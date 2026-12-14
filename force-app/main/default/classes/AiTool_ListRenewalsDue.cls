/** Read tool: list_renewals_due. Activated Contracts that end within a window, as the calling user (WITH USER_MODE). */
public with sharing class AiTool_ListRenewalsDue {
    private static final String TOOL = 'list_renewals_due';
    private static final Integer DEFAULT_DAYS = 120;
    private static final Integer MIN_DAYS = 1;
    private static final Integer MAX_DAYS = 365;

    public class Request {
        @InvocableVariable(label='Days ahead' description='Look this many days ahead, 1 to 365. Empty means 120.')
        public Integer daysAhead;
    }

    public class Response {
        @InvocableVariable public String outcome;
        @InvocableVariable public String message;
        @InvocableVariable public Integer rowCount;
        @InvocableVariable public String resultJson;
    }

    @InvocableMethod(label='AI Tool: List Renewals Due' description='Lists Contracts the user can see that end within the next N days. Returns allowlisted fields.')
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
            Integer days = (req == null || req.daysAhead == null) ? DEFAULT_DAYS : req.daysAhead;
            if (!decision.allowed) {
                res.outcome = 'Denied';
                res.message = decision.reason;
                reason = decision.reason;
            } else if (days < MIN_DAYS || days > MAX_DAYS) {
                res.outcome = 'Denied';
                res.message = 'daysAhead must be between ' + MIN_DAYS + ' and ' + MAX_DAYS;
                reason = res.message;
            } else {
                List<String> fields = AiToolGateway.allowedFields(TOOL, 'Contract');
                Date fromDate = Date.today();
                Date toDate = fromDate.addDays(days);
                Integer maxRows = decision.maxRows;
                Set<Id> roleIds = myRoleIds();
                Id me = UserInfo.getUserId();
                String soql = 'SELECT ' + String.join(fields, ',') + ' FROM Contract WHERE Status = \'Activated\''
                    + ' AND EndDate >= :fromDate AND EndDate <= :toDate'
                    + ' AND (OwnerId = :me OR Owner.UserRoleId IN :roleIds) ORDER BY EndDate, ContractNumber LIMIT :maxRows';
                // AccessLevel.USER_MODE is the same as WITH USER_MODE in the query text.
                List<SObject> rows = Database.queryWithBinds(soql,
                    new Map<String, Object>{ 'fromDate' => fromDate, 'toDate' => toDate, 'maxRows' => maxRows, 'me' => me, 'roleIds' => roleIds }, AccessLevel.USER_MODE);
                for (SObject r : rows) {
                    ids.add(r.Id);
                }
                res.outcome = 'Allowed';
                res.rowCount = rows.size();
                res.message = rows.size() + ' contract(s) end within ' + days + ' days';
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

    /**
     * Contract is Private, but a user who can read an Account also reads its Contracts (seen in the org),
     * so record access alone shows another line's Contracts. "My contracts" = owned by me, or by a user in my
     * role or in a role below mine. Peers share a role, as they share Opportunities. See ADR 0012.
     */
    private static Set<Id> myRoleIds() {
        Id myRole = UserInfo.getUserRoleId();
        Set<Id> result = new Set<Id>();
        if (myRole == null) {
            return result;
        }
        result.add(myRole);
        Map<Id, List<Id>> children = new Map<Id, List<Id>>();
        for (UserRole r : [SELECT Id, ParentRoleId FROM UserRole WHERE ParentRoleId != NULL]) { // NOPMD ApexCRUDViolation: role hierarchy is read in system mode on purpose (no user access to UserRole needed); it only returns Ids, see ADR 0012
            if (!children.containsKey(r.ParentRoleId)) {
                children.put(r.ParentRoleId, new List<Id>());
            }
            children.get(r.ParentRoleId).add(r.Id);
        }
        List<Id> queue = new List<Id>{ myRole };
        while (!queue.isEmpty()) {
            Id next = queue.remove(0);
            for (Id child : children.containsKey(next) ? children.get(next) : new List<Id>()) {
                if (result.add(child)) {
                    queue.add(child);
                }
            }
        }
        return result;
    }
}
