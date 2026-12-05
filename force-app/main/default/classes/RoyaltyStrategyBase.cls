public abstract class RoyaltyStrategyBase implements IRoyaltyCalculator {
    public class RoyaltyException extends Exception {}

    protected abstract Decimal computeRoyalty(RoyaltyContext context);
    protected abstract String describeRoyalty(RoyaltyContext context, Decimal royalty);

    public RoyaltyResult calculate(RoyaltyContext context) {
        Decimal gross = context.grossSales == null ? 0 : context.grossSales;
        Decimal adRate = context.adFundRatePct == null ? 0 : context.adFundRatePct;
        RoyaltyResult result = new RoyaltyResult();
        result.royalty = round2(computeRoyalty(context));
        result.adFund = round2(gross * adRate / 100);
        result.notes = describeRoyalty(context, result.royalty)
            + ' Ad fund ' + text(adRate) + '% of ' + text(gross) + ' = ' + text(result.adFund)
            + '.';
        return result;
    }

    public static Decimal round2(Decimal value) {
        return value.setScale(2, RoundingMode.HALF_UP);
    }

    /** Plain digits with two decimals, the same in every locale. */
    public static String text(Decimal value) {
        return String.valueOf(round2(value));
    }
}