/** Read tool: search_accounts. Runs as the calling user (WITH USER_MODE) and returns allowlisted fields only. */
public with sharing class AiTool_SearchAccounts {
    private static final String TOOL = 'search_accounts';
    private static final Integer MIN_QUERY_LENGTH = 2;

    public class Request {
        @InvocableVariable(label='Query' description='Text to find in the Account name or billing city (min 2 characters)' required=true)
        public String query;
    }

    public class Response {
        @InvocableVariable public String outcome;
        @InvocableVariable public String message;
        @InvocableVariable public Integer rowCount;
        @InvocableVariable public String resultJson;
    }

    @InvocableMethod(label='AI Tool: Search Accounts' description='Finds Accounts the user can see. Returns allowlisted fields.')
    public static List<Response> run(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request req : requests) {
            responses.add(runOne(req));
        }
        return responses;
    }

    private static Response runOne(Request req) {
        Long started = System.currentTimeMillis();
        String inputJson = JSON.serialize(req);
        Response res = new Response();
        res.rowCount = 0;
        List<Id> ids = new List<Id>();
        String reason;
        try {
            AiToolGateway.Decision decision = AiToolGateway.authorize(TOOL);
            if (!decision.allowed) {
                res.outcome = 'Denied';
                res.message = decision.reason;
                reason = decision.reason;
            } else if (req == null || String.isBlank(req.query) || req.query.trim().length() < MIN_QUERY_LENGTH) {
                res.outcome = 'Error';
                res.message = 'Query needs at least ' + MIN_QUERY_LENGTH + ' characters';
            } else {
                List<String> fields = AiToolGateway.allowedFields(TOOL, 'Account');
                String term = '%' + req.query.trim().replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_') + '%';
                Integer maxRows = decision.maxRows;
                String soql = 'SELECT ' + String.join(fields, ',') + ' FROM Account WHERE Name LIKE :term OR BillingCity LIKE :term'
                    + ' ORDER BY Name LIMIT :maxRows';
                // AccessLevel.USER_MODE is the same as WITH USER_MODE in the query text: object, field and record access of the caller.
                List<SObject> rows = Database.queryWithBinds(soql, new Map<String, Object>{ 'term' => term, 'maxRows' => maxRows }, AccessLevel.USER_MODE);
                for (SObject r : rows) {
                    ids.add(r.Id);
                }
                res.outcome = 'Allowed';
                res.rowCount = rows.size();
                res.message = rows.size() + ' account(s) found';
                res.resultJson = JSON.serialize(AiToolGateway.trim(rows, fields));
            }
        } catch (Exception e) {
            res.outcome = 'Error';
            res.message = 'The tool call failed';
            reason = e.getTypeName() + ': ' + e.getMessage();
        }
        AiAudit.log(TOOL, res.outcome, reason, ids, res.rowCount, System.currentTimeMillis() - started, inputJson);
        return res;
    }
}
