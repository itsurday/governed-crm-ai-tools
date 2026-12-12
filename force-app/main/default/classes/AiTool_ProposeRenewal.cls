/**
 * Propose tool: propose_renewal. It creates a Pending Renewal proposal for an Activated Contract
 * that ends within 120 days and has no renewal yet. It never creates the Opportunity itself.
 */
public with sharing class AiTool_ProposeRenewal {
    private static final String TOOL = 'propose_renewal';
    private static final Integer WINDOW_DAYS = 120;

    public class Request {
        @InvocableVariable(label='Contract Id' required=true)
        public String contractId;
        @InvocableVariable(label='Reason' required=true description='Why the renewal is proposed. 255 characters at most.')
        public String reason;
    }

    public class Response {
        @InvocableVariable public String outcome;
        @InvocableVariable public String message;
        @InvocableVariable public String proposalId;
    }

    @InvocableMethod(label='AI Tool: Propose Renewal' description='Proposes a renewal Opportunity for a Contract. The person must confirm it.')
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
        List<Id> ids = new List<Id>();
        String reason;
        try {
            AiToolGateway.Decision decision = AiToolGateway.authorize(TOOL);
            if (!decision.allowed) {
                deny(res, decision.reason);
            } else {
                propose(req, res, ids);
            }
        } catch (Exception e) {
            res.outcome = 'Error';
            res.message = 'The tool call failed';
            reason = e.getTypeName() + ': ' + e.getMessage();
        }
        if (res.outcome == 'Denied' || res.outcome == 'Error') {
            reason = reason == null ? res.message : reason;
        }
        AiAudit.log(TOOL, res.outcome, reason, ids, res.proposalId == null ? 0 : 1, System.currentTimeMillis() - started, inputJson);
        return res;
    }

    private static void propose(Request req, Response res, List<Id> ids) {
        Id contractId = parseId(req.contractId);
        if (contractId == null || String.isBlank(req.reason) || req.reason.length() > 255) {
            res.outcome = 'Error';
            res.message = 'contractId and reason are required. Reason is 255 characters at most.';
            return;
        }
        List<Contract> rows = [SELECT Id, Status, EndDate FROM Contract WHERE Id = :contractId WITH USER_MODE LIMIT 1];
        if (rows.isEmpty()) {
            deny(res, 'Contract not found');
            return;
        }
        ids.add(contractId);
        Contract c = rows[0];
        if (c.Status != 'Activated') {
            deny(res, 'The Contract is not Activated');
        } else if (c.EndDate == null || c.EndDate > Date.today().addDays(WINDOW_DAYS)) {
            deny(res, 'The Contract does not end within ' + WINDOW_DAYS + ' days');
        } else if (renewalExists(contractId)) {
            deny(res, 'A renewal is already proposed or created for this Contract');
        } else {
            AI_Action_Proposal__c p = new AI_Action_Proposal__c(Type__c = 'Renewal', Target_Id__c = contractId, Reason__c = req.reason);
            Database.insert(p, AccessLevel.USER_MODE);
            res.outcome = 'Allowed';
            res.proposalId = p.Id;
            res.message = 'Renewal proposal created. The person must confirm it before anything is created.';
        }
    }

    /** Pending proposals of the same person and renewal Opportunities the person can see. */
    private static Boolean renewalExists(Id contractId) {
        String target = String.valueOf(contractId);
        Integer pending = [SELECT COUNT() FROM AI_Action_Proposal__c WHERE Type__c = 'Renewal' AND Status__c = 'Pending' AND Target_Id__c = :target WITH USER_MODE];
        Integer opps = [SELECT COUNT() FROM Opportunity WHERE Renewal_Of__c = :contractId WITH USER_MODE];
        return pending > 0 || opps > 0;
    }

    private static void deny(Response res, String message) {
        res.outcome = 'Denied';
        res.message = message;
    }

    private static Id parseId(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        try {
            Id parsed = Id.valueOf(value.trim());
            return parsed.getSObjectType() == Contract.SObjectType ? parsed : null;
        } catch (StringException e) {
            return null;
        }
    }
}
