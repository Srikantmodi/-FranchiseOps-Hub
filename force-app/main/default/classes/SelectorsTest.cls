@IsTest
private class SelectorsTest {
    @IsTest
    static void zoneSelectorReadsAndLocks() {
        Territory_Zone__c zoneA = TestDataFactory.zone('999201', 'South', 5, true);
        Territory_Zone__c zoneB = TestDataFactory.zone('999202', 'South', 3, true);
        Set<Id> ids = new Set<Id>{ zoneA.Id, zoneB.Id };
        System.assertEquals(2, TerritoryZoneSelector.selectByIdsSystem(ids).size());
        System.assertEquals(5, TerritoryZoneSelector.selectByIdsSystem(ids).get(zoneA.Id).Max_Allowed_Outlets__c);
        System.assertEquals(2, TerritoryZoneSelector.lockByIdsSystem(ids).size());
        System.assert(TerritoryZoneSelector.selectAllSystem().size() >= 2);
    }
    @IsTest
    static void franchiseeSelectorFindsFranchisees() {
        Account franchisee = TestDataFactory.franchisee('SEL-001', 'North', true);
        Account plain = new Account(Name = 'Not a franchisee');
        insert plain;
        System.assertEquals('SEL-001', FranchiseeSelector.selectByIdsSystem(new Set<Id>{ franchisee.Id }).get(franchisee.Id).Franchisee_Code__c);
        Set<Id> all = FranchiseeSelector.selectAllFranchiseeIdsSystem();
        System.assert(all.contains(franchisee.Id));
        System.assert(!all.contains(plain.Id), 'an Account without a Franchisee Code is not a franchisee');
    }
    @IsTest
    static void outletSelectorCountsSlotHoldersAndActiveOutlets() {
        Account franchisee = TestDataFactory.franchisee('SEL-002', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999203', 'South', 10, true);
        Franchise_Outlet__c approved = TestDataFactory.outlet('SEL201', franchisee.Id, zone.Id, 'Territory Approved', true);
        Franchise_Outlet__c active1 = TestDataFactory.outlet('SEL202', franchisee.Id, zone.Id, 'Active', true);
        Franchise_Outlet__c active2 = TestDataFactory.outlet('SEL203', franchisee.Id, zone.Id, 'Active', true);
        TestDataFactory.outlet('SEL204', franchisee.Id, zone.Id, 'Site Applied', true);
        Map<Id, Integer> holders = FranchiseOutletSelector.countSlotHoldersByZoneSystem(new Set<Id>{ zone.Id }, new Set<Id>());
        System.assertEquals(3, holders.get(zone.Id), 'Site Applied does not hold a slot');
        Map<Id, Integer> holdersExcluding = FranchiseOutletSelector.countSlotHoldersByZoneSystem(new Set<Id>{ zone.Id }, new Set<Id>{ approved.Id });
        System.assertEquals(2, holdersExcluding.get(zone.Id));
        Map<Id, Integer> active = FranchiseOutletSelector.countActiveByFranchiseeSystem(new Set<Id>{ franchisee.Id });
        System.assertEquals(2, active.get(franchisee.Id));
        System.assertEquals(3, FranchiseOutletSelector.selectByIdsSystem(new Set<Id>{ approved.Id, active1.Id, active2.Id }).size());
        System.assertEquals(2, FranchiseOutletSelector.selectByIds(new Set<Id>{ active1.Id, active2.Id }).size());
    }
    @IsTest
    static void agreementSelectorReturnsOnlyActive() {
        Account franchisee = TestDataFactory.franchisee('SEL-003', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999204', 'South', 10, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet('SEL301', franchisee.Id, zone.Id, 'Active', true);
        Franchise_Agreement__c active = TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);
        Franchise_Agreement__c draft = TestDataFactory.agreement(outlet.Id, 'SLAB', null, false);
        draft.Status__c = 'Draft';
        insert draft;
        List<Franchise_Agreement__c> found = FranchiseAgreementSelector.selectActiveByOutletsSystem(new Set<Id>{ outlet.Id });
        System.assertEquals(1, found.size());
        System.assertEquals(active.Id, found[0].Id);
    }
    @IsTest
    static void noticeSelectorSeparatesBlockingFromStandard() {
        Account franchisee = TestDataFactory.franchisee('SEL-004', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999205', 'South', 10, true);
        Franchise_Outlet__c outletA = TestDataFactory.outlet('SEL401', franchisee.Id, zone.Id, 'Active', true);
        Franchise_Outlet__c outletB = TestDataFactory.outlet('SEL402', franchisee.Id, zone.Id, 'Active', true);
        TestDataFactory.cureNotice(outletA.Id, 'Critical', true);
        TestDataFactory.cureNotice(outletB.Id, 'Standard', true);
        Set<Id> ids = new Set<Id>{ franchisee.Id };
        System.assertEquals(1, CureNoticeSelector.countBlockingByFranchiseeSystem(ids).get(franchisee.Id));
        List<Cure_Notice__c> blocking = CureNoticeSelector.selectBlockingByFranchiseesSystem(ids);
        System.assertEquals(1, blocking.size());
        System.assertEquals('SEL401', blocking[0].Outlet__r.Outlet_Code__c);
    }
    @IsTest
    static void statementSelectorFindsOverdueStatements() {
        Account franchisee = TestDataFactory.franchisee('SEL-005', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999206', 'South', 10, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet('SEL501', franchisee.Id, zone.Id, 'Active', true);
        TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);
        Royalty_Statement__c old = TestDataFactory.statement('SEL501', outlet.Id, Date.today().addMonths(-4), 100000, false);
        old.Calculated_Royalty__c = 5000; old.Ad_Fund_Fee__c = 2000;
        Royalty_Statement__c recent = TestDataFactory.statement('SEL501', outlet.Id, Date.today().addMonths(-3), 100000, false);
        recent.Calculated_Royalty__c = 5000; recent.Ad_Fund_Fee__c = 2000;
        insert new List<Royalty_Statement__c>{ old, recent };
        // FL-01 sets the due date on create; move the two due dates to known values afterwards
        old.Due_Date__c = Date.today().addDays(-70);
        recent.Due_Date__c = Date.today().addDays(-10);
        update new List<Royalty_Statement__c>{ old, recent };
        Set<Id> ids = new Set<Id>{ franchisee.Id };
        Date cutoff = Date.today().addDays(-60);
        System.assertEquals(1, RoyaltyStatementSelector.countOverdueByFranchiseeSystem(ids, cutoff).get(franchisee.Id));
        List<Royalty_Statement__c> overdue = RoyaltyStatementSelector.selectOverdueByFranchiseesSystem(ids, cutoff);
        System.assertEquals(1, overdue.size());
        System.assertEquals('SEL501', overdue[0].Outlet__r.Outlet_Code__c);

        List<Royalty_Statement__c> syncRows = RoyaltyStatementSelector.selectForSyncSystem(
            new Set<Id>{ old.Id, recent.Id }
        );
        System.assertEquals(2, syncRows.size());
        System.assertEquals('SEL501', syncRows[0].Outlet__r.Outlet_Code__c);
        System.assertEquals(
            0,
            RoyaltyStatementSelector.countPendingWaiversSystem(new Set<Id>()).size()
        );
        System.assert(RoyaltyStatementSelector.queryLocatorOverdueSystem().getQuery().contains('Outstanding__c'));
    }
    @IsTest
    static void auditSelectorReadsShareRowsAndAudits() {
        User auditor = TestDataFactory.user('selaud1', true);
        User viewer = TestDataFactory.user('selview', true);
        Account franchisee = TestDataFactory.franchisee('SEL-006', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999207', 'South', 10, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet('SEL601', franchisee.Id, zone.Id, 'Active', true);
        Store_Audit__c audit = TestDataFactory.audit('SEL601-TEST', outlet.Id, auditor.Id, true);
        insert new Store_Audit__Share(
            ParentId = audit.Id, UserOrGroupId = viewer.Id, AccessLevel = 'Read',
            RowCause = Schema.Store_Audit__Share.RowCause.Rotating_Auditor__c);
        Boolean viewerRowFound = false;
        for (Store_Audit__Share share : StoreAuditSelector.selectRotatingSharesSystem(new Set<Id>{ audit.Id })) {
            if (share.UserOrGroupId == viewer.Id) { viewerRowFound = true; }
        }
        System.assert(viewerRowFound, 'the manually added Rotating_Auditor__c share is returned');
        Set<Id> allAuditIds = new Map<Id, Store_Audit__c>
            (StoreAuditSelector.selectAllSystem()).keySet();
        System.assert(allAuditIds.contains(audit.Id));
    }
}