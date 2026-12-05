// verify-p17.apex: compares the console controller with figures computed here by plain SOQL. Read only. Run as the VP (admin).
Integer failures = 0;

FranchiseOpsConsoleController.ConsoleData all = FranchiseOpsConsoleController.getConsoleData('{}');
Integer outletCount = [SELECT COUNT() FROM Franchise_Outlet__c];
Boolean ok1 = all.rows.size() == outletCount && all.truncated == false;
if (!ok1) { failures++; }
System.debug('RESULT ' + (ok1 ? 'PASS' : 'FAIL') + ' rows ' + all.rows.size() + ' (expected ' + outletCount + ' outlets, not truncated)');

AggregateResult money = [SELECT SUM(Outstanding__c) total FROM Royalty_Statement__c];
Decimal expectedOutstanding = money.get('total') == null ? 0 : (Decimal) money.get('total');
Boolean ok2 = all.kpis.totalOutstanding == expectedOutstanding;
if (!ok2) { failures++; }
System.debug('RESULT ' + (ok2 ? 'PASS' : 'FAIL') + ' total outstanding ' + all.kpis.totalOutstanding + ' (expected ' + expectedOutstanding + ')');

Integer expectedOverdue = [SELECT COUNT() FROM Royalty_Statement__c WHERE Outstanding__c > 0 AND Due_Date__c < TODAY];
Boolean ok3 = all.kpis.overdueStatements == expectedOverdue;
if (!ok3) { failures++; }
System.debug('RESULT ' + (ok3 ? 'PASS' : 'FAIL') + ' overdue statements ' + all.kpis.overdueStatements + ' (expected ' + expectedOverdue + '; 4 between 4 and 15 December 2026)');

Integer expectedNotices = [SELECT COUNT() FROM Cure_Notice__c WHERE Resolution_Status__c = 'Open'];
Boolean ok4 = all.kpis.openCureNotices == expectedNotices;
if (!ok4) { failures++; }
System.debug('RESULT ' + (ok4 ? 'PASS' : 'FAIL') + ' open cure notices ' + all.kpis.openCureNotices + ' (expected ' + expectedNotices + ')');

Integer expectedBlocked = [SELECT COUNT() FROM Account WHERE Expansion_Blocked__c = true];
Boolean ok5 = all.kpis.blockedFranchisees == expectedBlocked;
if (!ok5) { failures++; }
System.debug('RESULT ' + (ok5 ? 'PASS' : 'FAIL') + ' blocked franchisees ' + all.kpis.blockedFranchisees + ' (expected ' + expectedBlocked + '; 2: Apex Retail Group and Metro Kiosks)');

FranchiseOpsConsoleController.ConsoleData south = FranchiseOpsConsoleController.getConsoleData('{"region":"South"}');
Integer expectedSouth = [SELECT COUNT() FROM Franchise_Outlet__c WHERE Territory_Zone__r.Region__c = 'South'];
Boolean ok6 = south.rows.size() == expectedSouth;
if (!ok6) { failures++; }
System.debug('RESULT ' + (ok6 ? 'PASS' : 'FAIL') + ' South rows ' + south.rows.size() + ' (expected ' + expectedSouth + ', 15 in the seed)');

FranchiseOpsConsoleController.ConsoleData hyd = FranchiseOpsConsoleController.getConsoleData('{"searchTerm":"hyd001"}');
Boolean ok7 = hyd.rows.size() == 1 && hyd.rows[0].code == 'HYD001';
if (!ok7) { failures++; }
System.debug('RESULT ' + (ok7 ? 'PASS' : 'FAIL') + ' search hyd001 gives ' + hyd.rows.size() + ' row');

Id hydId = [SELECT Id FROM Franchise_Outlet__c WHERE Outlet_Code__c = 'HYD001'].Id;
FranchiseOpsConsoleController.OutletDetail detail = FranchiseOpsConsoleController.getOutletDetail(hydId);
Boolean ok8 = detail.audits.size() >= 1 && detail.notices.size() >= 1 && detail.statements.size() == 3;
if (!ok8) { failures++; }
System.debug('RESULT ' + (ok8 ? 'PASS' : 'FAIL') + ' HYD001 detail: ' + detail.audits.size() + ' audits, ' + detail.notices.size() + ' notices, ' + detail.statements.size() + ' statements (expected at least 1, at least 1, 3)');

FranchiseOpsConsoleController.EligibilityResult eligibility = FranchiseOpsConsoleController.recheckEligibility(hydId);
Boolean ok9 = eligibility.isEligible == false && eligibility.reasonCodes.contains('FRANCHISEE_BLOCKED');
if (!ok9) { failures++; }
System.debug('RESULT ' + (ok9 ? 'PASS' : 'FAIL') + ' HYD001 recheck: ' + eligibility.message);

System.debug('RESULT failures = ' + failures);
