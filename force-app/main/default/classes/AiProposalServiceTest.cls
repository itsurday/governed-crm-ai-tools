/** Proves confirm and reject: the change happens only on confirm, and stale, expired or invalid changes are refused. */
@IsTest
private class AiProposalServiceTest {
    @TestSetup
    static void setup() {
        AiTestData.makeUsers();
    }

    private static Id propose(Id oppId, String field, String value) {
        AiTool_ProposeOpportunityUpdate.Request req = new AiTool_ProposeOpportunityUpdate.Request();
        req.opportunityId = oppId;
        req.field = field;
        req.newValue = value;
        req.reason = 'Customer confirmed by email';
        AiTool_ProposeOpportunityUpdate.Response res = AiTool_ProposeOpportunityUpdate.run(new List<AiTool_ProposeOpportunityUpdate.Request>{ req })[0];
        System.assertEquals('Allowed', res.outcome, res.message);
        return res.proposalId;
    }

    private static Opportunity stageOpp(User repA, Date closeDate) {
        Account acc = AiTestData.newAccount('Svc ' + closeDate, repA.Id);
        return AiTestData.newOpp(acc.Id, 'Line A', repA.Id, closeDate);
    }

    @IsTest
    static void confirmAppliesTheValue() {
        User repA = AiTestData.userByAlias('ptra');
        Opportunity opp = stageOpp(repA, Date.today().addDays(30));
        AiProposalService.Result res;
        Id proposalId;
        System.runAs(repA) {
            proposalId = propose(opp.Id, 'StageName', 'Qualification');
            System.assertEquals(1, AiProposalService.listMyPending(opp.Id).size());
            System.assertEquals(1, AiProposalService.listMyPending(null).size());
            res = AiProposalService.confirm(proposalId);
        }
        System.assertEquals('Applied', res.status, res.message);
        System.assertEquals('Qualification', [SELECT StageName FROM Opportunity WHERE Id = :opp.Id].StageName);
        AI_Action_Proposal__c p = [SELECT Status__c, Decided_By__c, Decided_At__c FROM AI_Action_Proposal__c WHERE Id = :proposalId];
        System.assertEquals('Applied', p.Status__c);
        System.assertEquals(repA.Id, p.Decided_By__c);
        System.assertNotEquals(null, p.Decided_At__c);
        System.assertEquals(1, [SELECT COUNT() FROM AI_Tool_Call__c WHERE Tool__c = 'confirm_proposal' AND Outcome__c = 'Allowed']);
        System.runAs(repA) {
            System.assertEquals(0, AiProposalService.listMyPending(null).size(), 'No longer Pending');
            System.assertEquals('Applied', AiProposalService.confirm(proposalId).status, 'A second confirm returns the final status');
        }
    }

    @IsTest
    static void confirmAppliesANumberAndADate() {
        User repA = AiTestData.userByAlias('ptra');
        Opportunity opp = stageOpp(repA, Date.today().addDays(30));
        System.runAs(repA) {
            System.assertEquals('Applied', AiProposalService.confirm(propose(opp.Id, 'Amount', '2500.50')).status);
            Opportunity changed = [SELECT Amount FROM Opportunity WHERE Id = :opp.Id];
            System.assertEquals(2500.50, changed.Amount);
            System.assertEquals('Applied', AiProposalService.confirm(propose(opp.Id, 'CloseDate', '2031-01-15')).status);
        }
        System.assertEquals(Date.newInstance(2031, 1, 15), [SELECT CloseDate FROM Opportunity WHERE Id = :opp.Id].CloseDate);
    }

    @IsTest
    static void opportunityEditedAfterTheProposalIsStale() {
        User repA = AiTestData.userByAlias('ptra');
        Opportunity opp = stageOpp(repA, Date.today().addDays(30));
        Id proposalId;
        System.runAs(repA) {
            proposalId = propose(opp.Id, 'StageName', 'Qualification');
        }
        // LastModifiedDate has second precision, so an edit in the same second is not visible.
        // The test moves the stored timestamp back: this is what an edit after the proposal looks like.
        AI_Action_Proposal__c p = new AI_Action_Proposal__c(Id = proposalId, Target_Last_Modified__c = System.now().addMinutes(-5));
        update p;
        AiProposalService.Result res;
        System.runAs(repA) {
            res = AiProposalService.confirm(proposalId);
        }
        System.assertEquals('Stale', res.status);
        System.assertEquals('Prospecting', [SELECT StageName FROM Opportunity WHERE Id = :opp.Id].StageName);
        System.assertEquals('Stale', [SELECT Status__c FROM AI_Action_Proposal__c WHERE Id = :proposalId].Status__c);
    }

