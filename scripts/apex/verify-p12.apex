// verify-p12.apex: compares repaired counters and expansion blocks with the seeded data.
Integer failures = 0;
List<String> out = new List<String>();

Map<String, Integer> expectedZones = new Map<String, Integer>{
    '500034' => 1,
    '500081' => 3,
    '560001' => 3,
    '560103' => 3,
    '600001' => 3,
    '682001' => 1,
    '110001' => 4,
    '110017' => 3,
    '122002' => 3,
    '160017' => 1,
    '302001' => 3,
    '226001' => 1
};
Set<String> seenZonePins = new Set<String>();
for (Territory_Zone__c zone : [
    SELECT Zone_PIN_Code__c, Max_Allowed_Outlets__c, Occupied_Slots__c
    FROM Territory_Zone__c
    WHERE Zone_PIN_Code__c IN :expectedZones.keySet()
    ORDER BY Zone_PIN_Code__c
]) {
    seenZonePins.add(zone.Zone_PIN_Code__c);
    Integer occupied = zone.Occupied_Slots__c == null
        ? 0
        : zone.Occupied_Slots__c.intValue();
    Integer expected = expectedZones.get(zone.Zone_PIN_Code__c);
    Boolean ok = expected != null && occupied == expected;
    if (!ok) {
        failures++;
    }
    out.add(
        (ok ? 'PASS' : 'FAIL') + ' zone ' + zone.Zone_PIN_Code__c +
        ' occupied ' + occupied + ' of ' + zone.Max_Allowed_Outlets__c +
        ' (expected ' + expected + ')'
    );
}
for (String pin : expectedZones.keySet()) {
    if (!seenZonePins.contains(pin)) {
        failures++;
        out.add('FAIL missing zone ' + pin);
    }
}

Map<String, Integer> expectedActive = new Map<String, Integer>{
    'FR-001' => 1,
    'FR-002' => 4,
    'FR-003' => 3,
    'FR-004' => 3,
    'FR-005' => 3,
    'FR-006' => 3,
    'FR-007' => 3,
    'FR-008' => 2
};
Set<String> expectedBlocked = new Set<String>{ 'FR-001', 'FR-003' };
Set<String> seenFranchisees = new Set<String>();
for (Account franchisee : [
    SELECT Franchisee_Code__c, Name, Total_Active_Outlets__c,
        Expansion_Blocked__c, Expansion_Block_Reason__c
    FROM Account
    WHERE Franchisee_Code__c != null
    ORDER BY Franchisee_Code__c
]) {
    String code = franchisee.Franchisee_Code__c;
    seenFranchisees.add(code);
    Boolean knownFranchisee = expectedActive.containsKey(code);
    Integer activeOutlets = franchisee.Total_Active_Outlets__c == null
        ? 0
        : franchisee.Total_Active_Outlets__c.intValue();
    Boolean okCount = knownFranchisee &&
        activeOutlets == expectedActive.get(code);
    Boolean shouldBeBlocked = expectedBlocked.contains(code);
    Boolean okReason = shouldBeBlocked
        ? !String.isBlank(franchisee.Expansion_Block_Reason__c)
        : String.isBlank(franchisee.Expansion_Block_Reason__c);

    if (code == 'FR-001') {
        okReason = franchisee.Expansion_Block_Reason__c != null &&
            franchisee.Expansion_Block_Reason__c.contains(
                '1 open Critical or Legal Default cure notice ' +
                '(Apex Retail Group: the Critical notice at HYD001)'
            );
    } else if (code == 'FR-003') {
        okReason = franchisee.Expansion_Block_Reason__c != null &&
            franchisee.Expansion_Block_Reason__c.contains(
                '1 statement overdue by more than 60 days ' +
                '(Metro Kiosks LLP: statement DEL003-202609, due 1 Oct 2026)'
            );
    }

    Boolean okBlock = knownFranchisee &&
        franchisee.Expansion_Blocked__c == shouldBeBlocked &&
        okReason;
    if (!okCount) {
        failures++;
    }
    if (!okBlock) {
        failures++;
    }
    out.add(
        (okCount ? 'PASS' : 'FAIL') + ' ' + code +
        ' active outlets ' + activeOutlets
    );
    out.add(
        (okBlock ? 'PASS' : 'FAIL') + ' ' + code +
        ' blocked=' + franchisee.Expansion_Blocked__c +
        ' reason=' + franchisee.Expansion_Block_Reason__c
    );
}
for (String code : expectedActive.keySet()) {
    if (!seenFranchisees.contains(code)) {
        failures += 2;
        out.add('FAIL ' + code + ' active outlets missing');
        out.add('FAIL ' + code + ' expansion block record missing');
    }
}

for (String line : out) {
    System.debug('RESULT ' + line);
}
System.debug('RESULT failures = ' + failures);
