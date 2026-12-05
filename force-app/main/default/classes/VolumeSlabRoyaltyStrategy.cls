/** BR-10: marginal slabs. Each rate applies only to the sales inside its band. */
public class VolumeSlabRoyaltyStrategy extends RoyaltyStrategyBase {
    private static Decimal portion(Royalty_Slab__mdt slab, Decimal gross) {
        Decimal top = (slab.Upper_Bound__c == null) ? gross : Math.min(gross, 
slab.Upper_Bound__c);
        return Math.max(0, top - slab.Lower_Bound__c);
    }
    protected override Decimal computeRoyalty(RoyaltyContext context) {
        if (context.slabs == null || context.slabs.isEmpty()) {
            throw new RoyaltyException('The SLAB plan has no Royalty_Slab__mdt records.');
        }
        Decimal gross = context.grossSales == null ? 0 : context.grossSales;
        Decimal total = 0;
        for (Royalty_Slab__mdt slab : context.slabs) {
            total += portion(slab, gross) * slab.Rate_Pct__c / 100;
        }
        return total;
    }
    protected override String describeRoyalty(RoyaltyContext context, Decimal royalty) {
        Decimal gross = context.grossSales == null ? 0 : context.grossSales;
        List<String> parts = new List<String>();
        for (Royalty_Slab__mdt slab : context.slabs) {
            Decimal sales = portion(slab, gross);
            if (sales > 0) {
                parts.add(text(sales) + ' x ' + text(slab.Rate_Pct__c) + '%');
            }
        }

return 'SLAB plan (marginal): ' + (parts.isEmpty() ? 'no sales' : String.join(parts, ' + ')) + ' = ' + text(royalty) + '.';
}
}