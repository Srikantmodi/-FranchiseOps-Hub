public with sharing class CureNoticeTriggerHandler extends TriggerHandler {
    protected override String handlerName() { return 'CureNoticeTriggerHandler'; }
    protected override void afterInsert() {
        recalculateFor((List<Cure_Notice__c>) Trigger.new, null);
    }
    protected override void afterUpdate() {
        Set<Id> fresh = onlyUnprocessed(Trigger.new, new List<String>{ 'Resolution_Status__c', 'Severity__c', 'Outlet__c' });
        List<Cure_Notice__c> toProcess = new List<Cure_Notice__c>();
        for (Cure_Notice__c notice : (List<Cure_Notice__c>) Trigger.new) {
            if (fresh.contains(notice.Id)) {
                toProcess.add(notice);
            }
        }
        recalculateFor(toProcess, (Map<Id, Cure_Notice__c>) Trigger.oldMap);
    }
    private void recalculateFor(List<Cure_Notice__c> notices, Map<Id, Cure_Notice__c> oldMap) {
        Set<Id> outletIds = new Set<Id>();
        for (Cure_Notice__c notice : notices) {
            Cure_Notice__c old = (oldMap == null) ? null : oldMap.get(notice.Id);
            Boolean relevant = old == null
                || notice.Resolution_Status__c != old.Resolution_Status__c
                || notice.Severity__c != old.Severity__c
                || notice.Outlet__c != old.Outlet__c;
            if (relevant) {
                outletIds.add(notice.Outlet__c);
                if (old != null) { outletIds.add(old.Outlet__c); }
            }
        }
        outletIds.remove(null);
        if (outletIds.isEmpty()) {
            return;
        }
        Set<Id> franchiseeIds = new Set<Id>();
        for (Franchise_Outlet__c outlet : FranchiseOutletSelector.selectByIdsSystem(outletIds).values()) {
            franchiseeIds.add(outlet.Franchisee__c);
        }
        ExpansionBlockService.recalculate(franchiseeIds);
    }
}