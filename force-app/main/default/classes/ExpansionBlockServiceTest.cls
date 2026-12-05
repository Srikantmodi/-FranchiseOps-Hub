@IsTest
private class ExpansionBlockServiceTest {
    private static Account reload(Id accountId) {
        return [SELECT Expansion_Blocked__c, Expansion_Block_Reason__c FROM Account WHERE Id = :accountId];
    }
    /** One franchisee, one zone, one Active outlet with an Active FLAT agreement. */
    private static Franchise_Outlet__c outletFor(Account franchisee, String code, String pin) {
        Territory_Zone__c zone = TestDataFactory.zone(pin, 'South', 10, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet(code, franchisee.Id, zone.Id, 'Active', true);
        TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);
        return outlet;
    }
    /** An unpaid statement (royalty 5,000 + ad fund 2,000) whose due date is moved to daysOverdue days ago. */
    private static Royalty_Statement__c unpaidStatement(String code, Id outletId, Integer daysOverdue) {
        Royalty_Statement__c statement = TestDataFactory.statement(code, outletId, Date.today().addMonths(-4), 100000, false);
        statement.Calculated_Royalty__c = 5000;
        statement.Ad_Fund_Fee__c = 2000;
        insert statement;
        statement.Due_Date__c = Date.today().addDays(-daysOverdue);
        update statement;
        return statement;
    }

    @IsTest
    static void openCriticalNoticeBlocksAndResolvingClears() {
        Account franchisee = TestDataFactory.franchisee('EB-001', 'South', true);
        Franchise_Outlet__c outlet = outletFor(franchisee, 'EB101', '999301');
        Cure_Notice__c notice = TestDataFactory.cureNotice(outlet.Id, 'Critical', true);
        Account blocked = reload(franchisee.Id);
        System.assertEquals(true, blocked.Expansion_Blocked__c);
        System.assert(blocked.Expansion_Block_Reason__c.contains('open Critical or Legal Default cure notice'), blocked.Expansion_Block_Reason__c);
        System.assert(
            blocked.Expansion_Block_Reason__c.contains(
                'Test Franchisee EB-001: the Critical notice at EB101'
            ),
            blocked.Expansion_Block_Reason__c
        );
        notice.Resolution_Status__c = 'Resolved';
        notice.Resolution_Notes__c = 'Fault repaired and verified on site by the regional office.';
        update notice;
        Account cleared = reload(franchisee.Id);
        System.assertEquals(false, cleared.Expansion_Blocked__c);
        System.assertEquals(null, cleared.Expansion_Block_Reason__c);
    }
    @IsTest
    static void aStandardNoticeDoesNotBlock() {
        Account franchisee = TestDataFactory.franchisee('EB-002', 'South', true);
        Franchise_Outlet__c outlet = outletFor(franchisee, 'EB201', '999302');
        TestDataFactory.cureNotice(outlet.Id, 'Standard', true);
        System.assertEquals(false, reload(franchisee.Id).Expansion_Blocked__c);
    }

    @IsTest
    static void severityAndOutletChangesRecalculateBothFranchisees() {
        Account firstFranchisee = TestDataFactory.franchisee('EB-008', 'South', true);
        Account secondFranchisee = TestDataFactory.franchisee('EB-009', 'South', true);
        Franchise_Outlet__c firstOutlet =
            outletFor(firstFranchisee, 'EB801', '999308');
        Franchise_Outlet__c secondOutlet =
            outletFor(secondFranchisee, 'EB901', '999309');
        Cure_Notice__c notice =
            TestDataFactory.cureNotice(firstOutlet.Id, 'Standard', true);

        notice.Severity__c = FranchiseConstants.SEVERITY_CRITICAL;
        notice.Reason__c = 'Critical Safety Failure';
        update notice;
        System.assertEquals(true, reload(firstFranchisee.Id).Expansion_Blocked__c);

        notice.Outlet__c = secondOutlet.Id;
        update notice;
        System.assertEquals(false, reload(firstFranchisee.Id).Expansion_Blocked__c);
        System.assertEquals(true, reload(secondFranchisee.Id).Expansion_Blocked__c);

        Cure_Notice__c unrelated =
            TestDataFactory.cureNotice(secondOutlet.Id, 'Standard', true);
        unrelated.Resolution_Notes__c = 'Non-blocking administrative note.';
        update unrelated;
        System.assertEquals(true, reload(secondFranchisee.Id).Expansion_Blocked__c);
    }

