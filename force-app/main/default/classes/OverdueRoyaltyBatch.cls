/**
 * OverdueRoyaltyBatch (BR-15). Recomputes the late penalty of every overdue statement.
 * The value is ASSIGNED from days overdue each run, never added, so reruns cannot compound or
 * double count.
 * Penalty = (Calculated_Royalty__c + Ad_Fund_Fee__c) x tier percentage, rounded half-up.
 * Tiers start at day 6 (5-day grace).
 */
public with sharing class OverdueRoyaltyBatch
    implements Database.Batchable<SObject>, Database.Stateful {
    @TestVisible private static final String PENALTY_PREFIX = 'Late penalty:';
    public Integer processed = 0;
    public Integer updated = 0;
    public Integer failed = 0;

    public Database.QueryLocator start(Database.BatchableContext context) {
        return RoyaltyStatementSelector.queryLocatorOverdueSystem();
    }

    public void execute(Database.BatchableContext context, List<Royalty_Statement__c> scope) {
        List<Royalty_Statement__c> changed = new List<Royalty_Statement__c>();
        for (Royalty_Statement__c statement : scope) {
            processed++;
            Integer days = statement.Due_Date__c.daysBetween(Date.today());
            Decimal pct = ComplianceSettings.penaltyPct(days);
            Decimal royalty = statement.Calculated_Royalty__c == null
                ? 0
                : statement.Calculated_Royalty__c;
            Decimal adFund = statement.Ad_Fund_Fee__c == null
                ? 0
                : statement.Ad_Fund_Fee__c;
            Decimal penalty = ((royalty + adFund) * pct / 100)
                .setScale(2, RoundingMode.HALF_UP);
            Decimal current = statement.Late_Penalty__c == null
                ? 0
                : statement.Late_Penalty__c;
            if (current != penalty) {
                changed.add(new Royalty_Statement__c(
                    Id = statement.Id,
                    Late_Penalty__c = penalty,
                    Calculation_Notes__c = withPenaltyNote(
                        statement.Calculation_Notes__c,
                        pct,
                        royalty,
                        adFund,
                        penalty
                    )
                ));
            }
        }

        if (changed.isEmpty()) {
            return;
        }

        // the handler has nothing to do for a penalty; the block is recalculated once in finish()
        TriggerHandler.bypass('RoyaltyStatementTriggerHandler');
        List<Database.SaveResult> results = Database.update(changed, false);
        TriggerHandler.clearBypass('RoyaltyStatementTriggerHandler');
        List<Error_Integration_Log__c> logs = new List<Error_Integration_Log__c>();
        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                updated++;
            } else {
                failed++;
                logs.add(ErrorLogService.build(
                    FranchiseConstants.SOURCE_BATCH,
                    'OverdueRoyaltyBatch',
                    FranchiseConstants.LOG_ERROR,
                    'Late penalty not saved: ' + results[i].getErrors()[0].getMessage(),
                    String.valueOf(changed[i].Id)
                ));
            }
        }
        ErrorLogService.logAll(logs);
    }

    public void finish(Database.BatchableContext context) {
        Integer blockChanges = ExpansionBlockService.recalculateAll();
        String jobId = (context == null) ? null : String.valueOf(context.getJobId());
        ErrorLogService.log(
            FranchiseConstants.SOURCE_BATCH,
            'OverdueRoyaltyBatch',
            FranchiseConstants.LOG_INFO,
            'Overdue royalty run finished: ' + processed + ' statements processed, ' +
                updated + ' penalties changed, ' + failed + ' failed, ' +
                blockChanges + ' expansion blocks changed.',
            jobId
        );
    }

    /** Replaces the previous penalty line instead of adding another one. */
    @TestVisible
    private static String withPenaltyNote(
        String notes,
        Decimal pct,
        Decimal royalty,
        Decimal adFund,
        Decimal penalty
    ) {
        List<String> kept = new List<String>();
        if (notes != null) {
            for (String line : notes.split('\n')) {
                if (!line.startsWith(PENALTY_PREFIX) && String.isNotBlank(line)) {
                    kept.add(line);
                }
            }
        }
        if (penalty > 0) {
            kept.add(
                PENALTY_PREFIX + ' (' + royalty + ' + ' + adFund + ') x ' + pct +
                '% = ' + penalty + ', computed on ' + String.valueOf(Date.today()) + '.'
            );
        }
        String joined = String.join(kept, '\n');
        return String.isBlank(joined) ? null : joined.left(2000);
    }
}