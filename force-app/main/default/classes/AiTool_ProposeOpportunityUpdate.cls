/**
 * Propose tool: propose_opportunity_update. It never changes the Opportunity.
 * It stores a Pending AI_Action_Proposal__c. The person confirms it later (AiProposalService.confirm).
 */
public with sharing class AiTool_ProposeOpportunityUpdate {
    private static final String TOOL = 'propose_opportunity_update';
    private static final Integer MAX_REASON = 255;

    public class Request {
        @InvocableVariable(label='Opportunity Id' required=true)
        public String opportunityId;
        @InvocableVariable(label='Field' required=true description='API name of the field to change, for example StageName')
        public String field;
        @InvocableVariable(label='New Value' required=true)
        public String newValue;
        @InvocableVariable(label='Reason' required=true description='Why the change is proposed. 255 characters at most.')
        public String reason;
    }

    public class Response {
        @InvocableVariable public String outcome;
        @InvocableVariable public String message;
        @InvocableVariable public String proposalId;
    }

    @InvocableMethod(label='AI Tool: Propose Opportunity Update' description='Proposes one field change on an Opportunity. The person must confirm it. Nothing changes now.')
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
        Id oppId = parseId(req.opportunityId);
        if (oppId == null || String.isBlank(req.field) || req.newValue == null || String.isBlank(req.reason) || req.reason.length() > MAX_REASON) {
            res.outcome = 'Error';
            res.message = 'opportunityId, field, newValue and reason are required. Reason is 255 characters at most.';
            return;
        }
        String field = req.field.trim();
        if (!AiToolGateway.allowedFields(TOOL, 'Opportunity').contains(field)) {
            deny(res, 'Field ' + field + ' is not allowed for this tool');
            return;
        }
        List<Opportunity> rows = Database.queryWithBinds(
            'SELECT Id, LastModifiedDate, ' + field + ' FROM Opportunity WHERE Id = :oppId LIMIT 1',
            new Map<String, Object>{ 'oppId' => oppId }, AccessLevel.USER_MODE
        );
        if (rows.isEmpty()) {
            deny(res, 'Opportunity not found');
            return;
        }
        ids.add(oppId);
        if (!AiProposalService.hasEditAccess(oppId)) {
            deny(res, 'You do not have edit access to this Opportunity');
            return;
        }
        Object oldValue = rows[0].get(field);
        AI_Action_Proposal__c p = new AI_Action_Proposal__c(
            Type__c = 'Field Update', Target_Id__c = oppId, Field__c = field,
            Old_Value__c = oldValue == null ? null : String.valueOf(oldValue).left(255),
            New_Value__c = req.newValue.left(255), Reason__c = req.reason,
            Target_Last_Modified__c = rows[0].LastModifiedDate
        );
        Database.insert(p, AccessLevel.USER_MODE);
        res.outcome = 'Allowed';
        res.proposalId = p.Id;
        res.message = 'Proposal created. The person must confirm it before anything changes.';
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
            return parsed.getSObjectType() == Opportunity.SObjectType ? parsed : null;
        } catch (StringException e) {
            return null;
        }
    }
}
