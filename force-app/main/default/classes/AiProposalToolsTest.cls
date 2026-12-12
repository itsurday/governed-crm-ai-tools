/** Proves the two propose tools: they only create proposals, and they refuse what the person may not do. */
@IsTest
private class AiProposalToolsTest {
    @TestSetup
    static void setup() {
        AiTestData.makeUsers();
    }

    private static AiTool_ProposeOpportunityUpdate.Response propose(String oppId, String field, String value) {
        AiTool_ProposeOpportunityUpdate.Request req = new AiTool_ProposeOpportunityUpdate.Request();
        req.opportunityId = oppId;
        req.field = field;
        req.newValue = value;
        req.reason = 'Customer confirmed by email';
        return AiTool_ProposeOpportunityUpdate.run(new List<AiTool_ProposeOpportunityUpdate.Request>{ req })[0];
    }

    private static AiTool_ProposeRenewal.Response renew(Id contractId) {
        AiTool_ProposeRenewal.Request req = new AiTool_ProposeRenewal.Request();
        req.contractId = contractId;
        req.reason = 'Contract ends soon';
        return AiTool_ProposeRenewal.run(new List<AiTool_ProposeRenewal.Request>{ req })[0];
    }

    @IsTest
    static void proposingDoesNotChangeTheOpportunity() {
        User repA = AiTestData.userByAlias('ptra');
        Account acc = AiTestData.newAccount('Propose A', repA.Id);
        Opportunity opp = AiTestData.newOpp(acc.Id, 'Line A', repA.Id, Date.today().addDays(30));
        AiTool_ProposeOpportunityUpdate.Response res;
        System.runAs(repA) {
            res = propose(opp.Id, 'StageName', 'Qualification');
        }
        System.assertEquals('Allowed', res.outcome, res.message);
        System.assertEquals('Prospecting', [SELECT StageName FROM Opportunity WHERE Id = :opp.Id].StageName);
        AI_Action_Proposal__c p = [SELECT Status__c, Type__c, Old_Value__c, New_Value__c, Target_Last_Modified__c, Expires_At__c FROM AI_Action_Proposal__c WHERE Id = :res.proposalId];
        System.assertEquals('Pending', p.Status__c, 'The expiry flow sets Pending');
        System.assertEquals('Prospecting', p.Old_Value__c);
        System.assertEquals('Qualification', p.New_Value__c);
        System.assert(p.Expires_At__c > System.now().addHours(23) && p.Expires_At__c < System.now().addHours(25), 'Expires in one day');
        System.assertEquals([SELECT LastModifiedDate FROM Opportunity WHERE Id = :opp.Id].LastModifiedDate, p.Target_Last_Modified__c);
        System.assertEquals(1, [SELECT COUNT() FROM AI_Tool_Call__c WHERE Tool__c = 'propose_opportunity_update' AND Outcome__c = 'Allowed']);
    }

    @IsTest
    static void fieldOutsideTheAllowlistIsDenied() {
        User repA = AiTestData.userByAlias('ptra');
        Account acc = AiTestData.newAccount('Propose B', repA.Id);
        Opportunity opp = AiTestData.newOpp(acc.Id, 'Line A', repA.Id, Date.today().addDays(30));
        AiTool_ProposeOpportunityUpdate.Response res;
        System.runAs(repA) {
            res = propose(opp.Id, 'Description', 'anything');
        }
        System.assertEquals('Denied', res.outcome);
        System.assertEquals(null, res.proposalId);
        System.assertEquals(0, [SELECT COUNT() FROM AI_Action_Proposal__c]);
    }

    @IsTest
    static void userWithoutEditAccessIsDenied() {
        User repA = AiTestData.userByAlias('ptra');
        User readOnly = AiTestData.userByAlias('ptro');
        Account acc = AiTestData.newAccount('Propose C', repA.Id);
        Opportunity opp = AiTestData.newOpp(acc.Id, 'Line A', repA.Id, Date.today().addDays(30));
        insert new OpportunityShare(OpportunityId = opp.Id, UserOrGroupId = readOnly.Id, OpportunityAccessLevel = 'Read', RowCause = 'Manual');
        AiTool_ProposeOpportunityUpdate.Response res;
        System.runAs(readOnly) {
            res = propose(opp.Id, 'StageName', 'Qualification');
        }
        System.assertEquals('Denied', res.outcome);
        System.assert(res.message.contains('edit access'), res.message);
        System.assertEquals(0, [SELECT COUNT() FROM AI_Action_Proposal__c]);
    }

    @IsTest
    static void opportunityOfAnotherLineIsDenied() {
        User repA = AiTestData.userByAlias('ptra');
        User repB = AiTestData.userByAlias('ptrb');
        Account acc = AiTestData.newAccount('Propose D', repA.Id);
        Opportunity opp = AiTestData.newOpp(acc.Id, 'Line A', repA.Id, Date.today().addDays(30));
        AiTool_ProposeOpportunityUpdate.Response res;
        System.runAs(repB) {
            res = propose(opp.Id, 'StageName', 'Qualification');
        }
        System.assertEquals('Denied', res.outcome);
    }

    @IsTest
    static void invalidInputIsAnError() {
        User repA = AiTestData.userByAlias('ptra');
        AiTool_ProposeOpportunityUpdate.Response res;
        System.runAs(repA) {
            res = propose('not an id', 'StageName', 'Qualification');
        }
        System.assertEquals('Error', res.outcome);
    }

