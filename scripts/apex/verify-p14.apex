// verify-p14.apex: audit shares and the eligibility action against the seeded data.
Integer failures = 0;
Integer edit = 0;
Integer read = 0;

for (Store_Audit__Share share : [
    SELECT AccessLevel
    FROM Store_Audit__Share
    WHERE RowCause = :Schema.Store_Audit__Share.RowCause.Rotating_Auditor__c
]) {
    if (share.AccessLevel == 'Edit') {
        edit++;
    } else if (share.AccessLevel == 'Read') {
        read++;
    }
}

Boolean okShares = edit == 3 && read == 17;
if (!okShares) {
    failures++;
}
System.debug(
    'RESULT ' + (okShares ? 'PASS' : 'FAIL') +
    ' rotating shares: Edit ' + edit + ' (expected 3), Read ' + read +
    ' (expected 17)'
);

Map<String, Id> accounts = new Map<String, Id>();
for (Account account : [
    SELECT Id, Franchisee_Code__c
    FROM Account
    WHERE Franchisee_Code__c != null
]) {
    accounts.put(account.Franchisee_Code__c, account.Id);
}

Map<String, Id> zones = new Map<String, Id>();
for (Territory_Zone__c zone : [
    SELECT Id, Zone_PIN_Code__c
    FROM Territory_Zone__c
]) {
    zones.put(zone.Zone_PIN_Code__c, zone.Id);
}

List<List<String>> cases = new List<List<String>>{
    new List<String>{ 'FR-004', '500034', '' },
    new List<String>{ 'FR-005', '500081', 'ZONE_FULL' },
    new List<String>{ 'FR-001', '682001', 'FRANCHISEE_BLOCKED' },
    new List<String>{ 'FR-003', '110001', 'ZONE_FULL,FRANCHISEE_BLOCKED' }
};

for (List<String> testCase : cases) {
    Id franchiseeId = accounts.get(testCase[0]);
    Id zoneId = zones.get(testCase[1]);
    if (franchiseeId == null || zoneId == null) {
        failures++;
        System.debug(
            'RESULT FAIL ' + testCase[0] + ' / ' + testCase[1] +
            ' missing seeded franchisee or zone'
        );
        continue;
    }

    FranchiseEligibilityInvocable.Request request =
        new FranchiseEligibilityInvocable.Request();
    request.franchiseeId = franchiseeId;
    request.zoneId = zoneId;
    FranchiseEligibilityInvocable.Response response =
        FranchiseEligibilityInvocable.check(
            new List<FranchiseEligibilityInvocable.Request>{ request }
        )[0];

    Boolean ok = response.reasonCodes == testCase[2];
    if (!ok) {
        failures++;
    }
    System.debug(
        'RESULT ' + (ok ? 'PASS' : 'FAIL') + ' ' + testCase[0] +
        ' / ' + testCase[1] + ' codes [' + response.reasonCodes +
        '] remaining ' + response.remainingSlots + ' outlets [' +
        response.blockingOutletCodes + '] days ' + response.maxDaysOverdue +
        ' balance ' + response.outstandingBalance
    );
    System.debug('RESULT ' + response.message);
}

System.debug('RESULT failures = ' + failures);
