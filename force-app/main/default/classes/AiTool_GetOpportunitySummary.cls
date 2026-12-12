/** Read tool: get_opportunity_summary. A record the user cannot see looks the same as a missing one. */
public with sharing class AiTool_GetOpportunitySummary {
    private static final String TOOL = 'get_opportunity_summary';

    public class Request {
        @InvocableVariable(label='Opportunity Id' required=true)
        public String opportunityId;
    }

    public class Response {
        @InvocableVariable public String outcome;
        @InvocableVariable public String message;
        @InvocableVariable public Integer rowCount;
        @InvocableVariable public String resultJson;
    }

    @InvocableMethod(label='AI Tool: Get Opportunity Summary' description='Returns one Opportunity the user can see, allowlisted fields only.')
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
            } else {
                Id oppId = parseOpportunityId(req);
                if (oppId == null) {
                    res.outcome = 'Error';
                    res.message = 'opportunityId must be a valid Opportunity Id';
                } else {
                    res.outcome = 'Allowed';
                    fill(res, oppId, decision.maxRows, ids);
                }
            }
        } catch (Exception e) {
            res.outcome = 'Error';
            res.message = 'The tool call failed';
            reason = e.getTypeName() + ': ' + e.getMessage();
        }
        AiAudit.log(TOOL, res.outcome, reason, ids, res.rowCount, System.currentTimeMillis() - started, inputJson);
        return res;
    }

    private static void fill(Response res, Id oppId, Integer maxRows, List<Id> ids) {
        List<String> fields = AiToolGateway.allowedFields(TOOL, 'Opportunity');
        Set<String> queried = new Set<String>(fields);
        queried.add('Product_Line__c');
        queried.add('AccountId');
        String soql = 'SELECT ' + String.join(new List<String>(queried), ',') + ' FROM Opportunity WHERE Id = :oppId LIMIT :maxRows';
        // AccessLevel.USER_MODE is the same as WITH USER_MODE in the query text.
        List<SObject> rows = Database.queryWithBinds(soql, new Map<String, Object>{ 'oppId' => oppId, 'maxRows' => maxRows }, AccessLevel.USER_MODE);
        if (rows.isEmpty()) {
            res.message = 'Not found';
            return;
        }
        Opportunity opp = (Opportunity) rows[0];
        Map<String, Object> row = AiToolGateway.trim(rows, fields)[0];
        row.put('contractEndDate', contractEndDate(opp.AccountId, opp.Product_Line__c));
        ids.add(opp.Id);
        res.rowCount = 1;
        res.message = 'Found';
        res.resultJson = JSON.serialize(row);
    }

    /** Latest Activated Contract on the same product line, only if the user can see it. */
    private static Date contractEndDate(Id accountId, String productLine) {
        try {
            List<Contract> contracts = [
                SELECT EndDate FROM Contract
                WHERE AccountId = :accountId AND Status = 'Activated' AND Product_Line__c = :productLine
                WITH USER_MODE ORDER BY EndDate DESC NULLS LAST LIMIT 1
            ];
            return contracts.isEmpty() ? null : contracts[0].EndDate;
        } catch (QueryException e) {
            return null; // the user has no access to Contract: leave the value out
        }
    }

    private static Id parseOpportunityId(Request req) {
        if (req == null || String.isBlank(req.opportunityId)) {
            return null;
        }
        try {
            Id parsed = Id.valueOf(req.opportunityId.trim());
            return parsed.getSObjectType() == Opportunity.SObjectType ? parsed : null;
        } catch (StringException e) {
            return null;
        }
    }
}
