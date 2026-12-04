/**
 * ErrorLogService: the one place Apex writes to Error_Integration_Log__c.
 * without sharing so a log row is written even when the running user cannot create log
records.
 * Note: if the surrounding transaction is rolled back (for example by addError), the row is
rolled back too.
 */
public without sharing class ErrorLogService {
    private static final Integer TEXT_LIMIT = 10000;
    /** Builds a row without inserting it (used by batches that log many rows at once). */
    public static Error_Integration_Log__c build(String source, String component, String severity, String message, String relatedId) {
        return new Error_Integration_Log__c(
            Source__c = source,
            Component_Name__c = truncate(component, 100),
            Severity__c = severity,
            Message__c = truncate(message, TEXT_LIMIT),
            Related_Record_Id__c = String.isBlank(relatedId) ? null : relatedId.left(18),
            Retry_Count__c = 0,
            Status__c = (severity == FranchiseConstants.LOG_INFO) ? 'Resolved' : 'New');
    }
    public static Id log(String source, String component, String severity, String message, String relatedId) {
        Error_Integration_Log__c row = build(source, component, severity, message, relatedId);
        Database.SaveResult result = Database.insert(row, false);
        return result.isSuccess() ? row.Id : null;
    }
    public static Id logException(String source, String component, Exception ex, String relatedId) {
        Error_Integration_Log__c row = build(source, component, FranchiseConstants.LOG_ERROR,
            ex.getTypeName() + ': ' + ex.getMessage(), relatedId);
        row.Stack_Trace__c = truncate(ex.getStackTraceString(), TEXT_LIMIT);
        Database.SaveResult result = Database.insert(row, false);
        return result.isSuccess() ? row.Id : null;
    }
    public static void logAll(List<Error_Integration_Log__c> rows) {
        if (rows != null && !rows.isEmpty()) {
            Database.insert(rows, false);
        }
    }
    private static String truncate(String value, Integer maxLength) {
        if (value == null) { return null; }
        return value.length() > maxLength ? value.substring(0, maxLength) : value;
    }
}