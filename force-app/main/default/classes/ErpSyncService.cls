/**
 * ERP sync front door and the one place that decides retry or failure.
 * Used by the console controller, queueable, and finalizer.
 */
public with sharing class ErpSyncService {
    public static final Integer CHUNK_SIZE = 20;

    public class EnqueueResult {
        public Integer queued = 0;
        public Integer refused = 0;
        public List<String> messages = new List<String>();
    }

    /** Validates statements, marks them Queued, and starts one job per chunk of 20. */
    public static EnqueueResult enqueue(List<Id> statementIds) {
        EnqueueResult result = new EnqueueResult();
        if (statementIds == null || statementIds.isEmpty()) {
            return result;
        }

        Set<Id> ids = new Set<Id>(statementIds);
        List<Royalty_Statement__c> rows = RoyaltyStatementSelector.selectForSyncSystem(ids);
        Map<Id, Integer> pending = RoyaltyStatementSelector.countPendingWaiversSystem(ids);
        List<Royalty_Statement__c> accepted = new List<Royalty_Statement__c>();

        for (Royalty_Statement__c row : rows) {
            Integer pendingCount = pending.containsKey(row.Id) ? pending.get(row.Id) : 0;
            String reason = refusalReason(row, pendingCount);
            if (reason == null) {
                accepted.add(
                    new Royalty_Statement__c(
                        Id = row.Id,
                        ERP_Sync_Status__c = FranchiseConstants.ERP_QUEUED
                    )
                );
            } else {
                result.refused++;
                result.messages.add(row.POS_Period_Key__c + ': ' + reason);
            }
        }

        if (accepted.isEmpty()) {
            return result;
        }

        update accepted;
        result.queued = accepted.size();
        List<Id> chunk = new List<Id>();
        for (Royalty_Statement__c statement : accepted) {
            chunk.add(statement.Id);
            if (chunk.size() == CHUNK_SIZE) {
                System.enqueueJob(new ErpInvoiceSyncQueueable(chunk, 1));
                chunk = new List<Id>();
            }
        }
        if (!chunk.isEmpty()) {
            System.enqueueJob(new ErpInvoiceSyncQueueable(chunk, 1));
        }
        return result;
    }

    @TestVisible
    private static String refusalReason(
        Royalty_Statement__c row,
        Integer pendingWaivers
    ) {
        if (row.Status__c != FranchiseConstants.STATEMENT_CALCULATED) {
            return 'only statements in status Calculated can be sent (this one is ' +
                row.Status__c +
                ').';
        }
        if (row.ERP_Sync_Status__c == FranchiseConstants.ERP_SYNCED) {
            return 'already synced as invoice ' + row.ERP_Invoice_Number__c + '.';
        }
        if (row.ERP_Sync_Status__c == FranchiseConstants.ERP_QUEUED) {
            return 'already queued for sync.';
        }
        if (pendingWaivers > 0) {
            return 'a waiver is waiting for approval; the net payable may still change.';
        }
        return null;
    }

    /**
     * Retry below ERP_Max_Retries__c; otherwise mark the remaining statements Failed.
     * Only statements that are still not Synced are touched.
     */
    public static void handleRetryable(Set<Id> statementIds, Integer attempt, String reason) {
        List<Royalty_Statement__c> openStatements = notSynced(statementIds);
        if (openStatements.isEmpty()) {
            return;
        }

        if (attempt < ComplianceSettings.erpMaxRetries()) {
            List<Id> nextAttemptIds = new List<Id>();
            for (Royalty_Statement__c row : openStatements) {
                nextAttemptIds.add(row.Id);
            }
            AsyncOptions options = new AsyncOptions();
            if (!Test.isRunningTest()) {
                options.MinimumQueueableDelayInMinutes = 1;
            }
            System.enqueueJob(
                new ErpInvoiceSyncQueueable(nextAttemptIds, attempt + 1),
                options
            );
        } else {
            markFailed(statementIds, reason);
        }
    }

    /** Sets Failed, logs each failure, and emails Finance. */
    public static void markFailed(Set<Id> statementIds, String reason) {
        List<Royalty_Statement__c> openStatements = notSynced(statementIds);
        if (openStatements.isEmpty()) {
            return;
        }

        List<Royalty_Statement__c> updates = new List<Royalty_Statement__c>();
        List<Error_Integration_Log__c> logs = new List<Error_Integration_Log__c>();
        List<String> keys = new List<String>();
        for (Royalty_Statement__c row : openStatements) {
            updates.add(
                new Royalty_Statement__c(
                    Id = row.Id,
                    ERP_Sync_Status__c = FranchiseConstants.ERP_FAILED
                )
            );
            keys.add(row.POS_Period_Key__c);
            logs.add(
                ErrorLogService.build(
                    FranchiseConstants.SOURCE_INTEGRATION,
                    'ErpSyncService',
                    FranchiseConstants.LOG_ERROR,
                    'ERP sync marked Failed for ' + row.POS_Period_Key__c + ': ' + reason,
                    String.valueOf(row.Id)
                )
            );
        }

        List<Database.SaveResult> saveResults = Database.update(updates, false);
        for (Integer index = 0; index < saveResults.size(); index++) {
            if (!saveResults[index].isSuccess()) {
                logs.add(
                    ErrorLogService.build(
                        FranchiseConstants.SOURCE_INTEGRATION,
                        'ErpSyncService',
                        FranchiseConstants.LOG_ERROR,
                        'Could not mark statement Failed: ' +
                            saveResults[index].getErrors()[0].getMessage(),
                        String.valueOf(updates[index].Id)
                    )
                );
            }
        }
        ErrorLogService.logAll(logs);
        sendFailureEmail(keys, reason);
    }

    private static List<Royalty_Statement__c> notSynced(Set<Id> statementIds) {
        List<Royalty_Statement__c> openStatements = new List<Royalty_Statement__c>();
        if (statementIds == null || statementIds.isEmpty()) {
            return openStatements;
        }
        for (
            Royalty_Statement__c row : RoyaltyStatementSelector.selectForSyncSystem(statementIds)
        ) {
            if (row.ERP_Sync_Status__c != FranchiseConstants.ERP_SYNCED) {
                openStatements.add(row);
            }
        }
        return openStatements;
    }

    /** Emails Finance group members, or the running user if the group has no members. */
    private static void sendFailureEmail(List<String> keys, String reason) {
        Set<Id> userIds = new Set<Id>();
        for (
            GroupMember member : [
                SELECT UserOrGroupId
                FROM GroupMember
                WHERE Group.DeveloperName = 'Finance_Group'
            ]
        ) {
            if (String.valueOf(member.UserOrGroupId).startsWith('005')) {
                userIds.add(member.UserOrGroupId);
            }
        }

        List<String> addresses = new List<String>();
        for (User user : [SELECT Email FROM User WHERE Id IN :userIds AND IsActive = true]) {
            addresses.add(user.Email);
        }
        if (addresses.isEmpty()) {
            addresses.add(UserInfo.getUserEmail());
        }

        Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
        email.setToAddresses(addresses);
        email.setSubject(
            'FranchiseOps Hub: ERP invoice sync failed for ' +
            keys.size() +
            ' statement(s)'
        );
        email.setPlainTextBody(
            'The ERP sync could not be completed after all attempts.\nStatements: ' +
            String.join(keys, ', ') +
            '\nLast reason: ' +
            reason +
            '\nOpen the statement, check the Error Integration Log, and send it again from the console once the ERP is back.'
        );
        try {
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ email });
        } catch (Exception emailError) {
            ErrorLogService.log(
                FranchiseConstants.SOURCE_INTEGRATION,
                'ErpSyncService',
                FranchiseConstants.LOG_WARNING,
                'Failure email not sent: ' + emailError.getMessage(),
                null
            );
        }
    }
}