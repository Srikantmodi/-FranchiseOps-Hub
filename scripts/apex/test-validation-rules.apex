// test-validation-rules.apex: tries to break VR-01 to VR-15 and then rolls everything back.
// Run: sf apex run --file scripts/apex/test-validation-rules.apex --target-org franchiseops-dev
List<String> out = new List<String>();
String msg;
Boolean hasReopen = FeatureManagement.checkPermission('Can_Reopen_Audit');
Boolean hasCorrect = FeatureManagement.checkPermission('Can_Correct_Synced_Statement');
Boolean hasBypass = FeatureManagement.checkPermission('Bypass_Automation');
if (hasBypass) {
    out.add('FAIL You hold Bypass_Automation: remove PS Bypass Automation from yourself and run again');
}
Savepoint sp = Database.setSavepoint();

// ---------- test data ----------
Account acc = new Account(Name = 'VRT Group', Franchisee_Code__c = 'VRT-01', Region__c = 'South');
insert acc;
Account blockedAcc = new Account(Name = 'VRT Blocked Group', Franchisee_Code__c = 'VRT-02', Region__c = 'South', Expansion_Blocked__c = true);
insert blockedAcc;
Territory_Zone__c zone = new Territory_Zone__c(Name = 'VRT Zone', Zone_PIN_Code__c = '999991', Region__c = 'South', Max_Allowed_Outlets__c = 5);
insert zone;
Franchise_Outlet__c outlet = new Franchise_Outlet__c(Name = 'VRT Outlet', Outlet_Code__c = 'VRT001', Franchisee__c = acc.Id, Territory_Zone__c = zone.Id);
insert outlet;
Franchise_Outlet__c blockedOutlet = new Franchise_Outlet__c(Name = 'VRT Blocked Outlet', Outlet_Code__c = 'VRT002', Franchisee__c = blockedAcc.Id, Territory_Zone__c = zone.Id);
insert blockedOutlet;

// ---------- VR-01 ----------
outlet.Status__c = 'Active';
msg = null;
try { update outlet; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-01') ? 'PASS' : 'FAIL') + ' VR-01 blocks Active when the gates are not met');
outlet.License_Verified__c = true;
outlet.Franchise_Fee_Paid__c = true;
outlet.Regulatory_License_Expiry__c = Date.today().addDays(365);
msg = null;
try { update outlet; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg == null ? 'PASS' : 'FAIL: ' + msg) + ' VR-01 allows Active when the gates are met');

// ---------- VR-03 ----------
outlet.Status__c = 'Suspended';
outlet.Suspension_Reason__c = null;
msg = null;
try { update outlet; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-03') ? 'PASS' : 'FAIL') + ' VR-03 blocks Suspended without a reason');
outlet.Suspension_Reason__c = 'Other';
msg = null;
try { update outlet; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg == null ? 'PASS' : 'FAIL: ' + msg) + ' VR-03 allows Suspended with a reason');

// ---------- VR-02 ----------
blockedOutlet.Status__c = 'Territory Approved';
msg = null;
try { update blockedOutlet; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-02') ? 'PASS' : 'FAIL') + ' VR-02 blocks Territory Approved for a blocked franchisee');
blockedAcc.Expansion_Blocked__c = false;
update blockedAcc;
msg = null;
try { update blockedOutlet; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg == null ? 'PASS' : 'FAIL: ' + msg) + ' VR-02 allows Territory Approved once the block is lifted');

// ---------- VR-04 and VR-05 ----------
Franchise_Agreement__c ag = new Franchise_Agreement__c(Outlet__c = outlet.Id, Royalty_Plan_Code__c = 'FLAT',
    Start_Date__c = Date.today(), End_Date__c = Date.today(), Region__c = 'South');
msg = null;
try { insert ag; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-04') ? 'PASS' : 'FAIL') + ' VR-04 blocks an end date that is not after the start date');
ag.End_Date__c = Date.today().addDays(365);
msg = null;
try { insert ag; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg == null ? 'PASS' : 'FAIL: ' + msg) + ' VR-04 allows a valid term');

Franchise_Agreement__c ag2 = new Franchise_Agreement__c(Outlet__c = outlet.Id, Royalty_Plan_Code__c = 'MINGUARANTEE',
    Start_Date__c = Date.today(), End_Date__c = Date.today().addDays(365), Region__c = 'South');
msg = null;
try { insert ag2; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-05') ? 'PASS' : 'FAIL') + ' VR-05 blocks MINGUARANTEE without a guarantee');
ag2.Minimum_Monthly_Guarantee__c = 50000;
msg = null;
try { insert ag2; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg == null ? 'PASS' : 'FAIL: ' + msg) + ' VR-05 allows MINGUARANTEE with a guarantee');

// ---------- VR-06 and VR-07 ----------
Royalty_Statement__c st = new Royalty_Statement__c(POS_Period_Key__c = 'VRT001-202611', Outlet__c = outlet.Id,
    Billing_Month__c = Date.newInstance(2026, 11, 15), Gross_Sales__c = 100000);
msg = null;
try { insert st; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-06') ? 'PASS' : 'FAIL') + ' VR-06 blocks a billing month that is not the 1st');
st.Billing_Month__c = Date.newInstance(2026, 11, 1);
msg = null;
try { insert st; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg == null ? 'PASS' : 'FAIL: ' + msg) + ' VR-06 allows the 1st of the month');

