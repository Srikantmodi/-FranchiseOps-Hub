@IsTest
private class AuditSharingServiceTest {
    @TestSetup
    static void setup() {
        // users are setup objects: create them inside runAs so they can share a test with ordinary records
        System.runAs(new User(Id = UserInfo.getUserId())) {
            TestDataFactory.user('aud1', true);
            TestDataFactory.user('aud2', true);
        }
    }
    private static List<User> auditors() {
        return [SELECT Id FROM User WHERE Alias IN ('aud1', 'aud2') ORDER BY Alias];
    }
    private static Franchise_Outlet__c outlet(String code, String pin) {
        Account franchisee = TestDataFactory.franchisee('AS-' + code, 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone(pin, 'South', 10, true);
        return TestDataFactory.outlet(code, franchisee.Id, zone.Id, 'Active', true);
    }
    private static List<Store_Audit__Share> rows(Id auditId) {
        return StoreAuditSelector.selectRotatingSharesSystem(new Set<Id>{ auditId });
    }
    @IsTest
    static void insertGrantsEditToTheAssignedAuditor() {
        List<User> users = auditors();
        Franchise_Outlet__c o = outlet('ASI001', '999801');
        Store_Audit__c audit = TestDataFactory.audit('ASI001-1', o.Id, users[0].Id, true);
        List<Store_Audit__Share> shares = rows(audit.Id);
        System.assertEquals(1, shares.size());
        System.assertEquals(users[0].Id, shares[0].UserOrGroupId);
        System.assertEquals('Edit', shares[0].AccessLevel);
    }
    @IsTest
    static void lockingReducesTheAuditorToRead() {
        List<User> users = auditors();
        Franchise_Outlet__c o = outlet('ASL001', '999802');
        Store_Audit__c audit = TestDataFactory.audit('ASL001-1', o.Id, users[0].Id, true);
        audit.Audit_Status__c = 'In Progress';
        update audit;
        TestDataFactory.auditItem(audit.Id, 10, 'Pass', false, true);
        audit.Audit_Status__c = 'Locked';
        update audit;
        List<Store_Audit__Share> shares = rows(audit.Id);
        System.assertEquals(1, shares.size(), 'still exactly one row');
        System.assertEquals('Read', shares[0].AccessLevel);
    }

    @IsTest
    static void reassigningRemovesThePreviousAuditor() {
        List<User> users = auditors();
        Franchise_Outlet__c o = outlet('ASR001', '999803');
        Store_Audit__c audit = TestDataFactory.audit('ASR001-1', o.Id, users[0].Id, true);
        audit.Assigned_Auditor__c = users[1].Id;
        update audit;
        List<Store_Audit__Share> shares = rows(audit.Id);
        System.assertEquals(1, shares.size());
        System.assertEquals(users[1].Id, shares[0].UserOrGroupId, 'only the new auditor remains');
        System.assertEquals('Edit', shares[0].AccessLevel);
    }
    @IsTest
    static void anAuditorWhoIsAlsoTheOwnerGetsNoRow() {
        Franchise_Outlet__c o = outlet('ASO001', '999804');
        Store_Audit__c audit = TestDataFactory.audit('ASO001-1', o.Id, UserInfo.getUserId(), true);
        System.assertEquals(0, rows(audit.Id).size());
    }
    @IsTest
    static void syncIsIdempotentAndBulkSafe() {
        List<User> users = auditors();
        Franchise_Outlet__c o = outlet('ASB001', '999805');
        TriggerHandler.bypass('StoreAuditTriggerHandler');
        List<Store_Audit__c> audits = new List<Store_Audit__c>();
        for (Integer i = 0; i < 100; i++) {
            audits.add(TestDataFactory.audit('ASB001-' + i, o.Id, users[0].Id, false));
        }
        insert audits;
        TriggerHandler.clearBypass('StoreAuditTriggerHandler');
        Set<Id> ids = new Map<Id, Store_Audit__c>(audits).keySet();
        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        Integer dmlBefore = Limits.getDmlStatements();
        AuditSharingService.SyncResult first = AuditSharingService.sync(ids);
        Integer queriesUsed = Limits.getQueries() - queriesBefore;
        Integer dmlUsed = Limits.getDmlStatements() - dmlBefore;
        Test.stopTest();
        System.assertEquals(100, first.inserted);
        System.assertEquals(0, first.failed);
        System.assert(queriesUsed <= 3, 'SOQL queries used: ' + queriesUsed);
        System.assert(dmlUsed <= 2, 'DML statements used: ' + dmlUsed);

        AuditSharingService.SyncResult second = AuditSharingService.sync(ids);
        System.assertEquals(0, second.inserted);
        System.assertEquals(0, second.deleted);
    }

    @IsTest
    static void syncAllReconcilesAudits() {
        List<User> users = auditors();
        Franchise_Outlet__c o = outlet('ASA001', '999806');
        TriggerHandler.bypass('StoreAuditTriggerHandler');
        TestDataFactory.audit('ASA001-1', o.Id, users[0].Id, true);
        TriggerHandler.clearBypass('StoreAuditTriggerHandler');

        Test.startTest();
        AuditSharingService.SyncResult result = AuditSharingService.syncAll();
        Test.stopTest();

        System.assertEquals(1, result.inserted);
        System.assertEquals(0, result.failed);
    }

    @IsTest
    static void failedShareInsertIsReported() {
        User inactiveAuditor = TestDataFactory.user('audinactive', true);
        System.runAs(new User(Id = UserInfo.getUserId())) {
            inactiveAuditor.IsActive = false;
            update inactiveAuditor;
        }

        Franchise_Outlet__c o = outlet('ASE001', '999807');
        TriggerHandler.bypass('StoreAuditTriggerHandler');
        Store_Audit__c audit =
            TestDataFactory.audit('ASE001-1', o.Id, inactiveAuditor.Id, true);
        TriggerHandler.clearBypass('StoreAuditTriggerHandler');

        AuditSharingService.SyncResult result =
            AuditSharingService.sync(new Set<Id>{ audit.Id });

        System.assertEquals(1, result.failed);
        System.assertEquals(0, result.inserted);
    }

    @IsTest
    static void nothingToDoIsHarmless() {
        AuditSharingService.SyncResult result = AuditSharingService.sync(new Set<Id>());
        System.assertEquals(0, result.inserted + result.deleted + result.failed);
    }
}