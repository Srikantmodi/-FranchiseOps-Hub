@IsTest
private class ErpMockInvoiceApiTest {
    private static final String VALID_BODY =
        '{"invoiceNumber":"INV-1001","franchiseeCode":"FR-001","amount":125.50,"currency":"USD"}';

    @IsTest
    static void acceptsAndReplaysInvoicesIdempotently() {
        invoke(VALID_BODY, 'idem-1001', System.Label.Erp_Mock_Api_Key, null);
        System.assertEquals(201, RestContext.response.statusCode);
        Map<String, Object> created = responseBody();
        System.assertEquals('accepted', created.get('status'));
        System.assertEquals('INV-1001', created.get('invoiceNumber'));
        System.assertEquals(false, created.get('duplicate'));

        invoke(VALID_BODY, 'idem-1001', System.Label.Erp_Mock_Api_Key, null);
        System.assertEquals(200, RestContext.response.statusCode);
        System.assertEquals(true, responseBody().get('duplicate'));

        String changedBody =
            '{"invoiceNumber":"INV-1001","franchiseeCode":"FR-001","amount":126.50,"currency":"USD"}';
        invoke(changedBody, 'idem-1001', System.Label.Erp_Mock_Api_Key, null);
        System.assertEquals(409, RestContext.response.statusCode);
        System.assertEquals('IDEMPOTENCY_CONFLICT', responseBody().get('code'));
        System.assertEquals(1, [SELECT COUNT() FROM Erp_Mock_Invoice__c]);
    }

    @IsTest
    static void validatesApiKeyAndIdempotencyHeader() {
        invoke(VALID_BODY, 'idem-auth', null, null);
        System.assertEquals(401, RestContext.response.statusCode);

        invoke(VALID_BODY, null, System.Label.Erp_Mock_Api_Key, null);
        System.assertEquals(400, RestContext.response.statusCode);
        System.assertEquals('INVALID_IDEMPOTENCY_KEY', responseBody().get('code'));

        invoke(VALID_BODY, 'idem-auth', 'incorrect-key', null);
        System.assertEquals(401, RestContext.response.statusCode);
        System.assertEquals(0, [SELECT COUNT() FROM Erp_Mock_Invoice__c]);
    }

    @IsTest
    static void validatesInvoiceAndReturnsSimulatedErrors() {
        invoke(VALID_BODY, 'idem-bad-request', System.Label.Erp_Mock_Api_Key, 'bad_request');
        System.assertEquals(400, RestContext.response.statusCode);
        System.assertEquals('SIMULATED_BAD_REQUEST', responseBody().get('code'));

        invoke(VALID_BODY, 'idem-server-error', System.Label.Erp_Mock_Api_Key, 'server_error');
        System.assertEquals(503, RestContext.response.statusCode);
        System.assertEquals('SIMULATED_ERP_UNAVAILABLE', responseBody().get('code'));

        invoke(
            '{"invoiceNumber":"INV-1002","amount":0,"currency":"USD"}',
            'idem-invalid',
            System.Label.Erp_Mock_Api_Key,
            null
        );
        System.assertEquals(400, RestContext.response.statusCode);
        System.assertEquals('INVALID_INVOICE', responseBody().get('code'));
        System.assertEquals(0, [SELECT COUNT() FROM Erp_Mock_Invoice__c]);
    }

    private static void invoke(
        String body,
        String idempotencyKey,
        String apiKey,
        String simulatedError
    ) {
        RestRequest request = new RestRequest();
        request.requestUri = '/services/apexrest/invoices';
        request.httpMethod = 'POST';
        request.addHeader('Content-Type', 'application/json');
        if (apiKey != null) {
            request.addHeader('X-API-Key', apiKey);
        }
        if (idempotencyKey != null) {
            request.addHeader('Idempotency-Key', idempotencyKey);
        }
        if (simulatedError != null) {
            request.addHeader('X-Simulate-Error', simulatedError);
        }
        if (body != null) {
            request.requestBody = Blob.valueOf(body);
        }

        RestContext.request = request;
        RestContext.response = new RestResponse();
        ErpMockInvoiceApi.createInvoice();
    }

    private static Map<String, Object> responseBody() {
        return (Map<String, Object>) JSON.deserializeUntyped(
            RestContext.response.responseBody.toString()
        );
    }
}