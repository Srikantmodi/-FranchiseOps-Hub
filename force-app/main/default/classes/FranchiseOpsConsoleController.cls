/**
 * FranchiseOpsConsoleController: the model for the console (Master 15.4).
 * with sharing and WITH USER_MODE everywhere: object permissions, field permissions and sharing of the running user apply,
 * so each persona sees only their own data and totals. The only elevated code is behind FranchiseEligibilityInvocable.
 */
public with sharing class FranchiseOpsConsoleController {

    @TestVisible private static Integer rowLimit = 200;
    @TestVisible private static Boolean syncPermissionOverride;   // tests only (D-67)

    private static final Integer DETAIL_ROWS = 3;
    private static final Integer SEARCH_MAX = 80;

    // ---------- data transfer objects ----------
    public class Filter {
        public String searchTerm;
        public String region;
        public String format;
        public String status;
    }

    public class Kpis {
        @AuraEnabled public Decimal totalOutstanding;
        @AuraEnabled public Integer overdueStatements;
        @AuraEnabled public Integer openCureNotices;
        @AuraEnabled public Integer blockedFranchisees;
    }

    public class OutletRow {
        @AuraEnabled public String outletId;
        @AuraEnabled public String code;
        @AuraEnabled public String name;
        @AuraEnabled public String franchisee;
        @AuraEnabled public String format;
        @AuraEnabled public String region;
        @AuraEnabled public String status;
        @AuraEnabled public String auditGrade;
        @AuraEnabled public Decimal outstanding;
    }

    public class ConsoleData {
        @AuraEnabled public Kpis kpis = new Kpis();
        @AuraEnabled public List<OutletRow> rows = new List<OutletRow>();
        @AuraEnabled public Boolean truncated = false;
        @AuraEnabled public Integer rowLimit;
        @AuraEnabled public Boolean canSeeMoney = false;
        @AuraEnabled public Boolean canSeeGrade = false;
    }

    public class AuditRow {
        @AuraEnabled public String id;
        @AuraEnabled public String reference;
        @AuraEnabled public Date auditDate;
        @AuraEnabled public String status;
        @AuraEnabled public String grade;
        @AuraEnabled public Decimal scorePct;
        @AuraEnabled public Integer passCount = 0;
        @AuraEnabled public Integer partialCount = 0;
        @AuraEnabled public Integer failCount = 0;
        @AuraEnabled public Decimal criticalFails;
    }

    public class NoticeRow {
        @AuraEnabled public String id;
        @AuraEnabled public String reason;
        @AuraEnabled public String severity;
        @AuraEnabled public String status;
        @AuraEnabled public Datetime deadline;
    }

    public class StatementRow {
        @AuraEnabled public String id;
        @AuraEnabled public String periodKey;
        @AuraEnabled public Date billingMonth;
        @AuraEnabled public Decimal netPayable;
        @AuraEnabled public Decimal outstanding;
        @AuraEnabled public Decimal daysOverdue;
        @AuraEnabled public String status;
        @AuraEnabled public String erpStatus;
        @AuraEnabled public String invoiceNumber;
        @AuraEnabled public Boolean syncable;
    }

    public class OutletDetail {
        @AuraEnabled public String outletId;
        @AuraEnabled public String code;
        @AuraEnabled public String name;
        @AuraEnabled public String franchisee;
        @AuraEnabled public String zone;
        @AuraEnabled public String status;
        @AuraEnabled public Boolean canSeeAudits = false;
        @AuraEnabled public Boolean canSeeNotices = false;
        @AuraEnabled public Boolean canSeeStatements = false;
        @AuraEnabled public List<AuditRow> audits = new List<AuditRow>();
        @AuraEnabled public List<NoticeRow> notices = new List<NoticeRow>();
        @AuraEnabled public List<StatementRow> statements = new List<StatementRow>();
    }

    public class SyncResult {
        @AuraEnabled public Integer queued;
        @AuraEnabled public Integer refused;
        @AuraEnabled public String message;
    }

    public class EligibilityResult {
        @AuraEnabled public Boolean isEligible;
        @AuraEnabled public Integer remainingSlots;
        @AuraEnabled public String reasonCodes;
        @AuraEnabled public String message;
    }

    // ---------- 1. list and KPIs ----------
    @AuraEnabled(cacheable=true)
    public static ConsoleData getConsoleData(String filterJson) {
        try {
            Filter filter = parse(filterJson);
            Boolean seeFranchisee = Schema.sObjectType.Account.isAccessible();
            Boolean seeGrade = Schema.sObjectType.Franchise_Outlet__c.fields.Latest_Audit_Grade__c.isAccessible();
            Boolean seeMoney = Schema.sObjectType.Royalty_Statement__c.isAccessible()
                && Schema.sObjectType.Royalty_Statement__c.fields.Outstanding__c.isAccessible();
            Boolean seeNotices = Schema.sObjectType.Cure_Notice__c.isAccessible();
            Boolean seeBlock = seeFranchisee && Schema.sObjectType.Account.fields.Expansion_Blocked__c.isAccessible();

            Map<String, Object> binds = new Map<String, Object>();
            String outletWhere = buildWhere(filter, binds, seeFranchisee);

            String soql = 'SELECT Id, Name, Outlet_Code__c, Status__c, Region__c, Format_Label__c'
                + (seeFranchisee ? ', Franchisee__c, Franchisee__r.Name' : '')
                + (seeGrade ? ', Latest_Audit_Grade__c' : '')
                + ' FROM Franchise_Outlet__c WHERE ' + outletWhere
                + ' ORDER BY Outlet_Code__c LIMIT ' + (rowLimit + 1);
            List<Franchise_Outlet__c> outlets = (List<Franchise_Outlet__c>) Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);

            ConsoleData data = new ConsoleData();
            data.rowLimit = rowLimit;
            data.canSeeMoney = seeMoney;
            data.canSeeGrade = seeGrade;
            if (outlets.size() > rowLimit) {
                data.truncated = true;
                outlets.remove(outlets.size() - 1);
            }

            Map<Id, Decimal> outstandingByOutlet = new Map<Id, Decimal>();
            if (seeMoney && !outlets.isEmpty()) {
                Set<Id> outletIds = new Map<Id, Franchise_Outlet__c>(outlets).keySet();
                Map<String, Object> aggBinds = new Map<String, Object>{ 'outletIds' => outletIds };
                for (SObject row : Database.queryWithBinds(
                        'SELECT Outlet__c outletId, SUM(Outstanding__c) total FROM Royalty_Statement__c WHERE Outlet__c IN :outletIds GROUP BY Outlet__c',
                        aggBinds, AccessLevel.USER_MODE)) {
                    AggregateResult result = (AggregateResult) row;
                    outstandingByOutlet.put((Id) result.get('outletId'), asDecimal(result.get('total')));
                }
            }
            for (Franchise_Outlet__c outlet : outlets) {
                OutletRow row = new OutletRow();
                row.outletId = outlet.Id;
                row.code = outlet.Outlet_Code__c;
                row.name = outlet.Name;
                row.format = outlet.Format_Label__c;
                row.region = outlet.Region__c;
                row.status = outlet.Status__c;
                if (seeFranchisee && outlet.Franchisee__r != null) { row.franchisee = outlet.Franchisee__r.Name; }
                if (seeGrade) { row.auditGrade = outlet.Latest_Audit_Grade__c; }
                if (seeMoney) { row.outstanding = outstandingByOutlet.containsKey(outlet.Id) ? outstandingByOutlet.get(outlet.Id) : 0; }
                data.rows.add(row);
            }

            // KPIs follow the filter and cover every matching outlet, not only the visible rows (D-68)
            String sub = '(SELECT Id FROM Franchise_Outlet__c WHERE ' + outletWhere + ')';
            if (seeMoney) {
                data.kpis.totalOutstanding = asDecimal(aggregate(
                    'SELECT SUM(Outstanding__c) total FROM Royalty_Statement__c WHERE Outlet__c IN ' + sub, binds).get('total'));
                data.kpis.overdueStatements = asInteger(aggregate(
                    'SELECT COUNT(Id) total FROM Royalty_Statement__c WHERE Outstanding__c > 0 AND Due_Date__c < TODAY AND Outlet__c IN ' + sub, binds).get('total'));
            }
            if (seeNotices) {
                data.kpis.openCureNotices = asInteger(aggregate(
                    'SELECT COUNT(Id) total FROM Cure_Notice__c WHERE Resolution_Status__c = \'Open\' AND Outlet__c IN ' + sub, binds).get('total'));
            }
            if (seeBlock) {
                data.kpis.blockedFranchisees = asInteger(aggregate(
                    'SELECT COUNT(Id) total FROM Account WHERE Expansion_Blocked__c = true AND Id IN (SELECT Franchisee__c FROM Franchise_Outlet__c WHERE '
                    + outletWhere + ')', binds).get('total'));
            }
            return data;
        } catch (AuraHandledException e) {
            throw e;
        } catch (QueryException e) {
            throw fail('You do not have access to the data this console needs. Ask your administrator to assign the Console Access permission set. (' + e.getMessage() + ')');
        } catch (Exception e) {
            ErrorLogService.logException(FranchiseConstants.SOURCE_LWC, 'FranchiseOpsConsoleController.getConsoleData', e, null);
            throw fail('The console data could not be loaded: ' + e.getMessage());
        }
    }

    // ---------- 2. one outlet ----------
    @AuraEnabled(cacheable=true)
    public static OutletDetail getOutletDetail(Id outletId) {
        try {
            List<Franchise_Outlet__c> found = FranchiseOutletSelector.selectDetailUser(outletId);
            if (found.isEmpty()) {
                throw fail('The outlet was not found or you do not have access to it.');
            }
            Franchise_Outlet__c outlet = found[0];
            OutletDetail detail = new OutletDetail();
            detail.outletId = outlet.Id;
            detail.code = outlet.Outlet_Code__c;
            detail.name = outlet.Name;
            detail.franchisee = outlet.Franchisee__r == null ? null : outlet.Franchisee__r.Name;
            detail.zone = outlet.Territory_Zone__r == null ? null : outlet.Territory_Zone__r.Name;
            detail.status = outlet.Status__c;

            detail.canSeeAudits = Schema.sObjectType.Store_Audit__c.isAccessible();
            if (detail.canSeeAudits) {
                List<Store_Audit__c> audits = StoreAuditSelector.selectRecentByOutletUser(outletId, DETAIL_ROWS);
                Map<Id, Map<String, Integer>> counts = audits.isEmpty()
                    ? new Map<Id, Map<String, Integer>>()
                    : (Schema.sObjectType.Audit_Checklist_Item__c.isAccessible()
                        ? StoreAuditSelector.resultCountsByAuditUser(new Map<Id, Store_Audit__c>(audits).keySet())
                        : new Map<Id, Map<String, Integer>>());
                for (Store_Audit__c audit : audits) {
                    AuditRow row = new AuditRow();
                    row.id = audit.Id;
                    row.reference = audit.Audit_Ref__c;
                    row.auditDate = audit.Audit_Date__c;
                    row.status = audit.Audit_Status__c;
                    row.grade = audit.Audit_Grade__c;
                    row.scorePct = audit.Score_Pct__c;
                    row.criticalFails = audit.Critical_Fail_Count__c;
                    Map<String, Integer> byResult = counts.containsKey(audit.Id) ? counts.get(audit.Id) : new Map<String, Integer>();
                    row.passCount = byResult.containsKey('Pass') ? byResult.get('Pass') : 0;
                    row.partialCount = byResult.containsKey('Partial') ? byResult.get('Partial') : 0;
                    row.failCount = byResult.containsKey('Fail') ? byResult.get('Fail') : 0;
                    detail.audits.add(row);
                }
            }

            detail.canSeeNotices = Schema.sObjectType.Cure_Notice__c.isAccessible();
            if (detail.canSeeNotices) {
                for (Cure_Notice__c notice : CureNoticeSelector.selectByOutletUser(outletId, DETAIL_ROWS * 2)) {
                    NoticeRow row = new NoticeRow();
                    row.id = notice.Id;
                    row.reason = notice.Reason__c;
                    row.severity = notice.Severity__c;
                    row.status = notice.Resolution_Status__c;
                    row.deadline = notice.Fix_Deadline__c;
                    detail.notices.add(row);
                }
            }

            detail.canSeeStatements = Schema.sObjectType.Royalty_Statement__c.isAccessible();
            if (detail.canSeeStatements) {
                for (Royalty_Statement__c statement : RoyaltyStatementSelector.selectRecentByOutletUser(outletId, DETAIL_ROWS)) {
                    StatementRow row = new StatementRow();
                    row.id = statement.Id;
                    row.periodKey = statement.POS_Period_Key__c;
                    row.billingMonth = statement.Billing_Month__c;
                    row.netPayable = statement.Net_Payable__c;
                    row.outstanding = statement.Outstanding__c;
                    row.daysOverdue = statement.Days_Overdue__c;
                    row.status = statement.Status__c;
                    row.erpStatus = statement.ERP_Sync_Status__c;
                    row.invoiceNumber = statement.ERP_Invoice_Number__c;
                    row.syncable = statement.Status__c == FranchiseConstants.STATEMENT_CALCULATED
                        && statement.ERP_Sync_Status__c != FranchiseConstants.ERP_SYNCED;
                    detail.statements.add(row);
                }
            }
            return detail;
        } catch (AuraHandledException e) {
            throw e;
        } catch (QueryException e) {
            throw fail('You do not have access to some of the data of this outlet. (' + e.getMessage() + ')');
        } catch (Exception e) {
            ErrorLogService.logException(FranchiseConstants.SOURCE_LWC, 'FranchiseOpsConsoleController.getOutletDetail', e, String.valueOf(outletId));
            throw fail('The outlet details could not be loaded: ' + e.getMessage());
        }
    }

    // ---------- 3. Sync Invoice (Finance and VP) ----------
    @AuraEnabled
    public static SyncResult syncInvoice(Id statementId) {
        try {
            if (!hasSyncPermission()) {
                throw fail('You do not have the Can Trigger ERP Sync permission, so you cannot send this statement to the ERP.');
            }
            List<Royalty_Statement__c> visible = RoyaltyStatementSelector.selectByIdUser(statementId);
            if (visible.isEmpty()) {
                throw fail('The statement was not found or you do not have access to it.');
            }
            if (visible[0].Status__c != FranchiseConstants.STATEMENT_CALCULATED) {
                throw fail('Only a Calculated statement can be sent to the ERP. This one is ' + visible[0].Status__c + '.');
            }
            ErpSyncService.EnqueueResult enqueued = ErpSyncService.enqueue(new List<Id>{ statementId });
            SyncResult result = new SyncResult();
            result.queued = enqueued.queued;
            result.refused = enqueued.refused;
            result.message = (enqueued.messages == null || enqueued.messages.isEmpty())
                ? (enqueued.queued > 0 ? 'The invoice sync was queued. The statement updates in a few seconds.' : 'Nothing was queued.')
                : String.join(enqueued.messages, ' ');
            return result;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            ErrorLogService.logException(FranchiseConstants.SOURCE_LWC, 'FranchiseOpsConsoleController.syncInvoice', e, String.valueOf(statementId));
            throw fail('The sync could not be started: ' + e.getMessage());
        }
    }

    // ---------- 4. Recheck Eligibility ----------
    @AuraEnabled
    public static EligibilityResult recheckEligibility(Id outletId) {
        try {
            List<Franchise_Outlet__c> found = FranchiseOutletSelector.selectDetailUser(outletId);
            if (found.isEmpty()) {
                throw fail('The outlet was not found or you do not have access to it.');
            }
            FranchiseEligibilityInvocable.Request request = new FranchiseEligibilityInvocable.Request();
            request.franchiseeId = found[0].Franchisee__c;
            request.zoneId = found[0].Territory_Zone__c;
            FranchiseEligibilityInvocable.Response response =
                FranchiseEligibilityInvocable.check(new List<FranchiseEligibilityInvocable.Request>{ request })[0];
            EligibilityResult result = new EligibilityResult();
            result.isEligible = response.isEligible;
            result.remainingSlots = response.remainingSlots;
            result.reasonCodes = response.reasonCodes;
            result.message = response.message;
            return result;
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            ErrorLogService.logException(FranchiseConstants.SOURCE_LWC, 'FranchiseOpsConsoleController.recheckEligibility', e, String.valueOf(outletId));
            throw fail('The eligibility check failed: ' + e.getMessage());
        }
    }

    // ---------- helpers ----------
    private static Boolean hasSyncPermission() {
        if (syncPermissionOverride != null) {
            return syncPermissionOverride;
        }
        return FeatureManagement.checkPermission('Can_Trigger_ERP_Sync');
    }

    private static Filter parse(String filterJson) {
        if (String.isBlank(filterJson)) {
            return new Filter();
        }
        try {
            Filter filter = (Filter) JSON.deserialize(filterJson, Filter.class);
            return filter == null ? new Filter() : filter;
        } catch (JSONException e) {
            throw fail('The filter could not be read.');
        }
    }

    /** Fixed text only. Every value is a bind variable (D-65). Returns the WHERE text and fills the bind map. */
    private static String buildWhere(Filter filter, Map<String, Object> binds, Boolean seeFranchisee) {
        List<String> conditions = new List<String>{ 'Id != null' };
        if (!String.isBlank(filter.region)) {
            conditions.add('Region__c = :region');
            binds.put('region', filter.region);
        }
        if (!String.isBlank(filter.format)) {
            conditions.add('Format_Label__c = :format');
            binds.put('format', filter.format);
        }
        if (!String.isBlank(filter.status)) {
            conditions.add('Status__c = :status');
            binds.put('status', filter.status);
        }
        if (!String.isBlank(filter.searchTerm)) {
            String cleaned = filter.searchTerm.trim().left(SEARCH_MAX)
                .replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
            binds.put('term', '%' + cleaned + '%');
            conditions.add(seeFranchisee
                ? '(Name LIKE :term OR Outlet_Code__c LIKE :term OR Franchisee__r.Name LIKE :term)'
                : '(Name LIKE :term OR Outlet_Code__c LIKE :term)');
        }
        return String.join(conditions, ' AND ');
    }

    private static AggregateResult aggregate(String soql, Map<String, Object> binds) {
        List<SObject> rows = Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
        return (AggregateResult) rows[0];
    }

    private static Decimal asDecimal(Object value) {
        return value == null ? 0 : (Decimal) value;
    }

    private static Integer asInteger(Object value) {
        return value == null ? 0 : Integer.valueOf(value);
    }

    private static AuraHandledException fail(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);   // without this the browser only sees "Script-thrown exception"
        return error;
    }
}