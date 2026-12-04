/**
 * EventPublisher: publishes Outlet_Compliance_Updated__e (publish behaviour: After Commit).
 * The event carries Ids only, never business data, so a subscriber must re-read the records
it is allowed to see.
 * A publish failure is logged and never stops the business transaction.
 */
public with sharing class EventPublisher {
    public class EventData {
        public String eventType;
        public Id outletId;
        public Id accountId;
        public Id zoneId;
        public EventData(String eventType, Id outletId, Id accountId, Id zoneId) {
            this.eventType = eventType;
            this.outletId = outletId;
            this.accountId = accountId;
            this.zoneId = zoneId;
        }
    }
    /** The events built by the most recent call. Tests read it because platform events cannot be queried. */
    @TestVisible private static List<Outlet_Compliance_Updated__e> lastPublished = new List<Outlet_Compliance_Updated__e>();
    public static Integer publish(String eventType, Id outletId, Id accountId, Id zoneId) {
        return publishAll(new List<EventData>{ new EventData(eventType, outletId, accountId, zoneId) });
    }
     /** Returns the number of events accepted by the event bus. */
    public static Integer publishAll(List<EventData> items) {
        lastPublished = new List<Outlet_Compliance_Updated__e>();
        if (items == null || items.isEmpty()) {
            return 0;
        }
        for (EventData item : items) {
            lastPublished.add(new Outlet_Compliance_Updated__e(
                Event_Type_c__c = item.eventType,
                Outlet_Id_c__c = asText(item.outletId),
                Account_Id_c__c = asText(item.accountId),
                Zone_Id_c__c = asText(item.zoneId)));
        }
        List<Database.SaveResult> results = EventBus.publish(lastPublished);
        Integer accepted = 0;
        for (Database.SaveResult result : results) {
            if (result.isSuccess()) {
                accepted++;
            } else {
                ErrorLogService.log(FranchiseConstants.SOURCE_TRIGGER, 'EventPublisher', FranchiseConstants.LOG_ERROR,
                    'Platform event not published: ' + result.getErrors()[0].getMessage(), null);
            }
        }
        return accepted;
    }
    private static String asText(Id value) {
        return value == null ? null : String.valueOf(value);
    }
}