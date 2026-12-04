// verify-foundation.apex: confirms the Custom Metadata the Apex code depends on. Read-only.
Integer failures = 0;
List<String> out = new List<String>();

Boolean ok = (ComplianceSettings.cureNoticeDays() == 14 &&
    ComplianceSettings.overdueBlockDays() == 60 &&
    ComplianceSettings.expiryAlertDays() == 60);
if (!ok) { failures++; }
out.add((ok ? 'PASS' : 'FAIL') + ' Compliance Setting Default: 14 / 60 / 60');

ok = (ComplianceSettings.slabsFor('SLAB').size() == 3);
if (!ok) { failures++; }
out.add((ok ? 'PASS' : 'FAIL') + ' three SLAB slabs');

ok = (ComplianceSettings.penaltyPct(5) == 0 &&
    ComplianceSettings.penaltyPct(6) == 1 &&
    ComplianceSettings.penaltyPct(16) == 2 &&
    ComplianceSettings.penaltyPct(31) == 3);
if (!ok) { failures++; }
out.add((ok ? 'PASS' : 'FAIL') + ' penalty tiers 0 / 1 / 2 / 3 percent');

ok = (ComplianceSettings.planRule('FLAT') != null &&
    ComplianceSettings.planRule('SLAB') != null &&
    ComplianceSettings.planRule('MINGUARANTEE') != null);
if (!ok) { failures++; }
out.add((ok ? 'PASS' : 'FAIL') + ' three plan rules');

for (String line : out) { System.debug('RESULT ' + line); }
System.debug('RESULT failures = ' + failures);
