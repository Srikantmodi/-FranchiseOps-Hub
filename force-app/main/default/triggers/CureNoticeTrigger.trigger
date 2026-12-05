trigger CureNoticeTrigger on Cure_Notice__c (after insert, after update) {
    new CureNoticeTriggerHandler().run();
}