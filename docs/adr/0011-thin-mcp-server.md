# 0011. Thin MCP server in TypeScript over stdio, running as the signed-in user

Status: accepted

## Decision
- `mcp-server/` is a TypeScript (Node 20+) stdio server built on `@modelcontextprotocol/sdk`. Inputs are checked with zod.
- It has no business rules, filtering or caching. Each tool maps to one Apex invocable action, called at `/services/data/v68.0/actions/custom/apex/<Class>` with the user's own session token. Sharing, field access, the allowlist and the audit log stay in Salesforce (see ADR 0001).
- The token comes from the Salesforce CLI: `sf org display` for the instance URL and `sf org auth show-access-token` for the token (`display` redacts it; see docs/notes/token-check.md). It is held in memory only, never logged and never in a tool result. After HTTP 401 the server fetches a new token once and retries once.
- `--target-org <alias>` is required. One server process serves one user.
- Apex outcomes `Denied` and `Error`, `isSuccess: false` and HTTP errors become MCP results with `isError: true`. "Not found" from the read tools is a normal result, so a denied record looks like a missing one.
- The `sf` call uses a shell on Windows only (the CLI is `sf.cmd`); the alias is checked against a strict pattern first.
- Tests mock `fetch` and `child_process` with vitest; one test starts the built server to check the missing-argument exit.

## Consequences
- The server holds no secrets and needs no OAuth code. The week 2 hosted MCP server can replace it without changing Apex.
- A user who has not authorized the alias in the CLI cannot connect. This is acceptable for a demo and avoids storing credentials.
- The smoke script imports the SDK client from `mcp-server/node_modules`, so `npm ci` in `mcp-server/` must run first.
