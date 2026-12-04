public inherited sharing class FranchiseAgreementSelector {
    /** Active agreements for the outlets, newest start date first. */
    public static List<Franchise_Agreement__c> selectActiveByOutletsSystem(Set<Id> outletIds)
{
        String active = FranchiseConstants.AGREEMENT_ACTIVE;
        return [SELECT Id, Name, Outlet__c, Status__c, Royalty_Plan_Code__c, Minimum_Monthly_Guarantee__c, Start_Date__c, End_Date__c FROM Franchise_Agreement__c
                WHERE Outlet__c IN :outletIds AND Status__c = :active
                WITH SYSTEM_MODE
                ORDER BY Start_Date__c DESC];
    }
}