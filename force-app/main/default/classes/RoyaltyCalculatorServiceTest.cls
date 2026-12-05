@IsTest
private class RoyaltyCalculatorServiceTest {
    private static String messages(Database.SaveResult result) {
        String all = '';
        for (Database.Error error : result.getErrors()) {
            all += error.getMessage() + ' | ';
        }
        return all;
    }

    private static Franchise_Outlet__c outletWithPlan(
        String code,
        String pin,
        String plan,
        Decimal guarantee
    ) {
        Account franchisee = TestDataFactory.franchisee('RC-' + code, 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone(pin, 'South', 10, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet(
            code,
            franchisee.Id,
            zone.Id,
            'Active',
            true
        );
        TestDataFactory.agreement(outlet.Id, plan, guarantee, true);
        return outlet;
    }

    private static Royalty_Statement__c reload(Id id) {
        return [
            SELECT Calculated_Royalty__c, Ad_Fund_Fee__c, Status__c, Agreement__c,
                Royalty_Plan_Type__c, Calculation_Notes__c
            FROM Royalty_Statement__c
            WHERE Id = :id
        ];
    }

    @IsTest
    static void threePlansProduceTheMasterFiguresS5() {
        Franchise_Outlet__c slab = outletWithPlan('RCS001', '999501', 'SLAB', null);
        Franchise_Outlet__c flat = outletWithPlan('RCF001', '999502', 'FLAT', null);
        Franchise_Outlet__c min = outletWithPlan('RCM001', '999503', 'MINGUARANTEE', 60000);
        Date month = Date.today().toStartOfMonth();
        Royalty_Statement__c a =
            TestDataFactory.statement('RCS001', slab.Id, month, 850000, true);
        Royalty_Statement__c b =
            TestDataFactory.statement('RCF001', flat.Id, month, 800000, true);
        Royalty_Statement__c c =
            TestDataFactory.statement('RCM001', min.Id, month, 600000, true);
        Royalty_Statement__c ra = reload(a.Id);
        System.assertEquals(47500.00, ra.Calculated_Royalty__c);
        System.assertEquals(17000.00, ra.Ad_Fund_Fee__c);
        System.assertEquals('Calculated', ra.Status__c);
        System.assertEquals('SLAB', ra.Royalty_Plan_Type__c);
        System.assertNotEquals(null, ra.Agreement__c);
        System.assert(ra.Calculation_Notes__c.contains('SLAB plan'));
        System.assertEquals(40000.00, reload(b.Id).Calculated_Royalty__c);
        System.assertEquals(60000.00, reload(c.Id).Calculated_Royalty__c);
    }

    @IsTest
    static void noActiveAgreementIsRejected() {
        Account franchisee = TestDataFactory.franchisee('RC-NA', 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone('999504', 'South', 10, true);
        Franchise_Outlet__c outlet = TestDataFactory.outlet(
            'RCN001',
            franchisee.Id,
            zone.Id,
            'Active',
            true
        );
        Royalty_Statement__c statement = TestDataFactory.statement(
            'RCN001',
            outlet.Id,
            Date.today().toStartOfMonth(),
            300000,
            false
        );
        Database.SaveResult result = Database.insert(statement, false);
        System.assertEquals(false, result.isSuccess());
        System.assert(
            messages(result).contains('No Active franchise agreement'),
            messages(result)
        );
    }

    @IsTest
    static void changingGrossRecalculates() {
        Franchise_Outlet__c slab = outletWithPlan('RCG001', '999505', 'SLAB', null);
        Royalty_Statement__c statement = TestDataFactory.statement(
            'RCG001',
            slab.Id,
            Date.today().toStartOfMonth(),
            850000,
            true
        );
        statement.Gross_Sales__c = 860000;
        update statement;
        Royalty_Statement__c saved = reload(statement.Id);
        System.assertEquals(48000.00, saved.Calculated_Royalty__c, '30,000 + 360,000 x 5%');
        System.assertEquals(17200.00, saved.Ad_Fund_Fee__c);
    }

    @IsTest
    static void aSyncedStatementIsLeftAlone() {
        Franchise_Outlet__c flat = outletWithPlan('RCY001', '999506', 'FLAT', null);
        Royalty_Statement__c statement = TestDataFactory.statement(
            'RCY001',
            flat.Id,
            Date.today().toStartOfMonth(),
            800000,
            false
        );
        statement.ERP_Sync_Status__c = 'Synced';
        statement.Calculated_Royalty__c = 123;
        statement.Ad_Fund_Fee__c = 45;
        insert statement;
        System.assertEquals(
            123,
            reload(statement.Id).Calculated_Royalty__c,
            'the engine skipped the Synced statement'
        );
    }

    @IsTest
    static void aStatusBeyondDraftIsNotMovedBackwards() {
        Franchise_Outlet__c flat = outletWithPlan('RCT001', '999507', 'FLAT', null);
        Royalty_Statement__c statement = TestDataFactory.statement(
            'RCT001',
            flat.Id,
            Date.today().toStartOfMonth(),
            800000,
            true
        );
        statement.Status__c = 'Invoiced';
        update statement;
        statement.Gross_Sales__c = 820000;
        update statement;
        System.assertEquals('Invoiced', reload(statement.Id).Status__c);
        System.assertEquals(41000.00, reload(statement.Id).Calculated_Royalty__c);
    }

    @IsTest
    static void twoHundredStatementsStayInsideTheLimits() {
        Franchise_Outlet__c flat = outletWithPlan('RCB001', '999508', 'FLAT', null);
        List<Royalty_Statement__c> statements = new List<Royalty_Statement__c>();
        for (Integer i = 0; i < 200; i++) {
            statements.add(TestDataFactory.statement(
                'RCB001',
                flat.Id,
                Date.newInstance(2010, 1, 1).addMonths(i),
                100000,
                false
            ));
        }
        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        Integer dmlBefore = Limits.getDmlStatements();
        List<Database.SaveResult> results = Database.insert(statements, false);
        Integer queriesUsed = Limits.getQueries() - queriesBefore;
        Integer dmlUsed = Limits.getDmlStatements() - dmlBefore;
        Test.stopTest();
        Integer failures = 0;
        for (Database.SaveResult result : results) {
            if (!result.isSuccess()) {
                failures++;
            }
        }
        System.assertEquals(0, failures);
        System.assertEquals(
            200,
            [
                SELECT COUNT()
                FROM Royalty_Statement__c
                WHERE Calculated_Royalty__c = 5000 AND Ad_Fund_Fee__c = 2000
            ]
        );
        System.assert(queriesUsed <= 60, 'SOQL queries used: ' + queriesUsed);
        System.assert(dmlUsed <= 20, 'DML statements used: ' + dmlUsed);
    }
}