trigger StoreAuditTrigger on Store_Audit__c (after insert, after update) {
    new StoreAuditTriggerHandler().run();
}