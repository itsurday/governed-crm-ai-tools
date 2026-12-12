# MVP definition-of-done check

Run 2026-12-12 on a fresh scratch org `gcai` (deleted with `sf org delete scratch --target-org gcai --no-prompt`, then rebuilt). There is no GitHub repo yet, so the CI steps were run locally.

## 1. [x] Deploys to a fresh scratch org with one documented command

Command: `powershell -File scripts/setup.ps1` (create org, deploy, users, seed). Exit code 0. Last 20 lines of the output:

```text
  Number of SOQL queries: 7 out of 100
  Number of query rows: 8 out of 50000
  Number of SOSL queries: 0 out of 20
  Number of DML statements: 4 out of 150
  Number of Publish Immediate DML: 0 out of 150
  Number of DML rows: 94 out of 10000
  Maximum CPU time: 63 out of 10000
  Maximum heap size: 0 out of 10000000
  Number of callouts: 0 out of 100
  Number of Email Invocations: 0 out of 10
  Number of future calls: 0 out of 50
  Number of queueable jobs added to the queue: 0 out of 50
  Number of Mobile Apex push calls: 0 out of 10

23:20:30.997 (997300854)|CUMULATIVE_LIMIT_USAGE_END

23:20:30.68 (997454595)|CODE_UNIT_FINISHED|execute_anonymous_apex
23:20:30.68 (997466455)|EXECUTION_FINISHED

Setup finished.
```

Found during this check: the Home page was not the Sales app default in a fresh org, because it had been activated by hand in the old org. Fixed by shipping the app override in source (ADR 0010).

## 2. [x] All tests pass

| Step | Command | Result |
|---|---|---|
| Apex, all local tests | `powershell -File scripts/test-all.ps1` | 53 passed, 0 failed, org-wide coverage 95% |
| Coverage gate (>= 90%) | same script | AiToolGateway 94.5%, AiAudit 100.0%, AiTool_SearchAccounts 100.0%, AiTool_GetOpportunitySummary 95.2%, AiTool_ProposeOpportunityUpdate 98.5%, AiTool_ProposeRenewal 95.3%, AiProposalService 91.6% |
| LWC Jest | `npm run test:unit` | 1 suite, 6 tests passed |
| ESLint | `npm run lint` | exit 0, no findings |
| MCP server | `cd mcp-server; npm test` | 18 tests passed |
| `test-all.ps1` overall | | `TEST-ALL PASSED`, exit 0 |
| Code Analyzer | `sf code-analyzer run --workspace force-app --severity-threshold 2` | exit 0. 0 High (severity 2), 14 Moderate, 41 Low, 6 Info. |

Code Analyzer found 2 High items on the first run. Both are fixed:
- `AiProposalService.hasEditAccess` queries `UserRecordAccess`, a read-only system object with no CRUD or FLS. A `NOPMD` marker with a comment explains it.
- Flow `AI_Proposal_Set_Expiry` had no entry criteria. It now has `ISNEW()`.

Also fixed: `npm run test:unit` picked up the vitest files in `mcp-server/` once its `node_modules` existed. `jest.config.js` now ignores that folder.

Smoke runs (see `docs/notes/smoke.md` for the format):
- `node scripts/smoke-mcp.mjs --as rep-a`: exit 0, `PASS (expected the opportunity)`.
- `node scripts/smoke-mcp.mjs --as rep-b`: exit 0, `PASS (expected Not found)`.

CI: `.github/workflows/ci.yml` has jobs `lwc`, `mcp-server` and `code-analyzer`. They are not run on GitHub yet; the same commands ran locally as shown above.

## 3. [x] Seed data loads with one script

`scripts/seed.apex` runs inside `scripts/setup.ps1` (the output above ends with the anonymous Apex run and `Setup finished.`). It asserts its own counts, for example 12 activated contracts and 5 ending within 120 days.

## 4. [x] The demo script (spec 4.9) runs end to end

Screenshots in `docs/screenshots/`, taken in the fresh org with seed data:

| Step | File | Shows |
|---|---|---|
| Rep A reads through MCP | `demo-1-rep-a-mcp-read.png` | `search_accounts` and `get_opportunity_summary`, allowlisted fields only |
| Rep B on the shared Account | `demo-2-rep-b-mcp-not-found.png` | the Line A opportunity returns `Not found` |
| Proposal in the inbox | `demo-3-inbox-pending.png` | Prospecting to Negotiation, waiting for Confirm |
| Confirm | `demo-4-inbox-confirmed.png` | after Confirm, the inbox is empty |
| Renewal | `demo-5-renewal-confirmed.png` | renewal Opportunity created after Confirm |
| Revenue Ops audit | `demo-6-revops-audit-report.png` | AI Tool Calls report as `revops`, 8 calls listed |

The stale-proposal refusal and the injection Account are not in the screenshots. Apex tests prove them: `AiProposalServiceTest` (stale check) and `ThreatModelTest` (injection Description never returned, no write without confirm). The build-vs-configure table is `docs/build-vs-configure.md`.

## 5. [x] README complete; threat model has a passing negative test per threat

`README.md` has the problem, job mapping, run and test sections. `docs/threat-model.md` maps each threat to a control and a test in `ThreatModelTest`; that class is part of the 53 passing Apex tests above.
