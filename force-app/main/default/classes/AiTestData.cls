/** Test data for the proposal tests: users, an Opportunity and Contracts. Not used by production code. */
@IsTest
public class AiTestData {
    public static void makeUsers() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Map<String, Id> roles = new Map<String, Id>();
            for (UserRole r : [SELECT Id, DeveloperName FROM UserRole]) {
                roles.put(r.DeveloperName, r.Id);
            }
            Id profileId = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1].Id;
            List<User> users = new List<User>{
                newUser('ptra', roles.get('Line_A_Rep'), profileId),
                newUser('ptrb', roles.get('Line_B_Rep'), profileId),
                newUser('ptro', roles.get('Line_A_Rep'), profileId)
            };
            insert users;
            Map<String, Id> sets = new Map<String, Id>();
            for (PermissionSet ps : [SELECT Id, Name FROM PermissionSet WHERE Name IN ('Sales_Rep', 'AI_Tools_User')]) {
                sets.put(ps.Name, ps.Id);
            }
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (User u : users) {
                assignments.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = sets.get('Sales_Rep')));
                assignments.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = sets.get('AI_Tools_User')));
            }
            insert assignments;
        }
    }

    private static User newUser(String alias, Id roleId, Id profileId) {
        return new User(
            Alias = alias, LastName = alias, Email = alias + '@proposal-test.example.com',
            Username = alias + '.' + UserInfo.getOrganizationId() + '@proposal-test.example.com',
            ProfileId = profileId, UserRoleId = roleId,
            TimeZoneSidKey = 'Europe/Berlin', LocaleSidKey = 'en_GB', EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US'
        );
    }

    public static User userByAlias(String alias) {
        return [SELECT Id FROM User WHERE Alias = :alias LIMIT 1];
    }

    public static Account newAccount(String name, Id ownerId) {
        Account a = new Account(Name = name, OwnerId = ownerId);
        insert a;
        return a;
    }

    public static Opportunity newOpp(Id accountId, String line, Id ownerId, Date closeDate) {
        Opportunity o = new Opportunity(
            Name = 'Test opp', AccountId = accountId, Product_Line__c = line, OwnerId = ownerId,
            RecordTypeId = recordType(line), StageName = 'Prospecting', CloseDate = closeDate, Amount = 1000
        );
        insert o;
        return o;
    }

    public static Id recordType(String line) {
        return Schema.SObjectType.Opportunity.getRecordTypeInfosByDeveloperName().get(line.replace(' ', '_')).getRecordTypeId();
    }

    /** EndDate is calculated from StartDate and ContractTerm, so work back from the wanted end date. */
    public static Contract newContract(Id accountId, String line, Id ownerId, Integer daysToEnd) {
        Contract c = new Contract(
            AccountId = accountId, Status = 'Draft', ContractTerm = 12, Product_Line__c = line, OwnerId = ownerId,
            StartDate = Date.today().addDays(daysToEnd).addMonths(-12).addDays(1)
        );
        insert c;
        c.Status = 'Activated';
        update c;
        return [SELECT Id, EndDate, AccountId, Product_Line__c FROM Contract WHERE Id = :c.Id];
    }
}