st.Gross_Sales__c = -1;
msg = null;
try { update st; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-07') ? 'PASS' : 'FAIL') + ' VR-07 blocks negative gross sales');

// ---------- VR-08 ----------
st = [SELECT Id FROM Royalty_Statement__c WHERE Id = :st.Id];
st.ERP_Sync_Status__c = 'Synced';
update st;
st = [SELECT Id FROM Royalty_Statement__c WHERE Id = :st.Id];
st.Gross_Sales__c = 200000;
msg = null;
try { update st; } catch (DmlException e) { msg = e.getMessage(); }
if (hasCorrect) {
    out.add('SKIP VR-08 (you hold Can_Correct_Synced_Statement through PSG_VP_Ops; do the P8.8 steps to test it)');
} else {
    out.add((msg != null && msg.contains('VR-08') ? 'PASS' : 'FAIL') + ' VR-08 blocks a gross sales change on a synced statement');
}

// ---------- VR-09 and VR-10 ----------
st = [SELECT Id FROM Royalty_Statement__c WHERE Id = :st.Id];
st.Calculated_Royalty__c = 1000;
st.Late_Penalty__c = 0;
update st;
Royalty_Waiver__c w = new Royalty_Waiver__c(Royalty_Statement__c = st.Id, Waiver_Type__c = 'Late Fee Waiver',
    Requested_Amount__c = 500);
msg = null;
try { insert w; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-09') ? 'PASS' : 'FAIL') + ' VR-09 blocks a waiver without a justification');
w.Justification__c = 'Documented POS outage during the billing month.';
w.Requested_Amount__c = 5000;
msg = null;
try { insert w; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-10') ? 'PASS' : 'FAIL') + ' VR-10 blocks a waiver above royalty plus penalty');
w.Requested_Amount__c = 500;
msg = null;
try { insert w; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg == null ? 'PASS' : 'FAIL: ' + msg) + ' VR-09 and VR-10 allow a valid waiver');

// ---------- VR-11, VR-12, VR-13 ----------
Store_Audit__c au = new Store_Audit__c(Audit_Ref__c = 'VRT001-20261201', Outlet__c = outlet.Id,
    Assigned_Auditor__c = UserInfo.getUserId(), Audit_Status__c = 'In Progress');
insert au;
au.Audit_Status__c = 'Locked';
msg = null;
try { update au; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-11') ? 'PASS' : 'FAIL') + ' VR-11 blocks locking an audit with no items');

insert new List<Audit_Checklist_Item__c>{
    new Audit_Checklist_Item__c(Name = 'Item 1', Store_Audit__c = au.Id, Weight__c = 5, Result__c = 'Pass'),
    new Audit_Checklist_Item__c(Name = 'Item 2', Store_Audit__c = au.Id, Weight__c = 5, Result__c = 'Partial')
};
msg = null;
try { update au; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg == null ? 'PASS' : 'FAIL: ' + msg) + ' VR-11 allows locking an audit with items');

if (hasReopen) {
    out.add('SKIP VR-12 and VR-13 (you hold Can_Reopen_Audit through PSG_VP_Ops; do the P8.8 steps to test them)');
} else {
    au = [SELECT Id FROM Store_Audit__c WHERE Id = :au.Id];
    au.Audit_Date__c = Date.today().addDays(1);
    msg = null;
    try { update au; } catch (DmlException e) { msg = e.getMessage(); }
    out.add((msg != null && msg.contains('VR-12') ? 'PASS' : 'FAIL') + ' VR-12 blocks any change to a locked audit');
    msg = null;
    try {
        insert new Audit_Checklist_Item__c(Name = 'Item 3', Store_Audit__c = au.Id, Weight__c = 2, Result__c = 'Pass');
    } catch (DmlException e) { msg = e.getMessage(); }
    out.add((msg != null && msg.contains('VR-13') ? 'PASS' : 'FAIL') + ' VR-13 blocks a new item on a locked audit');
}

// ---------- VR-14 and VR-15 ----------
Cure_Notice__c cn = new Cure_Notice__c(Outlet__c = outlet.Id, Reason__c = 'Low Audit Score', Severity__c = 'Standard',
    Fix_Deadline__c = System.now().addDays(-1));
msg = null;
try { insert cn; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-15') ? 'PASS' : 'FAIL') + ' VR-15 blocks a deadline in the past');
cn.Fix_Deadline__c = System.now().addDays(14);
msg = null;
try { insert cn; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg == null ? 'PASS' : 'FAIL: ' + msg) + ' VR-15 allows a future deadline');

cn.Resolution_Status__c = 'Resolved';
cn.Resolution_Notes__c = 'short';
msg = null;
try { update cn; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg != null && msg.contains('VR-14') ? 'PASS' : 'FAIL') + ' VR-14 blocks resolving with short notes');
cn.Resolution_Notes__c = 'Equipment repaired and re-inspected on site.';
msg = null;
try { update cn; } catch (DmlException e) { msg = e.getMessage(); }
out.add((msg == null ? 'PASS' : 'FAIL: ' + msg) + ' VR-14 allows resolving with proper notes');

// ---------- clean up and report ----------
Database.rollback(sp);
Integer fails = 0;
for (String line : out) {
    if (line.startsWith('FAIL')) { fails++; }
    System.debug('RESULT ' + line);
}
System.debug('RESULT SUMMARY failures = ' + fails);