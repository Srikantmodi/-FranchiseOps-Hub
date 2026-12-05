public inherited sharing class CureNoticeSelector {
    /** Open Critical or Legal Default notices per franchisee. */
    public static Map<Id, Integer> countBlockingByFranchiseeSystem(Set<Id> accountIds) {
        String openStatus = FranchiseConstants.NOTICE_OPEN;
        Set<String> severities = FranchiseConstants.BLOCKING_SEVERITIES;
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT Outlet__r.Franchisee__c accountId, COUNT(Id) notices
            FROM Cure_Notice__c
            WHERE Resolution_Status__c = :openStatus AND Severity__c IN :severities AND Outlet__r.Franchisee__c IN :accountIds
            WITH SYSTEM_MODE
            GROUP BY Outlet__r.Franchisee__c]) {
            counts.put((Id) row.get('accountId'), (Integer) row.get('notices'));
        }
        return counts;
    }
    public static List<Cure_Notice__c> selectBlockingByFranchiseesSystem(Set<Id> accountIds) {
        String openStatus = FranchiseConstants.NOTICE_OPEN;

        Set<String> severities = FranchiseConstants.BLOCKING_SEVERITIES;
        return [SELECT Id, Name, Severity__c, Fix_Deadline__c, Outlet__r.Outlet_Code__c, Outlet__r.Franchisee__c
                FROM Cure_Notice__c
                WHERE Resolution_Status__c = :openStatus AND Severity__c IN :severities AND Outlet__r.Franchisee__c IN :accountIds WITH SYSTEM_MODE];
    }

    /** User mode: the latest notices of one outlet. */
    public static List<Cure_Notice__c> selectByOutletUser(Id outletId, Integer maxRows) {
        return [SELECT Id, Reason__c, Severity__c, Resolution_Status__c, Fix_Deadline__c
                FROM Cure_Notice__c WHERE Outlet__c = :outletId
                WITH USER_MODE ORDER BY CreatedDate DESC LIMIT :maxRows];
    }
}