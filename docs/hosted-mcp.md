# Hosted MCP server (week 2, feasibility)

Result: **partly worked**. The hosted MCP server is configured in a scratch org with metadata only. No client call was made. A call needs an interactive browser OAuth sign-in. That is a hand check for the user (see "Hand check").

## Documentation read

| URL | Date read | Result |
| --- | --- | --- |
| https://developer.salesforce.com/docs/platform/hosted-mcp-servers/guide/custom-servers.html | 2026-12-13 | Not readable by the agent: HTTP 403 for automated fetch. Web search snippets only. |
| https://developer.salesforce.com/docs/platform/sfdx-dev/guide/sfdx-dev-scratch-orgs-def-file-config-values.html | 2026-12-13 | Search snippet only: scratch feature `SalesforceHostedMCP` enables hosted MCP servers. |

Because the guide could not be read, the setup below was found by inspecting the scratch org itself (metadata types, Tooling API describe, and error messages). Treat the names as observed on 2026-12-13, API v66/v68.

## Steps tried

1. `config/project-scratch-def-hosted-mcp.json`: copy of the normal definition plus feature `SalesforceHostedMCP`. `config/project-scratch-def.json` is unchanged.
2. `sf org create scratch --definition-file config/project-scratch-def-hosted-mcp.json --alias gcai-mcp --duration-days 7`. Result: success.
3. `sf project deploy start --source-dir force-app`. Result: success. (`scripts/setup.ps1 -Alias gcai-mcp -DefinitionFile config/project-scratch-def-hosted-mcp.json -DurationDays 7` does the same and also creates users. Run it only if you accept that the `rep-a` style sf aliases move to this org. The aliases are global in the sf CLI.)
4. The org now has metadata type `McpServerDefinition` and Tooling objects `McpServerDefinition`, `McpServerToolDefinition`, `McpServerToolApiDefinition`, `McpServerAccess`, `McpServerPromptDefinition`. Server API name rule from the error message: "Server name must start with a letter, contain only alphanumeric characters, and be 2-40 characters long". So `Governed_CRM_Tools` was rejected and `GovernedCrmTools` accepted.
5. A tool is an invocable Apex action with `apiSource` `CLASSIC`, `apiIdentifier` `/actions/custom/apex/<ClassName>` and `operation` `<ClassName>`. The first guesses (`AiTool_SearchAccounts`, `apex/...`) failed with `No "AiTool_SearchAccounts" identifier found for source "CLASSIC_REST"`. The error for the right identifier with a wrong operation listed the valid operations.
6. The server `GovernedCrmTools` exposes 5 tools: `search_accounts`, `get_opportunity_summary`, `propose_opportunity_update`, `propose_renewal`, `list_renewals_due`. No new Apex. It is stored in `force-app-hosted-mcp/` (a second package directory, so the normal `gcai` deploy does not include it; `gcai` has no hosted MCP feature).
7. Activation record (Tooling API, not retrievable as source in CLI v2.159):
   `sf data create record --use-tooling-api --sobject McpServerAccess --values "DeveloperName=GovernedCrmTools MasterLabel='Governed CRM Tools' McpServerId=<server id> Active=true" --target-org gcai-mcp`
   (`DeveloperName` must equal the server `DeveloperName`.)
8. Probe: the CLI session token sent to `https://api.salesforce.com/platform/mcp/v1/custom/GovernedCrmTools` returns `401 {"errors":[{"message":"Invalid token"}]}`. A made-up server name returns the same, so this does not prove the endpoint path. The URL is a guess from search snippets and is not confirmed.

## Deploy the server config

```powershell
sf project deploy start --target-org gcai-mcp --source-dir force-app-hosted-mcp
```

## Hand check (user, interactive)

A client needs an OAuth token from an External Client App in `gcai-mcp`. The sign-in is in a browser, so the agent cannot do it.

1. `sf org open --target-org gcai-mcp`, sign in as admin.
2. Setup, search "MCP". Open the hosted MCP servers page and confirm `Governed CRM Tools` is listed and active. Copy the server URL shown there.
3. Setup, External Client App Manager: create an app with OAuth enabled, a callback URL of your MCP client, and scopes `api` and the MCP scope the page names. Do not paste any secret into this repo.
4. Add the server URL to your MCP client (for example Claude Code: `claude mcp add --transport http gcai-hosted <server URL>`). Sign in in the browser as `rep-a`. This needs `rep-a` to exist in `gcai-mcp`: run `scripts/setup-users.ps1 -Alias gcai-mcp`, then `sf org generate password`/login as that user.
5. Ask the client to call `search_accounts`. Then run as admin:
   `sf data query --query "SELECT COUNT() FROM AI_Tool_Call__c WHERE Tool__c = 'search_accounts'" --target-org gcai-mcp`
   Expect 1 or more.

Not saved in the repo: tokens, client secrets, login URLs.

## Local stdio vs hosted (expected, to confirm by the hand check)

| | Local stdio server (`mcp-server/`) | Hosted custom MCP server |
| --- | --- | --- |
| Where it runs | On the user's PC | In Salesforce |
| Sign-in | User's `sf` CLI login (token in local sf store) | Per-user OAuth through an External Client App |
| Where controls run | In the invocable Apex (user mode, permission sets) | Same Apex, same controls |
| What is logged | `AI_Tool_Call__c` written by the Apex | Same (not yet verified through the hosted path) |
| Cost | None | Docs/snippets say hosted MCP may bill, aimed at Flex Credit customers. Unverified. |