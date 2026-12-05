Integer failures = 0;
Map<String, Decimal> net = new Map<String, Decimal>();
Map<String, Decimal> out = new Map<String, Decimal>();
Map<String, Decimal> pen = new Map<String, Decimal>();
Map<String, Integer> cnt = new Map<String, Integer>();
for (AggregateResult row : [SELECT Region__c r, CALENDAR_YEAR(Billing_Month__c) y, CALENDAR_MONTH(Billing_Month__c) m,
                                   SUM(Net_Payable__c) n, SUM(Outstanding__c) o, SUM(Late_Penalty__c) p, COUNT(Id) c
                            FROM Royalty_Statement__c
                            GROUP BY Region__c, CALENDAR_YEAR(Billing_Month__c), CALENDAR_MONTH(Billing_Month__c)]) {
    String key = row.get('r') + '|' + row.get('y') + '-' + row.get('m');
    net.put(key, (Decimal) row.get('n'));
    out.put(key, (Decimal) row.get('o'));
    pen.put(key, (Decimal) row.get('p'));
    cnt.put(key, (Integer) row.get('c'));
    System.debug('RESULT R-01 ' + key + ' statements ' + row.get('c') + ' net ' + row.get('n') + ' outstanding ' + row.get('o') + ' penalty ' + row.get('p'));
}
Map<String, List<Decimal>> expectedOct = new Map<String, List<Decimal>>{
    'South|2026-10' => new List<Decimal>{ 606900.00, 84100.00, 11 },
    'North|2026-10' => new List<Decimal>{ 672500.00, 44800.00, 13 } };
for (String key : expectedOct.keySet()) {
    List<Decimal> e = expectedOct.get(key);
    Boolean ok = net.containsKey(key)
        && (net.get(key) - pen.get(key)) == e[0]
        && (out.get(key) - pen.get(key)) == e[1]
        && cnt.get(key) == e[2].intValue();
    if (!ok) { failures++; }
    System.debug('RESULT ' + (ok ? 'PASS' : 'FAIL') + ' R-01 ' + key + ' without penalties: net ' + e[0] + ', outstanding ' + e[1] + ', ' + e[2] + ' statements');
}
Map<String, Integer> grid = new Map<String, Integer>();
Integer lockedTotal = 0;
for (Store_Audit__c audit : [SELECT Audit_Grade__c, Outlet__r.Format_Label__c FROM Store_Audit__c
                             WHERE Audit_Status__c = 'Locked' AND Audit_Date__c = LAST_N_DAYS:90]) {
    String key = audit.Outlet__r.Format_Label__c + '|' + audit.Audit_Grade__c;
    grid.put(key, grid.containsKey(key) ? grid.get(key) + 1 : 1);
    lockedTotal++;
}
Boolean okGrid = (lockedTotal == 17);
if (!okGrid) { failures++; }
System.debug('RESULT ' + (okGrid ? 'PASS' : 'FAIL') + ' R-02 locked audits ' + lockedTotal + ' (expected 17)');
List<Account> blocked = [SELECT Franchisee_Code__c FROM Account WHERE Expansion_Blocked__c = true ORDER BY Franchisee_Code__c];
Boolean okBlocked = (blocked.size() == 2 && blocked[0].Franchisee_Code__c == 'FR-001' && blocked[1].Franchisee_Code__c == 'FR-003');
if (!okBlocked) { failures++; }
System.debug('RESULT ' + (okBlocked ? 'PASS' : 'FAIL') + ' R-04 blocked franchisees ' + blocked.size() + ' (expected 2)');
System.debug('RESULT failures = ' + failures);
