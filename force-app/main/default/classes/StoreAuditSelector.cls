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
}