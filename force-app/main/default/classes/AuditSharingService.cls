/**
* AuditSharingService: Apex managed sharing for Store_Audit__c (Master 11.6).
* Not locked: the assigned auditor gets Edit. Locked: the auditor gets Read. Reassigned: the
* previous auditor's row is removed.
* without sharing so that grant and revoke also succeed when the user who saves is the
* auditor and not the owner.
 * Bulk: one query of audits, one query of existing shares, one delete, one insert.
 */
public without sharing class AuditSharingService {
    public class SyncResult {
        public Integer inserted = 0;
        public Integer deleted = 0;
        public Integer failed = 0;
    }
    public static SyncResult syncAll() {
        return sync(new Map<Id, Store_Audit__c>(StoreAuditSelector.selectAllSystem()).keySet());
    }
    public static SyncResult sync(Set<Id> auditIds) {
        SyncResult result = new SyncResult();
        if (auditIds == null || auditIds.isEmpty()) {
            return result;
        }
        Map<Id, Store_Audit__c> audits = new Map<Id, Store_Audit__c>([
            SELECT Id, OwnerId, Assigned_Auditor__c, Audit_Status__c
            FROM Store_Audit__c WHERE Id IN :auditIds WITH SYSTEM_MODE]);
        Map<Id, List<Store_Audit__Share>> existing = new Map<Id, List<Store_Audit__Share>>();
        for (Store_Audit__Share share : StoreAuditSelector.selectRotatingSharesSystem(audits.keySet())) {
            if (!existing.containsKey(share.ParentId)) {
                existing.put(share.ParentId, new List<Store_Audit__Share>());
            }
            existing.get(share.ParentId).add(share);
        }
        List<Store_Audit__Share> toDelete = new List<Store_Audit__Share>();
        List<Store_Audit__Share> toInsert = new List<Store_Audit__Share>();
        for (Store_Audit__c audit : audits.values()) {
            Id wantedUser = (audit.Assigned_Auditor__c == audit.OwnerId) ? null : audit.Assigned_Auditor__c;
            String wantedAccess = (audit.Audit_Status__c == FranchiseConstants.AUDIT_LOCKED) ? 'Read' : 'Edit';
            Boolean kept = false;
            List<Store_Audit__Share> rows = existing.containsKey(audit.Id) ? existing.get(audit.Id) : new List<Store_Audit__Share>();
            for (Store_Audit__Share row : rows) {
                if (!kept && wantedUser != null && row.UserOrGroupId == wantedUser && row.AccessLevel == wantedAccess) {
                    kept = true;

                } else {
                    toDelete.add(row);
                }
            }
            if (wantedUser != null && !kept) {
                toInsert.add(new Store_Audit__Share(
                    ParentId = audit.Id,
                    UserOrGroupId = wantedUser,
                    AccessLevel = wantedAccess,
                    RowCause = Schema.Store_Audit__Share.RowCause.Rotating_Auditor__c));
            }
        }
        if (!toDelete.isEmpty()) {
            for (Database.DeleteResult deleteResult : Database.delete(toDelete, false)) {
                if (deleteResult.isSuccess()) {
                    result.deleted++;
                } else {
                    result.failed++;
                    ErrorLogService.log(FranchiseConstants.SOURCE_TRIGGER, 'AuditSharingService', FranchiseConstants.LOG_ERROR,
                        'Share row not removed: ' + deleteResult.getErrors()[0].getMessage(), null);
                }
            }
        }
        if (!toInsert.isEmpty()) {
            List<Database.SaveResult> saveResults = Database.insert(toInsert, false);
            for (Integer i = 0; i < saveResults.size(); i++) {
                if (saveResults[i].isSuccess()) {
                    result.inserted++;
                } else {
                    result.failed++;
                    ErrorLogService.log(FranchiseConstants.SOURCE_TRIGGER, 'AuditSharingService', FranchiseConstants.LOG_ERROR,
                        'Share row not created: ' + saveResults[i].getErrors()[0].getMessage(), String.valueOf(toInsert[i].ParentId));
                }
            }
        }
        return result;
    }
}