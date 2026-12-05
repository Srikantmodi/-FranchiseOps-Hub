trigger FranchiseOutletTrigger on Franchise_Outlet__c (before insert, before update, after insert, after update) {
    new FranchiseOutletTriggerHandler().run();
}