@IsTest
private class ErpBillingClientTest {
    private static Royalty_Statement__c statementFor(String outletCode) {
        Account franchisee = TestDataFactory.franchisee('ER-' + outletCode, 'South', true);
        Territory_Zone__c zone = TestDataFactory.zone(
            '998' + outletCode.right(3),
            'South',
            10,
            true
        );
        Franchise_Outlet__c outlet = TestDataFactory.outlet(
            outletCode,
            franchisee.Id,
            zone.Id,
            'Active',
            true
        );
        TestDataFactory.agreement(outlet.Id, 'FLAT', null, true);
        Royalty_Statement__c statement = TestDataFactory.statement(
            outletCode,
            outlet.Id,
            Date.today().toStartOfMonth(),
            800000,
            true
        );
        return RoyaltyStatementSelector.selectForSyncSystem(new Set<Id>{ statement.Id })[0];
    }

    @IsTest
    static void payloadFollowsTheContract() {
        Royalty_Statement__c statement = statementFor('ERC001');
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(
            ErpBillingClient.buildPayload(statement)
        );
        System.assertEquals('ERC001', body.get('outletCode'));
        System.assertEquals('INR', body.get('currency'));
        System.assertEquals(40000.00, Decimal.valueOf(String.valueOf(body.get('royalty'))));
        System.assertEquals(
            16000.00,
            Decimal.valueOf(String.valueOf(body.get('adFund')))
        );
        System.assertEquals(
            56000.00,
            Decimal.valueOf(String.valueOf(body.get('netPayable')))
        );
        System.assertEquals(9, body.keySet().size(), 'exactly the nine fields of Master 14.1');
    }

    @IsTest
    static void successReturnsTheInvoiceNumberAndSendsTheIdempotencyKey() {
        Royalty_Statement__c statement = statementFor('ERC002');
        ErpHttpMock mock = ErpHttpMock.created('INV-ERP-00007');
        Test.setMock(HttpCalloutMock.class, mock);
        Test.startTest();
        ErpBillingClient.Result result = ErpBillingClient.createInvoice(statement);
        Test.stopTest();
        System.assertEquals('INV-ERP-00007', result.invoiceNumber);
        System.assertEquals(statement.POS_Period_Key__c, mock.lastIdempotencyKey);
    }

    @IsTest
    static void serverErrorIsRetryable() {
        Royalty_Statement__c statement = statementFor('ERC003');
        Test.setMock(HttpCalloutMock.class, new ErpHttpMock(500, '{"error":"down"}'));
        ErpBillingClient.ErpException caughtFailure;
        Test.startTest();
        try {
            ErpBillingClient.createInvoice(statement);
            System.assert(false, 'an exception was expected');
        } catch (ErpBillingClient.ErpException failure) {
            caughtFailure = failure;
        }
        Test.stopTest();
        System.assertEquals(true, caughtFailure.retryable);
        System.assertEquals(500, caughtFailure.statusCode);
        System.assert(caughtFailure.payload.contains('ERC003'));
    }

    @IsTest
    static void badRequestIsNotRetryable() {
        Royalty_Statement__c statement = statementFor('ERC004');
        Test.setMock(HttpCalloutMock.class, new ErpHttpMock(400, '{"error":"bad"}'));
        ErpBillingClient.ErpException caughtFailure;
        Test.startTest();
        try {
            ErpBillingClient.createInvoice(statement);
            System.assert(false, 'an exception was expected');
        } catch (ErpBillingClient.ErpException failure) {
            caughtFailure = failure;
        }
        Test.stopTest();
        System.assertEquals(false, caughtFailure.retryable);
    }

    @IsTest
    static void aTimeoutIsRetryable() {
        Royalty_Statement__c statement = statementFor('ERC005');
        ErpHttpMock mock = new ErpHttpMock(200, '');
        mock.throwTimeout = true;
        Test.setMock(HttpCalloutMock.class, mock);
        ErpBillingClient.ErpException caughtFailure;
        Test.startTest();
        try {
            ErpBillingClient.createInvoice(statement);
            System.assert(false, 'an exception was expected');
        } catch (ErpBillingClient.ErpException failure) {
            caughtFailure = failure;
        }
        Test.stopTest();
        System.assertEquals(true, caughtFailure.retryable);
        System.assert(caughtFailure.getMessage().contains('No answer'));
    }
}