# Build vs configure

Salesforce hosts MCP servers that run as the signed-in user, including the `sobject-reads` and `sobject-all` servers [8]. This table shows what the platform already does (configure it), what this project adds (build it) and why. Sources: [3] and [8] are the Salesforce hosted MCP server documentation (GA 2026-04): the agent gets the same permissions as the human who signs in, sign-in is through an External Client App, and `sobject-reads` and `sobject-all` are the standard servers. Where a cell is not backed by [3] or [8], it says what this project does, not what the platform lacks.

| Capability | Salesforce hosted MCP (sobject-reads / sobject-all) | This project | Configure or build |
|---|---|---|---|
| Run-as-user permissions | Runs as the user who signs in through OAuth [8] | Local server uses the person's own `sf` login. Apex tools use `AccessLevel.USER_MODE` | Configure (hosted, week 2). Nothing to build in Apex beyond using user mode |
| FLS and sharing | Enforced for the user [8] | Same rules, proved for every tool by `AccessModelTest` and `ThreatModelTest` T1 | Configure |
| Scope of the tool list | Whole-object tools for objects the user can reach [3][8] | 4 curated tools. No delete, bulk, SOQL, export, email or owner change | Build: curation is the gap |
| Field limits for the AI channel | Returns what the user can read, so FLS is the only built-in limit [8] | Per-tool allowlist in `AI_Field_Allowlist__mdt`, narrower than FLS (ADR 0003) | Build |
| Confirmation before writes | `sobject-all` writes directly [8] | Writes are proposals. The same person confirms a diff in the LWC (ADR 0002) | Build |
| Stale-change detection | No proposal step, so no compare against a later edit | `Target_Last_Modified__c` compared on confirm (T5) | Build |
| Audit of tool calls | No project-specific audit object that Revenue Ops can report on | `AI_Tool_Call__c` row per call, with hash, outcome and reason, plus a Revenue Ops report | Build |
| Delete actions | Whole-object write access in `sobject-all` [8] | Not exposed | Build (by leaving it out) |
| Hosting and transport | Salesforce hosts it. Sign-in through an External Client App [3][8] | Local stdio server now (ADR 0001, ADR 0011). Logic sits in invocable Apex so the transport can change | Configure later (week 2), build now |
| Setup in a scratch org | Needs an External Client App, which cannot be created in a scratch org's Setup (workaround: package from the Dev Hub) [3] | `scripts/setup.ps1` builds everything from source | Configure when proven. Today: build |
| Expiry of old proposals | No proposal step, so nothing to expire | Nightly scheduled Flow calls a subflow that updates Pending proposals past `Expires_At__c` to Expired | Configure |

Result: the project configures what Salesforce already enforces (identity, FLS, sharing, and in time hosting) and builds only curation, confirmation, stale detection and audit.
