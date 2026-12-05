@IsTest
private class FranchiseOpsConsoleControllerTest {

    /** Stub for the ERP callout made by the queueable that ErpSyncService starts (P15). */
    private class OkMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest request) {
            HttpResponse response = new HttpResponse();
            response.setStatusCode(201);
            response.setHeader('Content-Type', 'application/json');
            response.setBody('{"invoiceNumber":"INV-TEST-1","status":"CREATED"}');
            return response;
        }
    }

    @TestSetup
    static void setup() {
        // users and permission set assignments are setup objects: create them inside runAs (mixed DML)
        System.runAs(new User(Id = UserInfo.getUserId())) {
            User viewer = TestDataFactory.user('cviewer', true);
            TestDataFactory.user('cnoperm', true);
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (PermissionSet permissionSet : [SELECT Id FROM PermissionSet WHERE Name IN ('PS_Core_Read', 'PS_Console_Access')]) {
                assignments.add(new PermissionSetAssignment(AssigneeId = viewer.Id, PermissionSetId = permissionSet.Id));
            }
            insert assignments;
        }
    }

    private static Franchise_Outlet__c outlet(String code, String pin, String region, String status, Account franchisee) {
        Territory_Zone__c zone = TestDataFactory.zone(pin, region, 50, true);
        Franchise_Outlet__c record = TestDataFactory.outlet(code, franchisee.Id, zone.Id, status, true);
        TestDataFactory.agreement(record.Id, 'FLAT', null, true);
        return record;
    }

    private static User userByAlias(String alias) {
        return [SELECT Id FROM User WHERE Alias = :alias];
    }

    /** One franchisee, one Active outlet, one statement 70 days overdue (outstanding 7,000) and one open Critical notice. */
    private static Franchise_Outlet__c fullScenario() {
        Account franchisee = TestDataFactory.franchisee('CT-001', 'South', true);
        Franchise_Outlet__c record = outlet('CTA001', '999801', 'South', 'Active', franchisee);
        Royalty_Statement__c statement = TestDataFactory.statement('CTA001', record.Id, Date.today().addMonths(-4), 100000, true);
        statement.Due_Date__c = Date.today().addDays(-70);
        update statement;
        TestDataFactory.cureNotice(record.Id, 'Critical', true);
        return record;
    }

    @IsTest
    static void rowsAndKpisForTheRunningUser() {
        fullScenario();
        FranchiseOpsConsoleController.ConsoleData data = FranchiseOpsConsoleController.getConsoleData('{}');
        System.assertEquals(1, data.rows.size());
        FranchiseOpsConsoleController.OutletRow row = data.rows[0];
        System.assertEquals('CTA001', row.code);
        System.assertEquals('Test Franchisee CT-001', row.franchisee);
        System.assertEquals('Express Kiosk', row.format);
        System.assertEquals('South', row.region);
        System.assertEquals(7000, row.outstanding);
        System.assertEquals(7000, data.kpis.totalOutstanding);
        System.assertEquals(1, data.kpis.overdueStatements);
        System.assertEquals(1, data.kpis.openCureNotices);
        System.assertEquals(1, data.kpis.blockedFranchisees);
        System.assertEquals(false, data.truncated);
    }

    @IsTest
    static void filtersNarrowTheRowsAndTheKpis() {
        Account franchisee = TestDataFactory.franchisee('CT-002', 'South', true);
        outlet('CTF001', '999801', 'South', 'Active', franchisee);
        outlet('CTF002', '999802', 'North', 'Suspended', franchisee);

        System.assertEquals(2, FranchiseOpsConsoleController.getConsoleData(null).rows.size());
        System.assertEquals(1, FranchiseOpsConsoleController.getConsoleData('{"region":"North"}').rows.size());
        System.assertEquals('CTF002', FranchiseOpsConsoleController.getConsoleData('{"region":"North"}').rows[0].code);
        System.assertEquals(1, FranchiseOpsConsoleController.getConsoleData('{"status":"Active"}').rows.size());
        System.assertEquals(2, FranchiseOpsConsoleController.getConsoleData('{"format":"Express Kiosk"}').rows.size());
        System.assertEquals(0, FranchiseOpsConsoleController.getConsoleData('{"format":"Flagship Store"}').rows.size());
        System.assertEquals(1, FranchiseOpsConsoleController.getConsoleData('{"searchTerm":"ctf001"}').rows.size(), 'search by code, any case');
        System.assertEquals(2, FranchiseOpsConsoleController.getConsoleData('{"searchTerm":"Test Franchisee CT-002"}').rows.size(), 'search by franchisee name');
        System.assertEquals(0, FranchiseOpsConsoleController.getConsoleData('{"region":"North","status":"Active"}').rows.size(), 'filters combine with AND');
    }

    @IsTest
    static void aTextThatLooksLikeSoqlIsJustText() {
        Account franchisee = TestDataFactory.franchisee('CT-003', 'South', true);
        outlet('CTI001', '999803', 'South', 'Active', franchisee);
        FranchiseOpsConsoleController.ConsoleData data =
            FranchiseOpsConsoleController.getConsoleData('{"searchTerm":"\' OR Name != \'"}');
        System.assertEquals(0, data.rows.size(), 'the quote characters were data, not query text');
        System.assertEquals(0, FranchiseOpsConsoleController.getConsoleData('{"searchTerm":"%"}').rows.size(), 'a percent sign is escaped and matches nothing');
    }

    @IsTest
    static void aBrokenFilterGivesAReadableError() {
        try {
            FranchiseOpsConsoleController.getConsoleData('{not json');
            System.assert(false, 'an exception was expected');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('filter could not be read'), e.getMessage());
        }
    }

    @IsTest
    static void theTableIsCappedAndSaysSo() {
        Account franchisee = TestDataFactory.franchisee('CT-004', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999804', 'South', 50, true);
        List<Franchise_Outlet__c> outlets = new List<Franchise_Outlet__c>();
        for (Integer i = 0; i < 8; i++) {
            outlets.add(TestDataFactory.outlet('CTT' + String.valueOf(i).leftPad(3, '0'), franchisee.Id, zone.Id, 'Site Applied', false));
        }
        insert outlets;
        FranchiseOpsConsoleController.rowLimit = 5;
        FranchiseOpsConsoleController.ConsoleData data = FranchiseOpsConsoleController.getConsoleData('{}');
        System.assertEquals(5, data.rows.size());
        System.assertEquals(true, data.truncated);
        System.assertEquals(5, data.rowLimit);
    }

    @IsTest
    static void aUserWithoutAnyAccessGetsAClearMessage() {
        Account franchisee = TestDataFactory.franchisee('CT-005', 'South', true);
        outlet('CTN001', '999805', 'South', 'Active', franchisee);
        System.runAs(userByAlias('cnoperm')) {
            try {
                FranchiseOpsConsoleController.getConsoleData('{}');
                System.assert(false, 'an exception was expected');
            } catch (AuraHandledException e) {
                System.assert(e.getMessage().contains('do not have access'), e.getMessage());
            }
        }
    }

    @IsTest
    static void aUserWithReadAccessButNoSharingSeesNoRows() {
        Account franchisee = TestDataFactory.franchisee('CT-006', 'South', true);
        outlet('CTV001', '999806', 'South', 'Active', franchisee);
        System.runAs(userByAlias('cviewer')) {
            FranchiseOpsConsoleController.ConsoleData data = FranchiseOpsConsoleController.getConsoleData('{}');
            System.assertEquals(0, data.rows.size(), 'the data is Private: the user owns nothing and nothing is shared');
            System.assertEquals(false, data.canSeeMoney, 'PS_Core_Read gives no access to royalty statements');
            System.assertEquals(null, data.kpis.totalOutstanding, 'not available, never a fake zero (D-66)');
        }
    }

    @IsTest
    static void detailShowsTheLatestThreeStatementsAuditsAndNotices() {
        Account franchisee = TestDataFactory.franchisee('CT-007', 'South', true);
        Franchise_Outlet__c record = outlet('CTD001', '999807', 'South', 'Active', franchisee);
        for (Integer i = 1; i <= 4; i++) {
            TestDataFactory.statement('CTD001', record.Id, Date.today().addMonths(-i), 100000, true);
        }
        Store_Audit__c audit = TestDataFactory.audit('CTD001-1', record.Id, UserInfo.getUserId(), true);
        TestDataFactory.auditItem(audit.Id, 10, 'Pass', false, true);
        TestDataFactory.auditItem(audit.Id, 10, 'Fail', false, true);
        TestDataFactory.cureNotice(record.Id, 'Standard', true);

        FranchiseOpsConsoleController.OutletDetail detail = FranchiseOpsConsoleController.getOutletDetail(record.Id);
        System.assertEquals('CTD001', detail.code);
        System.assertEquals('Test Zone 999807', detail.zone);
        System.assertEquals(3, detail.statements.size(), 'the last three of four');
        System.assertEquals(1, detail.audits.size());
        System.assertEquals(1, detail.audits[0].passCount);
        System.assertEquals(1, detail.audits[0].failCount);
        System.assertEquals(1, detail.notices.size());
        System.assertEquals(true, detail.statements[0].syncable, 'Calculated and not Synced');
        System.assertEquals(true, detail.canSeeStatements);
    }

    @IsTest
    static void syncInvoiceNeedsThePermission() {
        Account franchisee = TestDataFactory.franchisee('CT-008', 'South', true);
        Franchise_Outlet__c record = outlet('CTS001', '999808', 'South', 'Active', franchisee);
        Royalty_Statement__c statement = TestDataFactory.statement('CTS001', record.Id, Date.today().addMonths(-1), 100000, true);
        FranchiseOpsConsoleController.syncPermissionOverride = false;
        try {
            FranchiseOpsConsoleController.syncInvoice(statement.Id);
            System.assert(false, 'an exception was expected');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('Can Trigger ERP Sync'), e.getMessage());
        }
    }

    @IsTest
    static void syncInvoiceQueuesACalculatedStatement() {
        Account franchisee = TestDataFactory.franchisee('CT-009', 'South', true);
        Franchise_Outlet__c record = outlet('CTQ001', '999809', 'South', 'Active', franchisee);
        Royalty_Statement__c statement = TestDataFactory.statement('CTQ001', record.Id, Date.today().addMonths(-1), 100000, true);
        FranchiseOpsConsoleController.syncPermissionOverride = true;
        Test.setMock(HttpCalloutMock.class, new OkMock());

        Test.startTest();
        FranchiseOpsConsoleController.SyncResult result = FranchiseOpsConsoleController.syncInvoice(statement.Id);
        Test.stopTest();

        System.assertEquals(1, result.queued);
        System.assertEquals(0, result.refused);
    }

    @IsTest
    static void syncInvoiceRefusesAStatementThatIsNotCalculated() {
        Account franchisee = TestDataFactory.franchisee('CT-010', 'South', true);
        Franchise_Outlet__c record = outlet('CTR001', '999810', 'South', 'Active', franchisee);
        Royalty_Statement__c statement = TestDataFactory.statement('CTR001', record.Id, Date.today().addMonths(-1), 100000, true);
        statement.Status__c = 'Invoiced';
        update statement;
        FranchiseOpsConsoleController.syncPermissionOverride = true;
        try {
            FranchiseOpsConsoleController.syncInvoice(statement.Id);
            System.assert(false, 'an exception was expected');
        } catch (AuraHandledException e) {
            System.assert(e.getMessage().contains('Only a Calculated statement'), e.getMessage());
        }
    }

    @IsTest
    static void recheckEligibilityReusesTheSharedRule() {
        Account franchisee = TestDataFactory.franchisee('CT-011', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999811', 'South', 1, true);
        Franchise_Outlet__c record = TestDataFactory.outlet('CTE001', franchisee.Id, zone.Id, 'Active', true);
        FranchiseOpsConsoleController.EligibilityResult result = FranchiseOpsConsoleController.recheckEligibility(record.Id);
        System.assertEquals(false, result.isEligible);
        System.assertEquals('ZONE_FULL', result.reasonCodes, 'the outlet itself holds the only slot');
        System.assert(result.message.startsWith('Not eligible'), result.message);
    }

    @IsTest
    static void oneHundredFiftyOutletsUseAFewQueries() {
        Account franchisee = TestDataFactory.franchisee('CT-012', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999812', 'South', 50, true);
        List<Franchise_Outlet__c> outlets = new List<Franchise_Outlet__c>();
        for (Integer i = 0; i < 150; i++) {
            outlets.add(TestDataFactory.outlet('CTG' + String.valueOf(i).leftPad(3, '0'), franchisee.Id, zone.Id, 'Site Applied', false));
        }
        insert outlets;
        Test.startTest();
        Integer before = Limits.getQueries();
        FranchiseOpsConsoleController.ConsoleData data = FranchiseOpsConsoleController.getConsoleData('{}');
        Integer used = Limits.getQueries() - before;
        Test.stopTest();
        System.assertEquals(150, data.rows.size());
        System.assert(used <= 8, 'SOQL queries used: ' + used);
    }
}