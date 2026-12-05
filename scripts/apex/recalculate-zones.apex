// recalculate-zones.apex: repairs every counter derived from data. Idempotent.
TerritoryCapacityService.RecalcResult result =
    TerritoryCapacityService.recalculateAll();
System.debug(
    'RESULT zones changed = ' + result.zonesChanged +
    ', franchisees whose active outlet count changed = ' + result.franchiseesChanged
);

Integer blockChanges = ExpansionBlockService.recalculateAll();
System.debug(
    'RESULT franchisees whose expansion block changed = ' + blockChanges
);
