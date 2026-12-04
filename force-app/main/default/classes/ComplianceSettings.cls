/**
 * ComplianceSettings: one reader for all Custom Metadata (BR-09 to BR-12 rules, slabs,
penalty tiers, thresholds).
 * Nothing else in Apex hard-codes a rate or a number of days.
 * Values are cached per transaction by the platform; getInstance and getAll do not count as
SOQL queries.
 */
public with sharing class ComplianceSettings {
    public class SettingsException extends Exception {}
    private static Compliance_Setting__mdt cachedSetting;
    public static Compliance_Setting__mdt get() {
        if (cachedSetting == null) {
            cachedSetting = Compliance_Setting__mdt.getInstance('Default');
            if (cachedSetting == null) {
                throw new SettingsException('Custom Metadata record Compliance_Setting__mdt "Default" is missing. Create it in Setup > Custom Metadata Types.');
            }
        }
        return cachedSetting;
    }
    public static Decimal auditPassPct() { return get().Audit_Pass_Pct__c; }
    public static Integer cureNoticeDays() { return asInteger(get().Cure_Notice_Days__c); }
    public static Integer overdueBlockDays() { return asInteger(get().Overdue_Block_Days__c);
}
    public static Integer expiryAlertDays() { return asInteger(get().Expiry_Alert_Days__c); }
    public static Integer erpMaxRetries() { return asInteger(get().ERP_Max_Retries__c); }
    /** The rule row for a plan code (FLAT, SLAB, MINGUARANTEE), or null when the code is
blank or unknown. */
    public static Royalty_Plan_Rule__mdt planRule(String planCode) {
        if (String.isBlank(planCode)) { return null; }
        return Royalty_Plan_Rule__mdt.getInstance(planCode);
    }
    /** The slabs of one plan, ordered by Sequence__c. */
    public static List<Royalty_Slab__mdt> slabsFor(String planCode) {
        List<Royalty_Slab__mdt> slabs = new List<Royalty_Slab__mdt>();
        for (Royalty_Slab__mdt slab : Royalty_Slab__mdt.getAll().values()) {
            if (slab.Plan_Code__c == planCode) {
                slabs.add(slab);
            }
        }
        // insertion sort: a plan never has more than a handful of slabs
        for (Integer i = 1; i < slabs.size(); i++) {
            Royalty_Slab__mdt current = slabs[i];
            Integer j = i - 1;
            while (j >= 0 && slabs[j].Sequence__c > current.Sequence__c) {

                slabs[j + 1] = slabs[j];
                j--;
            }
            slabs[j + 1] = current;
        }
        return slabs;
    }
    /** Late penalty percentage for a number of days overdue (0 inside the grace period). */
    public static Decimal penaltyPct(Integer daysOverdue) {
        for (Late_Penalty_Tier__mdt tier : Late_Penalty_Tier__mdt.getAll().values()) {
            Boolean aboveMin = daysOverdue >= tier.Min_Days_Overdue__c;
            Boolean belowMax = tier.Max_Days_Overdue__c == null || daysOverdue <=
tier.Max_Days_Overdue__c;
            if (aboveMin && belowMax) {
                return tier.Penalty_Pct__c;
            }
        }
        return 0;
    }
    private static Integer asInteger(Decimal value) {
        return value == null ? 0 : value.intValue();
    }
}