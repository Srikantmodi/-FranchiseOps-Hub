/** Safety net after a queueable crash; it retries only unhandled exceptions. */
public with sharing class ErpSyncFinalizer implements Finalizer {
    private List<Id> statementIds;
    private Integer attempt;

    public ErpSyncFinalizer(List<Id> statementIds, Integer attempt) {
        this.statementIds = statementIds;
        this.attempt = attempt;
    }

    public void execute(FinalizerContext context) {
        if (context.getResult() == ParentJobResult.UNHANDLED_EXCEPTION) {
            Exception failure = context.getException();
            ErrorLogService.log(
                FranchiseConstants.SOURCE_INTEGRATION,
                'ErpSyncFinalizer',
                FranchiseConstants.LOG_ERROR,
                'Sync job ' +
                    context.getAsyncApexJobId() +
                    ' crashed on attempt ' +
                    attempt +
                    ' for ' +
                    statementIds.size() +
                    ' statement(s): ' +
                    failure.getMessage(),
                null
            );
            ErpSyncService.handleRetryable(
                new Set<Id>(statementIds),
                attempt,
                failure.getMessage()
            );
        }
    }
}