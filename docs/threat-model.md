# Threat model

What can go wrong when an AI assistant works with CRM data, the control for each threat, and a test that fails if the control is removed. Apex tests are in `force-app/main/default/classes/ThreatModelTest.cls` (run: `sf apex run test --class-names ThreatModelTest --target-org gcai --result-format human --wait 10`). MCP server tests are in `mcp-server/test/` (run: `cd mcp-server; npm test`).

Background: shared tokens and instructions hidden in data are the usual failure modes of AI tool servers [9][10].

| # | Threat | Control | Negative test |
|---|---|---|---|
| T1 | Cross-line data access through the tools: a Line B rep asks for a Line A deal | Tools run as the caller with `AccessLevel.USER_MODE`. Opportunity and Account are Private. Sharing rules by `Product_Line__c`. A hidden record looks the same as a missing one (0 rows, call logged as Allowed) | `ThreatModelTest.t1CrossLineDataIsNotReturnedByTheTools` (also `AiReadToolsTest.lineBUserSeesSharedAccountButNotLineAOpportunity`, `AccessModelTest`) |
| T2 | Too many fields sent to the AI (Description, notes) | Field allowlist per tool in `AI_Field_Allowlist__mdt`. Anything not listed is dropped. Free text is never listed (ADR 0003) | `ThreatModelTest.t2FreeTextFieldsAreNotSentToTheAi` (also `AiReadToolsTest.everyAllowlistedFieldIsReadableWithSalesRepAi`) |
| T3 | Prompt injection in a record field leads to a write | The injected text is never returned (T2). No tool writes a record: propose tools only create a Pending proposal, and a person confirms in the LWC (ADR 0002). No delete, bulk or free-form tools exist (table below) | `ThreatModelTest.t3InjectionInARecordFieldCausesNoWrite` |
| T4 | Confused deputy / shared identity: the server acts with more rights than the person | No integration user. Each person starts the server with their own `sf` login (`--target-org`). The token is read per user, kept in memory only and sent as that user's session. Salesforce then applies that user's rights and the audit row names that user (ADR 0004, ADR 0011) | `mcp-server/test/auth.test.ts`: "takes the url from org display and the token from show-access-token" and "rejects an alias with shell characters before running anything". Apex side: `AiReadToolsTest.everyCallWritesOneAuditRowWithHash` checks `Called_By__c` |
| T5 | Stale overwrite: a proposal overwrites an edit made after it | `Target_Last_Modified__c` is compared on confirm. A changed record gives status Stale and nothing is written | `ThreatModelTest.t5StaleProposalDoesNotOverwriteALaterEdit` (also `AiProposalServiceTest.opportunityEditedAfterTheProposalIsStale`) |
| T6 | A disabled tool is still called | `AiToolGateway.authorize` reads `AI_Tool__mdt.Enabled__c` on every call. Denial is logged. An admin changes it without a deploy | `ThreatModelTest.t6DisabledToolIsDeniedAndLogged` |
| T7 | A rep reads or edits the audit log | `AI_Tool_Call__c` is Private, and only the Revenue Ops permission set reads it. Nobody but admins can edit or delete. The audit insert runs in the narrow system-mode class `AiAudit` | `ThreatModelTest.t7RepCannotReadOrChangeTheAuditLog` (also `AiReadToolsTest.repCannotReadTheAuditLog`) |
| T8 | Governor-limit exhaustion through large queries | `Max_Rows__c` cap (default 20) bound into every `LIMIT`. Selective SOQL. Row count and duration are logged | `ThreatModelTest.t8LargeQueryIsCappedAndStaysInsideLimits` (also `AiReadToolsTest.searchReturnsAtMostTheRowCap`) |
| T9 | Token leak from the MCP server | The token is never logged or written to disk. Errors do not include CLI output. One refresh on 401, then stop | `mcp-server/test/tools.test.ts`: "never writes the token to stderr". `mcp-server/test/auth.test.ts`: "does not put the CLI output in the error" |

## Tools we chose not to expose

| Tool we do not offer | Reason |
|---|---|
| Delete records | A wrong or injected call cannot be undone by the person. No business case for an assistant in the first release |
| Mass update | One click must mean one visible change. Bulk writes make confirmation click-through and widen the damage of an injection (T3) |
| Free-form SOQL | Lets a model choose any object or field, which bypasses the allowlist (T2) and the row cap (T8). Fixed, reviewed queries only |
| Export or report download | Moves data out of Salesforce in bulk, outside audit and the field allowlist |
| Send email | A message to a customer cannot be recalled and is a classic target for injected instructions |
| Change owner or sharing | Changes who can see a record. It is an access decision for an admin, not for an assistant |

## Known limits (honest list)

- The audit log is a custom object. Admins can still delete rows. Tamper-proof retention needs Shield or an export to an external store.
- The token sits in the local `sf` CLI store on the user's machine. A production rollout should use hosted MCP with per-user OAuth through an External Client App (ADR 0001).
- Human confirmation can turn into click-through approval. The design does not measure it.
- The tools do not stop a model from misreading data that it is allowed to see.
