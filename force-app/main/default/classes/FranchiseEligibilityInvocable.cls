/**
 * FranchiseEligibilityInvocable: one implementation of "can this franchisee apply for this 
zone?".
 * Read only, bulk-safe, no lock taken: the answer is advisory. The slot is claimed later at 
Territory Approved.
 * Reused by FL-06 now, and by the Agentforce agent and the console LWC later.
 */
public with sharing class FranchiseEligibilityInvocable {
    public static final String ZONE_FULL = 'ZONE_FULL';
    public static final String FRANCHISEE_BLOCKED = 'FRANCHISEE_BLOCKED';
    public class Request {
        @InvocableVariable(label='Franchisee Id' description='Account Id of the franchisee group' required=true)
        public Id franchiseeId;
        @InvocableVariable(label='Territory Zone Id' description='Territory Zone the group wants' required=true)
        public Id zoneId;
    }
    public class Response {
        @InvocableVariable(label='Is Eligible') public Boolean isEligible;
        @InvocableVariable(label='Zone Is Full') public Boolean zoneFull;
        @InvocableVariable(label='Franchisee Is Blocked') public Boolean franchiseeBlocked;
        @InvocableVariable(label='Remaining Slots') public Integer remainingSlots;
        @InvocableVariable(label='Reason Codes') public String reasonCodes;
        @InvocableVariable(label='Blocking Outlet Codes') public String blockingOutletCodes;
        @InvocableVariable(label='Max Days Overdue') public Integer maxDaysOverdue;
        @InvocableVariable(label='Outstanding Balance') public Decimal outstandingBalance;
        @InvocableVariable(label='Message') public String message;
    }
    @InvocableMethod(label='Check Franchisee Eligibility' category='FranchiseOps'
        description='Returns whether the franchisee group may apply for the territory zone, with the reasons.')
    public static List<Response> check(List<Request> requests) {
        List<Response> responses = new List<Response>();
        if (requests == null || requests.isEmpty()) {
            return responses;
        }
        Set<Id> zoneIds = new Set<Id>();
        Set<Id> franchiseeIds = new Set<Id>();
        for (Request request : requests) {
            zoneIds.add(request.zoneId);
            franchiseeIds.add(request.franchiseeId);
        }
        zoneIds.remove(null);
        franchiseeIds.remove(null);
        Map<Id, Territory_Zone__c> zones = TerritoryZoneSelector.selectByIdsSystem(zoneIds);
        Map<Id, Account> franchisees = FranchiseeSelector.selectByIdsSystem(franchiseeIds);
        Map<Id, ExpansionBlockService.BlockInfo> info = ExpansionBlockService.evaluate(franchiseeIds);
        Set<Id> blockedIds = new Set<Id>();
        for (Id franchiseeId : info.keySet()) {
            if (info.get(franchiseeId).isBlocked) {
                blockedIds.add(franchiseeId);
            }
        }
        Map<Id, ExpansionBlockService.BlockDetail> details = blockedIds.isEmpty()
            ? new Map<Id, ExpansionBlockService.BlockDetail>() : ExpansionBlockService.details(blockedIds);
        for (Request request : requests) {
            responses.add(build(request, zones.get(request.zoneId), franchisees.get(request.franchiseeId),
                info.get(request.franchiseeId), details.get(request.franchiseeId)));
        }
        return responses;
    }
    private static Response build(Request request, Territory_Zone__c zone, Account franchisee,
                                  ExpansionBlockService.BlockInfo block, ExpansionBlockService.BlockDetail detail) {
        Response response = new Response();
        response.maxDaysOverdue = 0;
        response.outstandingBalance = 0;

        response.remainingSlots = 0;
        response.zoneFull = false;
        response.franchiseeBlocked = false;
        if (zone == null || franchisee == null) {
            response.isEligible = false;
            response.reasonCodes = '';
            response.message = 'The franchisee or the territory zone could not be found, or you do not have access to it.';
            return response;
        }
        Decimal max = zone.Max_Allowed_Outlets__c == null ? 0 : zone.Max_Allowed_Outlets__c;
        Decimal occupied = zone.Occupied_Slots__c == null ? 0 : zone.Occupied_Slots__c;
        response.remainingSlots = Math.max(0, (max - occupied).intValue());
        response.zoneFull = response.remainingSlots <= 0;
        response.franchiseeBlocked = block != null && block.isBlocked;
        List<String> codes = new List<String>();
        List<String> sentences = new List<String>();
        if (response.zoneFull) {
            codes.add(ZONE_FULL);
            sentences.add('zone ' + zone.Name + ' is full (' + occupied.intValue() + ' of ' + max.intValue() + ' slots taken)');
        }
        if (response.franchiseeBlocked) {
            codes.add(FRANCHISEE_BLOCKED);
            String outlets = (detail == null || detail.outletCodes.isEmpty()) ? '' : String.join(new List<String>(detail.outletCodes), ', ');
            response.blockingOutletCodes = outlets;
            if (detail != null) {
                response.maxDaysOverdue = detail.maxDaysOverdue;
                response.outstandingBalance = detail.outstanding;
            }
            String reason = franchisee.Expansion_Block_Reason__c;
            if (String.isBlank(reason)) {
                List<String> reasonDetails = new List<String>();
                if (detail != null) {
                    reasonDetails.addAll(detail.blockingNoticeDetails);
                    reasonDetails.addAll(detail.overdueStatementDetails);
                }
                reason = reasonDetails.isEmpty()
                    ? 'open compliance issues'
                    : String.join(reasonDetails, '; ');
            }
            String text = franchisee.Name + ' is blocked from new territory: ' + reason;
            if (outlets != '') { text += ' (outlets: ' + outlets + ')'; }
            if (response.maxDaysOverdue > 0) {
                text += '; longest overdue ' + response.maxDaysOverdue + ' days, outstanding INR ' + response.outstandingBalance.setScale(2);
            }
            sentences.add(text);
        }
        response.reasonCodes = String.join(codes, ',');
        response.isEligible = codes.isEmpty();
        response.message = response.isEligible
            ? 'Eligible: ' + response.remainingSlots + ' slot' + (response.remainingSlots == 1 ? '' : 's') + ' remaining in zone ' + zone.Name + '.'
            : 'Not eligible: ' + String.join(sentences, '. ') + '.';
        return response;

    }
}