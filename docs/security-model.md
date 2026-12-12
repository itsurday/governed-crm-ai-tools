# Security model

Two product lines (Line A, Line B) share one Salesforce org. Sales reps must not see the other line's deals. Metadata is in `force-app/main/default`. Users are made by `scripts/setup-users.ps1`.

## Role tree

```
VP_Sales                      (admin user)
├── Line_A_Manager            (mgr-a)
│   └── Line_A_Rep            (rep-a)
├── Line_B_Manager
│   └── Line_B_Rep            (rep-b)
└── Revenue_Ops               (revops)
```

"Grant access using hierarchies" stays on, so a manager reads and edits what the reps below them own.

## Organisation-wide defaults

| Object | Internal | External | Note |
|---|---|---|---|
| Account | Private | Private | Set in `objects/Account/Account.object-meta.xml` |
| Opportunity | Private | Private | Set in `objects/Opportunity/Opportunity.object-meta.xml` |
| Contract | Private | Private | Platform default. `ControlledByParent` is rejected for Contract in this org. See ADR 0007 |

## Sharing rules

| Object | Rule | Type | Shared with | Access |
|---|---|---|---|---|
| Opportunity | `Line_A_To_Line_A_Roles`: `Product_Line__c = Line A` | Criteria | Role and Subordinates: `Line_A_Manager` | Read Only |
| Opportunity | `Line_B_To_Line_B_Roles`: `Product_Line__c = Line B` | Criteria | Role and Subordinates: `Line_B_Manager` | Read Only |
| Opportunity | `VP_Sales_Owned_To_Revenue_Ops`: owner in Role and Subordinates `VP_Sales` | Owner | Role `Revenue_Ops` | Read Only |

"Role and Subordinates: Line_A_Manager" includes the `Line_A_Rep` role. So every Line A rep reads every Line A opportunity, and no Line B opportunity. Account has no sharing rules. Contract does not support sharing rules in this org.

## Permission sets

| Permission set | Account | Opportunity | Contract | New fields | Other |
|---|---|---|---|---|---|
| `Sales_Rep` | read, create, edit | read, create, edit | read | `Opportunity.Renewal_Of__c` edit, `Contract.Product_Line__c` read | Record types `Line_A`, `Line_B` |
| `Sales_Manager` | as `Sales_Rep` | as `Sales_Rep` | as `Sales_Rep` | as `Sales_Rep` | Record types `Line_A`, `Line_B` |
| `Revenue_Ops` | read | read | read | read | Record types `Line_A`, `Line_B` |
| `AI_Tools_User` | none | none | none | none | Custom permission `AI_Tools_User` |

Permission set group `Sales_Rep_AI` = `Sales_Rep` + `AI_Tools_User`. Assignments: rep-a and rep-b get `Sales_Rep_AI`; mgr-a gets `Sales_Manager` and `AI_Tools_User`; revops gets `Revenue_Ops`.

`Opportunity.Product_Line__c` is a required field. Salesforce does not allow field-level security on required fields, so it is not in the permission sets.
The demo users use the Standard User profile. That profile already allows object access, so the record-level limits come from the sharing model above, not from the profile.

## Why Account access comes from implicit parent sharing

Account is Private and has no sharing rules. A rep reads an Account only because they can read one of its Opportunities. Salesforce grants read on the parent Account to any user who can see a child Opportunity (implicit parent sharing). So a rep sees a shared Account through their own line's opportunity. A rep never sees an Account that has only the other line's opportunities. Account sharing rules would open whole accounts and break the line separation.

## How it is tested

- `AccessModelTest` (Apex, own users and data): manager edit, Revenue Ops read-only on both lines, shared Account seen through own line only, Line B account hidden from Line A rep, Line B opportunity hidden from a Line A rep.
- Apex tests do not build criteria-based sharing rows, so the peer read inside one line cannot be asserted there. `scripts/verify-access.ps1` asserts it against the seeded org as rep-a, rep-b, mgr-a and revops.

## Audit and proposal objects

Both objects have organisation-wide default Private. Metadata: `objects/AI_Tool_Call__c`, `objects/AI_Action_Proposal__c`, permission sets above.

| Object | Sales rep (`Sales_Rep_AI`) | Sales manager | Revenue Ops | Admin | System (Apex) |
|---|---|---|---|---|---|
| `AI_Tool_Call__c` (audit log) | none: no object access, so no read, edit or delete | none | read all rows, read-only fields (report folder `AI_Tool_Reports` is shared with `Revenue_Ops`) | full | insert only, by the `without sharing` class `AiAudit`. No other code writes it |
| `AI_Action_Proposal__c` | create and edit own rows (the tools and the confirm service run as the rep). No delete. Other users' rows are not visible | same as rep, for own rows | read only, own-visible rows | full | none: the confirm service applies the change as the confirming user |

Why: reps must not read or change the evidence of what the AI did, but every call must still be logged, so only the audit insert runs in system mode (see ADR 0008). A proposal belongs to its proposer, and only the proposer sees and confirms it. Tests: `ThreatModelTest.t7RepCannotReadOrChangeTheAuditLog`, `AiProposalServiceTest.anotherUserCannotSeeOrConfirmTheProposal`.
