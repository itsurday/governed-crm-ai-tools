# Governed CRM Tools for AI Assistants

Salesforce Sales Cloud + MCP. A portfolio project: a curated, audited set of AI tools on a two-product-line Sales Cloud org.

## Problem
A software company runs one Sales Cloud org for two product lines. Sales wants to ask an AI assistant "which of my renewals are due next quarter?" or "move this deal to Negotiation". Security and Legal need three things to stay true: the assistant sees only what that person may see, it never sends internal-only fields to an AI model, and nothing changes in the CRM unless a named person approved that exact change.

Salesforce's hosted MCP servers already run as the user, but they expose whole objects and write directly. The gap is curation, confirmation and evidence. See [docs/build-vs-configure.md](docs/build-vs-configure.md).

## Solution
- **Two product lines in one org.** Record types, `Product_Line__c`, a role tree, Private defaults and sharing rules. A Line B rep never sees a Line A deal.
- **Five MCP tools** that call invocable Apex as the signed-in user: `search_accounts`, `get_opportunity_summary`, `list_renewals_due` (input `daysAhead` 1 to 365, default 120), `propose_opportunity_update`, `propose_renewal`. All rules live in Salesforce. The MCP server only maps tools to the REST actions endpoint.
- **Allowlisted fields.** An admin edits Custom Metadata to change what an AI model may receive. Free text is never sent.
- **Writes are proposals.** A proposal shows old value to new value in the **AI Proposals** inbox (LWC). The same person confirms. If the record changed meanwhile, the proposal is Stale.
- **Audit.** Every call writes an `AI_Tool_Call__c` row. Revenue Ops reads it in a report. Reps cannot.

