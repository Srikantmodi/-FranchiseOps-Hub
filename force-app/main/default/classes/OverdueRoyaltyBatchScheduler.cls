/** Runs OverdueRoyaltyBatch every day at 01:00 (cron 0 0 1 * * ?). */
public with sharing class OverdueRoyaltyBatchScheduler implements Schedulable {
    public static final String JOB_NAME = 'FranchiseOps Overdue Royalty Daily';
    public static final String CRON = '0 0 1 * * ?';
    public void execute(SchedulableContext context) {
        Database.executeBatch(new OverdueRoyaltyBatch(), 200);
    }
    /** Safe to call twice: an existing job with the same name is aborted first. */
    public static Id scheduleDaily() {
        for (CronTrigger existing : [SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = :JOB_NAME]) {
            System.abortJob(existing.Id);
        }
        return System.schedule(JOB_NAME, CRON, new OverdueRoyaltyBatchScheduler());
    }
}