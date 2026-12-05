public inherited sharing class FranchiseOutletSelector {
    /** User mode: used by the console controller in P17. */
    public static List<Franchise_Outlet__c> selectByIds(Set<Id> outletIds) {
        return [SELECT Id, Name, Outlet_Code__c, Status__c, Franchisee__c, Territory_Zone__c, Region__c,
                Latest_Audit_Grade__c

                FROM Franchise_Outlet__c WHERE Id IN :outletIds WITH USER_MODE];
    }
    public static Map<Id, Franchise_Outlet__c> selectByIdsSystem(Set<Id> outletIds) {
        return new Map<Id, Franchise_Outlet__c>([
            SELECT Id, Name, Outlet_Code__c, Status__c, Franchisee__c, Territory_Zone__c, Region__c
            FROM Franchise_Outlet__c WHERE Id IN :outletIds WITH SYSTEM_MODE]);
    }
    /** Outlets per zone that currently hold a slot, leaving out the Ids in excludeOutletIds. */
    public static Map<Id, Integer> countSlotHoldersByZoneSystem(Set<Id> zoneIds, Set<Id> excludeOutletIds) {
        Set<String> slotStatuses = FranchiseConstants.SLOT_STATUSES;
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT Territory_Zone__c zoneId, COUNT(Id) holders
            FROM Franchise_Outlet__c
            WHERE Territory_Zone__c IN :zoneIds AND Status__c IN :slotStatuses AND Id NOT IN :excludeOutletIds
            WITH SYSTEM_MODE
            GROUP BY Territory_Zone__c]) {
            counts.put((Id) row.get('zoneId'), (Integer) row.get('holders'));
        }
        return counts;
    }
    /** Active outlets per franchisee (feeds Total_Active_Outlets__c). */
    public static Map<Id, Integer> countActiveByFranchiseeSystem(Set<Id> accountIds) {
        String active = FranchiseConstants.OUTLET_ACTIVE;
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT Franchisee__c accountId, COUNT(Id) activeOutlets
            FROM Franchise_Outlet__c
            WHERE Franchisee__c IN :accountIds AND Status__c = :active
            WITH SYSTEM_MODE
            GROUP BY Franchisee__c]) {
            counts.put((Id) row.get('accountId'), (Integer) row.get('activeOutlets'));
        }
        return counts;
    }

    /** User mode: one outlet with the names the console shows. */
    public static List<Franchise_Outlet__c> selectDetailUser(Id outletId) {
        return [SELECT Id, Name, Outlet_Code__c, Status__c, Franchisee__c, Franchisee__r.Name,
                       Territory_Zone__c, Territory_Zone__r.Name
                FROM Franchise_Outlet__c WHERE Id = :outletId WITH USER_MODE];
    }
}