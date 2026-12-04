public inherited sharing class FranchiseeSelector {
    public static Map<Id, Account> selectByIdsSystem(Set<Id> accountIds) {
        return new Map<Id, Account>([
            SELECT Id, Name, Franchisee_Code__c, Region__c, Expansion_Blocked__c, Expansion_Block_Reason__c, Total_Active_Outlets__c
            FROM Account WHERE Id IN :accountIds WITH SYSTEM_MODE]);
    }
    /** Every Account that is a franchisee (has a Franchisee Code). */
    public static Set<Id> selectAllFranchiseeIdsSystem() {
        return new Map<Id, Account>([
            SELECT Id FROM Account WHERE Franchisee_Code__c != null WITH SYSTEM_MODE]).keySet();
    }
}