    @IsTest
    static void stageChangeWithPastCloseDateFailsWithTheValidationMessage() {
        User repA = AiTestData.userByAlias('ptra');
        Opportunity opp = stageOpp(repA, Date.today().addDays(-3));
        Id proposalId;
        AiProposalService.Result res;
        System.runAs(repA) {
            proposalId = propose(opp.Id, 'StageName', 'Qualification');
            res = AiProposalService.confirm(proposalId);
        }
        System.assertEquals('Failed', res.status);
        System.assert(res.message.contains('Close Date cannot be in the past'), res.message);
        AI_Action_Proposal__c p = [SELECT Status__c, Failure_Message__c FROM AI_Action_Proposal__c WHERE Id = :proposalId];
        System.assertEquals('Failed', p.Status__c);
        System.assert(p.Failure_Message__c.contains('Close Date cannot be in the past'));
        System.assertEquals('Prospecting', [SELECT StageName FROM Opportunity WHERE Id = :opp.Id].StageName);
        System.assertEquals(1, [SELECT COUNT() FROM AI_Tool_Call__c WHERE Tool__c = 'confirm_proposal' AND Outcome__c = 'Error']);
    }

    @IsTest
    static void invalidValueFails() {
        User repA = AiTestData.userByAlias('ptra');
        Opportunity opp = stageOpp(repA, Date.today().addDays(30));
        AiProposalService.Result res;
        System.runAs(repA) {
            res = AiProposalService.confirm(propose(opp.Id, 'Amount', 'a lot'));
        }
        System.assertEquals('Failed', res.status);
    }

    @IsTest
    static void expiredProposalIsExpired() {
        User repA = AiTestData.userByAlias('ptra');
        Opportunity opp = stageOpp(repA, Date.today().addDays(30));
        Id proposalId;
        System.runAs(repA) {
            proposalId = propose(opp.Id, 'StageName', 'Qualification');
        }
        update new AI_Action_Proposal__c(Id = proposalId, Expires_At__c = System.now().addHours(-1));
        AiProposalService.Result res;
        System.runAs(repA) {
            res = AiProposalService.confirm(proposalId);
        }
        System.assertEquals('Expired', res.status);
        System.assertEquals('Prospecting', [SELECT StageName FROM Opportunity WHERE Id = :opp.Id].StageName);
        System.assertEquals('Expired', [SELECT Status__c FROM AI_Action_Proposal__c WHERE Id = :proposalId].Status__c);
    }

    @IsTest
    static void rejectSetsRejectedAndChangesNothing() {
        User repA = AiTestData.userByAlias('ptra');
        Opportunity opp = stageOpp(repA, Date.today().addDays(30));
        Id proposalId;
        AiProposalService.Result res;
        System.runAs(repA) {
            proposalId = propose(opp.Id, 'StageName', 'Qualification');
            res = AiProposalService.reject(proposalId);
        }
        System.assertEquals('Rejected', res.status);
        System.assertEquals('Prospecting', [SELECT StageName FROM Opportunity WHERE Id = :opp.Id].StageName);
        System.assertEquals('Rejected', [SELECT Status__c FROM AI_Action_Proposal__c WHERE Id = :proposalId].Status__c);
        System.assertEquals(1, [SELECT COUNT() FROM AI_Tool_Call__c WHERE Tool__c = 'reject_proposal' AND Outcome__c = 'Allowed']);
        System.runAs(repA) {
            System.assertEquals('Rejected', AiProposalService.reject(proposalId).status, 'Already decided');
        }
    }

    @IsTest
    static void anotherUserCannotSeeOrConfirmTheProposal() {
        User repA = AiTestData.userByAlias('ptra');
        User repB = AiTestData.userByAlias('ptrb');
        Opportunity opp = stageOpp(repA, Date.today().addDays(30));
        Id proposalId;
        System.runAs(repA) {
            proposalId = propose(opp.Id, 'StageName', 'Qualification');
        }
        AiProposalService.Result res;
        System.runAs(repB) {
            res = AiProposalService.confirm(proposalId);
            System.assertEquals(0, AiProposalService.listMyPending(null).size());
        }
        System.assertEquals('NotFound', res.status);
        System.assertEquals('Prospecting', [SELECT StageName FROM Opportunity WHERE Id = :opp.Id].StageName);
    }

