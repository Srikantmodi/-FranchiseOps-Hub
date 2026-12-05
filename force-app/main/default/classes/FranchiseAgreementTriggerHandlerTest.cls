@IsTest
private class FranchiseAgreementTriggerHandlerTest {
    private static String messages(Database.SaveResult result) {
        String all = '';
        for (Database.Error error : result.getErrors()) {
            all += error.getMessage() + ' | ';
        }
        return all;
    }

    private static Franchise_Outlet__c newOutlet(String code, String pin, String region) {
        Account franchisee = TestDataFactory.franchisee('FA-' + code, region, true);
        Territory_Zone__c zone = TestDataFactory.zone(pin, region, 10, true);
        return TestDataFactory.outlet(code, franchisee.Id, zone.Id, 'Active', true);
    }

    @IsTest
    static void regionIsStampedFromTheOutletsZone() {
        Franchise_Outlet__c outlet = newOutlet('FAR001', '999401', 'North');
        Franchise_Agreement__c agreement =
            TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);
        System.assertEquals(
            'North',
            [SELECT Region__c FROM Franchise_Agreement__c WHERE Id = :agreement.Id].Region__c
        );
    }

    @IsTest
    static void aSecondActiveAgreementForTheSameOutletIsRejected() {
        Franchise_Outlet__c outlet = newOutlet('FAS001', '999402', 'South');
        TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);
        Franchise_Agreement__c second =
            TestDataFactory.agreement(outlet.Id, 'SLAB', null, false);
        Database.SaveResult result = Database.insert(second, false);
        System.assertEquals(false, result.isSuccess());
        System.assert(
            messages(result).contains('Only one Active agreement'),
            messages(result)
        );
    }

    @IsTest
    static void aDraftIsAllowedButCannotBeActivatedWhileAnotherIsActive() {
        Franchise_Outlet__c outlet = newOutlet('FAD001', '999403', 'South');
        Franchise_Agreement__c active =
            TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);
        Franchise_Agreement__c draft =
            TestDataFactory.agreement(outlet.Id, 'SLAB', null, false);
        draft.Status__c = 'Draft';
        insert draft;
        draft.Status__c = 'Active';
        System.assertEquals(
            false,
            Database.update(draft, false).isSuccess(),
            'two Active agreements are not allowed'
        );
        active.Status__c = 'Expired';
        update active;
        System.assertEquals(
            true,
            Database.update(draft, false).isSuccess(),
            'after the first one expires the draft can be activated'
        );
    }

    @IsTest
    static void twoActiveAgreementsForOneOutletInTheSameSaveAreCaught() {
        Franchise_Outlet__c outlet = newOutlet('FAB001', '999404', 'South');
        Franchise_Agreement__c one =
            TestDataFactory.agreement(outlet.Id, 'FLAT', null, false);
        Franchise_Agreement__c two =
            TestDataFactory.agreement(outlet.Id, 'SLAB', null, false);
        List<Database.SaveResult> results = Database.insert(
            new List<Franchise_Agreement__c>{ one, two },
            false
        );
        System.assertEquals(true, results[0].isSuccess(), 'the first is accepted');
        System.assertEquals(false, results[1].isSuccess(), 'the second is rejected');
    }

    @IsTest
    static void fiftyOutletsWithOneAgreementEachAllSucceed() {
        Account franchisee = TestDataFactory.franchisee('FA-BULK', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999405', 'South', 99, true);
        List<Franchise_Outlet__c> outlets = new List<Franchise_Outlet__c>();
        for (Integer i = 0; i < 50; i++) {
            outlets.add(TestDataFactory.outlet(
                'FAK' + String.valueOf(i).leftPad(3, '0'),
                franchisee.Id,
                zone.Id,
                'Active',
                false
            ));
        }

        insert outlets;
        List<Franchise_Agreement__c> agreements = new List<Franchise_Agreement__c>();
        for (Franchise_Outlet__c outlet : outlets) {
            agreements.add(TestDataFactory.agreement(outlet.Id, 'FLAT', null, false));
        }

        Test.startTest();
        List<Database.SaveResult> results = Database.insert(agreements, false);
        Test.stopTest();
        for (Database.SaveResult result : results) {
            System.assert(result.isSuccess(), messages(result));
        }
    }
}