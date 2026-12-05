@IsTest
private class OverdueRoyaltyBatchTest {
    /** One outlet on the FLAT plan: gross 100,000 gives royalty 5,000 + ad fund 2,000 = principal 7,000. */
    private static Franchise_Outlet__c flatOutlet(String code, String pin) {
        Account franchisee = TestDataFactory.franchisee('OB-' + code, 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone(pin, 'South', 10, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet(
            code,
            franchisee.Id,
            zone.Id,
            'Active',
            true
        );
        TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);
        return outlet;
    }

    private static Royalty_Statement__c overdue(
        String code,
        Id outletId,
        Integer monthsBack,
        Integer daysOverdue
    ) {
        Royalty_Statement__c statement = TestDataFactory.statement(
            code,
            outletId,
            Date.today().addMonths(-monthsBack),
            100000,
            true
        );
        statement.Due_Date__c = Date.today().addDays(-daysOverdue);
        update statement;
        return statement;
    }

    private static List<Royalty_Statement__c> scope() {
        return [
            SELECT Id, Due_Date__c, Calculated_Royalty__c, Ad_Fund_Fee__c,
                Late_Penalty__c, Calculation_Notes__c, Outlet__r.Franchisee__c
            FROM Royalty_Statement__c
            WHERE Outstanding__c > 0 AND Due_Date__c < TODAY
        ];
    }

    private static Decimal penaltyOf(Id id) {
        Decimal penalty = [
            SELECT Late_Penalty__c
            FROM Royalty_Statement__c
            WHERE Id = :id
        ].Late_Penalty__c;
        return penalty == null ? 0 : penalty;
    }

    @IsTest
    static void tiersAndGracePeriod() {
        Franchise_Outlet__c outlet = flatOutlet('OBT001', '999701');
        Royalty_Statement__c d5 = overdue('OBT001', outlet.Id, 1, 5);
        Royalty_Statement__c d6 = overdue('OBT001', outlet.Id, 2, 6);
        Royalty_Statement__c d16 = overdue('OBT001', outlet.Id, 3, 16);
        Royalty_Statement__c d31 = overdue('OBT001', outlet.Id, 4, 31);
        OverdueRoyaltyBatch batch = new OverdueRoyaltyBatch();
        batch.execute(null, scope());
        System.assertEquals(0.00, penaltyOf(d5.Id), '5 days is inside the grace period');
        System.assertEquals(70.00, penaltyOf(d6.Id), '6 days: 1% of 7,000');
        System.assertEquals(140.00, penaltyOf(d16.Id), '16 days: 2% of 7,000');
        System.assertEquals(210.00, penaltyOf(d31.Id), '31 days: 3% of 7,000');
        System.assertEquals(4, batch.processed);
        System.assertEquals(3, batch.updated);
        System.assertEquals(0, batch.failed);
    }

    @IsTest
    static void masterScenarioS6() {
        Account franchisee = TestDataFactory.franchisee('OB-S6', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999702', 'South', 10, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet(
            'OBS001',
            franchisee.Id,
            zone.Id,
            'Active',
            true
        );
        TestDataFactory.agreement(outlet.Id, 'SLAB', null, true);
        Royalty_Statement__c statement = TestDataFactory.statement(
            'OBS001',
            outlet.Id,
            Date.today().addMonths(-2),
            850000,
            true
        );
        statement.Due_Date__c = Date.today().addDays(-20);
        update statement;
        new OverdueRoyaltyBatch().execute(null, scope());
        System.assertEquals(1290.00, penaltyOf(statement.Id), '(47,500 + 17,000) x 2%');
    }

    @IsTest
    static void rerunningNeverCompoundsAndKeepsOnePenaltyNote() {
        Franchise_Outlet__c outlet = flatOutlet('OBR001', '999703');
        Royalty_Statement__c statement = overdue('OBR001', outlet.Id, 2, 20);
        OverdueRoyaltyBatch first = new OverdueRoyaltyBatch();
        first.execute(null, scope());
        Decimal afterFirst = penaltyOf(statement.Id);
        System.assertEquals(140.00, afterFirst);

        OverdueRoyaltyBatch second = new OverdueRoyaltyBatch();
        second.execute(null, scope());
        System.assertEquals(afterFirst, penaltyOf(statement.Id), 'same penalty after the second run');
        System.assertEquals(0, second.updated, 'nothing needed changing');
        String notes = [
            SELECT Calculation_Notes__c
            FROM Royalty_Statement__c
            WHERE Id = :statement.Id
        ].Calculation_Notes__c;
        System.assertEquals(
            1,
            notes.split('Late penalty:').size() - 1,
            'exactly one penalty line: ' + notes
        );
        System.assert(notes.contains('FLAT plan'), 'the engine explanation is kept');
    }

    @IsTest
    static void aPaidStatementIsNotInScopeAndStaysAtZero() {
        Franchise_Outlet__c outlet = flatOutlet('OBP001', '999704');
        Royalty_Statement__c statement = overdue('OBP001', outlet.Id, 2, 40);
        statement.Amount_Paid__c = 7000;
        update statement;
        System.assertEquals(0, scope().size());
        new OverdueRoyaltyBatch().execute(null, scope());
        System.assertEquals(0.00, penaltyOf(statement.Id));
    }

    @IsTest
    static void missingPrincipalAmountsAreTreatedAsZero() {
        OverdueRoyaltyBatch batch = new OverdueRoyaltyBatch();
        batch.execute(
            null,
            new List<Royalty_Statement__c>{
                new Royalty_Statement__c(Due_Date__c = Date.today().addDays(-40))
            }
        );
        System.assertEquals(1, batch.processed);
        System.assertEquals(0, batch.updated);
        System.assertEquals(0, batch.failed);
    }

    @IsTest
    static void endToEndRunWritesTheSummaryLogAndBlocksTheFranchisee() {
        Franchise_Outlet__c outlet = flatOutlet('OBE001', '999705');
        overdue('OBE001', outlet.Id, 3, 65);
        Test.startTest();
        Database.executeBatch(new OverdueRoyaltyBatch(), 200);
        Test.stopTest();
        List<Error_Integration_Log__c> logs = [
            SELECT Message__c, Severity__c
            FROM Error_Integration_Log__c
            WHERE Component_Name__c = 'OverdueRoyaltyBatch' AND Severity__c = 'Info'
        ];
        System.assertEquals(1, logs.size());
        System.assert(logs[0].Message__c.contains('statements processed'), logs[0].Message__c);
        System.assertEquals(
            true,
            [
                SELECT Expansion_Blocked__c
                FROM Account
                WHERE Id = :outlet.Franchisee__c
            ].Expansion_Blocked__c,
            'finish() recalculated the block: 65 days overdue'
        );
    }

    @IsTest
    static void twoHundredStatementsInOneScope() {
        Franchise_Outlet__c outlet = flatOutlet('OBK001', '999706');
        List<Royalty_Statement__c> statements = new List<Royalty_Statement__c>();
        for (Integer i = 0; i < 200; i++) {
            Royalty_Statement__c statement = TestDataFactory.statement(
                'OBK001',
                outlet.Id,
                Date.newInstance(2010, 1, 1).addMonths(i),
                100000,
                false
            );
            statement.Due_Date__c = Date.today().addDays(-31);
            statements.add(statement);
        }
        insert statements;
        List<Royalty_Statement__c> rows = scope();
        System.assertEquals(200, rows.size());

        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        Integer dmlBefore = Limits.getDmlStatements();
        OverdueRoyaltyBatch batch = new OverdueRoyaltyBatch();
        batch.execute(null, rows);
        Integer queriesUsed = Limits.getQueries() - queriesBefore;
        Integer dmlUsed = Limits.getDmlStatements() - dmlBefore;
        Test.stopTest();
        System.assertEquals(200, batch.updated);
        System.assertEquals(
            200,
            [
                SELECT COUNT()
                FROM Royalty_Statement__c
                WHERE Late_Penalty__c = 210
            ]
        );
        System.assert(queriesUsed <= 10, 'SOQL queries used: ' + queriesUsed);
        System.assert(dmlUsed <= 3, 'DML statements used: ' + dmlUsed);
    }

    @IsTest
    static void schedulerCreatesOneDailyJobEvenWhenCalledTwice() {
        Test.startTest();
        OverdueRoyaltyBatchScheduler.scheduleDaily();
        OverdueRoyaltyBatchScheduler.scheduleDaily();
        Test.stopTest();
        List<CronTrigger> jobs = [
            SELECT CronExpression
            FROM CronTrigger
            WHERE CronJobDetail.Name = :OverdueRoyaltyBatchScheduler.JOB_NAME
        ];
        System.assertEquals(1, jobs.size());
        System.assertEquals('0 0 1 * * ?', jobs[0].CronExpression);
    }
}