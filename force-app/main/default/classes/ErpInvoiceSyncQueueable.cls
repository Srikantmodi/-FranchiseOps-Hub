/**
 * Sends up to 20 statements to the ERP: all callouts first, then DML.
 */
public with sharing class ErpInvoiceSyncQueueable implements Queueable, Database.AllowsCallouts {
    private List<Id> statementIds;
    private Integer attempt;

    public ErpInvoiceSyncQueueable(List<Id> statementIds, Integer attempt) {
        this.statementIds = statementIds;
        this.attempt = attempt;
    }

    public void execute(QueueableContext context) {
        if (context != null) {
            System.attachFinalizer(new ErpSyncFinalizer(statementIds, attempt));
        }

        List<Royalty_Statement__c> succeeded = new List<Royalty_Statement__c>();
        List<EventPublisher.EventData> eventCandidates = new List<EventPublisher.EventData>();
        List<Error_Integration_Log__c> logs = new List<Error_Integration_Log__c>();
        Set<Id> retryable = new Set<Id>();
        Set<Id> permanent = new Set<Id>();
        String retryReason;
        String permanentReason;

        for (
            Royalty_Statement__c row : RoyaltyStatementSelector.selectForSyncSystem(
                new Set<Id>(statementIds)
            )
        ) {
            if (
                row.ERP_Sync_Status__c == FranchiseConstants.ERP_SYNCED ||
                row.Status__c != FranchiseConstants.STATEMENT_CALCULATED
            ) {
                continue;
            }

            try {
                ErpBillingClient.Result result = ErpBillingClient.createInvoice(row);
                succeeded.add(
                    new Royalty_Statement__c(
                        Id = row.Id,
                        ERP_Invoice_Number__c = result.invoiceNumber,
                        ERP_Sync_Status__c = FranchiseConstants.ERP_SYNCED,
                        Status__c = FranchiseConstants.STATEMENT_INVOICED
                    )
                );
                eventCandidates.add(
                    new EventPublisher.EventData(
                        FranchiseConstants.EVENT_ROYALTY_SYNCED,
                        row.Outlet__c,
                        row.Outlet__r.Franchisee__c,
                        null
                    )
                );
            } catch (ErpBillingClient.ErpException failure) {
                Error_Integration_Log__c log = ErrorLogService.build(
                    FranchiseConstants.SOURCE_INTEGRATION,
                    'ErpInvoiceSyncQueueable',
                    FranchiseConstants.LOG_ERROR,
                    'Attempt ' +
                        attempt +
                        ' for ' +
                        row.POS_Period_Key__c +
                        ' failed: ' +
                        failure.getMessage() +
                        ' | payload: ' +
                        failure.payload,
                    String.valueOf(row.Id)
                );
                log.Retry_Count__c = attempt;
                logs.add(log);
                if (failure.retryable) {
                    retryable.add(row.Id);
                    retryReason = failure.getMessage();
                } else {
                    permanent.add(row.Id);
                    permanentReason = failure.getMessage();
                }
            }
        }

        List<EventPublisher.EventData> events = new List<EventPublisher.EventData>();
        if (!succeeded.isEmpty()) {
            List<Database.SaveResult> saveResults = Database.update(succeeded, false);
            for (Integer index = 0; index < saveResults.size(); index++) {
                if (saveResults[index].isSuccess()) {
                    events.add(eventCandidates[index]);
                } else {
                    logs.add(
                        ErrorLogService.build(
                            FranchiseConstants.SOURCE_INTEGRATION,
                            'ErpInvoiceSyncQueueable',
                            FranchiseConstants.LOG_ERROR,
                            'ERP accepted the invoice but the statement was not saved: ' +
                                saveResults[index].getErrors()[0].getMessage(),
                            String.valueOf(succeeded[index].Id)
                        )
                    );
                }
            }
            EventPublisher.publishAll(events);
        }

        ErrorLogService.logAll(logs);
        if (!permanent.isEmpty()) {
            ErpSyncService.markFailed(permanent, permanentReason);
        }
        if (!retryable.isEmpty()) {
            ErpSyncService.handleRetryable(retryable, attempt, retryReason);
        }
    }
}