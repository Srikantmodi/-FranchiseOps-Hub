/** BR-11: royalty = the larger of gross x base rate and the agreement's minimum monthly guarantee. */
public class MinGuaranteeRoyaltyStrategy extends RoyaltyStrategyBase {
    private static Decimal percentPart(RoyaltyContext context) {
        return (context.grossSales == null ? 0 : context.grossSales) *
            context.baseRatePct / 100;
    }

    protected override Decimal computeRoyalty(RoyaltyContext context) {
        if (context.baseRatePct == null) {
            throw new RoyaltyException(
                'The MINGUARANTEE plan has no Base_Rate_Pct__c in ' +
                'Royalty_Plan_Rule__mdt.'
            );
        }
        if (context.minimumGuarantee == null) {
            throw new RoyaltyException(
                'The agreement uses the MINGUARANTEE plan but ' +
                'Minimum_Monthly_Guarantee__c is empty.'
            );
        }
        return Math.max(percentPart(context), context.minimumGuarantee);
    }

    protected override String describeRoyalty(RoyaltyContext context, Decimal royalty) {
        return 'MINGUARANTEE plan: larger of ' + text(context.baseRatePct) + '% of ' +
            text(context.grossSales == null ? 0 : context.grossSales) +
            ' (= ' + text(percentPart(context)) + ') and the guarantee ' +
            text(context.minimumGuarantee) + ' = ' + text(royalty) + '.';
    }
}