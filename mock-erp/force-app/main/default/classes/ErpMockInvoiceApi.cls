@RestResource(urlMapping='/invoices')
global with sharing class ErpMockInvoiceApi {
    private static final Integer MAX_IDEMPOTENCY_KEY_LENGTH = 255;
    private static final String API_KEY_HEADER = 'X-API-Key';
    private static final String IDEMPOTENCY_HEADER = 'Idempotency-Key';
    private static final String SIMULATION_HEADER = 'X-Simulate-Error';

    @HttpPost
    global static void createInvoice() {
        RestRequest request = RestContext.request;
        if (RestContext.response == null) {
            RestContext.response = new RestResponse();
        }
        if (request == null) {
            writeResponse(500, errorBody('MISSING_CONTEXT', 'The REST request context is unavailable.'));
            return;
        }

        String configuredApiKey = System.Label.Erp_Mock_Api_Key;
        String suppliedApiKey = getHeader(request, API_KEY_HEADER);
        if (String.isBlank(configuredApiKey) || suppliedApiKey != configuredApiKey) {
            writeResponse(401, errorBody('UNAUTHORIZED', 'A valid API key is required.'));
            return;
        }

        String idempotencyKey = getHeader(request, IDEMPOTENCY_HEADER);
        if (
            String.isBlank(idempotencyKey) ||
            idempotencyKey.length() > MAX_IDEMPOTENCY_KEY_LENGTH
        ) {
            writeResponse(
                400,
                errorBody('INVALID_IDEMPOTENCY_KEY', 'A 1-255 character Idempotency-Key is required.')
            );
            return;
        }

        String simulatedError = getHeader(request, SIMULATION_HEADER);
        if (simulatedError == 'bad_request') {
            writeResponse(400, errorBody('SIMULATED_BAD_REQUEST', 'Simulated ERP validation failure.'));
            return;
        }
        if (simulatedError == 'server_error') {
            writeResponse(
                503,
                errorBody('SIMULATED_ERP_UNAVAILABLE', 'Simulated ERP service interruption.')
            );
            return;
        }
        if (!String.isBlank(simulatedError)) {
            writeResponse(
                400,
                errorBody('INVALID_SIMULATION', 'X-Simulate-Error must be bad_request or server_error.')
            );
            return;
        }

        String requestBody = request.requestBody == null ? '' : request.requestBody.toString();
        Map<String, Object> invoice = parseInvoice(requestBody);
        if (invoice == null) {
            return;
        }

        String invoiceNumber = readRequiredText(invoice, 'invoiceNumber', 80);
        if (invoiceNumber == null) {
            writeResponse(
                400,
                errorBody('INVALID_INVOICE', 'invoiceNumber must be a non-empty string of at most 80 characters.')
            );
            return;
        }

        Decimal amount = readAmount(invoice.get('amount'));
        if (amount == null || amount <= 0) {
            writeResponse(400, errorBody('INVALID_INVOICE', 'amount must be a positive number.'));
            return;
        }

        String currencyCode = readRequiredText(invoice, 'currency', 3);
        if (currencyCode == null || !Pattern.matches('^[A-Z]{3}$', currencyCode)) {
            writeResponse(400, errorBody('INVALID_INVOICE', 'currency must be a three-letter uppercase code.'));
            return;
        }

        String franchiseeCode = readOptionalText(invoice, 'franchiseeCode', 20);
        if (invoice.containsKey('franchiseeCode') && franchiseeCode == null) {
            writeResponse(
                400,
                errorBody('INVALID_INVOICE', 'franchiseeCode must be a string of at most 20 characters.')
            );
            return;
        }

        String requestHash = sha256(requestBody);
        String idempotencyHash = sha256(idempotencyKey);
        Erp_Mock_Invoice__c existing = findByIdempotencyHash(idempotencyHash);
        if (existing != null) {
            respondToReplay(existing, requestHash);
            return;
        }

        String mockInvoiceId = 'ERP-' + idempotencyHash.substring(0, 12).toUpperCase();
        Map<String, Object> acceptedBody = acceptedBody(
            mockInvoiceId,
            invoiceNumber,
            amount,
            currencyCode,
            franchiseeCode,
            false
        );
        Erp_Mock_Invoice__c storedInvoice = new Erp_Mock_Invoice__c(
            Idempotency_Hash__c = idempotencyHash,
            Request_Hash__c = requestHash,
            Invoice_Number__c = invoiceNumber,
            Mock_Invoice_Id__c = mockInvoiceId,
            Amount__c = amount,
            Currency__c = currencyCode,
            Franchisee_Code__c = franchiseeCode
        );

        try {
            insert storedInvoice;
        } catch (DmlException dmlError) {
            if (dmlError.getDmlStatusCode(0) != 'DUPLICATE_VALUE') {
                throw dmlError;
            }
            existing = findByIdempotencyHash(idempotencyHash);
            if (existing == null) {
                throw dmlError;
            }
            respondToReplay(existing, requestHash);
            return;
        }

        writeResponse(201, acceptedBody);
    }

    private static Map<String, Object> parseInvoice(String requestBody) {
        if (String.isBlank(requestBody)) {
            writeResponse(400, errorBody('INVALID_JSON', 'A JSON invoice body is required.'));
            return null;
        }

        Object parsed;
        try {
            parsed = JSON.deserializeUntyped(requestBody);
        } catch (JSONException parseError) {
            writeResponse(400, errorBody('INVALID_JSON', 'The request body must be valid JSON.'));
            return null;
        }

        if (!(parsed instanceof Map<String, Object>)) {
            writeResponse(400, errorBody('INVALID_JSON', 'The request body must be a JSON object.'));
            return null;
        }
        return (Map<String, Object>) parsed;
    }

    private static String readRequiredText(
        Map<String, Object> values,
        String fieldName,
        Integer maxLength
    ) {
        Object value = values.get(fieldName);
        if (!(value instanceof String)) {
            return null;
        }
        String text = ((String) value).trim();
        return String.isBlank(text) || text.length() > maxLength ? null : text;
    }

    private static String readOptionalText(
        Map<String, Object> values,
        String fieldName,
        Integer maxLength
    ) {
        Object value = values.get(fieldName);
        if (value == null) {
            return null;
        }
        if (!(value instanceof String)) {
            return null;
        }
        String text = ((String) value).trim();
        return String.isBlank(text) || text.length() > maxLength ? null : text;
    }

    private static Decimal readAmount(Object value) {
        if (!(value instanceof Decimal) && !(value instanceof Integer) && !(value instanceof Long)) {
            return null;
        }
        return Decimal.valueOf(String.valueOf(value));
    }

    private static Erp_Mock_Invoice__c findByIdempotencyHash(String idempotencyHash) {
        List<Erp_Mock_Invoice__c> invoices = [
            SELECT
                Idempotency_Hash__c,
                Request_Hash__c,
                Invoice_Number__c,
                Mock_Invoice_Id__c,
                Amount__c,
                Currency__c,
                Franchisee_Code__c
            FROM Erp_Mock_Invoice__c
            WHERE Idempotency_Hash__c = :idempotencyHash
            LIMIT 1
        ];
        return invoices.isEmpty() ? null : invoices[0];
    }

    private static void respondToReplay(
        Erp_Mock_Invoice__c existing,
        String requestHash
    ) {
        if (existing.Request_Hash__c != requestHash) {
            writeResponse(
                409,
                errorBody(
                    'IDEMPOTENCY_CONFLICT',
                    'This Idempotency-Key was already used with a different request body.'
                )
            );
            return;
        }

        writeResponse(
            200,
            acceptedBody(
                existing.Mock_Invoice_Id__c,
                existing.Invoice_Number__c,
                existing.Amount__c,
                existing.Currency__c,
                existing.Franchisee_Code__c,
                true
            )
        );
    }

    private static Map<String, Object> acceptedBody(
        String mockInvoiceId,
        String invoiceNumber,
        Decimal amount,
        String currencyCode,
        String franchiseeCode,
        Boolean duplicate
    ) {
        return new Map<String, Object>{
            'status' => 'accepted',
            'invoiceId' => mockInvoiceId,
            'invoiceNumber' => invoiceNumber,
            'amount' => amount,
            'currency' => currencyCode,
            'franchiseeCode' => franchiseeCode,
            'duplicate' => duplicate
        };
    }

    private static Map<String, Object> errorBody(String code, String message) {
        return new Map<String, Object>{ 'status' => 'error', 'code' => code, 'message' => message };
    }

    private static String getHeader(RestRequest request, String name) {
        for (String headerName : request.headers.keySet()) {
            if (headerName.equalsIgnoreCase(name)) {
                return request.headers.get(headerName);
            }
        }
        return null;
    }

    private static String sha256(String value) {
        return EncodingUtil.convertToHex(
            Crypto.generateDigest('SHA-256', Blob.valueOf(value))
        );
    }

    private static void writeResponse(Integer statusCode, Map<String, Object> body) {
        RestContext.response.statusCode = statusCode;
        RestContext.response.addHeader('Content-Type', 'application/json');
        RestContext.response.responseBody = Blob.valueOf(JSON.serialize(body));
    }
}