/**
 * TestDataFactory: builds valid records that pass every validation rule and flow in the org.
 * Every method takes doInsert: false returns an unsaved record so a test can change it first
or insert many at once.
 */
@IsTest
public class TestDataFactory {
    public static Id outletRecordTypeId(String developerName) {
        return
Schema.SObjectType.Franchise_Outlet__c.getRecordTypeInfosByDeveloperName().get(developerName).
getRecordTypeId();
    }
    public static Account franchisee(String code, String region, Boolean doInsert) {
        Account record = new Account(
            Name = 'Test Franchisee ' + code,
            Franchisee_Code__c = code,
            Region__c = region,
            GST_Number__c = ('99TST' + code.replaceAll('[^A-Za-z0-9]', '')).left(15));
        if (doInsert) { insert record; }
        return record;
    }
    public static Territory_Zone__c zone(String pin, String region, Integer maxOutlets, Boolean doInsert) {
        Territory_Zone__c record = new Territory_Zone__c(
            Name = 'Test Zone ' + pin, Zone_PIN_Code__c = pin, Region__c = region, Max_Allowed_Outlets__c = maxOutlets);
        if (doInsert) { insert record; }
        return record;
    }
    public static Franchise_Outlet__c outlet(String code, Id franchiseeId, Id zoneId, String status, Boolean doInsert) {
        Franchise_Outlet__c record = new Franchise_Outlet__c(
            Name = 'Test Outlet ' + code,
            Outlet_Code__c = code,
            Franchisee__c = franchiseeId,
            Territory_Zone__c = zoneId,
            RecordTypeId = outletRecordTypeId('Express_Kiosk'),
            Status__c = status,
            License_Verified__c = true,
            Franchise_Fee_Paid__c = true,
            Regulatory_License_Number__c = 'LIC-' + code,
            Regulatory_License_Expiry__c = Date.today().addMonths(12));
        if (status == FranchiseConstants.OUTLET_SUSPENDED) {
            record.Suspension_Reason__c = 'Other';
        }
        if (doInsert) { insert record; }
        return record;
    }
    public static Franchise_Agreement__c agreement(Id outletId, String planCode, Decimal guarantee, Boolean doInsert) {
        Franchise_Agreement__c record = new Franchise_Agreement__c(
            Outlet__c = outletId,
            Status__c = 'Active',
            Signed_Date__c = Date.today().addDays(-60),
            Start_Date__c = Date.today().addDays(-30),
            End_Date__c = Date.today().addYears(5),
            Term_Years__c = 5,
             Royalty_Plan_Code__c = planCode,
            Minimum_Monthly_Guarantee__c = guarantee);
        if (doInsert) { insert record; }
        return record;
    }
    /** The key is built the way FL-01 expects it: OutletCode-YYYYMM. */
    public static Royalty_Statement__c statement(String outletCode, Id outletId, Date billingMonth, Decimal gross, Boolean doInsert) {
        Date firstOfMonth = billingMonth.toStartOfMonth();
        Royalty_Statement__c record = new Royalty_Statement__c(
            Outlet__c = outletId,
            Billing_Month__c = firstOfMonth,
            POS_Period_Key__c = outletCode + '-' + String.valueOf(firstOfMonth.year()) + String.valueOf(firstOfMonth.month()).leftPad(2, '0'),
            Gross_Sales__c = gross);
        if (doInsert) { insert record; }
        return record;
    }
    public static Store_Audit__c audit(String reference, Id outletId, Id auditorId, Boolean doInsert) {
        Store_Audit__c record = new Store_Audit__c(
            Audit_Ref__c = reference,
            Outlet__c = outletId,
            Assigned_Auditor__c = auditorId,
            Audit_Date__c = Date.today(),
            Audit_Status__c = 'Scheduled');
        if (doInsert) { insert record; }
        return record;
    }
    public static Audit_Checklist_Item__c auditItem(Id auditId, Integer weight, String result, Boolean critical, Boolean doInsert) {
        Audit_Checklist_Item__c record = new Audit_Checklist_Item__c(
            Name = 'Test checklist item',
            Store_Audit__c = auditId,
            Category__c = 'Food Safety',
            Weight__c = weight,
            Result__c = result,
            Is_Critical_Safety__c = critical);
        if (doInsert) { insert record; }
        return record;
    }
    public static Cure_Notice__c cureNotice(Id outletId, String severity, Boolean doInsert) {
        Boolean critical = (severity == FranchiseConstants.SEVERITY_CRITICAL);
        Cure_Notice__c record = new Cure_Notice__c(
            Outlet__c = outletId,
            Reason__c = critical ? 'Critical Safety Failure' : 'Low Audit Score',
            Severity__c = severity,
            Fix_Deadline__c = System.now().addDays(14),
            Resolution_Status__c = FranchiseConstants.NOTICE_OPEN);
        if (doInsert) { insert record; }
        return record;
    }
    /** A user with a basic profile. Inserted inside runAs so it can sit in the same test as other inserts (mixed DML). */
    public static User user(String alias, Boolean doInsert) {
        Id profileId = [SELECT Id FROM Profile WHERE Name IN ('Standard Platform User', 'Standard User') ORDER BY Name DESC LIMIT 1].Id;
        String unique = String.valueOf(Math.abs(Crypto.getRandomInteger()));
        User record = new User(
            Alias = alias.left(8),
            LastName = 'Test ' + alias,
            Username = alias + '.' + unique + '@franchiseops-test.demo',
            Email = alias + '.' + unique + '@franchiseops-test.demo',
            ProfileId = profileId,
            TimeZoneSidKey = 'Asia/Kolkata',
            LocaleSidKey = 'en_IN',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US');
        if (doInsert) {
            System.runAs(new User(Id = UserInfo.getUserId())) {
                insert record;
            }
        }
        return record;
    }
}