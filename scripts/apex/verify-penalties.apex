// verify-penalties.apex: independently checks late penalties using literal tiers.
Integer failures = 0;
Integer checked = 0;

for (Royalty_Statement__c row : [
    SELECT POS_Period_Key__c, Due_Date__c, Calculated_Royalty__c,
        Ad_Fund_Fee__c, Late_Penalty__c, Outstanding__c, Amount_Paid__c
    FROM Royalty_Statement__c
    WHERE Due_Date__c < TODAY
    ORDER BY POS_Period_Key__c
]) {
    Boolean overdueWithBalance = row.Outstanding__c > 0;
    if (!overdueWithBalance) {
        continue;
    }

    Integer days = row.Due_Date__c.daysBetween(Date.today());
    Decimal pct = days >= 31 ? 3 : (days >= 16 ? 2 : (days >= 6 ? 1 : 0));
    Decimal royalty = row.Calculated_Royalty__c == null
        ? 0
        : row.Calculated_Royalty__c;
    Decimal adFund = row.Ad_Fund_Fee__c == null
        ? 0
        : row.Ad_Fund_Fee__c;
    Decimal expected = ((royalty + adFund) * pct / 100)
        .setScale(2, RoundingMode.HALF_UP);
    Boolean ok = row.Late_Penalty__c == expected;
    if (!ok) {
        failures++;
    }
    checked++;
    System.debug(
        'RESULT ' + (ok ? 'PASS' : 'FAIL') + ' ' + row.POS_Period_Key__c +
        ' days overdue ' + days + ' penalty ' + row.Late_Penalty__c +
        ' (expected ' + expected + ')'
    );
}

System.debug('RESULT statements checked = ' + checked);
System.debug('RESULT failures = ' + failures);