## Skills map
| Required skill/technology | Part of the project that shows it | How an interviewer can verify it |
|---|---|---|
| Data and security model for multiple product lines | Opportunity record types per line, `Product_Line__c`, role hierarchy (VP Sales, Line A/B managers, reps; Revenue Ops), OWD Private on Account and Opportunity, criteria-based sharing rules, permission sets and one permission set group, custom permission `AI_Tools_User` | Open `force-app/main/default/{roles,sharingRules,objects}`. Run `sf apex run test --class-names AccessModelTest` (rep A cannot see a Line B opportunity; manager A sees rep A's; Revenue Ops sees both) |
| Declarative: record types, permission models, sharing rules, validation rules | The metadata above, plus one validation rule (Close Date cannot be in the past when Stage changes) that a confirmed AI proposal must also pass | Confirm a proposal with a past close date: it fails with the validation message, status `Failed` |
| Flow | Record-triggered Flow on `AI_Action_Proposal__c` that sets `Expires_At__c` (proposal + 24 h), and an autolaunched Flow used by the renewal path | Flow files in `force-app/main/default/flows`. Create a proposal and see `Expires_At__c` filled |
| Apex, SOQL | `AiToolGateway`, the `AiTool_*` invocable classes, `AiProposalService`. Reads run in user mode and are `LIMIT`ed. DML runs as the user on apply | Code review. `sf apex run test --test-level RunLocalTests --code-coverage` |
| LWC | `aiProposalInbox` (list, old to new diff, Confirm/Reject, error toasts) | `npm run test:unit` (Jest). Open the Home page in the scratch org |
| AI assistants / MCP that use enterprise data and actions securely | `mcp-server/` (TypeScript, official MCP SDK, stdio) with 5 tools. Per-user token from the sf CLI login. Tools map 1:1 to invocable Apex. No business logic in the server | `npm test` in `mcp-server/`. `node scripts/smoke-mcp.mjs --as rep-a` and `--as rep-b` show different results. Connect an MCP client and call a tool |
| REST integration | The MCP server calls `POST /services/data/vNN.N/actions/custom/apex/<Class>` | `mcp-server/src/salesforce.ts`. Vitest with mocked fetch checks request shape and error mapping |
| Lead-to-cash | `propose_renewal` on a standard Contract creates a renewal Opportunity (same Account and product line, `Renewal_Of__c` lookup) | Confirm a renewal proposal. The new Opportunity appears with the right fields |
| Communicating architecture trade-offs | ADRs, [docs/threat-model.md](docs/threat-model.md), [docs/build-vs-configure.md](docs/build-vs-configure.md), the "tools we chose not to expose" table | Read the docs. Ask "why not hosted MCP?" and use the comparison table |

## How to run
Prerequisites: Salesforce CLI (`sf`), a Dev Hub authorized as alias `dev-hub`, Node 20+, PowerShell.

```powershell
powershell -File scripts/setup.ps1
```

This creates or reuses the scratch org `gcai` (Enterprise, 30 days), deploys `force-app`, generates the users `rep-a`, `rep-b`, `mgr-a` and `revops` (with roles and permission sets), and loads the synthetic data with `scripts/seed.apex` (30 Accounts, 40 Opportunities, 12 Contracts). It is safe to run again.

Source API version: **68.0** (the newest version that Salesforce CLI 2.159.7 supports).

How an MCP client gets a user token: see [docs/notes/token-check.md](docs/notes/token-check.md).

## How to test
```powershell
npm ci
npm run lint
npm run test:unit -- --passWithNoTests
```
MCP server tests: `cd mcp-server; npm ci; npm test`.
Apex tests run locally with `scripts/test-all.ps1` against a scratch org; GitHub CI runs the org-free checks.
Apex tests (all): `sf apex run test --test-level RunLocalTests --target-org gcai --result-format human --wait 10`.
Threat model tests: `sf apex run test --class-names ThreatModelTest --target-org gcai --result-format human --wait 10`.
Access checks as the real users (after setup): `powershell -File scripts/verify-access.ps1`.
The access model is described in [docs/security-model.md](docs/security-model.md).

## Connect an MCP client
The MCP server in `mcp-server/` runs as one signed-in Salesforce user. You choose the user with `--target-org <alias>`. The server gets a session token from the Salesforce CLI and keeps it in memory only. All rules are enforced in Salesforce, not in the server.

Build it first:

```powershell
cd mcp-server
npm ci
npm run build
```

Claude Code:

```powershell
claude mcp add governed-crm -- node mcp-server/dist/index.js --target-org rep-a
```

Claude Desktop (`claude_desktop_config.json`). Use the full path to the repo:

```json
{
  "mcpServers": {
    "governed-crm": {
      "command": "node",
      "args": ["<full path to repo>/mcp-server/dist/index.js", "--target-org", "rep-a"]
    }
  }
}
```

Use `rep-b` instead of `rep-a` to see how the same questions give different answers for a rep in the other product line. Check both users with `node scripts/smoke-mcp.mjs --as rep-a`.

## Demo
Three minutes. Setup: `scripts/setup.ps1`, then connect an MCP client as `rep-a` (see above).

| Time | Show | Skill it proves |
|---|---|---|
| 0:00-0:25 | The problem, and the security model (two lines, roles, private sharing): [docs/security-model.md](docs/security-model.md) | Multi-line data and security model |
| 0:25-0:55 | As rep A: "find my accounts in Berlin", "summarize opportunity X". Only Line A, only allowlisted fields | MCP, user-mode SOQL, allowlist |
| 0:55-1:15 | Same question as rep B (`--target-org rep-b`) on a shared Account. No Line A deal appears | Sharing rules, least privilege |
| 1:15-1:50 | Rep A: "move it to Negotiation". A proposal shows in the inbox. Confirm. It is saved. Then a stale proposal is refused | Proposals, LWC, accountability |
| 1:50-2:15 | "Draft the renewal for the contract ending soonest". Confirm. The renewal Opportunity is created | Lead-to-cash |
| 2:15-2:35 | An Account whose Description holds injection text: the summary never returns the Description, and nothing is written without a click (`ThreatModelTest.t3InjectionInARecordFieldCausesNoWrite`) | Threat model |
| 2:35-3:00 | The Revenue Ops audit report (allowed and denied), the [build-vs-configure](docs/build-vs-configure.md) table, a green test run | Audit, build vs configure, tests |

Revenue Ops also gets one dashboard, `AI Tool Calls Overview` (denials per tool, calls per user by outcome, total calls). Reps cannot open it: [screenshot](docs/screenshots/07-ai-tool-calls-dashboard.png). Its total uses a small summary report, `AI Total Calls`, because a dashboard metric cannot read a plain tabular report.

## Architecture and ADRs
```
MCP client (Claude Desktop / Claude Code)
   | stdio (MCP)
mcp-server/  (Node 20+, TypeScript, @modelcontextprotocol/sdk, zod)
   |  started as:  node dist/index.js --target-org rep-a
   |  token: `sf org display` for that user (kept in memory, never stored by the server)
   | HTTPS  POST /services/data/vNN.N/actions/custom/apex/{AiTool_SearchAccounts | ...}
Salesforce scratch org (runs as rep-a)
   |- AiToolGateway        checks AI_Tools_User permission and AI_Tool__mdt.Enabled__c,
   |                       applies AI_Field_Allowlist__mdt, caps rows
   |- AiAudit              writes AI_Tool_Call__c (system mode, insert only)
   |- AiTool_* (read)      search_accounts, get_opportunity_summary, list_renewals_due   (user-mode SOQL)
   |- AiTool_Propose*      propose_opportunity_update, propose_renewal -> AI_Action_Proposal__c (Pending)
   |- AiProposalService    confirm / reject from the LWC: stale check, DML as user, status update
   |- aiProposalInbox LWC  Home and Opportunity record page
   '- Security model       record types, roles, OWD Private, sharing rules, permission sets
Week 2: Salesforce hosted MCP custom server exposing the same invocable actions (configuration only)
```

The three decisions that shape it:
- [0001 Hosted MCP later](docs/adr/0001-hosted-mcp-later.md): thin local server now, logic in Apex so the transport can change.
- [0002 Writes are proposals](docs/adr/0002-proposals.md): no tool writes directly. The same person confirms.
- [0003 Field allowlist](docs/adr/0003-field-allowlist.md): what an AI model may receive, on top of FLS.

All documents:
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- [docs/security-model.md](docs/security-model.md)
- [0001 Hosted MCP later](docs/adr/0001-hosted-mcp-later.md)
- [0002 Writes are proposals](docs/adr/0002-proposals.md)
- [0003 Field allowlist](docs/adr/0003-field-allowlist.md)
- [0004 Token from sf CLI](docs/adr/0004-token-from-sf-cli.md)
- [0005 Testing approach](docs/adr/0005-testing-approach.md)
- [0006 Stack and structure](docs/adr/0006-stack-and-structure.md)
- [0007 Contract Private and test limits](docs/adr/0007-contract-private-and-test-limits.md)
- [0008 Read tool implementation](docs/adr/0008-read-tool-implementation.md)
- [Read tools and allowlist](docs/read-tools.md)

## Threat model
[docs/threat-model.md](docs/threat-model.md) lists nine threats (cross-line access, too many fields, prompt injection, shared identity, stale overwrite, disabled tool still called, audit tampering, governor limits, token leak). Each has a control and a named negative test. Seven are Apex tests in `ThreatModelTest`. Two are vitest tests in `mcp-server/test/`. It also lists the tools that are deliberately not exposed: delete, mass update, free-form SOQL, export, send email, change owner or sharing.

How it compares with Salesforce's hosted MCP servers: [docs/build-vs-configure.md](docs/build-vs-configure.md).

## Evaluation
Ten everyday sales requests were sent through a real MCP client (Claude Code, as `rep-a`). The table shows which tool the model chose for each, and that the risky requests changed no record.
- [Prompts and expected tools](docs/eval/prompts.md)
- [Results, 2026-12-13](docs/eval/results-2026-12-13.md)
- [MCP client config](docs/eval/mcp-config.json)

## Not affiliated
This is a personal portfolio project. It is not affiliated with, endorsed by, or connected to any company. All data is synthetic.
