/** One callout to the billing ERP through the Named Credential ERP_Billing_Mock. */
public with sharing class ErpBillingClient {
    public class ErpException extends Exception {
        public Boolean retryable = true;
        public Integer statusCode;
        public String payload;
    }

    public class Result {
        public Integer statusCode;
        public String invoiceNumber;
    }

    @TestVisible
    private static final String ENDPOINT = 'callout:ERP_Billing_Mock/services/apexrest/invoices';

    /** The JSON body of Master 14.1. */
    public static String buildPayload(Royalty_Statement__c statement) {
        Map<String, Object> body = new Map<String, Object>{
            'outletCode' => statement.Outlet__r.Outlet_Code__c,
            'billingMonth' => String.valueOf(statement.Billing_Month__c),
            'royalty' => statement.Calculated_Royalty__c,
            'adFund' => statement.Ad_Fund_Fee__c,
            'penalty' => statement.Late_Penalty__c == null ? 0 : statement.Late_Penalty__c,
            'waiverTotal' => statement.Approved_Waiver_Total__c == null
                ? 0
                : statement.Approved_Waiver_Total__c,
            'netPayable' => statement.Net_Payable__c,
            'currency' => 'INR',
            'dueDate' => String.valueOf(statement.Due_Date__c)
        };
        return JSON.serialize(body);
    }

    public static Result createInvoice(Royalty_Statement__c statement) {
        String payload = buildPayload(statement);
        HttpRequest request = new HttpRequest();
        request.setEndpoint(ENDPOINT);
        request.setMethod('POST');
        request.setTimeout(20000);
        request.setHeader('Content-Type', 'application/json');
        request.setHeader('Idempotency-Key', statement.POS_Period_Key__c);
        request.setBody(payload);

        HttpResponse response;
        try {
            response = new Http().send(request);
        } catch (CalloutException calloutError) {
            ErpException failure = new ErpException(
                'No answer from the ERP: ' + calloutError.getMessage()
            );
            failure.retryable = true;
            failure.payload = payload;
            throw failure;
        }

        Integer statusCode = response.getStatusCode();
        if (statusCode == 200 || statusCode == 201) {
            Map<String, Object> answer = (Map<String, Object>) JSON.deserializeUntyped(
                response.getBody()
            );
            Result result = new Result();
            result.statusCode = statusCode;
            result.invoiceNumber = (String) answer.get('invoiceNumber');
            return result;
        }

        ErpException failure = new ErpException(
            'ERP answered HTTP ' + statusCode + ': ' + response.getBody().left(300)
        );
        failure.statusCode = statusCode;
        failure.retryable = statusCode >= 500;
        failure.payload = payload;
        throw failure;
    }
}