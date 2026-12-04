public inherited sharing class RoyaltyStatementSelector {
    /** Statements with money outstanding whose due date is on or before the cutoff, counted per franchisee. */
    public static Map<Id, Integer> countOverdueByFranchiseeSystem(Set<Id> accountIds, Date cutoff) {
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT Outlet__r.Franchisee__c accountId, COUNT(Id) overdue
            FROM Royalty_Statement__c
            WHERE Outstanding__c > 0 AND Due_Date__c <= :cutoff AND Outlet__r.Franchisee__c IN :accountIds
            WITH SYSTEM_MODE
            GROUP BY Outlet__r.Franchisee__c]) {
            counts.put((Id) row.get('accountId'), (Integer) row.get('overdue'));
        }
        return counts;
    }
    public static List<Royalty_Statement__c> selectOverdueByFranchiseesSystem(Set<Id> accountIds, Date cutoff) {
        return [SELECT Id, POS_Period_Key__c, Due_Date__c, Outstanding__c, Days_Overdue__c, Outlet__r.Outlet_Code__c, Outlet__r.Franchisee__c
                FROM Royalty_Statement__c
                WHERE Outstanding__c > 0 AND Due_Date__c <= :cutoff AND Outlet__r.Franchisee__c IN :accountIds
                WITH SYSTEM_MODE
                ORDER BY Due_Date__c];
    }
    /** Every statement with money outstanding and a due date in the past: the nightly batch scope. */
    public static Database.QueryLocator queryLocatorOverdueSystem() {
        return Database.getQueryLocator([
            SELECT Id, Due_Date__c, Calculated_Royalty__c, Ad_Fund_Fee__c, Late_Penalty__c, Calculation_Notes__c, Outlet__r.Franchisee__c
            FROM Royalty_Statement__c
            WHERE Outstanding__c > 0 AND Due_Date__c < TODAY
            WITH SYSTEM_MODE
            ORDER BY Due_Date__c]);
    }
}