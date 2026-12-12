# Governed CRM Tools for AI Assistants

Salesforce Sales Cloud + MCP. Work in progress: MVP ticket 1 of 8 (skeleton).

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

This creates or reuses the scratch org `gcai` (Enterprise, 30 days), deploys `force-app`, generates the users `rep-a`, `rep-b`, `mgr-a` and `revops`, and runs `scripts/seed.apex` when it exists. It is safe to run again.

Source API version: **68.0** (the newest version that Salesforce CLI 2.159.7 supports).

How an MCP client gets a user token: see [docs/notes/token-check.md](docs/notes/token-check.md).

## How to test
```powershell
npm ci
npm run lint
npm run test:unit -- --passWithNoTests
```
Apex tests (ticket 2 onwards): `scripts/test-all.ps1`.

## Demo
TODO (ticket 8).

## Architecture and ADRs
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- [0001 Hosted MCP later](docs/adr/0001-hosted-mcp-later.md)
- [0002 Writes are proposals](docs/adr/0002-proposals.md)
- [0003 Field allowlist](docs/adr/0003-field-allowlist.md)
- [0004 Token from sf CLI](docs/adr/0004-token-from-sf-cli.md)
- [0005 Testing approach](docs/adr/0005-testing-approach.md)
- [0006 Stack and structure](docs/adr/0006-stack-and-structure.md)

## Threat model
TODO (ticket 8): `docs/threat-model.md`.

## Not affiliated
This is a personal portfolio project. It is not affiliated with, endorsed by, or connected to any company. All data is synthetic.
