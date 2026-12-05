AuditSharingService.SyncResult result = AuditSharingService.syncAll();
System.debug(
    'RESULT shares inserted = ' + result.inserted +
    ', deleted = ' + result.deleted +
    ', failed = ' + result.failed
);
