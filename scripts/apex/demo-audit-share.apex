// demo-audit-share.apex: demonstrates Edit-to-Read sharing when an audit is locked, then rolls back.
Savepoint sp = Database.setSavepoint();
User auditor = [SELECT Id FROM User WHERE Alias = 'userc' LIMIT 1];
Franchise_Outlet__c outlet = [
    SELECT Id
    FROM Franchise_Outlet__c
    WHERE Outlet_Code__c = 'BLR001'
];

Store_Audit__c audit = new Store_Audit__c(
    Audit_Ref__c = 'DEMO-SHARE-1',
    Outlet__c = outlet.Id,
    Assigned_Auditor__c = auditor.Id,
    Audit_Date__c = Date.today(),
    Audit_Status__c = 'Scheduled'
);
insert audit;

for (Store_Audit__Share share : [
    SELECT AccessLevel, RowCause
    FROM Store_Audit__Share
    WHERE ParentId = :audit.Id AND UserOrGroupId = :auditor.Id
]) {
    System.debug('RESULT after insert: ' + share.RowCause + ' ' + share.AccessLevel);
}

audit.Audit_Status__c = 'In Progress';
update audit;
insert new Audit_Checklist_Item__c(
    Name = 'Demo item',
    Store_Audit__c = audit.Id,
    Category__c = 'Food Safety',
    Weight__c = 10,
    Result__c = 'Pass',
    Is_Critical_Safety__c = false
);
audit.Audit_Status__c = 'Locked';
update audit;

for (Store_Audit__Share share : [
    SELECT AccessLevel, RowCause
    FROM Store_Audit__Share
    WHERE ParentId = :audit.Id AND UserOrGroupId = :auditor.Id
]) {
    System.debug('RESULT after lock: ' + share.RowCause + ' ' + share.AccessLevel);
}

Database.rollback(sp);
