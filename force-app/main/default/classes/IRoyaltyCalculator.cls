/** One royalty plan. Add a new plan by adding one class that implements this and one 
Royalty_Plan_Rule__mdt record. */
public interface IRoyaltyCalculator {
RoyaltyResult calculate(RoyaltyContext context);
}