@IsTest
private class ErpInvoiceSyncQueueableTest {
    private static List<Royalty_Statement__c> statements(Integer count, String prefix) {
        Account franchisee = TestDataFactory.franchisee('EQ-' + prefix, 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone(
            '997' + prefix.right(3),
            'South',
            50,
            true
        );
        Franchise_Outlet__c outlet = TestDataFactory.outlet(
            prefix,
            franchisee.Id,
            zone.Id,
            'Active',
            true
        );
        TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);

        List<Royalty_Statement__c> rows = new List<Royalty_Statement__c>();
        for (Integer index = 0; index < count; index++) {
            rows.add(
                TestDataFactory.statement(
                    prefix,
                    outlet.Id,
                    Date.newInstance(2015, 1, 1).addMonths(index),
                    100000,
                    false
                )
            );
        }
        insert rows;
        return rows;
    }

    private static List<Id> ids(List<Royalty_Statement__c> rows) {
        return new List<Id>(new Map<Id, Royalty_Statement__c>(rows).keySet());
    }

    @IsTest
    static void successStampsTheInvoiceAndPublishesEvents() {
        List<Royalty_Statement__c> rows = statements(3, 'EQS001');
        ErpHttpMock mock = ErpHttpMock.created('INV-ERP-20001');
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        new ErpInvoiceSyncQueueable(ids(rows), 1).execute(null);
        Test.stopTest();

        for (
            Royalty_Statement__c saved : [
                SELECT ERP_Sync_Status__c, Status__c, ERP_Invoice_Number__c
                FROM Royalty_Statement__c
                WHERE Id IN :rows
            ]
        ) {
            System.assertEquals(FranchiseConstants.ERP_SYNCED, saved.ERP_Sync_Status__c);
            System.assertEquals(FranchiseConstants.STATEMENT_INVOICED, saved.Status__c);
            System.assertEquals('INV-ERP-20001', saved.ERP_Invoice_Number__c);
        }
        System.assertEquals(3, mock.calls);
        System.assertEquals(3, EventPublisher.lastPublished.size());
        System.assertEquals(
            FranchiseConstants.EVENT_ROYALTY_SYNCED,
            EventPublisher.lastPublished[0].Event_Type_c__c
        );
    }

    @IsTest
    static void serverErrorOnTheFirstAttemptLogsAndQueuesAnotherAttempt() {
        List<Royalty_Statement__c> rows = statements(2, 'EQF001');
        String syncedStatus = FranchiseConstants.ERP_SYNCED;
        Test.setMock(HttpCalloutMock.class, new ErpHttpMock(500, '{"error":"down"}'));

        Test.startTest();
        new ErpInvoiceSyncQueueable(ids(rows), 1).execute(null);
        System.assertEquals(1, Limits.getQueueableJobs(), 'attempt 2 queued');
        Test.stopTest();

        System.assertEquals(
            2,
            [
                SELECT COUNT()
                FROM Error_Integration_Log__c
                WHERE Component_Name__c = 'ErpInvoiceSyncQueueable' AND Retry_Count__c = 1
            ]
        );
        System.assertEquals(
            0,
            [
                SELECT COUNT()
                FROM Royalty_Statement__c
                WHERE Id IN :rows AND ERP_Sync_Status__c = :syncedStatus
            ]
        );
    }

    @IsTest
    static void serverErrorOnTheLastAttemptMarksFailed() {
        List<Royalty_Statement__c> rows = statements(2, 'EQL001');
        String failedStatus = FranchiseConstants.ERP_FAILED;
        Test.setMock(HttpCalloutMock.class, new ErpHttpMock(500, '{"error":"down"}'));

        Test.startTest();
        new ErpInvoiceSyncQueueable(ids(rows), 2).execute(null);
        Integer emailInvocations = Limits.getEmailInvocations();
        Test.stopTest();

        System.assertEquals(
            2,
            [
                SELECT COUNT()
                FROM Royalty_Statement__c
                WHERE Id IN :rows AND ERP_Sync_Status__c = :failedStatus
            ]
        );
        System.assertEquals(1, emailInvocations, 'one email for the whole chunk');
    }

