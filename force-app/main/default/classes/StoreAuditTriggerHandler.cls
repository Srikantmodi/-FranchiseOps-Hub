public with sharing class StoreAuditTriggerHandler extends TriggerHandler {
    protected override String handlerName() { return 'StoreAuditTriggerHandler'; }
    protected override void afterInsert() {
        Set<Id> ids = new Set<Id>();
        for (Store_Audit__c audit : (List<Store_Audit__c>) Trigger.new) {
            if (audit.Assigned_Auditor__c != null) {
                ids.add(audit.Id);
            }
        }
        AuditSharingService.sync(ids);
    }
    protected override void afterUpdate() {
        Set<Id> fresh = onlyUnprocessed(Trigger.new, new List<String>{ 'Assigned_Auditor__c', 'Audit_Status__c', 'OwnerId' });
        Map<Id, Store_Audit__c> oldMap = (Map<Id, Store_Audit__c>) Trigger.oldMap;
        Set<Id> ids = new Set<Id>();
        for (Store_Audit__c audit : (List<Store_Audit__c>) Trigger.new) {
            Store_Audit__c old = oldMap.get(audit.Id);
            Boolean relevant = audit.Assigned_Auditor__c != old.Assigned_Auditor__c
                || audit.Audit_Status__c != old.Audit_Status__c
                || audit.OwnerId != old.OwnerId;
            if (relevant && fresh.contains(audit.Id)) {
                ids.add(audit.Id);
            }
        }
        AuditSharingService.sync(ids);
    }
}