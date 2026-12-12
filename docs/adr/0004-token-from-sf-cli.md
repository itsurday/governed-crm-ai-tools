# 0004 - MCP server takes the user's session token from the sf CLI

Status: Accepted

## Context
Each user must call Salesforce as themselves, with no shared integration user. `sf org display --json` redacts the access token in current CLI versions (see `docs/notes/token-check.md`).

## Decision
The server runs `sf org display` for `instanceUrl` and `sf org auth show-access-token --json` for the token. It holds the token in memory only.

## Consequences
- No OAuth app or stored secret in the repo.
- The token lives in the sf CLI store on the user's machine; production needs hosted MCP with per-user OAuth.
- The server depends on the CLI's output format.
