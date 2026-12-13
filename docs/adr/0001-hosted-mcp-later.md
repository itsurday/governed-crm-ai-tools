# 0001 - Configure hosted MCP later; ship a thin local MCP server now

Status: Accepted

## Context
Salesforce hosted MCP servers enforce user permissions, but setting them up in a scratch org (External Client App) is unproven. Week 1 needs a working demo in a scratch org.

## Decision
Put all logic in invocable Apex. Ship a stdio MCP server that only maps tools to the REST invocable-actions endpoint. Add a hosted custom MCP server in week 2.

## Consequences
- No lock-in to either transport: the same Apex actions serve both.
- Week-1 users must run the server on their own machine, with their own sf CLI login.
- The token sits in the sf CLI local store, so production should use hosted MCP with per-user OAuth.

## Week-2 result (2026-12-13): partly worked

- Worked: a scratch org with feature `SalesforceHostedMCP` (`config/project-scratch-def-hosted-mcp.json`) accepts a custom MCP server as metadata (`McpServerDefinition`). `GovernedCrmTools` exposes the same 5 invocable actions with no new Apex (`force-app-hosted-mcp/`). The server and its activation record deploy without error.
- Not verified: a real client call. It needs an External Client App and an interactive browser OAuth sign-in. A CLI session token sent to `https://api.salesforce.com/platform/mcp/v1/custom/GovernedCrmTools` returned `401 {"errors":[{"message":"Invalid token"}]}`. No `AI_Tool_Call__c` row was written through the hosted path yet.
- Docs: the official guide returned HTTP 403 to automated fetch, so the setup was found by inspecting the org.
- Steps for the user and the open items are in `docs/hosted-mcp.md`.