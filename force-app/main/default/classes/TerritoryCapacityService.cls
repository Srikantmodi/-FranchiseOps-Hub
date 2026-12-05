/**
 * Protects Territory Zone outlet capacity and repairs derived outlet counters.
 * Runs without sharing so counts include every matching outlet.
 */
public without sharing class TerritoryCapacityService {
    public class CapacityException extends Exception {}

    public class RecalcResult {
        public Integer zonesChanged = 0;
        public Integer franchiseesChanged = 0;
    }

    public static final String LOCK_BUSY_MESSAGE =
        'Another user is changing this territory at the same time. Please retry.';

    /**
     * Before save, locks zones for incoming slot-holding outlets and rejects rows that exceed
     * capacity. When multiple outlets compete for the same slots, trigger-list order is used.
     */
    public static void claimSlots(List<Franchise_Outlet__c> entering) {
        if (entering == null || entering.isEmpty()) {
            return;
        }

        Set<Id> zoneIds = new Set<Id>();
        Set<Id> enteringIds = new Set<Id>();
        for (Franchise_Outlet__c outlet : entering) {
            zoneIds.add(outlet.Territory_Zone__c);
            if (outlet.Id != null) {
                enteringIds.add(outlet.Id);
            }
        }
        zoneIds.remove(null);
        if (zoneIds.isEmpty()) {
            return;
        }

        Map<Id, Territory_Zone__c> zones;
        try {
            zones = new Map<Id, Territory_Zone__c>(
                TerritoryZoneSelector.lockByIdsSystem(zoneIds)
            );
        } catch (QueryException e) {
            for (Franchise_Outlet__c outlet : entering) {
                outlet.addError(LOCK_BUSY_MESSAGE);
            }
            return;
        }

        Map<Id, Integer> holders =
            FranchiseOutletSelector.countSlotHoldersByZoneSystem(zoneIds, enteringIds);
        Map<Id, Integer> acceptedSoFar = new Map<Id, Integer>();
        for (Franchise_Outlet__c outlet : entering) {
            Territory_Zone__c zone = zones.get(outlet.Territory_Zone__c);
            if (zone == null) {
                continue;
            }

            Integer taken = holders.containsKey(zone.Id) ? holders.get(zone.Id) : 0;
            Integer accepted = acceptedSoFar.containsKey(zone.Id)
                ? acceptedSoFar.get(zone.Id)
                : 0;
            Integer maximum = zone.Max_Allowed_Outlets__c == null
                ? 0
                : zone.Max_Allowed_Outlets__c.intValue();

            if (taken + accepted < maximum) {
                acceptedSoFar.put(zone.Id, accepted + 1);
            } else {
                outlet.addError(
                    'No slots remaining in zone ' + zone.Name + ' (' + zone.Zone_PIN_Code__c +
                    '): ' + (taken + accepted) + ' of ' + maximum +
                    ' slots are already taken (BR-02).'
                );
            }
        }
    }

    /**
     * After save, locks zones, recounts slot holders, and updates stale Occupied_Slots__c values.
     * Returns the number of zones changed.
     */
    public static Integer reconcile(Set<Id> zoneIds) {
        if (zoneIds == null || zoneIds.isEmpty()) {
            return 0;
        }

        Set<Id> ids = new Set<Id>(zoneIds);
        ids.remove(null);
        if (ids.isEmpty()) {
            return 0;
        }

        List<Territory_Zone__c> zones;
        try {
            zones = TerritoryZoneSelector.lockByIdsSystem(ids);
        } catch (QueryException e) {
            throw new CapacityException(LOCK_BUSY_MESSAGE);
        }

        Map<Id, Integer> holders =
            FranchiseOutletSelector.countSlotHoldersByZoneSystem(ids, new Set<Id>());
        List<Territory_Zone__c> changed = new List<Territory_Zone__c>();
        List<EventPublisher.EventData> events = new List<EventPublisher.EventData>();
        for (Territory_Zone__c zone : zones) {
            Integer actual = holders.containsKey(zone.Id) ? holders.get(zone.Id) : 0;
            Decimal stored = zone.Occupied_Slots__c == null ? 0 : zone.Occupied_Slots__c;
            if (stored != actual) {
                changed.add(new Territory_Zone__c(
                    Id = zone.Id,
                    Occupied_Slots__c = actual
                ));
                events.add(new EventPublisher.EventData(
                    FranchiseConstants.EVENT_TERRITORY_CHANGED,
                    null,
                    null,
                    zone.Id
                ));
            }
        }

        if (!changed.isEmpty()) {
            update changed;
            EventPublisher.publishAll(events);
        }
        return changed.size();
    }

    /**
     * Updates Total_Active_Outlets__c to match the real active-outlet count.
     * Returns the number of franchisee counters successfully updated.
     */
    public static Integer recountActiveOutlets(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return 0;
        }

        Set<Id> ids = new Set<Id>(accountIds);
        ids.remove(null);
        if (ids.isEmpty()) {
            return 0;
        }

        Map<Id, Account> franchisees = FranchiseeSelector.selectByIdsSystem(ids);
        Map<Id, Integer> counts = FranchiseOutletSelector.countActiveByFranchiseeSystem(ids);
        List<Account> changed = new List<Account>();
        for (Account franchisee : franchisees.values()) {
            Integer actual = counts.containsKey(franchisee.Id)
                ? counts.get(franchisee.Id)
                : 0;
            Decimal stored = franchisee.Total_Active_Outlets__c == null
                ? 0
                : franchisee.Total_Active_Outlets__c;
            if (stored != actual) {
                changed.add(new Account(
                    Id = franchisee.Id,
                    Total_Active_Outlets__c = actual
                ));
            }
        }

        if (changed.isEmpty()) {
            return 0;
        }

        Database.DMLOptions options = new Database.DMLOptions();
        options.optAllOrNone = false;
        options.duplicateRuleHeader.allowSave = true;
        List<Database.SaveResult> results = Database.update(changed, options);
        Integer updatedCount = 0;
        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                updatedCount++;
            } else {
                ErrorLogService.log(
                    FranchiseConstants.SOURCE_TRIGGER,
                    'TerritoryCapacityService',
                    FranchiseConstants.LOG_ERROR,
                    'Total_Active_Outlets__c not saved: ' +
                        results[i].getErrors()[0].getMessage(),
                    String.valueOf(changed[i].Id)
                );
            }
        }
        return updatedCount;
    }

    /** Recounts every zone and franchisee; safe to run as a repair operation. */
    public static RecalcResult recalculateAll() {
        RecalcResult result = new RecalcResult();
        Set<Id> zoneIds = new Map<Id, Territory_Zone__c>(
            TerritoryZoneSelector.selectAllSystem()
        ).keySet();
        result.zonesChanged = reconcile(zoneIds);
        result.franchiseesChanged =
            recountActiveOutlets(FranchiseeSelector.selectAllFranchiseeIdsSystem());
        return result;
    }

    /** Returns free slots per zone from the stored Remaining_Slots__c value. */
    public static Map<Id, Integer> remainingSlots(Set<Id> zoneIds) {
        Map<Id, Integer> remaining = new Map<Id, Integer>();
        if (zoneIds == null || zoneIds.isEmpty()) {
            return remaining;
        }

        Set<Id> ids = new Set<Id>(zoneIds);
        ids.remove(null);
        if (ids.isEmpty()) {
            return remaining;
        }

        for (Territory_Zone__c zone : TerritoryZoneSelector.selectByIdsSystem(ids).values()) {
            Decimal value = zone.Remaining_Slots__c == null ? 0 : zone.Remaining_Slots__c;
            remaining.put(zone.Id, value.intValue());
        }
        return remaining;
    }
}