    @IsTest
    static void aStatementOverdueSixtyDaysBlocksAndPaymentClears() {
        Account franchisee = TestDataFactory.franchisee('EB-003', 'South', true);
        Franchise_Outlet__c outlet = outletFor(franchisee, 'EB301', '999303');
        Royalty_Statement__c young = unpaidStatement('EB301', outlet.Id, 59);
        ExpansionBlockService.recalculate(new Set<Id>{ franchisee.Id });
        System.assertEquals(false, reload(franchisee.Id).Expansion_Blocked__c, '59 days is not enough');
        young.Due_Date__c = Date.today().addDays(-60);
        update young;
        ExpansionBlockService.recalculate(new Set<Id>{ franchisee.Id });
        Account blocked = reload(franchisee.Id);
        System.assertEquals(true, blocked.Expansion_Blocked__c, '60 days blocks');
        System.assert(blocked.Expansion_Block_Reason__c.contains('overdue by more than 60 days'), blocked.Expansion_Block_Reason__c);
        System.assert(
            blocked.Expansion_Block_Reason__c.contains('Test Franchisee EB-003: statement EB301-'),
            blocked.Expansion_Block_Reason__c
        );
        young.Amount_Paid__c = 7000;
        update young;
        ExpansionBlockService.recalculate(new Set<Id>{ franchisee.Id });
        System.assertEquals(false, reload(franchisee.Id).Expansion_Blocked__c, 'paying in full lifts the block');
    }
    @IsTest
    static void onlyFranchiseesWhoseBlockChangedAreUpdated() {
        Account a = TestDataFactory.franchisee('EB-004', 'South', true);
        Account b = TestDataFactory.franchisee('EB-005', 'South', true);
        Account c = TestDataFactory.franchisee('EB-006', 'South', true);
        Franchise_Outlet__c outletA = outletFor(a, 'EB401', '999304');
        outletFor(b, 'EB402', '999305');
        outletFor(c, 'EB403', '999306');
        TriggerHandler.bypass('CureNoticeTriggerHandler');
        TestDataFactory.cureNotice(outletA.Id, 'Critical', true);
        TriggerHandler.clearBypass('CureNoticeTriggerHandler');
        System.assertEquals(false, reload(a.Id).Expansion_Blocked__c, 'the handler was bypassed, so nothing is written yet');
        Set<Id> all = new Set<Id>{ a.Id, b.Id, c.Id };
        System.assertEquals(1, ExpansionBlockService.recalculate(all), 'only franchisee A changes');
        System.assertEquals(1, EventPublisher.lastPublished.size(), 'one event for the one change');
        System.assertEquals('EXPANSION_BLOCK_CHANGED', EventPublisher.lastPublished[0].Event_Type_c__c);
        System.assertEquals(0, ExpansionBlockService.recalculate(all), 'a second run changes nothing');
        System.assert(ExpansionBlockService.recalculateAll() >= 0);
    }
    @IsTest
    static void detailsExplainTheBlock() {
        Account franchisee = TestDataFactory.franchisee('EB-007', 'South', true);
        Franchise_Outlet__c outlet = outletFor(franchisee, 'EB701', '999307');
        unpaidStatement('EB701', outlet.Id, 75);
        Map<Id, ExpansionBlockService.BlockDetail> details = ExpansionBlockService.details(new Set<Id>{ franchisee.Id });
        ExpansionBlockService.BlockDetail detail = details.get(franchisee.Id);
        System.assert(detail.outletCodes.contains('EB701'));
        System.assertEquals(75, detail.maxDaysOverdue);
        System.assertEquals(7000, detail.outstanding);
        Map<Id, ExpansionBlockService.BlockInfo> info = ExpansionBlockService.evaluate(new Set<Id>{ franchisee.Id });
        System.assertEquals(1, info.get(franchisee.Id).overdueStatements);
        System.assertEquals(0, info.get(franchisee.Id).openBlockingNotices);
        System.assertEquals(true, info.get(franchisee.Id).isBlocked);
    }
    @IsTest
    static void nothingToDoIsHarmless() {
        System.assertEquals(0, ExpansionBlockService.recalculate(new Set<Id>()));
    }
}