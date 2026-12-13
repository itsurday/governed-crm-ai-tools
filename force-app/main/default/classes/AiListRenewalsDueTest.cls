/** Proves list_renewals_due: window, Line A/B visibility, range check, permission, switch and audit. */
@IsTest
private class AiListRenewalsDueTest {
    @TestSetup
    static void setup() {
        AiTestData.makeUsers();
    }

    private static AiTool_ListRenewalsDue.Response call(Integer daysAhead) {
        AiTool_ListRenewalsDue.Request req = new AiTool_ListRenewalsDue.Request();
        req.daysAhead = daysAhead;
        return AiTool_ListRenewalsDue.run(new List<AiTool_ListRenewalsDue.Request>{ req })[0];
    }

    private static Set<Id> returnedIds(AiTool_ListRenewalsDue.Response res) {
        Set<Id> ids = new Set<Id>();
        if (res.resultJson != null) {
            for (Object o : (List<Object>) JSON.deserializeUntyped(res.resultJson)) {
                ids.add((Id) ((Map<String, Object>) o).get('Id'));
            }
        }
        return ids;
    }

    @IsTest
    static void repsSeeOnlyTheirLineInsideTheWindow() {
        User repA = AiTestData.userByAlias('ptra');
        User repB = AiTestData.userByAlias('ptrb');
        Account acc = AiTestData.newAccount('Renewal Shared Co', repA.Id);
        Contract a = AiTestData.newContract(acc.Id, 'Line A', repA.Id, 30);
        Contract b = AiTestData.newContract(acc.Id, 'Line B', repB.Id, 40);
        Contract far = AiTestData.newContract(acc.Id, 'Line A', repA.Id, 200);
        System.runAs(repA) {
            AiTool_ListRenewalsDue.Response res = call(null);
            System.assertEquals('Allowed', res.outcome);
            Set<Id> ids = returnedIds(res);
            System.assert(ids.contains(a.Id), 'Line A contract in window');
            System.assert(!ids.contains(b.Id), 'Line B contract hidden');
            System.assert(!ids.contains(far.Id), 'outside the default 120 days');
            System.assert(!res.resultJson.contains('Description'));
        }
        System.runAs(repB) {
            Set<Id> ids = returnedIds(call(120));
            System.assert(ids.contains(b.Id));
            System.assert(!ids.contains(a.Id));
        }
        System.runAs(repA) {
            System.assert(returnedIds(call(365)).contains(far.Id), 'a wider window includes it');
            System.assert(!returnedIds(call(10)).contains(a.Id), 'a narrower window excludes it');
        }
    }

    @IsTest
    static void outOfRangeIsDenied() {
        System.runAs(AiTestData.userByAlias('ptra')) {
            for (Integer d : new List<Integer>{ 0, 400, -5 }) {
                AiTool_ListRenewalsDue.Response res = call(d);
                System.assertEquals('Denied', res.outcome);
                System.assert(res.message.contains('between 1 and 365'));
            }
        }
        List<AI_Tool_Call__c> rows = [SELECT Outcome__c, Denial_Reason__c FROM AI_Tool_Call__c];
        System.assertEquals(3, rows.size());
        System.assertNotEquals(null, rows[0].Denial_Reason__c);
    }

    @IsTest
    static void userWithoutPermissionIsDenied() {
        User u = AiTestData.userByAlias('ptro');
        System.runAs(new User(Id = UserInfo.getUserId())) {
            delete [SELECT Id FROM PermissionSetAssignment WHERE AssigneeId = :u.Id AND PermissionSet.Name = 'AI_Tools_User'];
        }
        System.runAs(u) {
            System.assertEquals('Denied', call(30).outcome);
        }
        System.assertEquals(1, [SELECT COUNT() FROM AI_Tool_Call__c WHERE Outcome__c = 'Denied']);
    }

