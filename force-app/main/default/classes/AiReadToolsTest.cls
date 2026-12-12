/** Proves the read tools: permission, switch, record visibility, allowlist, row cap, audit and FLS. */
@IsTest
private class AiReadToolsTest {
    @TestSetup
    static void makeUsers() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Map<String, Id> roles = new Map<String, Id>();
            for (UserRole r : [SELECT Id, DeveloperName FROM UserRole]) {
                roles.put(r.DeveloperName, r.Id);
            }
            Id profileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id;
            List<User> users = new List<User>{
                newUser('rta1', roles.get('Line_A_Rep'), profileId),
                newUser('rtb1', roles.get('Line_B_Rep'), profileId),
                newUser('rtno', roles.get('Line_A_Rep'), profileId),
                newUser('rtgrp', roles.get('Line_A_Rep'), profileId)
            };
            insert users;
            Map<String, Id> sets = new Map<String, Id>();
            for (PermissionSet ps : [SELECT Id, Name FROM PermissionSet WHERE Name IN ('Sales_Rep', 'AI_Tools_User')]) {
                sets.put(ps.Name, ps.Id);
            }
            Id groupId = [SELECT Id FROM PermissionSetGroup WHERE DeveloperName = 'Sales_Rep_AI' LIMIT 1].Id;
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (User u : users) {
                if (u.Alias == 'rtgrp') {
                    assignments.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetGroupId = groupId));
                    continue;
                }
                assignments.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = sets.get('Sales_Rep')));
                if (u.Alias != 'rtno') {
                    assignments.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = sets.get('AI_Tools_User')));
                }
            }
            insert assignments;
        }
    }

    private static User newUser(String alias, Id roleId, Id profileId) {
        return new User(
            Alias = alias, LastName = alias, Email = alias + '@readtools-test.example.com',
            Username = alias + '.' + UserInfo.getOrganizationId() + '@readtools-test.example.com',
            ProfileId = profileId, UserRoleId = roleId,
            TimeZoneSidKey = 'Europe/Berlin', LocaleSidKey = 'en_GB', EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US'
        );
    }

    private static User userByAlias(String alias) {
        return [SELECT Id FROM User WHERE Alias = :alias LIMIT 1];
    }

    private static Opportunity newOpp(String name, Id accountId, String line, Id ownerId) {
        Opportunity o = new Opportunity(
            Name = name, AccountId = accountId, Product_Line__c = line, OwnerId = ownerId,
            RecordTypeId = Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get(line.replace(' ', '_')).getRecordTypeId(),
            StageName = 'Prospecting', CloseDate = Date.today().addDays(30), Amount = 5000, NextStep = 'Call',
            Description = 'INTERNAL: do not send to a model'
        );
        insert o;
        return o;
    }

    private static AiTool_SearchAccounts.Response search(String query) {
        AiTool_SearchAccounts.Request req = new AiTool_SearchAccounts.Request();
        req.query = query;
        return AiTool_SearchAccounts.run(new List<AiTool_SearchAccounts.Request>{ req })[0];
    }

    private static AiTool_GetOpportunitySummary.Response summary(Id oppId) {
        AiTool_GetOpportunitySummary.Request req = new AiTool_GetOpportunitySummary.Request();
        req.opportunityId = oppId;
        return AiTool_GetOpportunitySummary.run(new List<AiTool_GetOpportunitySummary.Request>{ req })[0];
    }

    private static List<AI_Tool_Call__c> auditRows() {
        return [SELECT Tool__c, Called_By__c, Input_Hash__c, Outcome__c, Denial_Reason__c, Row_Count__c, Record_Ids__c FROM AI_Tool_Call__c];
    }

    @IsTest
    static void userWithoutPermissionIsDenied() {
        User u = userByAlias('rtno');
        System.runAs(u) {
            AiTool_SearchAccounts.Response res = search('Anything');
            System.assertEquals('Denied', res.outcome);
        }
        List<AI_Tool_Call__c> rows = auditRows();
        System.assertEquals(1, rows.size());
        System.assertEquals('Denied', rows[0].Outcome__c);
        System.assertEquals(u.Id, rows[0].Called_By__c);
    }

    @IsTest
    static void disabledToolIsDenied() {
        AI_Tool__mdt off = new AI_Tool__mdt(Tool_Name__c = 'search_accounts', Enabled__c = false, Kind__c = 'Read', Max_Rows__c = 20);
        AiToolGateway.toolOverride = new Map<String, AI_Tool__mdt>{ 'search_accounts' => off };
        System.runAs(userByAlias('rta1')) {
            AiTool_SearchAccounts.Response res = search('Anything');
            System.assertEquals('Denied', res.outcome);
            System.assertEquals('Tool is disabled', res.message);
        }
        System.assertEquals('Denied', auditRows()[0].Outcome__c);
    }

    @IsTest
    static void lineBUserSeesSharedAccountButNotLineAOpportunity() {
        User repA = userByAlias('rta1');
        User repB = userByAlias('rtb1');
        Account shared = new Account(Name = 'ReadTool Shared Co', OwnerId = repA.Id);
        insert shared;
        Opportunity oppA = newOpp('Read A', shared.Id, 'Line A', repA.Id);
        newOpp('Read B', shared.Id, 'Line B', repB.Id);
        System.runAs(repB) {
            AiTool_SearchAccounts.Response found = search('ReadTool Shared');
            System.assertEquals(1, found.rowCount);
            AiTool_GetOpportunitySummary.Response res = summary(oppA.Id);
            System.assertEquals('Allowed', res.outcome);
            System.assertEquals(0, res.rowCount);
            System.assertEquals('Not found', res.message);
        }
    }

    @IsTest
    static void resultKeysEqualTheAllowlistAndExcludeDescription() {
        User repA = userByAlias('rta1');
        Account acc = new Account(Name = 'ReadTool Keys Co', OwnerId = repA.Id, BillingCity = 'Oslo', Description = 'secret');
        insert acc;
        Opportunity opp = newOpp('Keys opp', acc.Id, 'Line A', repA.Id);
        System.runAs(repA) {
            AiTool_SearchAccounts.Response s = search('ReadTool Keys');
            List<Object> rows = (List<Object>) JSON.deserializeUntyped(s.resultJson);
            Map<String, Object> row = (Map<String, Object>) rows[0];
            System.assertEquals(new Set<String>{ 'Id', 'Name', 'BillingCity', 'Industry' }, row.keySet());

            AiTool_GetOpportunitySummary.Response o = summary(opp.Id);
            System.assertEquals(1, o.rowCount);
            Map<String, Object> oppRow = (Map<String, Object>) JSON.deserializeUntyped(o.resultJson);
            Set<String> expected = new Set<String>{
                'Id', 'Name', 'StageName', 'Amount', 'CloseDate', 'NextStep', 'Product_Line__c', 'AccountId', 'Account.Name', 'contractEndDate'
            };
            System.assertEquals(expected, oppRow.keySet());
            System.assert(!o.resultJson.contains('INTERNAL'), 'Description must not leak');
        }
    }

    @IsTest
    static void searchReturnsAtMostTheRowCap() {
        User repA = userByAlias('rta1');
        AiTool_SearchAccounts.Response res;
        System.runAs(repA) {
            List<Account> accounts = new List<Account>();
            for (Integer i = 0; i < 25; i++) {
                accounts.add(new Account(Name = 'CapTest ' + i, OwnerId = repA.Id));
            }
            insert accounts;
            res = search('CapTest');
        }
        System.assertEquals(20, res.rowCount, String.valueOf(auditRows()));
        System.assertEquals(20, ((List<Object>) JSON.deserializeUntyped(res.resultJson)).size());
    }

    @IsTest
    static void everyCallWritesOneAuditRowWithHash() {
        User repA = userByAlias('rta1');
        System.runAs(repA) {
            insert new Account(Name = 'Audit Co', OwnerId = repA.Id);
            search('Audit');
            search('Audit');
        }
        List<AI_Tool_Call__c> rows = auditRows();
        System.assertEquals(2, rows.size());
        for (AI_Tool_Call__c r : rows) {
            System.assertEquals(repA.Id, r.Called_By__c);
            System.assertEquals(64, r.Input_Hash__c.length());
            System.assertEquals('Allowed', r.Outcome__c);
            System.assert(r.Record_Ids__c != null);
        }
        System.assertEquals(rows[0].Input_Hash__c, rows[1].Input_Hash__c, 'Same input, same hash');
    }

    @IsTest
    static void repCannotReadTheAuditLog() {
        User repA = userByAlias('rta1');
        System.runAs(repA) {
            search('x1');
        }
        System.runAs(repA) {
            Integer count;
            try {
                count = Database.query('SELECT Id FROM AI_Tool_Call__c WITH USER_MODE').size();
            } catch (QueryException e) {
                count = 0;
            }
            System.assertEquals(0, count);
        }
    }

    @IsTest
    static void everyAllowlistedFieldIsReadableWithSalesRepAi() {
        Map<String, String> toolObjects = new Map<String, String>{
            'search_accounts' => 'Account', 'get_opportunity_summary' => 'Opportunity', 'propose_opportunity_update' => 'Opportunity'
        };
        System.runAs(userByAlias('rtgrp')) {
            for (String tool : toolObjects.keySet()) {
                String objectName = toolObjects.get(tool);
                List<String> fields = AiToolGateway.allowedFields(tool, objectName);
                System.assert(!fields.isEmpty(), 'Allowlist for ' + tool);
                for (String f : fields) {
                    System.assert(isReadable(objectName, f), tool + ' allows ' + objectName + '.' + f + ' but the user cannot read it');
                }
            }
        }
    }

    private static Boolean isReadable(String objectName, String path) {
        Schema.SObjectType type = Schema.getGlobalDescribe().get(objectName);
        List<String> parts = path.split('\\.');
        if (parts.size() == 2) {
            Schema.DescribeFieldResult rel = type.getDescribe().fields.getMap().get(parts[0] + 'Id').getDescribe();
            type = rel.getReferenceTo()[0];
            path = parts[1];
        }
        return type.getDescribe().fields.getMap().get(path).getDescribe().isAccessible();
    }

    @IsTest
    static void invalidOpportunityIdIsAnErrorAndLogged() {
        System.runAs(userByAlias('rta1')) {
            AiTool_GetOpportunitySummary.Request req = new AiTool_GetOpportunitySummary.Request();
            req.opportunityId = 'not-an-id';
            System.assertEquals('Error', AiTool_GetOpportunitySummary.run(new List<AiTool_GetOpportunitySummary.Request>{ req })[0].outcome);
            System.assertEquals('Error', search('x').outcome, 'Query shorter than 2 characters');
        }
        System.assertEquals(2, auditRows().size());
    }

    @IsTest
    static void summaryWithoutPermissionIsDenied() {
        System.runAs(userByAlias('rtno')) {
            AiTool_GetOpportunitySummary.Request req = new AiTool_GetOpportunitySummary.Request();
            req.opportunityId = '006000000000000AAA';
            System.assertEquals('Denied', AiTool_GetOpportunitySummary.run(new List<AiTool_GetOpportunitySummary.Request>{ req })[0].outcome);
        }
    }

    @IsTest
    static void summaryReturnsContractEndDateOfTheSameProductLine() {
        User repA = userByAlias('rta1');
        Account acc = new Account(Name = 'Contract Co', OwnerId = repA.Id);
        insert acc;
        Opportunity opp = newOpp('With contract', acc.Id, 'Line A', repA.Id);
        Contract c = new Contract(AccountId = acc.Id, Status = 'Draft', StartDate = Date.today(), ContractTerm = 12, Product_Line__c = 'Line A');
        insert c;
        c.Status = 'Activated';
        update c;
        AiTool_GetOpportunitySummary.Response res;
        System.runAs(repA) {
            res = summary(opp.Id);
        }
        System.assertEquals(1, res.rowCount, res.message);
        Map<String, Object> row = (Map<String, Object>) JSON.deserializeUntyped(res.resultJson);
        System.assertEquals(String.valueOf(Date.today().addMonths(12).addDays(-1)), String.valueOf(row.get('contractEndDate')).left(10));
    }

    @IsTest
    static void failingQueryIsReportedAsErrorWithoutDetails() {
        AiToolGateway.toolOverride = new Map<String, AI_Tool__mdt>{
            'search_accounts' => new AI_Tool__mdt(Tool_Name__c = 'search_accounts', Enabled__c = true, Kind__c = 'Read', Max_Rows__c = -1),
            'get_opportunity_summary' => new AI_Tool__mdt(Tool_Name__c = 'get_opportunity_summary', Enabled__c = true, Kind__c = 'Read', Max_Rows__c = -1)
        };
        System.runAs(userByAlias('rta1')) {
            AiTool_SearchAccounts.Response s = search('Anything');
            System.assertEquals('Error', s.outcome);
            System.assertEquals('The tool call failed', s.message);
            AiTool_GetOpportunitySummary.Response o = summary('006000000000000AAA');
            System.assertEquals('Error', o.outcome);
        }
        System.assertEquals(2, auditRows().size());
    }
}
