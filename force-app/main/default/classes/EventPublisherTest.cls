@IsTest
private class EventPublisherTest {
    @IsTest
    static void publishesOneEventCarryingOnlyIds() {
        Account franchisee = TestDataFactory.franchisee('EP-001', 'South', true);
        Test.startTest();
        Integer accepted = EventPublisher.publish(FranchiseConstants.EVENT_EXPANSION_BLOCK_CHANGED, null, franchisee.Id, null);
        Test.getEventBus().deliver();
        Test.stopTest();
        System.assertEquals(1, accepted);
        System.assertEquals(1, EventPublisher.lastPublished.size());
        Outlet_Compliance_Updated__e event = EventPublisher.lastPublished[0];
        System.assertEquals('EXPANSION_BLOCK_CHANGED', event.Event_Type_c__c);
        System.assertEquals(String.valueOf(franchisee.Id), event.Account_Id_c__c);
        System.assertEquals(null, event.Outlet_Id_c__c);
        System.assertEquals(null, event.Zone_Id_c__c);
    }
    @IsTest
    static void publishesManyEventsInOneCall() {
        Account franchisee = TestDataFactory.franchisee('EP-002', 'North', true);
        List<EventPublisher.EventData> items = new List<EventPublisher.EventData>();
        for (Integer i = 0; i < 5; i++) {
            items.add(new EventPublisher.EventData(FranchiseConstants.EVENT_TERRITORY_CHANGED, null, franchisee.Id, null));
        }
        Test.startTest();
        Integer accepted = EventPublisher.publishAll(items);
        Test.stopTest();
        System.assertEquals(5, accepted);
        System.assertEquals(5, EventPublisher.lastPublished.size());
    }
    @IsTest
    static void emptyOrNullInputPublishesNothing() {
        System.assertEquals(0, EventPublisher.publishAll(null));
        System.assertEquals(0, EventPublisher.publishAll(new List<EventPublisher.EventData>()));
        System.assertEquals(0, EventPublisher.lastPublished.size());
    }
}