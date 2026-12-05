/**
* RoyaltyCalculatorService: stamps royalty, ad fund, plan, agreement and notes on statements 
(BR-08 to BR-12).
* with sharing on purpose: it is not one of the elevated classes. A user who cannot see the 
agreement gets the
* "no Active agreement" message instead of a silent calculation.
Batch3 Apex Territory Royalty Audit P10P14 · page 80 of 124
 */
public with sharing class RoyaltyCalculatorService {
    public static final String NO_AGREEMENT = 'No Active franchise agreement for this outlet, so the royalty cannot be calculated (BR-08).';
    public static void calculate(List<Royalty_Statement__c> statements) {
        if (statements == null || statements.isEmpty()) {
            return;
        }
        Set<Id> outletIds = new Set<Id>();
        for (Royalty_Statement__c statement : statements) {
            outletIds.add(statement.Outlet__c);
        }
        outletIds.remove(null);
        // one query; the list is newest start date first, so the first agreement per outlet wins
        Map<Id, Franchise_Agreement__c> agreements = new Map<Id, Franchise_Agreement__c>();
        for (Franchise_Agreement__c agreement : FranchiseAgreementSelector.selectActiveByOutletsSystem(outletIds)) {
            if (!agreements.containsKey(agreement.Outlet__c)) {
                agreements.put(agreement.Outlet__c, agreement);
            }
        }
        Map<String, IRoyaltyCalculator> strategies = new Map<String, IRoyaltyCalculator>();
        for (Royalty_Statement__c statement : statements) {
            Franchise_Agreement__c agreement = agreements.get(statement.Outlet__c);
            if (agreement == null) {
                statement.addError(NO_AGREEMENT);
                continue;
            }
            try {
                Royalty_Plan_Rule__mdt rule = ComplianceSettings.planRule(agreement.Royalty_Plan_Code__c);
                if (rule == null || rule.Is_Active__c != true) {
                    throw new RoyaltyStrategyBase.RoyaltyException('Royalty plan "' + agreement.Royalty_Plan_Code__c + '" is not configured or not active.');
                }
                RoyaltyContext context = new RoyaltyContext();
                context.grossSales = statement.Gross_Sales__c == null ? 0 : statement.Gross_Sales__c;
                context.planCode = agreement.Royalty_Plan_Code__c;
                context.baseRatePct = rule.Base_Rate_Pct__c;
                context.adFundRatePct = rule.Ad_Fund_Rate_Pct__c;
                context.minimumGuarantee = agreement.Minimum_Monthly_Guarantee__c;

                context.slabs = ComplianceSettings.slabsFor(agreement.Royalty_Plan_Code__c);
                RoyaltyResult result = strategyFor(rule, strategies).calculate(context);
                statement.Agreement__c = agreement.Id;
                statement.Royalty_Plan_Type__c = agreement.Royalty_Plan_Code__c;
                statement.Calculated_Royalty__c = result.royalty;
                statement.Ad_Fund_Fee__c = result.adFund;
                statement.Calculation_Notes__c = result.notes.left(2000);
                if (String.isBlank(statement.Status__c) || statement.Status__c == FranchiseConstants.STATEMENT_DRAFT) {
                    statement.Status__c = FranchiseConstants.STATEMENT_CALCULATED;
                }
            } catch (RoyaltyStrategyBase.RoyaltyException e) {
                statement.addError(e.getMessage());
            }
        }
    }
    /** The class name comes from metadata, so a new plan needs no change here (open for 
extension). */
    private static IRoyaltyCalculator strategyFor(Royalty_Plan_Rule__mdt rule, Map<String, IRoyaltyCalculator> cache) {
        IRoyaltyCalculator found = cache.get(rule.Strategy_Class__c);
        if (found != null) {
            return found;
        }
        Type strategyType = Type.forName(rule.Strategy_Class__c);
        if (strategyType == null) {
            throw new RoyaltyStrategyBase.RoyaltyException('Strategy class "' + rule.Strategy_Class__c + '" does not exist.');
        }
        Object instance = strategyType.newInstance();
        if (!(instance instanceof IRoyaltyCalculator)) {
            throw new RoyaltyStrategyBase.RoyaltyException('Class "' + rule.Strategy_Class__c + '" does not implement IRoyaltyCalculator.');
        }
        found = (IRoyaltyCalculator) instance;
        cache.put(rule.Strategy_Class__c, found);
        return found;
    }
}