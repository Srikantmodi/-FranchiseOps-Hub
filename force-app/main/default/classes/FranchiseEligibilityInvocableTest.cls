@IsTest
private class FranchiseEligibilityInvocableTest {
    private static FranchiseEligibilityInvocable.Response ask(Id franchiseeId, Id zoneId) {
        FranchiseEligibilityInvocable.Request request =
            new FranchiseEligibilityInvocable.Request();
        request.franchiseeId = franchiseeId;
        request.zoneId = zoneId;
        return FranchiseEligibilityInvocable.check(
            new List<FranchiseEligibilityInvocable.Request>{ request }
        )[0];
    }

    private static Franchise_Outlet__c activeOutlet(
        Account franchisee,
        String code,
        Territory_Zone__c zone
    ) {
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

    @IsTest
    static void eligibleWhenASlotIsFreeAndNotBlocked() {
        Account franchisee = TestDataFactory.franchisee('EL-001', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999901', 'South', 2, true);
        activeOutlet(franchisee, 'ELA001', zone);
        FranchiseEligibilityInvocable.Response response = ask(franchisee.Id, zone.Id);
        System.assertEquals(true, response.isEligible);
        System.assertEquals(1, response.remainingSlots);
        System.assertEquals('', response.reasonCodes);
        System.assert(
            response.message.startsWith('Eligible: 1 slot remaining'),
            response.message
        );
    }

    @IsTest
    static void zoneFullIsReported() {
        Account franchisee = TestDataFactory.franchisee('EL-002', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999902', 'South', 1, true);
        activeOutlet(franchisee, 'ELF001', zone);
        FranchiseEligibilityInvocable.Response response = ask(franchisee.Id, zone.Id);
        System.assertEquals(false, response.isEligible);
        System.assertEquals(true, response.zoneFull);
        System.assertEquals(0, response.remainingSlots);
        System.assertEquals('ZONE_FULL', response.reasonCodes);
    }

    @IsTest
    static void blockedByACriticalNoticeNamesTheOutlet() {
        Account franchisee = TestDataFactory.franchisee('EL-003', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999903', 'South', 5, true);
        Franchise_Outlet__c outlet = activeOutlet(franchisee, 'ELB001', zone);
        TestDataFactory.cureNotice(outlet.Id, 'Critical', true);
        FranchiseEligibilityInvocable.Response response = ask(franchisee.Id, zone.Id);
        System.assertEquals(false, response.isEligible);
        System.assertEquals('FRANCHISEE_BLOCKED', response.reasonCodes);
        System.assertEquals('ELB001', response.blockingOutletCodes);
        System.assert(response.message.contains('ELB001'), response.message);
    }

    @IsTest
    static void overdueStatementReportsDaysAndBalance() {
        Account franchisee = TestDataFactory.franchisee('EL-004', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999904', 'South', 5, true);
        Franchise_Outlet__c outlet = activeOutlet(franchisee, 'ELO001', zone);
        Royalty_Statement__c statement = TestDataFactory.statement(
            'ELO001',
            outlet.Id,
            Date.today().addMonths(-4),
            100000,
            true
        );
        statement.Due_Date__c = Date.today().addDays(-75);
        update statement;
        FranchiseEligibilityInvocable.Response response = ask(franchisee.Id, zone.Id);
        System.assertEquals(true, response.franchiseeBlocked);
        System.assertEquals(75, response.maxDaysOverdue);
        System.assertEquals(7000, response.outstandingBalance);
    }

    @IsTest
    static void bothReasonsAreListed() {
        Account franchisee = TestDataFactory.franchisee('EL-005', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999905', 'South', 1, true);
        Franchise_Outlet__c outlet = activeOutlet(franchisee, 'ELM001', zone);
        TestDataFactory.cureNotice(outlet.Id, 'Legal Default', true);
        FranchiseEligibilityInvocable.Response response = ask(franchisee.Id, zone.Id);
        System.assertEquals('ZONE_FULL,FRANCHISEE_BLOCKED', response.reasonCodes);
    }

    @IsTest
    static void unknownIdsGiveAFriendlyAnswer() {
        Account franchisee = TestDataFactory.franchisee('EL-006', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999906', 'South', 1, true);
        delete zone;
        FranchiseEligibilityInvocable.Response response = ask(franchisee.Id, zone.Id);
        System.assertEquals(false, response.isEligible);
        System.assert(response.message.contains('could not be found'), response.message);
    }

    @IsTest
    static void twoHundredRequestsUseAFewQueries() {
        Account franchisee = TestDataFactory.franchisee('EL-007', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999907', 'South', 5, true);
        List<FranchiseEligibilityInvocable.Request> requests =
            new List<FranchiseEligibilityInvocable.Request>();
        for (Integer i = 0; i < 200; i++) {
            FranchiseEligibilityInvocable.Request request =
                new FranchiseEligibilityInvocable.Request();
            request.franchiseeId = franchisee.Id;
            request.zoneId = zone.Id;
            requests.add(request);
        }
        Test.startTest();
        Integer before = Limits.getQueries();
        List<FranchiseEligibilityInvocable.Response> responses =
            FranchiseEligibilityInvocable.check(requests);
        Integer used = Limits.getQueries() - before;
        Test.stopTest();
        System.assertEquals(200, responses.size());
        System.assert(used <= 6, 'SOQL queries used: ' + used);
        System.assertEquals(
            0,
            FranchiseEligibilityInvocable.check(
                new List<FranchiseEligibilityInvocable.Request>()
            ).size()
        );
    }
}