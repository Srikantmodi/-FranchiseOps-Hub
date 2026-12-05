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
    /** Everything the ERP payload needs, for the statements. */
    public static List<Royalty_Statement__c> selectForSyncSystem(Set<Id> statementIds) {
        return [
            SELECT Id, POS_Period_Key__c, Billing_Month__c, Due_Date__c, Status__c,
                ERP_Sync_Status__c, ERP_Invoice_Number__c, Calculated_Royalty__c,
                Ad_Fund_Fee__c, Late_Penalty__c, Approved_Waiver_Total__c, Net_Payable__c,
                Outlet__c, Outlet__r.Outlet_Code__c, Outlet__r.Franchisee__c
            FROM Royalty_Statement__c
            WHERE Id IN :statementIds
            WITH SYSTEM_MODE
            ORDER BY Id
        ];
    }

    /** Number of waivers waiting for approval, per statement. */
    public static Map<Id, Integer> countPendingWaiversSystem(Set<Id> statementIds) {
        String pending = FranchiseConstants.WAIVER_PENDING;
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT Royalty_Statement__c statementId, COUNT(Id) pending
            FROM Royalty_Waiver__c
            WHERE Royalty_Statement__c IN :statementIds AND Status__c = :pending
            WITH SYSTEM_MODE
            GROUP BY Royalty_Statement__c
        ]) {
            counts.put((Id) row.get('statementId'), (Integer) row.get('pending'));
        }
        return counts;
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

    /** User mode: the latest statements of one outlet. */
    public static List<Royalty_Statement__c> selectRecentByOutletUser(Id outletId, Integer maxRows) {
        return [SELECT Id, POS_Period_Key__c, Billing_Month__c, Net_Payable__c, Outstanding__c, Days_Overdue__c,
                       Status__c, ERP_Sync_Status__c, ERP_Invoice_Number__c
                FROM Royalty_Statement__c WHERE Outlet__c = :outletId
                WITH USER_MODE ORDER BY Billing_Month__c DESC LIMIT :maxRows];
    }

    /** User mode: one statement, used to prove the user can see it before an ERP sync. */
    public static List<Royalty_Statement__c> selectByIdUser(Id statementId) {
        return [SELECT Id, Status__c, ERP_Sync_Status__c FROM Royalty_Statement__c WHERE Id = :statementId WITH USER_MODE];
    }
}