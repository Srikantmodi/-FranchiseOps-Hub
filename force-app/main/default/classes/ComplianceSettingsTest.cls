@IsTest
private class ComplianceSettingsTest {
    @IsTest
    static void defaultRecordHasTheConfiguredValues() {
        System.assertEquals(70, ComplianceSettings.auditPassPct());
        System.assertEquals(14, ComplianceSettings.cureNoticeDays());
        System.assertEquals(60, ComplianceSettings.overdueBlockDays());
        System.assertEquals(60, ComplianceSettings.expiryAlertDays());
        System.assertEquals(2, ComplianceSettings.erpMaxRetries());
    }
    @IsTest
    static void planRulesAreFoundByCode() {
        Royalty_Plan_Rule__mdt slab = ComplianceSettings.planRule('SLAB');
        System.assertNotEquals(null, slab);
        System.assertEquals('VolumeSlabRoyaltyStrategy', slab.Strategy_Class__c);
        System.assertEquals('FlatRoyaltyStrategy',
ComplianceSettings.planRule('FLAT').Strategy_Class__c);
         System.assertEquals(null, ComplianceSettings.planRule('NOPE'));
        System.assertEquals(null, ComplianceSettings.planRule(null));
        System.assertEquals(null, ComplianceSettings.planRule(''));
    }
    @IsTest
    static void slabsAreSortedBySequence() {
        List<Royalty_Slab__mdt> slabs = ComplianceSettings.slabsFor('SLAB');
        System.assertEquals(3, slabs.size());
        System.assertEquals(1, slabs[0].Sequence__c);
        System.assertEquals(2, slabs[1].Sequence__c);
        System.assertEquals(3, slabs[2].Sequence__c);
        System.assertEquals(0, slabs[0].Lower_Bound__c);
        System.assertEquals(500000, slabs[1].Lower_Bound__c);
        System.assertEquals(null, slabs[2].Upper_Bound__c);
        System.assertEquals(0, ComplianceSettings.slabsFor('FLAT').size());
    }
    @IsTest
    static void penaltyTiersHonourTheGracePeriodAndTheEdges() {
        System.assertEquals(0, ComplianceSettings.penaltyPct(0));
        System.assertEquals(0, ComplianceSettings.penaltyPct(5), 'day 5 is still inside the grace period');
        System.assertEquals(1, ComplianceSettings.penaltyPct(6));
        System.assertEquals(1, ComplianceSettings.penaltyPct(15));
        System.assertEquals(2, ComplianceSettings.penaltyPct(16));
        System.assertEquals(2, ComplianceSettings.penaltyPct(30));
        System.assertEquals(3, ComplianceSettings.penaltyPct(31));
        System.assertEquals(3, ComplianceSettings.penaltyPct(400));
    }
}