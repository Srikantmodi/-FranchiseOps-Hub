@IsTest
private class TerritoryCapacityServiceTest {
    private static String messages(Database.SaveResult result) {
        String all = '';
        for (Database.Error error : result.getErrors()) {
            all += error.getMessage() + ' | ';
        }
        return all;
    }

    private static Territory_Zone__c reload(Id zoneId) {
        return [
            SELECT Occupied_Slots__c, Remaining_Slots__c
            FROM Territory_Zone__c
            WHERE Id = :zoneId
        ];
    }

    @IsTest
    static void twoHundredOutletsEnterAZoneWithFiftySlots() {
        Account franchisee = TestDataFactory.franchisee('TC-001', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999101', 'South', 50, true);
        List<Franchise_Outlet__c> outlets = new List<Franchise_Outlet__c>();
        for (Integer i = 0; i < 200; i++) {
            outlets.add(TestDataFactory.outlet(
                'TCB' + String.valueOf(i).leftPad(3, '0'),
                franchisee.Id,
                zone.Id,
                'Territory Approved',
                false
            ));
        }
        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        Integer dmlBefore = Limits.getDmlStatements();
        List<Database.SaveResult> results = Database.insert(outlets, false);
        Integer queriesUsed = Limits.getQueries() - queriesBefore;
        Integer dmlUsed = Limits.getDmlStatements() - dmlBefore;
        Test.stopTest();
        Integer succeeded = 0;
        Integer failed = 0;
        String firstFailure;
        for (Database.SaveResult result : results) {
            if (result.isSuccess()) {
                succeeded++;
            } else {
                failed++;
                if (firstFailure == null) {
                    firstFailure = messages(result);
                }
            }
        }
        System.assertEquals(50, succeeded, 'exactly the 50 free slots are used');
        System.assertEquals(150, failed, 'the other 150 are rejected');
        System.assert(
            firstFailure.contains('No slots remaining'),
            'message names the cause: ' + firstFailure
        );
        System.assertEquals(
            50,
            reload(zone.Id).Occupied_Slots__c,
            'the counter matches the real number of holders'
        );
        System.assertEquals(0, reload(zone.Id).Remaining_Slots__c);
        System.assert(queriesUsed <= 25, 'SOQL queries used: ' + queriesUsed);
        System.assert(dmlUsed <= 10, 'DML statements used: ' + dmlUsed);
    }

    @IsTest
    static void leavingASlotHoldingStatusReleasesTheSlot() {
        Account franchisee = TestDataFactory.franchisee('TC-002', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999102', 'South', 5, true);
        Franchise_Outlet__c first = TestDataFactory.outlet(
            'TCR001',
            franchisee.Id,
            zone.Id,
            'Active',
            true
        );
        TestDataFactory.outlet('TCR002', franchisee.Id, zone.Id, 'Active', true);
        System.assertEquals(2, reload(zone.Id).Occupied_Slots__c);
        System.assertEquals(
            2,
            [SELECT Total_Active_Outlets__c FROM Account WHERE Id = :franchisee.Id]
                .Total_Active_Outlets__c
        );
        first.Status__c = 'Terminated';
        update first;
        System.assertEquals(
            1,
            reload(zone.Id).Occupied_Slots__c,
            'Terminated frees the slot'
        );
        System.assertEquals(
            1,
            [SELECT Total_Active_Outlets__c FROM Account WHERE Id = :franchisee.Id]
                .Total_Active_Outlets__c
        );
    }

    @IsTest
    static void movingAnOutletToAnotherZoneMovesTheSlot() {
        Account franchisee = TestDataFactory.franchisee('TC-003', 'South', true);
        Territory_Zone__c zoneA = TestDataFactory.zone('999103', 'South', 5, true);
        Territory_Zone__c zoneB = TestDataFactory.zone('999104', 'South', 5, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet(
            'TCM001',
            franchisee.Id,
            zoneA.Id,
            'Active',
            true
        );
        System.assertEquals(1, reload(zoneA.Id).Occupied_Slots__c);
        System.assertEquals(0, reload(zoneB.Id).Occupied_Slots__c);
        outlet.Territory_Zone__c = zoneB.Id;
        update outlet;
        System.assertEquals(0, reload(zoneA.Id).Occupied_Slots__c);
        System.assertEquals(1, reload(zoneB.Id).Occupied_Slots__c);
    }

    @IsTest
    static void aFullZoneRejectsAMoveIntoIt() {
        Account franchisee = TestDataFactory.franchisee('TC-004', 'South', true);
        Territory_Zone__c full = TestDataFactory.zone('999105', 'South', 1, true);
        Territory_Zone__c other = TestDataFactory.zone('999106', 'South', 5, true);
        TestDataFactory.outlet('TCF001', franchisee.Id, full.Id, 'Active', true);
        Franchise_Outlet__c mover = TestDataFactory.outlet(
            'TCF002',
            franchisee.Id,
            other.Id,
            'Active',
            true
        );
        mover.Territory_Zone__c = full.Id;
        Database.SaveResult result = Database.update(mover, false);
        System.assertEquals(false, result.isSuccess());
        System.assert(messages(result).contains('No slots remaining'));
    }

    @IsTest
    static void siteAppliedDoesNotHoldASlot() {
        Account franchisee = TestDataFactory.franchisee('TC-005', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999107', 'South', 1, true);
        TestDataFactory.outlet('TCS001', franchisee.Id, zone.Id, 'Site Applied', true);
        TestDataFactory.outlet('TCS002', franchisee.Id, zone.Id, 'Site Applied', true);
        System.assertEquals(0, reload(zone.Id).Occupied_Slots__c);
    }

    @IsTest
    static void blockedFranchiseeCannotReachTerritoryApproved() {
        Account blocked = TestDataFactory.franchisee('TC-006', 'South', false);
        blocked.Expansion_Blocked__c = true;
        blocked.Expansion_Block_Reason__c = 'Test reason for the block';
        insert blocked;
        Territory_Zone__c zone = TestDataFactory.zone('999108', 'South', 5, true);
        Franchise_Outlet__c direct = TestDataFactory.outlet(
            'TCX001',
            blocked.Id,
            zone.Id,
            'Territory Approved',
            false
        );
        Database.SaveResult insertResult = Database.insert(direct, false);
        System.assertEquals(false, insertResult.isSuccess());
        System.assert(
            messages(insertResult).contains('Expansion blocked'),
            messages(insertResult)
        );
        System.assert(messages(insertResult).contains('Test reason for the block'));
        Franchise_Outlet__c applied = TestDataFactory.outlet(
            'TCX002',
            blocked.Id,
            zone.Id,
            'Site Applied',
            false
        );
        System.assertEquals(
            true,
            Database.insert(applied, false).isSuccess(),
            'applying is allowed'
        );
        applied.Status__c = 'Territory Approved';
        Database.SaveResult updateResult = Database.update(applied, false);
        System.assertEquals(false, updateResult.isSuccess(), 'approving territory is not');
        System.assert(messages(updateResult).contains('Expansion blocked'));
    }

    @IsTest
    static void recalculateAllRepairsCountersAfterABypassedLoad() {
        Account franchisee = TestDataFactory.franchisee('TC-007', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999109', 'South', 10, true);
        TriggerHandler.bypass('FranchiseOutletTriggerHandler');
        TestDataFactory.outlet('TCL001', franchisee.Id, zone.Id, 'Active', true);
        TestDataFactory.outlet('TCL002', franchisee.Id, zone.Id, 'Active', true);
        TestDataFactory.outlet('TCL003', franchisee.Id, zone.Id, 'Fit-Out', true);
        TriggerHandler.clearBypass('FranchiseOutletTriggerHandler');
        System.assertEquals(
            0,
            reload(zone.Id).Occupied_Slots__c,
            'nothing was counted while the handler was bypassed'
        );
        TerritoryCapacityService.RecalcResult result =
            TerritoryCapacityService.recalculateAll();
        System.assert(result.zonesChanged >= 1);
        System.assert(result.franchiseesChanged >= 1);
        System.assertEquals(3, reload(zone.Id).Occupied_Slots__c);
        System.assertEquals(
            2,
            [SELECT Total_Active_Outlets__c FROM Account WHERE Id = :franchisee.Id]
                .Total_Active_Outlets__c
        );
        System.assertEquals(
            0,
            TerritoryCapacityService.recalculateAll().zonesChanged,
            'a second run changes nothing'
        );
    }

    @IsTest
    static void remainingSlotsReadsTheCounter() {
        Account franchisee = TestDataFactory.franchisee('TC-008', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999110', 'South', 4, true);
        TestDataFactory.outlet('TCQ001', franchisee.Id, zone.Id, 'Active', true);
        System.assertEquals(
            3,
            TerritoryCapacityService.remainingSlots(new Set<Id>{ zone.Id }).get(zone.Id)
        );
    }

    @IsTest
    static void claimWithNothingToDoIsHarmless() {
        TerritoryCapacityService.claimSlots(null);
        TerritoryCapacityService.claimSlots(new List<Franchise_Outlet__c>());
        TerritoryCapacityService.claimSlots(
            new List<Franchise_Outlet__c>{ new Franchise_Outlet__c() }
        );
        System.assertEquals(0, TerritoryCapacityService.reconcile(new Set<Id>()));
        System.assertEquals(0, TerritoryCapacityService.reconcile(new Set<Id>{ null }));
        System.assertEquals(0, TerritoryCapacityService.recountActiveOutlets(new Set<Id>()));
        System.assertEquals(
            0,
            TerritoryCapacityService.recountActiveOutlets(new Set<Id>{ null })
        );
        System.assertEquals(
            0,
            TerritoryCapacityService.remainingSlots(null).size()
        );
        System.assertEquals(
            0,
            TerritoryCapacityService.remainingSlots(new Set<Id>{ null }).size()
        );
    }

    @IsTest
    static void claimIgnoresAZoneThatNoLongerExists() {
        Territory_Zone__c zone =
            TestDataFactory.zone('999111', 'South', 5, true);
        Id deletedZoneId = zone.Id;
        delete zone;

        TerritoryCapacityService.claimSlots(
            new List<Franchise_Outlet__c>{
                new Franchise_Outlet__c(Territory_Zone__c = deletedZoneId)
            }
        );
    }
}