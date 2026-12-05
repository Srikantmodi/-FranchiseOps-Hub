/** Callout mock that returns a configured response and records request details. */
@IsTest
public class ErpHttpMock implements HttpCalloutMock {
    public Integer statusCode;
    public String body;
    public Boolean throwTimeout = false;
    public Integer calls = 0;
    public String lastIdempotencyKey;
    public String lastBody;

    public ErpHttpMock(Integer statusCode, String body) {
        this.statusCode = statusCode;
        this.body = body;
    }

    public static ErpHttpMock created(String invoiceNumber) {
        return new ErpHttpMock(
            201,
            JSON.serialize(
                new Map<String, Object>{
                    'invoiceNumber' => invoiceNumber,
                    'status' => 'CREATED'
                }
            )
        );
    }

    public HttpResponse respond(HttpRequest request) {
        calls++;
        lastIdempotencyKey = request.getHeader('Idempotency-Key');
        lastBody = request.getBody();
        if (throwTimeout) {
            throw new CalloutException('Read timed out');
        }

        HttpResponse response = new HttpResponse();
        response.setStatusCode(statusCode);
        response.setHeader('Content-Type', 'application/json');
        response.setBody(body);
        return response;
    }
}