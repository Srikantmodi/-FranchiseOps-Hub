public inherited sharing class TerritoryZoneSelector {
    public static List<Territory_Zone__c> selectAllSystem() {
        return [SELECT Id, Name, Zone_PIN_Code__c, Region__c, Max_Allowed_Outlets__c, Occupied_Slots__c, Remaining_Slots__c FROM Territory_Zone__c WITH SYSTEM_MODE ORDER BY Zone_PIN_Code__c];
    }
    public static Map<Id, Territory_Zone__c> selectByIdsSystem(Set<Id> zoneIds) {
        return new Map<Id, Territory_Zone__c>([
            SELECT Id, Name, Zone_PIN_Code__c, Region__c, Max_Allowed_Outlets__c, Occupied_Slots__c, Remaining_Slots__c FROM Territory_Zone__c WHERE Id IN :zoneIds WITH SYSTEM_MODE]);
    }
    /** Row-locks the zones; Salesforce processes locked rows in Id order. */
    public static List<Territory_Zone__c> lockByIdsSystem(Set<Id> zoneIds) {
        return [SELECT Id, Name, Zone_PIN_Code__c, Max_Allowed_Outlets__c, Occupied_Slots__c
            FROM Territory_Zone__c WHERE Id IN :zoneIds WITH SYSTEM_MODE FOR UPDATE];
    }
}