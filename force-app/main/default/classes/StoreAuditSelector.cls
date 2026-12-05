public inherited sharing class StoreAuditSelector {
    /** The share rows this project manages (reason Rotating_Auditor__c) for the audits. */
    public static List<Store_Audit__Share> selectRotatingSharesSystem(Set<Id> auditIds) {
        String reason = Schema.Store_Audit__Share.RowCause.Rotating_Auditor__c;
        return [SELECT Id, ParentId, UserOrGroupId, AccessLevel, RowCause
                FROM Store_Audit__Share
                WHERE ParentId IN :auditIds AND RowCause = :reason
                WITH SYSTEM_MODE];
    }
    public static List<Store_Audit__c> selectAllSystem() {
        return [SELECT Id, OwnerId, Assigned_Auditor__c, Audit_Status__c FROM Store_Audit__c WITH SYSTEM_MODE];
    }

    /** User mode: the latest audits of one outlet. */
    public static List<Store_Audit__c> selectRecentByOutletUser(Id outletId, Integer maxRows) {
        return [SELECT Id, Audit_Ref__c, Audit_Date__c, Audit_Status__c, Audit_Grade__c, Score_Pct__c, Critical_Fail_Count__c
                FROM Store_Audit__c WHERE Outlet__c = :outletId
                WITH USER_MODE ORDER BY Audit_Date__c DESC LIMIT :maxRows];
    }

    /** User mode: checklist results per audit, as audit Id => (Pass, Partial, Fail) => count. */
    public static Map<Id, Map<String, Integer>> resultCountsByAuditUser(Set<Id> auditIds) {
        Map<Id, Map<String, Integer>> counts = new Map<Id, Map<String, Integer>>();
        for (AggregateResult row : [
            SELECT Store_Audit__c auditId, Result__c result, COUNT(Id) total
            FROM Audit_Checklist_Item__c WHERE Store_Audit__c IN :auditIds
            WITH USER_MODE GROUP BY Store_Audit__c, Result__c]) {
            Id auditId = (Id) row.get('auditId');
            if (!counts.containsKey(auditId)) {
                counts.put(auditId, new Map<String, Integer>());
            }
            counts.get(auditId).put(String.valueOf(row.get('result')), (Integer) row.get('total'));
        }
        return counts;
    }
}