    @IsTest
    static void disabledToolIsDenied() {
        AI_Tool__mdt off = new AI_Tool__mdt(Tool_Name__c = 'list_renewals_due', Enabled__c = false, Kind__c = 'Read', Max_Rows__c = 20);
        AiToolGateway.toolOverride = new Map<String, AI_Tool__mdt>{ 'list_renewals_due' => off };
        System.runAs(AiTestData.userByAlias('ptra')) {
            AiTool_ListRenewalsDue.Response res = call(30);
            System.assertEquals('Denied', res.outcome);
            System.assertEquals('Tool is disabled', res.message);
        }
        System.assertEquals(1, [SELECT COUNT() FROM AI_Tool_Call__c WHERE Tool__c = 'list_renewals_due']);
    }

    @IsTest
    static void rowCapAndAuditRow() {
        User repA = AiTestData.userByAlias('ptra');
        Account acc = AiTestData.newAccount('Renewal Cap Co', repA.Id);
        AiTestData.newContract(acc.Id, 'Line A', repA.Id, 10);
        AiTestData.newContract(acc.Id, 'Line A', repA.Id, 20);
        AI_Tool__mdt one = new AI_Tool__mdt(Tool_Name__c = 'list_renewals_due', Enabled__c = true, Kind__c = 'Read', Max_Rows__c = 1);
        AiToolGateway.toolOverride = new Map<String, AI_Tool__mdt>{ 'list_renewals_due' => one };
        System.runAs(repA) {
            AiTool_ListRenewalsDue.Response res = call(30);
            System.assertEquals(1, res.rowCount);
        }
        List<AI_Tool_Call__c> rows = [SELECT Outcome__c, Row_Count__c, Called_By__c FROM AI_Tool_Call__c];
        System.assertEquals(1, rows.size());
        System.assertEquals('Allowed', rows[0].Outcome__c);
        System.assertEquals(repA.Id, rows[0].Called_By__c);
    }

    @IsTest
    static void failingQueryIsReportedAsErrorWithoutDetails() {
        AI_Tool__mdt bad = new AI_Tool__mdt(Tool_Name__c = 'list_renewals_due', Enabled__c = true, Kind__c = 'Read', Max_Rows__c = -1);
        AiToolGateway.toolOverride = new Map<String, AI_Tool__mdt>{ 'list_renewals_due' => bad };
        System.runAs(AiTestData.userByAlias('ptra')) {
            AiTool_ListRenewalsDue.Response res = call(30);
            System.assertEquals('Error', res.outcome);
            System.assertEquals('The tool call failed', res.message);
        }
        System.assertEquals('Error', [SELECT Outcome__c FROM AI_Tool_Call__c].Outcome__c);
    }

    @IsTest
    static void managerSeesRepContracts() {
        User repA = AiTestData.userByAlias('ptra');
        Account acc = AiTestData.newAccount('Renewal Manager Co', repA.Id);
        Contract a = AiTestData.newContract(acc.Id, 'Line A', repA.Id, 30);
        User mgr;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Id roleId = [SELECT Id FROM UserRole WHERE DeveloperName = 'Line_A_Manager' LIMIT 1].Id;
            Id profileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id;
            mgr = new User(
                Alias = 'ptrm', LastName = 'ptrm', Email = 'ptrm@proposal-test.example.com',
                Username = 'ptrm.' + UserInfo.getOrganizationId() + '@proposal-test.example.com',
                ProfileId = profileId, UserRoleId = roleId,
                TimeZoneSidKey = 'Europe/Berlin', LocaleSidKey = 'en_GB', EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US'
            );
            insert mgr;
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (PermissionSet ps : [SELECT Id FROM PermissionSet WHERE Name IN ('Sales_Manager', 'AI_Tools_User')]) {
                assignments.add(new PermissionSetAssignment(AssigneeId = mgr.Id, PermissionSetId = ps.Id));
            }
            insert assignments;
        }
        System.runAs(mgr) {
            System.assert(returnedIds(call(120)).contains(a.Id), 'the manager reads the rep contract');
        }
    }
}
