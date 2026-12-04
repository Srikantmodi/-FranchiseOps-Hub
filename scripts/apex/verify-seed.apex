// verify-seed.apex: counts and spot checks after the P7 load.
// Run: sf apex run --file scripts/apex/verify-seed.apex --target-org franchiseops-dev
List<String> out = new List<String>();
Integer bad = 0;

// 1. Row counts
List<String> labels = new List<String>{
    'Territory zones', 'Franchisees with a code', 'Contacts on franchisees', 'Outlets', 'Agreements',
    'Statements', 'Audits', 'Checklist items', 'Cure notices', 'Waivers', 'Error logs',
    'Outlets owned by South manager', 'Outlets owned by North manager', 'Franchisees without a code'};
List<String> queries = new List<String>{
    'SELECT COUNT() FROM Territory_Zone__c',
    'SELECT COUNT() FROM Account WHERE Franchisee_Code__c != null',
    'SELECT COUNT() FROM Contact WHERE Account.Franchisee_Code__c != null',
    'SELECT COUNT() FROM Franchise_Outlet__c',
    'SELECT COUNT() FROM Franchise_Agreement__c',
    'SELECT COUNT() FROM Royalty_Statement__c',
    'SELECT COUNT() FROM Store_Audit__c',
    'SELECT COUNT() FROM Audit_Checklist_Item__c',
    'SELECT COUNT() FROM Cure_Notice__c',
    'SELECT COUNT() FROM Royalty_Waiver__c',
    'SELECT COUNT() FROM Error_Integration_Log__c',
    'SELECT COUNT() FROM Franchise_Outlet__c WHERE Owner.UserRole.Name = \'Regional Expansion Manager South\'',
    'SELECT COUNT() FROM Franchise_Outlet__c WHERE Owner.UserRole.Name = \'Regional Expansion Manager North\'',
    'SELECT COUNT() FROM Account WHERE Franchisee_Code__c = null'};
List<Integer> expected = new List<Integer>{12, 8, 10, 30, 30, 48, 20, 160, 5, 4, 3, 15, 15, 0};
for (Integer i = 0; i < labels.size(); i++) {
    Integer actual = Database.countQuery(queries[i]);
    Boolean ok = (actual == expected[i]);
    if (!ok) { bad++; }
    out.add((ok ? 'PASS ' : 'FAIL ') + labels[i] + ' = ' + actual + ' (expected ' + expected[i] + ')');
}

// 2. Outlet status mix
Map<String, Integer> statusCount = new Map<String, Integer>();
for (AggregateResult ar : [SELECT Status__c s, COUNT(Id) c FROM Franchise_Outlet__c GROUP BY Status__c]) {
    statusCount.put((String) ar.get('s'), (Integer) ar.get('c'));
}
Map<String, Integer> wantStatus = new Map<String, Integer>{
    'Active' => 22, 'Fit-Out' => 3, 'Territory Approved' => 2, 'Suspended' => 2, 'Site Applied' => 1};
for (String s : wantStatus.keySet()) {
    Integer got = statusCount.containsKey(s) ? statusCount.get(s) : 0;
    Boolean ok = (got == wantStatus.get(s));
    if (!ok) { bad++; }
    out.add((ok ? 'PASS ' : 'FAIL ') + 'Outlets at ' + s + ' = ' + got + ' (expected ' + wantStatus.get(s) + ')');
}

// 3. Statement spot checks
Royalty_Statement__c s1 = [SELECT Calculated_Royalty__c, Ad_Fund_Fee__c, Net_Payable__c, Outstanding__c
                           FROM Royalty_Statement__c WHERE POS_Period_Key__c = 'HYD002-202610'];
Boolean ok1 = (s1.Calculated_Royalty__c == 47500 && s1.Ad_Fund_Fee__c == 17000
               && s1.Net_Payable__c == 64500 && s1.Outstanding__c == 64500);
