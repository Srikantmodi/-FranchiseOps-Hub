public with sharing class FranchiseOutletTriggerHandler extends TriggerHandler {
    protected override String handlerName() {
        return 'FranchiseOutletTriggerHandler';
    }

    protected override void beforeInsert() {
        check((List<Franchise_Outlet__c>) Trigger.new, null);
    }

    protected override void beforeUpdate() {
        check(
            (List<Franchise_Outlet__c>) Trigger.new,
            (Map<Id, Franchise_Outlet__c>) Trigger.oldMap
        );
    }

    protected override void afterInsert() {
        reconcile((List<Franchise_Outlet__c>) Trigger.new, null);
    }

    protected override void afterUpdate() {
        Set<Id> fresh = onlyUnprocessed(
            Trigger.new,
            new List<String>{ 'Status__c', 'Territory_Zone__c', 'Franchisee__c' }
        );
        List<Franchise_Outlet__c> toProcess = new List<Franchise_Outlet__c>();
        for (Franchise_Outlet__c outlet : (List<Franchise_Outlet__c>) Trigger.new) {
            if (fresh.contains(outlet.Id)) {
                toProcess.add(outlet);
            }
        }
        reconcile(toProcess, (Map<Id, Franchise_Outlet__c>) Trigger.oldMap);
    }

    // ---- before save: expansion block (BR-04) and capacity (BR-02) ----
    private void check(
        List<Franchise_Outlet__c> outlets,
        Map<Id, Franchise_Outlet__c> oldMap
    ) {
        Set<Id> franchiseeIds = new Set<Id>();
        for (Franchise_Outlet__c outlet : outlets) {
            if (isEnteringTerritoryApproved(outlet, oldMap)) {
                franchiseeIds.add(outlet.Franchisee__c);
            }
        }
        franchiseeIds.remove(null);
        Map<Id, Account> franchisees = franchiseeIds.isEmpty()
            ? new Map<Id, Account>()
            : FranchiseeSelector.selectByIdsSystem(franchiseeIds);
        List<Franchise_Outlet__c> entering = new List<Franchise_Outlet__c>();
        for (Franchise_Outlet__c outlet : outlets) {
            if (isEnteringTerritoryApproved(outlet, oldMap)) {
                Account franchisee = franchisees.get(outlet.Franchisee__c);
                if (franchisee != null && franchisee.Expansion_Blocked__c == true) {
                    outlet.addError(
                        'Expansion blocked (BR-04): ' + franchisee.Name +
                        ' cannot add territory. ' +
                        (franchisee.Expansion_Block_Reason__c == null
                            ? ''
                            : franchisee.Expansion_Block_Reason__c)
                    );
                    continue;
                }
            }
            if (entersSlot(outlet, oldMap)) {
                entering.add(outlet);
            }
        }
        TerritoryCapacityService.claimSlots(entering);
    }

    // ---- after save: counters ----
    private void reconcile(
        List<Franchise_Outlet__c> outlets,
        Map<Id, Franchise_Outlet__c> oldMap
    ) {
        Set<Id> zoneIds = new Set<Id>();
        Set<Id> franchiseeIds = new Set<Id>();
        for (Franchise_Outlet__c outlet : outlets) {
            Franchise_Outlet__c old = (oldMap == null) ? null : oldMap.get(outlet.Id);
            Boolean slotChanged = old == null
                ? holdsSlot(outlet.Status__c)
                : (
                    holdsSlot(outlet.Status__c) != holdsSlot(old.Status__c) ||
                    outlet.Territory_Zone__c != old.Territory_Zone__c
                );
            if (slotChanged) {
                zoneIds.add(outlet.Territory_Zone__c);
                if (old != null) {
                    zoneIds.add(old.Territory_Zone__c);
                }
            }
            Boolean activeChanged = old == null
                ? isActive(outlet)
                : (
                    isActive(outlet) != isActive(old) ||
                    outlet.Franchisee__c != old.Franchisee__c
                );
            if (activeChanged) {
                franchiseeIds.add(outlet.Franchisee__c);
                if (old != null) {
                    franchiseeIds.add(old.Franchisee__c);
                }
            }
        }
        try {
            TerritoryCapacityService.reconcile(zoneIds);
        } catch (TerritoryCapacityService.CapacityException e) {
            for (Franchise_Outlet__c outlet : outlets) {
                outlet.addError(e.getMessage());
            }
            return;
        }
        TerritoryCapacityService.recountActiveOutlets(franchiseeIds);
    }

    private static Boolean holdsSlot(String status) {
        return status != null && FranchiseConstants.SLOT_STATUSES.contains(status);
    }

    private static Boolean isActive(Franchise_Outlet__c outlet) {
        return outlet.Status__c == FranchiseConstants.OUTLET_ACTIVE;
    }

    private static Boolean isEnteringTerritoryApproved(
        Franchise_Outlet__c outlet,
        Map<Id, Franchise_Outlet__c> oldMap
    ) {
        if (outlet.Status__c != FranchiseConstants.OUTLET_TERRITORY_APPROVED) {
            return false;
        }
        Franchise_Outlet__c old = (oldMap == null) ? null : oldMap.get(outlet.Id);
        return old == null || old.Status__c != FranchiseConstants.OUTLET_TERRITORY_APPROVED;
    }

    private static Boolean entersSlot(
        Franchise_Outlet__c outlet,
        Map<Id, Franchise_Outlet__c> oldMap
    ) {
        if (!holdsSlot(outlet.Status__c)) {
            return false;
        }
        Franchise_Outlet__c old = (oldMap == null) ? null : oldMap.get(outlet.Id);
        return old == null ||
            !holdsSlot(old.Status__c) ||
            outlet.Territory_Zone__c != old.Territory_Zone__c;
    }
}