    @IsTest
    static void confirmedRenewalCreatesTheOpportunity() {
        User repA = AiTestData.userByAlias('ptra');
        Account acc = AiTestData.newAccount('Renew Svc', repA.Id);
        Contract c = AiTestData.newContract(acc.Id, 'Line A', repA.Id, 60);
        AiTool_ProposeRenewal.Request req = new AiTool_ProposeRenewal.Request();
        req.contractId = c.Id;
        req.reason = 'Contract ends soon';
        AiProposalService.Result res;
        System.runAs(repA) {
            AiTool_ProposeRenewal.Response proposed = AiTool_ProposeRenewal.run(new List<AiTool_ProposeRenewal.Request>{ req })[0];
            System.assertEquals('Allowed', proposed.outcome, proposed.message);
            System.assertEquals(0, [SELECT COUNT() FROM Opportunity WHERE Renewal_Of__c = :c.Id], 'Proposing creates nothing');
            res = AiProposalService.confirm(proposed.proposalId);
        }
        System.assertEquals('Applied', res.status, res.message);
        List<Opportunity> renewals = [SELECT Name, AccountId, Product_Line__c, RecordTypeId, StageName, CloseDate FROM Opportunity WHERE Renewal_Of__c = :c.Id];
        System.assertEquals(1, renewals.size());
        System.assertEquals(acc.Id, renewals[0].AccountId);
        System.assertEquals('Line A', renewals[0].Product_Line__c);
        System.assertEquals(AiTestData.recordType('Line A'), renewals[0].RecordTypeId);
        System.assertEquals('Prospecting', renewals[0].StageName);
        System.assertEquals(c.EndDate, renewals[0].CloseDate);
        System.assertEquals('Renew Svc renewal ' + c.EndDate.year(), renewals[0].Name);
    }

    @IsTest
    static void unknownProposalIsNotFound() {
        User repA = AiTestData.userByAlias('ptra');
        System.runAs(repA) {
            System.assertEquals('NotFound', AiProposalService.confirm(null).status);
            System.assertEquals('NotFound', AiProposalService.reject(null).status);
            Account notAProposal = AiTestData.newAccount('Wrong type', repA.Id);
            System.assertEquals('NotFound', AiProposalService.confirm(notAProposal.Id).status, 'An Id of another object is not a proposal');
            System.assertEquals('NotFound', AiProposalService.reject(notAProposal.Id).status);
        }
    }

    @IsTest
    static void renewalFailsWhenARenewalOpportunityAppearedMeanwhile() {
        User repA = AiTestData.userByAlias('ptra');
        Account acc = AiTestData.newAccount('Renew Race', repA.Id);
        Contract c = AiTestData.newContract(acc.Id, 'Line A', repA.Id, 60);
        AiTool_ProposeRenewal.Request req = new AiTool_ProposeRenewal.Request();
        req.contractId = c.Id;
        req.reason = 'Contract ends soon';
        Id proposalId;
        System.runAs(repA) {
            proposalId = AiTool_ProposeRenewal.run(new List<AiTool_ProposeRenewal.Request>{ req })[0].proposalId;
        }
        Opportunity renewal = AiTestData.newOpp(acc.Id, 'Line A', repA.Id, Date.today().addDays(60));
        renewal.Renewal_Of__c = c.Id;
        update renewal;
        AiProposalService.Result res;
        System.runAs(repA) {
            res = AiProposalService.confirm(proposalId);
        }
        System.assertEquals('Failed', res.status);
        System.assertEquals(1, [SELECT COUNT() FROM Opportunity WHERE Renewal_Of__c = :c.Id], 'No second renewal');
    }

    @IsTest
    static void brokenProposalFailsWithoutACrash() {
        User repA = AiTestData.userByAlias('ptra');
        AiProposalService.Result res;
        System.runAs(repA) {
            AI_Action_Proposal__c broken = new AI_Action_Proposal__c(Type__c = 'Field Update', Reason__c = 'No target');
            insert broken;
            res = AiProposalService.confirm(broken.Id);
        }
        System.assertEquals('Failed', res.status);
        System.assertEquals(1, [SELECT COUNT() FROM AI_Tool_Call__c WHERE Tool__c = 'confirm_proposal' AND Outcome__c = 'Error']);
    }
}
