/** Proves the nightly expiry Flow: only Pending proposals past their expiry change, to Expired. */
@IsTest
private class AiExpireProposalsFlowTest {
    private static Id makeProposal(String status, Datetime expiresAt) {
        AI_Action_Proposal__c p = new AI_Action_Proposal__c(Type__c = 'Field Update', Field__c = 'StageName', New_Value__c = 'Qualification');
        insert p;
        // The create Flow forces Pending and now + 1 day, so set the test values with an update.
        p.Status__c = status;
        p.Expires_At__c = expiresAt;
        update p;
        return p.Id;
    }

    @IsTest
    static void expiresOnlyPendingProposalsPastExpiry() {
        Id pendingExpired = makeProposal('Pending', System.now().addHours(-2));
        Id pendingLive = makeProposal('Pending', System.now().addHours(5));
        Id appliedExpired = makeProposal('Applied', System.now().addHours(-2));

        Test.startTest();
        Flow.Interview.AI_Expire_Old_Proposals interview = new Flow.Interview.AI_Expire_Old_Proposals(new Map<String, Object>());
        interview.start();
        Test.stopTest();

        Map<Id, AI_Action_Proposal__c> byId = new Map<Id, AI_Action_Proposal__c>([
            SELECT Status__c, Decided_At__c FROM AI_Action_Proposal__c
        ]);
        System.assertEquals('Expired', byId.get(pendingExpired).Status__c);
        System.assertNotEquals(null, byId.get(pendingExpired).Decided_At__c, 'Decided At is set');
        System.assertEquals('Pending', byId.get(pendingLive).Status__c);
        System.assertEquals(null, byId.get(pendingLive).Decided_At__c);
        System.assertEquals('Applied', byId.get(appliedExpired).Status__c);
    }
}
