@IsTest
private class RoyaltyStatementTriggerHandlerTest {
    @IsTest
    static void payingAnOverdueStatementLiftsTheBlockWithoutAnyExplicitRecalculation() {
        Account franchisee = TestDataFactory.franchisee('RH-001', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999601', 'South', 10, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet('RHP001', franchisee.Id, zone.Id, 'Active', true);
        TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);

        Royalty_Statement__c statement = TestDataFactory.statement('RHP001', outlet.Id, Date.today().addMonths(-4), 100000, true);
        statement.Due_Date__c = Date.today().addDays(-70);
        update statement;
        System.assertEquals(true, [SELECT Expansion_Blocked__c FROM Account WHERE Id = :franchisee.Id].Expansion_Blocked__c,
            'a due date change recalculates the block');
        statement.Amount_Paid__c = 7000;
        update statement;
        System.assertEquals(false, [SELECT Expansion_Blocked__c FROM Account WHERE Id = :franchisee.Id].Expansion_Blocked__c,
            'a payment recalculates the block');
    }
    @IsTest
    static void aPenaltyChangeDoesNotTriggerTheBlockRecalculation() {
        Account franchisee = TestDataFactory.franchisee('RH-002', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999602', 'South', 10, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet('RHQ001', franchisee.Id, zone.Id, 'Active', true);
        TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);
        Royalty_Statement__c statement = TestDataFactory.statement('RHQ001', outlet.Id, Date.today().addMonths(-1), 100000, true);
        EventPublisher.lastPublished.clear();
        statement.Late_Penalty__c = 10;
        update statement;
        System.assertEquals(0, EventPublisher.lastPublished.size(), 'no event: nothing about the block changed');
    }
}