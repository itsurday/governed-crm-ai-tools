# Architecture

Source of truth: the approved spec (section 4.4). This file is the short version for readers of the repo.

## Components
```
MCP client (Claude Desktop / Claude Code)
   | stdio (MCP)
mcp-server/  (Node 20, TypeScript, MCP SDK, zod)      no business logic
   | HTTPS  POST /services/data/vNN.N/actions/custom/apex/<Class>
Salesforce scratch org (runs as the signed-in user)
   - AiToolGateway      custom permission, tool enabled, field allowlist, row cap, audit
   - AiReadTools        search_accounts, get_opportunity_summary, list_renewals_due (SOQL WITH USER_MODE)
   - AiProposalTools    propose_opportunity_update, propose_renewal -> AI_Action_Proposal__c
   - AiProposalService  confirm / reject: stale check, DML as user
   - aiProposalInbox    LWC on Home and Opportunity pages
   - Security model     record types, roles, OWD Private, sharing rules, permission sets
```

## Data flow
1. The person starts the MCP server with their own sf CLI alias. The server reads the session token (see `docs/notes/token-check.md`).
2. The assistant calls a tool. The server posts to the invocable action. Salesforce runs it as that person.
3. Reads return only records the person can see and only allowlisted fields. Every call writes an audit row.
4. Write tools only create a proposal. The person confirms in the LWC. The change is applied as that person.

## Integration points
- sf CLI (token source) -> MCP server.
- REST invocable-actions endpoint -> Apex (the only contract between server and org).
- Custom Metadata (`AI_Tool__mdt`, `AI_Field_Allowlist__mdt`) -> admin control without deployment.

## Quality attributes
| Attribute | How the design meets it |
|---|---|
| Least privilege | User-mode SOQL, private sharing, allowlist on top of FLS |
| Accountability | Writes only as the confirming user; audit row per call |
| Integrity | Stale check on confirm |
| Prompt-injection resistance | No free-text fields returned; no bulk, delete or send tools; every write needs a click |
| Limits safety | Row caps, selective SOQL |
| Changeability | Tool and field control in Custom Metadata |
| Replaceable transport | Logic in invocable Apex; server only maps tools |

## Key trade-offs
- Local stdio MCP now, hosted MCP later (ADR 0001).
- Proposals instead of direct writes (ADR 0002).
- Allowlist plus FLS, two places to keep in step (ADR 0003).
- Session token from the sf CLI instead of an OAuth app (ADR 0004).
- Audit insert runs in system mode in one small class, so reps cannot read or edit the log.

## Testing approach
Apex tests with `System.runAs` in the scratch org (`scripts/test-all.ps1`); Jest for LWC; vitest for the MCP server with mocked fetch; org-free checks in GitHub Actions (ADR 0005).

## Repo and tooling
Salesforce DX project (`force-app`), source API 68.0. PowerShell scripts for setup; Node tooling at the repo root for LWC lint and Jest.
