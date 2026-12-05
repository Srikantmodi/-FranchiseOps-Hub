@IsTest
private class ErpSyncServiceTest {
    private static Franchise_Outlet__c outlet(String code, String pin) {
        Account franchisee = TestDataFactory.franchisee('ES-' + code, 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone(pin, 'South', 10, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet(
            code,
            franchisee.Id,
            zone.Id,
            'Active',
            true
        );
        TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);
        return outlet;
    }

    private static Royalty_Statement__c statement(
        String code,
        Franchise_Outlet__c outletRecord,
        Integer monthsBack
    ) {
        return TestDataFactory.statement(
            code,
            outletRecord.Id,
            Date.today().addMonths(-monthsBack),
            800000,
            true
        );
    }

    private static Royalty_Statement__c reload(Id statementId) {
        return [
            SELECT Status__c, ERP_Sync_Status__c, ERP_Invoice_Number__c
            FROM Royalty_Statement__c
            WHERE Id = :statementId
        ];
    }

    @IsTest
    static void aCalculatedStatementIsQueued() {
        Royalty_Statement__c row = statement('ESQ001', outlet('ESQ001', '998101'), 0);
        Test.setMock(HttpCalloutMock.class, ErpHttpMock.created('INV-ERP-10001'));
        Test.startTest();
        ErpSyncService.EnqueueResult result = ErpSyncService.enqueue(new List<Id>{ row.Id });
        System.assertEquals(1, result.queued);
        System.assertEquals(0, result.refused);
        System.assertEquals('Queued', reload(row.Id).ERP_Sync_Status__c);
        Test.stopTest();
        System.assertEquals('Synced', reload(row.Id).ERP_Sync_Status__c, 'the job ran at stopTest');
    }

    @IsTest
    static void refusesWhatCannotBeSent() {
        Franchise_Outlet__c outletRecord = outlet('ESR001', '998102');
        Royalty_Statement__c invoiced = statement('ESR001', outletRecord, 1);
        invoiced.Status__c = FranchiseConstants.STATEMENT_INVOICED;
        invoiced.ERP_Sync_Status__c = FranchiseConstants.ERP_SYNCED;
        invoiced.ERP_Invoice_Number__c = 'INV-ERP-00099';
        update invoiced;

        Royalty_Statement__c queued = statement('ESR001', outletRecord, 2);
        queued.ERP_Sync_Status__c = FranchiseConstants.ERP_QUEUED;
        update queued;

        ErpSyncService.EnqueueResult result = ErpSyncService.enqueue(
            new List<Id>{ invoiced.Id, queued.Id }
        );
        System.assertEquals(0, result.queued);
        System.assertEquals(2, result.refused);
        System.assertEquals(2, result.messages.size());
        System.assert(
            result.messages[0].contains('Invoiced') ||
                result.messages[1].contains('Invoiced') ||
                result.messages[0].contains('already')
        );
    }

    @IsTest
    static void aPendingWaiverBlocksTheSync() {
        Royalty_Statement__c row = statement('ESW001', outlet('ESW001', '998103'), 0);
        Royalty_Statement__c selected = RoyaltyStatementSelector.selectForSyncSystem(
            new Set<Id>{ row.Id }
        )[0];
        System.assert(
            ErpSyncService.refusalReason(selected, 1).contains('waiver'),
            'a pending waiver must refuse sync'
        );
        System.assertEquals(null, ErpSyncService.refusalReason(selected, 0));
    }

    @IsTest
    static void firstFailureQueuesTheNextAttempt() {
        Royalty_Statement__c row = statement('ESF001', outlet('ESF001', '998104'), 0);
        row.ERP_Sync_Status__c = FranchiseConstants.ERP_QUEUED;
        update row;
        Test.setMock(HttpCalloutMock.class, ErpHttpMock.created('INV-ERP-10002'));

        Test.startTest();
        ErpSyncService.handleRetryable(new Set<Id>{ row.Id }, 1, 'ERP answered HTTP 500');
        System.assertEquals(1, Limits.getQueueableJobs(), 'attempt 2 was queued');
        Test.stopTest();

        System.assertNotEquals(FranchiseConstants.ERP_FAILED, reload(row.Id).ERP_Sync_Status__c);
    }

    @IsTest
    static void lastFailureMarksFailedLogsAndEmails() {
        Royalty_Statement__c row = statement('ESL001', outlet('ESL001', '998105'), 0);
        row.ERP_Sync_Status__c = FranchiseConstants.ERP_QUEUED;
        update row;

        Test.startTest();
        ErpSyncService.handleRetryable(new Set<Id>{ row.Id }, 2, 'ERP answered HTTP 500');
        Integer emailInvocations = Limits.getEmailInvocations();
        Test.stopTest();

        System.assertEquals(FranchiseConstants.ERP_FAILED, reload(row.Id).ERP_Sync_Status__c);
        System.assertEquals(1, emailInvocations);
        System.assertEquals(
            1,
            [
                SELECT COUNT()
                FROM Error_Integration_Log__c
                WHERE Component_Name__c = 'ErpSyncService' AND Severity__c = 'Error'
            ]
        );
    }

    @IsTest
    static void aSyncedStatementIsNeverMarkedFailed() {
        Royalty_Statement__c row = statement('ESS001', outlet('ESS001', '998106'), 0);
        row.ERP_Sync_Status__c = FranchiseConstants.ERP_SYNCED;
        row.Status__c = FranchiseConstants.STATEMENT_INVOICED;
        update row;

        ErpSyncService.markFailed(new Set<Id>{ row.Id }, 'late failure');
        System.assertEquals(FranchiseConstants.ERP_SYNCED, reload(row.Id).ERP_Sync_Status__c);
    }

    @IsTest
    static void emptyInputIsHarmless() {
        System.assertEquals(0, ErpSyncService.enqueue(new List<Id>()).queued);
        System.assertEquals(0, ErpSyncService.enqueue(null).queued);
    }
}