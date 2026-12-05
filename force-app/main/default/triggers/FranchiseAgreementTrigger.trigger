trigger FranchiseAgreementTrigger on Franchise_Agreement__c (before insert, before update) {
    new FranchiseAgreementTriggerHandler().run();
}