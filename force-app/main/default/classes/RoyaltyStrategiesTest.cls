@IsTest
private class RoyaltyStrategiesTest {
    private static RoyaltyContext context(String planCode, Decimal gross, Decimal guarantee) {
        Royalty_Plan_Rule__mdt rule = ComplianceSettings.planRule(planCode);
        RoyaltyContext ctx = new RoyaltyContext();
        ctx.grossSales = gross;
        ctx.planCode = planCode;
        ctx.baseRatePct = rule.Base_Rate_Pct__c;
        ctx.adFundRatePct = rule.Ad_Fund_Rate_Pct__c;
        ctx.minimumGuarantee = guarantee;
        ctx.slabs = ComplianceSettings.slabsFor(planCode);
        return ctx;
    }
    private static RoyaltyResult run(String planCode, Decimal gross, Decimal guarantee) {
        Type strategyType = Type.forName(ComplianceSettings.planRule(planCode).Strategy_Class__c);
        return ((IRoyaltyCalculator) strategyType.newInstance()).calculate(context(planCode, gross, guarantee));
    }
    @IsTest
    static void slabMasterScenarioS5() {
        RoyaltyResult result = run('SLAB', 850000, null);
        System.assertEquals(47500.00, result.royalty, '30,000 + 17,500');
        System.assertEquals(17000.00, result.adFund);
        System.assert(result.notes.contains('SLAB plan'), result.notes);
    }
    @IsTest
    static void slabBoundaries() {
        System.assertEquals(0.00, run('SLAB', 0, null).royalty);
        System.assertEquals(30000.00, run('SLAB', 500000, null).royalty, 'exactly the first band');
        System.assertEquals(55000.00, run('SLAB', 1000000, null).royalty, '30,000 + 25,000');
        System.assertEquals(63000.00, run('SLAB', 1200000, null).royalty, '55,000 + 200,000 x 4%');
    }
    @IsTest
    static void flatMasterScenarioS5() {
        RoyaltyResult result = run('FLAT', 800000, null);

        System.assertEquals(40000.00, result.royalty);
        System.assertEquals(16000.00, result.adFund);
    }
    @IsTest
    static void minimumGuaranteeAppliesWhenTheGuaranteeIsLarger() {
        RoyaltyResult low = run('MINGUARANTEE', 600000, 60000);
        System.assertEquals(60000.00, low.royalty, '6% is 36,000 which is below the guarantee');
        System.assert(low.notes.contains('guarantee'), low.notes);
        System.assertEquals(72000.00, run('MINGUARANTEE', 1200000, 60000).royalty, '6% is 72,000 which is above');
    }
    @IsTest
    static void minimumGuaranteeWithoutAGuaranteeIsAnError() {
        try {
            run('MINGUARANTEE', 600000, null);
            System.assert(false, 'an exception was expected');
        } catch (RoyaltyStrategyBase.RoyaltyException e) {
            System.assert(e.getMessage().contains('Minimum_Monthly_Guarantee__c'), e.getMessage());
        }
    }

    @IsTest
    static void minimumGuaranteeWithoutBaseRateIsAnError() {
        RoyaltyContext ctx = context('MINGUARANTEE', 600000, 60000);
        ctx.baseRatePct = null;
        try {
            new MinGuaranteeRoyaltyStrategy().calculate(ctx);
            System.assert(false, 'an exception was expected');
        } catch (RoyaltyStrategyBase.RoyaltyException e) {
            System.assert(e.getMessage().contains('Base_Rate_Pct__c'), e.getMessage());
        }
    }

    @IsTest
    static void flatPlanWithoutBaseRateIsAnError() {
        RoyaltyContext ctx = new RoyaltyContext();
        ctx.grossSales = 100;
        try {
            new FlatRoyaltyStrategy().calculate(ctx);
            System.assert(false, 'an exception was expected');
        } catch (RoyaltyStrategyBase.RoyaltyException e) {
            System.assert(e.getMessage().contains('Base_Rate_Pct__c'), e.getMessage());
        }
    }

    @IsTest
    static void roundingIsHalfUp() {
        // 333.33 x 5% = 16.6665 which must become 16.67 (half-up, 2 decimals)
        System.assertEquals(16.67, run('FLAT', 333.33, null).royalty);
        // 0.10 x 5% = 0.005 which must become 0.01
        System.assertEquals(0.01, run('FLAT', 0.10, null).royalty);
    }
    @IsTest
    static void everyConfiguredPlanPointsAtARealStrategy() {
        for (Royalty_Plan_Rule__mdt rule : Royalty_Plan_Rule__mdt.getAll().values()) {
            Type strategyType = Type.forName(rule.Strategy_Class__c);
            System.assertNotEquals(null, strategyType, 'class missing for plan ' + rule.DeveloperName);
            System.assert(strategyType.newInstance() instanceof IRoyaltyCalculator, rule.DeveloperName);
        }
    }
}