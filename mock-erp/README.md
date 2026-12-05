# Mock ERP invoice endpoint

The mock exposes `POST /services/apexrest/invoices`.

The endpoint validates `X-Api-Key` against the org-default `Mock_Setting__c.Api_Key__c` value. It requires `Idempotency-Key` and returns the same `INV-ERP-*` invoice number with HTTP 201 when the key is repeated.

The JSON body requires `outletCode`, `billingMonth`, `netPayable`, `currency`, and `dueDate`. `royalty`, `adFund`, `penalty`, and `waiverTotal` default to zero when omitted.

The endpoint returns HTTP 400 for malformed JSON, a missing idempotency key, or missing required fields. It simulates HTTP 500 when the org-default `Force_500__c` switch is enabled, when `X-Simulate-Error: 500` is supplied, or when `netPayable` is `666.66`.

Configure the hierarchy custom setting in Org 2 before calling the endpoint. The implementation uses `without sharing` as required for Site guest access; do not store a real production API secret in this mock setting.