if (!ok1) { bad++; }
out.add((ok1 ? 'PASS ' : 'FAIL ') + 'HYD002-202610 royalty 47500, ad fund 17000, outstanding 64500: ' + s1);

Royalty_Statement__c s2 = [SELECT Approved_Waiver_Total__c, Net_Payable__c, Outstanding__c
                           FROM Royalty_Statement__c WHERE POS_Period_Key__c = 'BLR002-202610'];
Boolean ok2 = (s2.Approved_Waiver_Total__c == 2500 && s2.Net_Payable__c == 84500 && s2.Outstanding__c == 0);
if (!ok2) { bad++; }
out.add((ok2 ? 'PASS ' : 'FAIL ') + 'BLR002-202610 waiver roll-up 2500, net payable 84500, outstanding 0: ' + s2);

Royalty_Statement__c s3 = [SELECT Days_Overdue__c FROM Royalty_Statement__c WHERE POS_Period_Key__c = 'DEL003-202609'];
Integer expDays = Date.newInstance(2026, 10, 1).daysBetween(Date.today());
Boolean ok3 = (s3.Days_Overdue__c == expDays);
if (!ok3) { bad++; }
out.add((ok3 ? 'PASS ' : 'FAIL ') + 'DEL003-202609 days overdue = ' + s3.Days_Overdue__c + ' (expected ' + expDays + ' today)');

// 4. Audit spot checks
Store_Audit__c a1 = [SELECT Checklist_Item_Count__c, Total_Weighted_Score__c, Total_Possible_Weight__c,
                            Critical_Fail_Count__c, Audit_Grade__c
                     FROM Store_Audit__c WHERE Audit_Ref__c = 'HYD001-20261104'];
Boolean ok4 = (a1.Checklist_Item_Count__c == 8 && a1.Total_Weighted_Score__c == 24
               && a1.Total_Possible_Weight__c == 40 && a1.Critical_Fail_Count__c == 1 && a1.Audit_Grade__c == 'Fail');
if (!ok4) { bad++; }
out.add((ok4 ? 'PASS ' : 'FAIL ') + 'HYD001-20261104 items 8, earned 24 of 40, 1 critical fail, grade Fail: ' + a1);

Store_Audit__c a2 = [SELECT Total_Weighted_Score__c, Total_Possible_Weight__c, Audit_Grade__c
                     FROM Store_Audit__c WHERE Audit_Ref__c = 'BLR001-20261102'];
Boolean ok5 = (a2.Total_Weighted_Score__c == 39 && a2.Total_Possible_Weight__c == 40 && a2.Audit_Grade__c == 'A');
if (!ok5) { bad++; }
out.add((ok5 ? 'PASS ' : 'FAIL ') + 'BLR001-20261102 earned 39 of 40, grade A: ' + a2);

// 5. Planted conditions
Integer critOpen = [SELECT COUNT() FROM Cure_Notice__c
                    WHERE Outlet__r.Outlet_Code__c = 'HYD001' AND Severity__c = 'Critical' AND Resolution_Status__c = 'Open'];
Boolean ok6 = (critOpen == 1);
if (!ok6) { bad++; }
out.add((ok6 ? 'PASS ' : 'FAIL ') + 'HYD001 has exactly one Open Critical notice = ' + critOpen);

Territory_Zone__c z = [SELECT Max_Allowed_Outlets__c, Occupied_Slots__c, Remaining_Slots__c
                       FROM Territory_Zone__c WHERE Zone_PIN_Code__c = '500034'];
Boolean ok7 = (z.Max_Allowed_Outlets__c == 2);
if (!ok7) { bad++; }
out.add((ok7 ? 'PASS ' : 'FAIL ') + 'PIN 500034 max 2 (occupied shows ' + z.Occupied_Slots__c + ' until the P12 recalculation)');

for (String line : out) { System.debug('CHECK ' + line); }
System.debug('CHECK SUMMARY failures = ' + bad);