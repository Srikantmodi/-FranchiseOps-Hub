@IsTest
private class ErrorLogServiceTest {
    @IsTest
    static void logWritesOneRowWithAllFields() {
        Id rowId = ErrorLogService.log(FranchiseConstants.SOURCE_BATCH, 'UnitTest', FranchiseConstants.LOG_WARNING, 'Something odd', '001000000000001AAA');
        System.assertNotEquals(null, rowId);
        Error_Integration_Log__c row = [SELECT Source__c, Component_Name__c, Severity__c, Message__c, Related_Record_Id__c, Retry_Count__c, Status__c
                                        FROM Error_Integration_Log__c WHERE Id = :rowId];
        System.assertEquals('Batch', row.Source__c);
        System.assertEquals('UnitTest', row.Component_Name__c);
        System.assertEquals('Warning', row.Severity__c);
        System.assertEquals('Something odd', row.Message__c);
        System.assertEquals('001000000000001AAA', row.Related_Record_Id__c);
        System.assertEquals(0, row.Retry_Count__c);
        System.assertEquals('New', row.Status__c);
    }
    @IsTest
    static void infoRowsAreMarkedResolved() {
        Id rowId = ErrorLogService.log(FranchiseConstants.SOURCE_BATCH, 'UnitTest', FranchiseConstants.LOG_INFO, 'All good', null);
        System.assertEquals('Resolved', [SELECT Status__c FROM Error_Integration_Log__c WHERE Id = :rowId].Status__c);
    }
    @IsTest
    static void logExceptionKeepsTypeMessageAndStackTrace() {
        Id rowId;
        try {
            Integer boom = 1 / 0;
        } catch (Exception e) {
            rowId = ErrorLogService.logException(FranchiseConstants.SOURCE_TRIGGER, 'UnitTest', e, null);
        }
        Error_Integration_Log__c row = [SELECT Severity__c, Message__c, Stack_Trace__c FROM Error_Integration_Log__c WHERE Id = :rowId];
        System.assertEquals('Error', row.Severity__c);
        System.assert(row.Message__c.contains('MathException'), 'message starts with the exception type');
        System.assertNotEquals(null, row.Stack_Trace__c);
    }
    @IsTest
    static void veryLongMessagesAreTruncated() {
        Id rowId = ErrorLogService.log(FranchiseConstants.SOURCE_FLOW, 'UnitTest', FranchiseConstants.LOG_ERROR, 'x'.repeat(12000), null);
        System.assertEquals(10000, [SELECT Message__c FROM Error_Integration_Log__c WHERE Id = :rowId].Message__c.length());
    }
     @IsTest
    static void logAllInsertsEveryRowAndToleratesAnEmptyList() {
        ErrorLogService.logAll(null);
        ErrorLogService.logAll(new List<Error_Integration_Log__c>());
        List<Error_Integration_Log__c> rows = new List<Error_Integration_Log__c>{
            ErrorLogService.build('Batch', 'UnitTest', 'Warning', 'one', null),
            ErrorLogService.build('Batch', 'UnitTest', 'Warning', 'two', null)
        };
        ErrorLogService.logAll(rows);
        System.assertEquals(2, [SELECT COUNT() FROM Error_Integration_Log__c WHERE Component_Name__c = 'UnitTest']);
    }
}