    @IsTest
    static void aBadRequestFailsAtOnceWithoutRetry() {
        List<Royalty_Statement__c> rows = statements(1, 'EQB001');
        String failedStatus = FranchiseConstants.ERP_FAILED;
        Test.setMock(HttpCalloutMock.class, new ErpHttpMock(400, '{"error":"bad"}'));

        Test.startTest();
        new ErpInvoiceSyncQueueable(ids(rows), 1).execute(null);
        System.assertEquals(0, Limits.getQueueableJobs(), 'no retry for a 4xx');
        Test.stopTest();

        Royalty_Statement__c saved = [
            SELECT ERP_Sync_Status__c
            FROM Royalty_Statement__c
            WHERE Id = :rows[0].Id
        ];
        System.assertEquals(failedStatus, saved.ERP_Sync_Status__c);
    }

    @IsTest
    static void aPartialOutageKeepsTheSuccesses() {
        List<Royalty_Statement__c> rows = statements(2, 'EQP001');
        String syncedStatus = FranchiseConstants.ERP_SYNCED;
        String failedStatus = FranchiseConstants.ERP_FAILED;
        Test.setMock(HttpCalloutMock.class, new FirstOkThenDown());

        Test.startTest();
        new ErpInvoiceSyncQueueable(ids(rows), 2).execute(null);
        Test.stopTest();

        System.assertEquals(
            1,
            [
                SELECT COUNT()
                FROM Royalty_Statement__c
                WHERE Id IN :rows AND ERP_Sync_Status__c = :syncedStatus
            ]
        );
        System.assertEquals(
            1,
            [
                SELECT COUNT()
                FROM Royalty_Statement__c
                WHERE Id IN :rows AND ERP_Sync_Status__c = :failedStatus
            ]
        );
    }

    @IsTest
    static void fortyStatementsUseTwoJobsAndStayInsideTheLimits() {
        List<Royalty_Statement__c> rows = statements(40, 'EQK001');
        String syncedStatus = FranchiseConstants.ERP_SYNCED;
        Test.setMock(HttpCalloutMock.class, ErpHttpMock.created('INV-ERP-30001'));

        Test.startTest();
        ErpSyncService.EnqueueResult result = ErpSyncService.enqueue(ids(rows));
        System.assertEquals(40, result.queued);
        System.assertEquals(2, Limits.getQueueableJobs(), 'chunks of 20');
        Test.stopTest();

        System.assertEquals(
            40,
            [
                SELECT COUNT()
                FROM Royalty_Statement__c
                WHERE Id IN :rows AND ERP_Sync_Status__c = :syncedStatus
            ]
        );
    }

    @IsTest
    static void aSecondRunSkipsStatementsAlreadySynced() {
        List<Royalty_Statement__c> rows = statements(1, 'EQR001');
        ErpHttpMock mock = ErpHttpMock.created('INV-ERP-40001');
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        new ErpInvoiceSyncQueueable(ids(rows), 1).execute(null);
        new ErpInvoiceSyncQueueable(ids(rows), 1).execute(null);
        Test.stopTest();

        System.assertEquals(1, mock.calls, 'no second callout for a synced statement');
    }

    private class FirstOkThenDown implements HttpCalloutMock {
        private Integer calls = 0;

        public HttpResponse respond(HttpRequest request) {
            calls++;
            HttpResponse response = new HttpResponse();
            response.setHeader('Content-Type', 'application/json');
            if (calls == 1) {
                response.setStatusCode(201);
                response.setBody('{"invoiceNumber":"INV-ERP-50001","status":"CREATED"}');
            } else {
                response.setStatusCode(500);
                response.setBody('{"error":"down"}');
            }
            return response;
        }
    }
}