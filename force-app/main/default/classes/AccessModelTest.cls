/**
 * Proves the two-product-line access model (docs/security-model.md).
 * Creates its own users, roles and records. It does not use the seed data.
 */
@IsTest
private class AccessModelTest {
    private static final String LINE_A = 'Line A';
    private static final String LINE_B = 'Line B';

    @TestSetup
    static void makeUsers() {
        // Role and permission set assignments are setup objects: create them in their own transaction context.
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Map<String, Id> roles = new Map<String, Id>();
            for (UserRole r : [SELECT Id, DeveloperName FROM UserRole]) {
                roles.put(r.DeveloperName, r.Id);
            }
            Id profileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id;
            List<User> users = new List<User>{
                newUser('repa1', roles.get('Line_A_Rep'), profileId),
                newUser('repa2', roles.get('Line_A_Rep'), profileId),
                newUser('repb1', roles.get('Line_B_Rep'), profileId),
                newUser('mgra1', roles.get('Line_A_Manager'), profileId),
                newUser('revop', roles.get('Revenue_Ops'), profileId)
            };
            insert users;
            Map<String, Id> sets = new Map<String, Id>();
            for (PermissionSet ps : [SELECT Id, Name FROM PermissionSet WHERE Name IN ('Sales_Rep', 'Sales_Manager', 'Revenue_Ops')]) {
                sets.put(ps.Name, ps.Id);
            }
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (User u : users) {
                String setName = u.Alias == 'revop' ? 'Revenue_Ops' : (u.Alias == 'mgra1' ? 'Sales_Manager' : 'Sales_Rep');
                assignments.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = sets.get(setName)));
            }
            insert assignments;
        }
    }

    private static User newUser(String alias, Id roleId, Id profileId) {
        return new User(
            Alias = alias, LastName = alias, Email = alias + '@access-test.example.com',
            Username = alias + '.' + UserInfo.getOrganizationId() + '@access-test.example.com',
            ProfileId = profileId, UserRoleId = roleId,
            TimeZoneSidKey = 'Europe/Berlin', LocaleSidKey = 'en_GB', EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US'
        );
    }

    private static User userByAlias(String alias) {
        return [SELECT Id FROM User WHERE Alias = :alias LIMIT 1];
    }

    private static Id recordType(String line) {
        return Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get(line.replace(' ', '_')).getRecordTypeId();
    }

    private static Account newAccount(String name, Id ownerId) {
        Account a = new Account(Name = name, OwnerId = ownerId);
        insert a;
        return a;
    }

    private static Opportunity newOpp(String name, Id accountId, String line, Id ownerId) {
        Opportunity o = new Opportunity(
            Name = name, AccountId = accountId, Product_Line__c = line, RecordTypeId = recordType(line),
            OwnerId = ownerId, StageName = 'Prospecting', CloseDate = Date.today().addDays(30)
        );
        insert o;
        return o;
    }

    /**
     * Apex tests do not materialise criteria-based sharing rule rows (they are calculated after commit), so
     * the peer read by a Line A rep cannot be asserted here. scripts/verify-access.ps1 asserts it against the
     * seeded org as rep-a. This test proves what the rules must never allow: a Line A rep, in the same role
     * as the owner of a Line A opportunity, does not see a Line B opportunity on the same Account.
     */
    @IsTest
    static void lineARepReadsPeerLineAOpportunityAndNoLineB() {
        User repA1 = userByAlias('repa1');
        User repA2 = userByAlias('repa2');
        User repB1 = userByAlias('repb1');
        Account acc = newAccount('Access Test A', repA2.Id);
        Opportunity peerOpp;
        System.runAs(repA2) {
            peerOpp = newOpp('A peer', acc.Id, LINE_A, repA2.Id);
        }
        Opportunity lineBOpp = newOpp('B hidden', acc.Id, LINE_B, repB1.Id);

        System.runAs(repA2) {
            System.assertEquals(1, [SELECT COUNT() FROM Opportunity WHERE Id = :peerOpp.Id], 'Owner reads own Line A opportunity');
        }
        System.runAs(repA1) {
            System.assertEquals(0, [SELECT COUNT() FROM Opportunity WHERE Id = :lineBOpp.Id], 'No Line B opportunity');
            System.assertEquals(0, [SELECT COUNT() FROM Opportunity WHERE Product_Line__c = :LINE_B], 'No Line B opportunity at all');
        }
    }

    @IsTest
    static void lineBRepSeesSharedAccountButNoLineAOpportunity() {
        User repA1 = userByAlias('repa1');
        User repB1 = userByAlias('repb1');
        Account shared = newAccount('Access Test Shared', repA1.Id);
        newOpp('A on shared', shared.Id, LINE_A, repA1.Id);
        newOpp('B on shared', shared.Id, LINE_B, repB1.Id);

        System.runAs(repB1) {
            System.assertEquals(1, [SELECT COUNT() FROM Account WHERE Id = :shared.Id], 'Shared Account is visible through the Line B opportunity');
            System.assertEquals(0, [SELECT COUNT() FROM Opportunity WHERE AccountId = :shared.Id AND Product_Line__c = :LINE_A], 'No Line A opportunity on the shared Account');
            System.assertEquals(1, [SELECT COUNT() FROM Opportunity WHERE AccountId = :shared.Id AND Product_Line__c = :LINE_B], 'Own Line B opportunity');
        }
    }

    @IsTest
    static void lineAManagerEditsRepOpportunity() {
        User repA1 = userByAlias('repa1');
        User mgrA1 = userByAlias('mgra1');
        Account acc = newAccount('Access Test Mgr', repA1.Id);
        Opportunity opp = newOpp('A managed', acc.Id, LINE_A, repA1.Id);

        System.runAs(mgrA1) {
            Opportunity o = [SELECT Id, Amount FROM Opportunity WHERE Id = :opp.Id];
            o.Amount = 1234;
            update o;
            System.assertEquals(1234, [SELECT Amount FROM Opportunity WHERE Id = :opp.Id].Amount, 'Manager edit saved');
        }
    }

    @IsTest
    static void revenueOpsReadsBothLinesAndCannotEdit() {
        User repA1 = userByAlias('repa1');
        User repB1 = userByAlias('repb1');
        User revOps = userByAlias('revop');
        Account acc = newAccount('Access Test RevOps', repA1.Id);
        Opportunity oppA = newOpp('A for revops', acc.Id, LINE_A, repA1.Id);
        Opportunity oppB = newOpp('B for revops', acc.Id, LINE_B, repB1.Id);

        System.runAs(revOps) {
            System.assertEquals(2, [SELECT COUNT() FROM Opportunity WHERE Id IN :new List<Id>{ oppA.Id, oppB.Id }], 'Both lines are readable');
            for (UserRecordAccess ura : [SELECT RecordId, HasReadAccess, HasEditAccess FROM UserRecordAccess
                                         WHERE UserId = :revOps.Id AND RecordId IN :new List<Id>{ oppA.Id, oppB.Id }]) {
                System.assert(ura.HasReadAccess, 'Read access');
                System.assert(!ura.HasEditAccess, 'No edit access');
            }
            Opportunity o = [SELECT Id FROM Opportunity WHERE Id = :oppA.Id];
            o.Amount = 99;
            try {
                update o;
                System.assert(false, 'Revenue Ops must not edit');
            } catch (DmlException e) {
                System.assert(true);
            }
        }
    }

    @IsTest
    static void lineARepCannotSeeAccountWithOnlyLineBOpportunities() {
        User repA1 = userByAlias('repa1');
        User repB1 = userByAlias('repb1');
        Account bOnly = newAccount('Access Test B Only', repB1.Id);
        newOpp('B only', bOnly.Id, LINE_B, repB1.Id);

        System.runAs(repA1) {
            System.assertEquals(0, [SELECT COUNT() FROM Account WHERE Id = :bOnly.Id], 'Account with only Line B opportunities is hidden');
        }
    }
}
