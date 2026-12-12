# Smoke test: MCP server as rep-a and rep-b

Run 2026-12-12 against scratch org `gcai`. The script `scripts/smoke-mcp.mjs` starts `mcp-server/dist/index.js` as the user, checks `listTools()`, then calls `search_accounts` and `get_opportunity_summary` for one Line A opportunity on an Account that also has Line B opportunities. The opportunity id comes from an admin query.

`listTools()` returned exactly: search_accounts, get_opportunity_summary, propose_opportunity_update, propose_renewal.

## Output

```text
=== node scripts/smoke-mcp.mjs --as rep-a
Opportunity: 006h9000002GahdAAC (Opportunity 01 Line A) on Account "Northwind Analytics 01"
governed-crm-tools ready as org alias rep-a
listTools(): search_accounts, get_opportunity_summary, propose_opportunity_update, propose_renewal
search_accounts as rep-a (isError=false):
[{"Name":"Northwind Analytics 01","Industry":null,"Id":"001h900000FI0PhAAL","BillingCity":"Amsterdam"}]
get_opportunity_summary as rep-a (isError=false):
{"contractEndDate":"2027-01-10","StageName":"Qualification","Product_Line__c":"Line A","NextStep":null,"Name":"Opportunity 01 Line A","Id":"006h9000002GahdAAC","CloseDate":"2026-12-21","Amount":10000.00,"AccountId":"001h900000FI0PhAAL","Account.Name":"Northwind Analytics 01"}
RESULT as rep-a: PASS (expected the opportunity)
exit=0
=== node scripts/smoke-mcp.mjs --as rep-b
Opportunity: 006h9000002GahdAAC (Opportunity 01 Line A) on Account "Northwind Analytics 01"
governed-crm-tools ready as org alias rep-b
listTools(): search_accounts, get_opportunity_summary, propose_opportunity_update, propose_renewal
search_accounts as rep-b (isError=false):
[{"Name":"Northwind Analytics 01","Industry":null,"Id":"001h900000FI0PhAAL","BillingCity":"Amsterdam"}]
get_opportunity_summary as rep-b (isError=false):
Not found
RESULT as rep-b: PASS (expected Not found)
exit=0
```

## AI Tool Calls report (revops)

Queried as `revops` (same object as the "AI Tool Calls" report). Called By shows both users:

| Tool | Called By | Outcome | Rows |
|---|---|---|---|
| get_opportunity_summary | Rep B | Allowed | 0 |
| search_accounts | Rep B | Allowed | 1 |
| get_opportunity_summary | Rep A | Allowed | 1 |
| search_accounts | Rep A | Allowed | 1 |

Rep B sees the shared Account but gets "Not found" for the Line A opportunity. Salesforce enforces this, not the MCP server.
