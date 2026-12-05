public with sharing class FranchiseAgreementTriggerHandler extends TriggerHandler {
    protected override String handlerName() { return 'FranchiseAgreementTriggerHandler'; }
    protected override void beforeInsert() {
        apply((List<Franchise_Agreement__c>) Trigger.new, null);
    }
    protected override void beforeUpdate() {
        apply((List<Franchise_Agreement__c>) Trigger.new, (Map<Id, Franchise_Agreement__c>) Trigger.oldMap);
    }
    private void apply(List<Franchise_Agreement__c> agreements, Map<Id, Franchise_Agreement__c> oldMap) {
        Set<Id> outletIds = new Set<Id>();
        Set<Id> batchIds = new Set<Id>();
        for (Franchise_Agreement__c agreement : agreements) {
            outletIds.add(agreement.Outlet__c);
            if (agreement.Id != null) { batchIds.add(agreement.Id); }
        }
        outletIds.remove(null);
        Map<Id, Franchise_Outlet__c> outlets = FranchiseOutletSelector.selectByIdsSystem(outletIds);
        // Active agreements that are already saved and are not part of this save
        Map<Id, Franchise_Agreement__c> savedActive = new Map<Id, Franchise_Agreement__c>();
        for (Franchise_Agreement__c existing : FranchiseAgreementSelector.selectActiveByOutletsSystem(outletIds)) {
            if (!batchIds.contains(existing.Id)) {
                savedActive.put(existing.Outlet__c, existing);
            }
        }
        // 1. stamp the region and note the agreements that were already Active and stay Active
        Set<Id> outletsWithActiveInBatch = new Set<Id>();
        for (Franchise_Agreement__c agreement : agreements) {
            Franchise_Outlet__c outlet = outlets.get(agreement.Outlet__c);
            if (outlet != null) {
                agreement.Region__c = outlet.Region__c;
            }
            if (agreement.Status__c == FranchiseConstants.AGREEMENT_ACTIVE && !becomingActive(agreement, oldMap)) {
                outletsWithActiveInBatch.add(agreement.Outlet__c);
            }
        }
        // 2. an agreement that is becoming Active must be the only one for its outlet (BR-07)
        for (Franchise_Agreement__c agreement : agreements) {
            if (agreement.Status__c == FranchiseConstants.AGREEMENT_ACTIVE && becomingActive(agreement, oldMap)) {
                Boolean conflictsWithSaved = savedActive.containsKey(agreement.Outlet__c);
                Boolean conflictsInBatch = outletsWithActiveInBatch.contains(agreement.Outlet__c);
                if (conflictsWithSaved || conflictsInBatch) {
                    String other = conflictsWithSaved ? savedActive.get(agreement.Outlet__c).Name : 'another agreement in this save';
                    agreement.addError('This outlet already has an Active agreement (' + other + '). Only one Active agreement is allowed per outlet (BR-07).');
                } else {
                    outletsWithActiveInBatch.add(agreement.Outlet__c);
                }
            }
        }
    }
    private static Boolean becomingActive(Franchise_Agreement__c agreement, Map<Id, Franchise_Agreement__c> oldMap) {
        Franchise_Agreement__c old = (oldMap == null) ? null : oldMap.get(agreement.Id);
        return old == null || old.Status__c != FranchiseConstants.AGREEMENT_ACTIVE;
    }
}