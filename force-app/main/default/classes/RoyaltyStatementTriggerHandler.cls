public with sharing class RoyaltyStatementTriggerHandler extends TriggerHandler {
    protected override String handlerName() { return 'RoyaltyStatementTriggerHandler'; }

    protected override void beforeInsert() {
        calculateFor((List<Royalty_Statement__c>) Trigger.new, null);
    }

    protected override void beforeUpdate() {
        calculateFor(
            (List<Royalty_Statement__c>) Trigger.new,
            (Map<Id, Royalty_Statement__c>) Trigger.oldMap
        );
    }

    protected override void afterUpdate() {
        Set<Id> fresh = onlyUnprocessed(
            Trigger.new,
            new List<String>{
                'Amount_Paid__c',
                'Due_Date__c',
                'Calculated_Royalty__c',
                'Ad_Fund_Fee__c'
            }
        );
        Map<Id, Royalty_Statement__c> oldMap = (Map<Id, Royalty_Statement__c>) Trigger.oldMap;
        Set<Id> outletIds = new Set<Id>();
        for (Royalty_Statement__c statement : (List<Royalty_Statement__c>) Trigger.new) {
            Royalty_Statement__c old = oldMap.get(statement.Id);
            Boolean moneyChanged = statement.Amount_Paid__c != old.Amount_Paid__c
                || statement.Due_Date__c != old.Due_Date__c
                || statement.Calculated_Royalty__c != old.Calculated_Royalty__c
                || statement.Ad_Fund_Fee__c != old.Ad_Fund_Fee__c;
            if (moneyChanged && fresh.contains(statement.Id)) {
                outletIds.add(statement.Outlet__c);
            }
        }
        outletIds.remove(null);
        if (outletIds.isEmpty()) {
            return;
        }
        Set<Id> franchiseeIds = new Set<Id>();
        for (Franchise_Outlet__c outlet :
            FranchiseOutletSelector.selectByIdsSystem(outletIds).values()) {
            franchiseeIds.add(outlet.Franchisee__c);
        }
        ExpansionBlockService.recalculate(franchiseeIds);
    }

    /** BR: runs when Gross Sales is new or changed (or the outlet changed) and the statement is not Synced to the ERP. */
    private void calculateFor(
        List<Royalty_Statement__c> statements,
        Map<Id, Royalty_Statement__c> oldMap
    ) {
        List<Royalty_Statement__c> toCalculate = new List<Royalty_Statement__c>();
        for (Royalty_Statement__c statement : statements) {
            if (statement.ERP_Sync_Status__c == FranchiseConstants.ERP_SYNCED) {
                continue;
            }

            Royalty_Statement__c old =
                (oldMap == null) ? null : oldMap.get(statement.Id);
            if (old == null ||
                statement.Gross_Sales__c != old.Gross_Sales__c ||
                statement.Outlet__c != old.Outlet__c) {
                toCalculate.add(statement);
            }
        }
        RoyaltyCalculatorService.calculate(toCalculate);
    }
}