/**
 * Recalculates franchisee expansion blocks from open compliance notices and overdue statements.
 * Runs without sharing so trigger automation evaluates all related records.
 */
public without sharing class ExpansionBlockService {
    public class BlockInfo {
        public Integer overdueStatements = 0;
        public Integer openBlockingNotices = 0;
        public Boolean isBlocked = false;
    }

    public class BlockDetail {
        public Set<String> outletCodes = new Set<String>();
        public List<String> blockingNoticeDetails = new List<String>();
        public List<String> overdueStatementDetails = new List<String>();
        public Integer maxDaysOverdue = 0;
        public Decimal outstanding = 0;
    }

    public static Map<Id, BlockInfo> evaluate(Set<Id> franchiseeIds) {
        Map<Id, BlockInfo> result = new Map<Id, BlockInfo>();
        Set<Id> ids = validIds(franchiseeIds);
        if (ids.isEmpty()) {
            return result;
        }

        Integer overdueDays = ComplianceSettings.overdueBlockDays();
        Date cutoff = Date.today().addDays(-overdueDays);
        Map<Id, Integer> overdueCounts =
            RoyaltyStatementSelector.countOverdueByFranchiseeSystem(ids, cutoff);
        Map<Id, Integer> noticeCounts =
            CureNoticeSelector.countBlockingByFranchiseeSystem(ids);

        for (Id franchiseeId : ids) {
            BlockInfo info = new BlockInfo();
            info.overdueStatements = overdueCounts.containsKey(franchiseeId)
                ? overdueCounts.get(franchiseeId)
                : 0;
            info.openBlockingNotices = noticeCounts.containsKey(franchiseeId)
                ? noticeCounts.get(franchiseeId)
                : 0;
            info.isBlocked = info.overdueStatements > 0 || info.openBlockingNotices > 0;
            result.put(franchiseeId, info);
        }
        return result;
    }

    public static Map<Id, BlockDetail> details(Set<Id> franchiseeIds) {
        Map<Id, BlockDetail> result = new Map<Id, BlockDetail>();
        Set<Id> ids = validIds(franchiseeIds);
        if (ids.isEmpty()) {
            return result;
        }

        for (Id franchiseeId : ids) {
            result.put(franchiseeId, new BlockDetail());
        }

        Integer overdueDays = ComplianceSettings.overdueBlockDays();
        Date cutoff = Date.today().addDays(-overdueDays);
        for (Royalty_Statement__c statement :
            RoyaltyStatementSelector.selectOverdueByFranchiseesSystem(ids, cutoff)) {
            Id franchiseeId = statement.Outlet__r.Franchisee__c;
            BlockDetail detail = result.get(franchiseeId);
            if (detail == null) {
                continue;
            }

            if (statement.Outlet__r.Outlet_Code__c != null) {
                detail.outletCodes.add(statement.Outlet__r.Outlet_Code__c);
            }
            String statementKey = String.isBlank(statement.POS_Period_Key__c)
                ? String.valueOf(statement.Id)
                : statement.POS_Period_Key__c;
            detail.overdueStatementDetails.add(
                'statement ' + statementKey + ', due ' + formatDate(statement.Due_Date__c)
            );
            Integer daysOverdue = statement.Days_Overdue__c == null
                ? 0
                : statement.Days_Overdue__c.intValue();
            detail.maxDaysOverdue = Math.max(detail.maxDaysOverdue, daysOverdue);
            if (statement.Outstanding__c != null) {
                detail.outstanding += statement.Outstanding__c;
            }
        }

        for (Cure_Notice__c notice : CureNoticeSelector.selectBlockingByFranchiseesSystem(ids)) {
            Id franchiseeId = notice.Outlet__r.Franchisee__c;
            BlockDetail detail = result.get(franchiseeId);
            if (detail != null && notice.Outlet__r.Outlet_Code__c != null) {
                detail.outletCodes.add(notice.Outlet__r.Outlet_Code__c);
            }
            if (detail != null) {
                String outletCode = notice.Outlet__r.Outlet_Code__c == null
                    ? 'an outlet'
                    : notice.Outlet__r.Outlet_Code__c;
                detail.blockingNoticeDetails.add(
                    'the ' + notice.Severity__c + ' notice at ' + outletCode
                );
            }
        }
        return result;
    }

    /**
     * Updates only franchisees whose block flag or explanation has changed.
     * Returns the number of franchisee records updated.
     */
    public static Integer recalculate(Set<Id> franchiseeIds) {
        Set<Id> ids = validIds(franchiseeIds);
        if (ids.isEmpty()) {
            return 0;
        }

        Map<Id, Account> franchisees = FranchiseeSelector.selectByIdsSystem(ids);
        if (franchisees.isEmpty()) {
            return 0;
        }

        Map<Id, BlockInfo> evaluations = evaluate(franchisees.keySet());
        Set<Id> blockedIds = new Set<Id>();
        for (Id franchiseeId : evaluations.keySet()) {
            if (evaluations.get(franchiseeId).isBlocked) {
                blockedIds.add(franchiseeId);
            }
        }
        Map<Id, BlockDetail> blockDetails = details(blockedIds);

        Integer overdueDays = ComplianceSettings.overdueBlockDays();
        List<Account> changed = new List<Account>();
        List<EventPublisher.EventData> events = new List<EventPublisher.EventData>();
        for (Account franchisee : franchisees.values()) {
            BlockInfo info = evaluations.get(franchisee.Id);
            if (info == null) {
                continue;
            }

            String reason = info.isBlocked
                ? buildReason(
                    info,
                    blockDetails.get(franchisee.Id),
                    overdueDays,
                    franchisee.Name
                )
                : null;
            if (franchisee.Expansion_Blocked__c != info.isBlocked ||
                franchisee.Expansion_Block_Reason__c != reason) {
                changed.add(new Account(
                    Id = franchisee.Id,
                    Expansion_Blocked__c = info.isBlocked,
                    Expansion_Block_Reason__c = reason
                ));
                events.add(new EventPublisher.EventData(
                    FranchiseConstants.EVENT_EXPANSION_BLOCK_CHANGED,
                    null,
                    franchisee.Id,
                    null
                ));
            }
        }

        if (changed.isEmpty()) {
            return 0;
        }

        update changed;
        EventPublisher.publishAll(events);
        return changed.size();
    }

    /** Recalculates every franchisee and returns the number of changed records. */
    public static Integer recalculateAll() {
        return recalculate(FranchiseeSelector.selectAllFranchiseeIdsSystem());
    }

    private static String buildReason(
        BlockInfo info,
        BlockDetail detail,
        Integer overdueDays,
        String franchiseeName
    ) {
        List<String> reasons = new List<String>();
        String name = String.isBlank(franchiseeName) ? 'Franchisee' : franchiseeName;
        if (info.openBlockingNotices > 0) {
            String noticeLabel = info.openBlockingNotices == 1
                ? 'open Critical or Legal Default cure notice'
                : 'open Critical or Legal Default cure notices';
            List<String> noticeDetails = new List<String>();
            if (detail != null) {
                noticeDetails.addAll(detail.blockingNoticeDetails);
            }
            noticeDetails.sort();
            reasons.add(
                String.valueOf(info.openBlockingNotices) + ' ' + noticeLabel + ' (' +
                name + ': ' + String.join(noticeDetails, '; ') + ')'
            );
        }
        if (info.overdueStatements > 0) {
            String statementLabel = info.overdueStatements == 1 ? 'statement' : 'statements';
            List<String> statementDetails = new List<String>();
            if (detail != null) {
                statementDetails.addAll(detail.overdueStatementDetails);
            }
            statementDetails.sort();
            reasons.add(
                String.valueOf(info.overdueStatements) + ' ' + statementLabel +
                ' overdue by more than ' + String.valueOf(overdueDays) + ' days (' +
                name + ': ' + String.join(statementDetails, '; ') + ')'
            );
        }

        return String.join(reasons, '; ');
    }

    private static String formatDate(Date value) {
        List<String> months = new List<String>{
            'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
            'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
        };
        return String.valueOf(value.day()) + ' ' +
            months[value.month() - 1] + ' ' + String.valueOf(value.year());
    }

    private static Set<Id> validIds(Set<Id> franchiseeIds) {
        Set<Id> ids = franchiseeIds == null
            ? new Set<Id>()
            : new Set<Id>(franchiseeIds);
        ids.remove(null);
        return ids;
    }
}