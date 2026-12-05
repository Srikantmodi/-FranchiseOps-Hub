trigger RoyaltyStatementTrigger on Royalty_Statement__c (before insert, before update, after update) {
    new RoyaltyStatementTriggerHandler().run();
}