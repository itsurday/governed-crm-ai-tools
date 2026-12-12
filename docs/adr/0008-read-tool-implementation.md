# 0008 - Read tool implementation details

Status: Accepted

## Context
Ticket 3 adds the read tools, the allowlist and the audit log. A few choices are not obvious.

## Decision
- Tools build their SOQL from the allowlist and run it with `Database.queryWithBinds(..., AccessLevel.USER_MODE)`. This is the same as `WITH USER_MODE`. The text clause cannot be combined with the access level argument.
- `AiAudit` is the only `without sharing` class. It inserts with `AccessLevel.SYSTEM_MODE` because reps have no access to `AI_Tool_Call__c`.
- `AI_Tool_Call__c` is Private. The `Revenue_Ops` permission set has read plus View All on it (and nothing else), so Revenue Ops sees every rep's rows in the report. No permission set can edit or delete.
- The allowlist is always read from the deployed Custom Metadata. Tests replace only the tool switch through `AiToolGateway.toolOverride`.
- A record the user cannot see returns `Allowed`, 0 rows, "Not found". Failures return a generic message; the detail goes only to the audit row.

## Consequences
- A field added to the allowlist that the rep permission set cannot read makes the query fail with Error. `AiReadToolsTest` checks this for every allowlisted field.
