/** BR-09: royalty = gross sales x base rate. */
public class FlatRoyaltyStrategy extends RoyaltyStrategyBase {

    protected override Decimal computeRoyalty(RoyaltyContext context) {
        if (context.baseRatePct == null) {
            throw new RoyaltyException('The FLAT plan has no Base_Rate_Pct__c in Royalty_Plan_Rule__mdt.');
        }
        return (context.grossSales == null ? 0 : context.grossSales) * context.baseRatePct / 100;
    }
    protected override String describeRoyalty(RoyaltyContext context, Decimal royalty) {
        return 'FLAT plan: gross ' + text(context.grossSales == null ? 0 : context.grossSales)
            + ' x ' + text(context.baseRatePct) + '% = ' + text(royalty) + '.';
    }
}