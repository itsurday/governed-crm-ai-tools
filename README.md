# Governed CRM Tools for AI Assistants

Salesforce Sales Cloud + MCP. Work in progress: MVP ticket 3 of 8 (read tools and audit log).

## Problem
TODO (ticket 8): an AI assistant must see only what the user may see, never send internal-only fields to a model, and change nothing without a named person's approval.

## Solution
TODO (ticket 8).

## Skills map
TODO (ticket 8).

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
Apex tests: `sf apex run test --class-names AiReadToolsTest,AccessModelTest --target-org gcai --result-format human --wait 10`.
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
TODO (ticket 8).

## Architecture and ADRs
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
TODO (ticket 8): `docs/threat-model.md`.

## Not affiliated
This is a personal portfolio project. It is not affiliated with, endorsed by, or connected to any company. All data is synthetic.