    @IsTest
    static void renewalForContractEndingLaterThan120DaysIsDenied() {
        User repA = AiTestData.userByAlias('ptra');
        Account acc = AiTestData.newAccount('Renew A', repA.Id);
        Contract c = AiTestData.newContract(acc.Id, 'Line A', repA.Id, 200);
        AiTool_ProposeRenewal.Response res;
        System.runAs(repA) {
            res = renew(c.Id);
        }
        System.assertEquals('Denied', res.outcome);
        System.assert(res.message.contains('120'), res.message);
    }

    @IsTest
    static void secondRenewalForTheSameContractIsDenied() {
        User repA = AiTestData.userByAlias('ptra');
        Account acc = AiTestData.newAccount('Renew B', repA.Id);
        Contract c = AiTestData.newContract(acc.Id, 'Line A', repA.Id, 60);
        AiTool_ProposeRenewal.Response first;
        AiTool_ProposeRenewal.Response second;
        System.runAs(repA) {
            first = renew(c.Id);
            second = renew(c.Id);
        }
        System.assertEquals('Allowed', first.outcome, first.message);
        System.assertEquals('Denied', second.outcome);
        System.assertEquals(1, [SELECT COUNT() FROM AI_Action_Proposal__c WHERE Type__c = 'Renewal']);
    }

    @IsTest
    static void renewalForContractWithExistingRenewalOpportunityIsDenied() {
        User repA = AiTestData.userByAlias('ptra');
        Account acc = AiTestData.newAccount('Renew C', repA.Id);
        Contract c = AiTestData.newContract(acc.Id, 'Line A', repA.Id, 60);
        Opportunity renewal = AiTestData.newOpp(acc.Id, 'Line A', repA.Id, Date.today().addDays(60));
        renewal.Renewal_Of__c = c.Id;
        update renewal;
        AiTool_ProposeRenewal.Response res;
        System.runAs(repA) {
            res = renew(c.Id);
        }
        System.assertEquals('Denied', res.outcome);
    }

    @IsTest
    static void repOfAnotherLineProposingRenewalIsDenied() {
        User repA = AiTestData.userByAlias('ptra');
        User repB = AiTestData.userByAlias('ptrb');
        Account acc = AiTestData.newAccount('Renew D', repA.Id);
        Contract c = AiTestData.newContract(acc.Id, 'Line A', repA.Id, 60);
        AiTool_ProposeRenewal.Response res;
        System.runAs(repB) {
            res = renew(c.Id);
        }
        System.assertEquals('Denied', res.outcome);
        System.assertEquals(0, [SELECT COUNT() FROM AI_Action_Proposal__c]);
    }

    @IsTest
    static void disabledToolsAreDenied() {
        AiToolGateway.toolOverride = new Map<String, AI_Tool__mdt>{
            'propose_opportunity_update' => new AI_Tool__mdt(Tool_Name__c = 'propose_opportunity_update', Enabled__c = false, Kind__c = 'Propose', Max_Rows__c = 1),
            'propose_renewal' => new AI_Tool__mdt(Tool_Name__c = 'propose_renewal', Enabled__c = false, Kind__c = 'Propose', Max_Rows__c = 1)
        };
        User repA = AiTestData.userByAlias('ptra');
        Account acc = AiTestData.newAccount('Off', repA.Id);
        Opportunity opp = AiTestData.newOpp(acc.Id, 'Line A', repA.Id, Date.today().addDays(30));
        Contract c = AiTestData.newContract(acc.Id, 'Line A', repA.Id, 60);
        System.runAs(repA) {
            System.assertEquals('Tool is disabled', propose(opp.Id, 'StageName', 'Qualification').message);
            System.assertEquals('Tool is disabled', renew(c.Id).message);
        }
        System.assertEquals(0, [SELECT COUNT() FROM AI_Action_Proposal__c]);
    }

    @IsTest
    static void missingOpportunityAndDraftContractAreDenied() {
        User repA = AiTestData.userByAlias('ptra');
        Account acc = AiTestData.newAccount('Missing', repA.Id);
        Opportunity opp = AiTestData.newOpp(acc.Id, 'Line A', repA.Id, Date.today().addDays(30));
        Id gone = opp.Id;
        delete opp;
        Contract draft = new Contract(AccountId = acc.Id, Status = 'Draft', ContractTerm = 12, Product_Line__c = 'Line A', OwnerId = repA.Id, StartDate = Date.today().addMonths(-11));
        insert draft;
        System.runAs(repA) {
            System.assertEquals('Denied', propose(gone, 'StageName', 'Qualification').outcome);
            AiTool_ProposeRenewal.Response res = renew(draft.Id);
            System.assertEquals('Denied', res.outcome);
            System.assert(res.message.contains('Activated'), res.message);
            System.assertEquals('Error', renew('001000000000000AAA').outcome, 'Not a Contract Id');
        }
    }

    @IsTest
    static void emptyRequestIsAnErrorNotACrash() {
        System.runAs(AiTestData.userByAlias('ptra')) {
            System.assertEquals('Error', AiTool_ProposeOpportunityUpdate.run(new List<AiTool_ProposeOpportunityUpdate.Request>{ null })[0].outcome);
            System.assertEquals('Error', AiTool_ProposeRenewal.run(new List<AiTool_ProposeRenewal.Request>{ null })[0].outcome);
        }
    }
}
