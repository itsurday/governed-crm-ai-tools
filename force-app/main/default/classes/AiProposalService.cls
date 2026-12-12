/**
 * Confirm or reject an AI proposal. This is the only place a proposal changes data.
 * Runs with sharing; every DML runs in user mode, so the person's own access decides.
 * Each confirm and reject writes one audit row through AiAudit.
 */
public with sharing class AiProposalService {
    public class Result {
        @AuraEnabled public String status;
        @AuraEnabled public String message;
        public Result(String status, String message) {
            this.status = status;
            this.message = message;
        }
    }

    private static final Integer MAX_LIST = 50;

    @AuraEnabled(cacheable=true)
    public static List<AI_Action_Proposal__c> listMyPending(Id recordId) {
        Id me = UserInfo.getUserId();
        String target = recordId == null ? null : String.valueOf(recordId);
        String soql = 'SELECT Id, Name, Type__c, Target_Id__c, Field__c, Old_Value__c, New_Value__c, Reason__c, Status__c, Expires_At__c, CreatedDate'
            + ' FROM AI_Action_Proposal__c WHERE OwnerId = :me AND Status__c = \'Pending\''
            + (target == null ? '' : ' AND Target_Id__c = :target')
            + ' ORDER BY CreatedDate DESC LIMIT :maxList';
        return Database.queryWithBinds(soql, new Map<String, Object>{ 'me' => me, 'target' => target, 'maxList' => MAX_LIST }, AccessLevel.USER_MODE);
    }

    @AuraEnabled
    public static Result confirm(Id proposalId) {
        Long started = System.currentTimeMillis();
        Result res;
        AI_Action_Proposal__c p;
        try {
            p = load(proposalId);
            res = p == null ? new Result('NotFound', 'Proposal not found') : decide(p);
        } catch (Exception e) {
            res = new Result('Failed', e.getMessage());
        }
        audit('confirm_proposal', proposalId, res, started);
        return res;
    }

    @AuraEnabled
    public static Result reject(Id proposalId) {
        Long started = System.currentTimeMillis();
        Result res;
        try {
            AI_Action_Proposal__c p = load(proposalId);
            if (p == null) {
                res = new Result('NotFound', 'Proposal not found');
            } else if (p.Status__c != 'Pending') {
                res = new Result(p.Status__c, 'The proposal is no longer Pending');
            } else if (!mayDecide(p)) {
                res = new Result('Denied', 'You may not decide this proposal');
            } else {
                finish(p, 'Rejected', null);
                res = new Result('Rejected', 'Proposal rejected. Nothing was changed.');
            }
        } catch (Exception e) {
            res = new Result('Failed', e.getMessage());
        }
        audit('reject_proposal', proposalId, res, started);
        return res;
    }

    /** True when the running user may edit the record (Contract and other objects included). */
    public static Boolean hasEditAccess(Id recordId) {
        // UserRecordAccess is a read-only system object that reports access; it has no CRUD/FLS to enforce.
        List<UserRecordAccess> rows = [ // NOPMD
            SELECT RecordId, HasEditAccess FROM UserRecordAccess WHERE UserId = :UserInfo.getUserId() AND RecordId = :recordId
        ];
        return !rows.isEmpty() && rows[0].HasEditAccess;
    }

    private static AI_Action_Proposal__c load(Id proposalId) {
        List<AI_Action_Proposal__c> rows = [
            SELECT Id, OwnerId, Type__c, Target_Id__c, Field__c, New_Value__c, Target_Last_Modified__c, Status__c, Expires_At__c
            FROM AI_Action_Proposal__c WHERE Id = :proposalId WITH USER_MODE LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    private static Boolean mayDecide(AI_Action_Proposal__c p) {
        return p.OwnerId == UserInfo.getUserId() || hasEditAccess(Id.valueOf(p.Target_Id__c));
    }

    private static Result decide(AI_Action_Proposal__c p) {
        if (p.Status__c != 'Pending') {
            return new Result(p.Status__c, 'The proposal is no longer Pending');
        }
        if (p.Expires_At__c != null && p.Expires_At__c < System.now()) {
            finish(p, 'Expired', null);
            return new Result('Expired', 'The proposal expired. Ask for a new one.');
        }
        if (!mayDecide(p)) {
            return new Result('Denied', 'You may not decide this proposal');
        }
        return p.Type__c == 'Renewal' ? applyRenewal(p) : applyFieldUpdate(p);
    }

    private static Result applyFieldUpdate(AI_Action_Proposal__c p) {
        Id targetId = Id.valueOf(p.Target_Id__c);
        List<SObject> current = Database.queryWithBinds(
            'SELECT Id, LastModifiedDate FROM ' + String.valueOf(targetId.getSObjectType()) + ' WHERE Id = :targetId',
            new Map<String, Object>{ 'targetId' => targetId }, AccessLevel.USER_MODE
        );
        if (current.isEmpty()) {
            return fail(p, 'The record is not visible or no longer exists');
        }
        if ((Datetime) current[0].get('LastModifiedDate') != p.Target_Last_Modified__c) {
            finish(p, 'Stale', 'The record changed after the proposal was made');
            return new Result('Stale', 'The record changed after the proposal was made. Nothing was changed.');
        }
        SObject rec = targetId.getSObjectType().newSObject(targetId);
        try {
            rec.put(p.Field__c, convert(targetId.getSObjectType(), p.Field__c, p.New_Value__c));
        } catch (Exception e) {
            return fail(p, 'Invalid value: ' + e.getMessage());
        }
        Database.SaveResult sr = Database.update(rec, false, AccessLevel.USER_MODE);
        if (!sr.isSuccess()) {
            return fail(p, sr.getErrors()[0].getMessage());
        }
        finish(p, 'Applied', null);
        return new Result('Applied', 'The change was applied.');
    }

    private static Result applyRenewal(AI_Action_Proposal__c p) {
        Id contractId = Id.valueOf(p.Target_Id__c);
        List<Contract> contracts = [SELECT Id FROM Contract WHERE Id = :contractId WITH USER_MODE LIMIT 1];
        if (contracts.isEmpty()) {
            return fail(p, 'The Contract is not visible or no longer exists');
        }
        if ([SELECT COUNT() FROM Opportunity WHERE Renewal_Of__c = :contractId WITH USER_MODE] > 0) {
            return fail(p, 'A renewal Opportunity already exists for this Contract');
        }
        try {
            Flow.Interview flowRun = Flow.Interview.createInterview('AI_Create_Renewal', new Map<String, Object>{ 'contractId' => String.valueOf(contractId) });
            flowRun.start();
            String oppId = (String) flowRun.getVariableValue('opportunityId');
            if (String.isBlank(oppId)) {
                return fail(p, 'The renewal Opportunity was not created');
            }
            finish(p, 'Applied', null);
            return new Result('Applied', 'The renewal Opportunity was created: ' + oppId);
        } catch (Exception e) {
            return fail(p, e.getMessage());
        }
    }

    private static Object convert(Schema.SObjectType type, String field, String value) {
        Schema.DescribeFieldResult d = type.getDescribe().fields.getMap().get(field).getDescribe();
        if (value == null) {
            return null;
        }
        switch on d.getType() {
            when DATE { return Date.valueOf(value); }
            when DATETIME { return (Datetime) JSON.deserialize('"' + value + '"', Datetime.class); }
            when DOUBLE, CURRENCY, PERCENT { return Decimal.valueOf(value); }
            when INTEGER { return Integer.valueOf(value); }
            when BOOLEAN { return Boolean.valueOf(value); }
            when else { return value; }
        }
    }

    private static Result fail(AI_Action_Proposal__c p, String message) {
        finish(p, 'Failed', message);
        return new Result('Failed', message);
    }

    private static void finish(AI_Action_Proposal__c p, String status, String message) {
        AI_Action_Proposal__c upd = new AI_Action_Proposal__c(Id = p.Id, Status__c = status, Failure_Message__c = message == null ? null : message.left(255));
        if (status == 'Applied' || status == 'Rejected') {
            upd.Decided_By__c = UserInfo.getUserId();
            upd.Decided_At__c = System.now();
        }
        Database.update(upd, AccessLevel.USER_MODE);
    }

    private static void audit(String tool, Id proposalId, Result res, Long started) {
        String outcome = res.status == 'Applied' || res.status == 'Rejected' ? 'Allowed' : (res.status == 'Failed' ? 'Error' : 'Denied');
        String reason = outcome == 'Allowed' ? null : res.status + ': ' + res.message;
        AiAudit.log(tool, outcome, reason, proposalId == null ? null : new List<Id>{ proposalId }, 1, System.currentTimeMillis() - started, JSON.serialize(new Map<String, Object>{ 'proposalId' => proposalId }));
    }
}
