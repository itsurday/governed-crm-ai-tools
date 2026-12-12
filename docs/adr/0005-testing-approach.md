# 0005 - Layered tests: Apex in the org, Jest and vitest in CI

Status: Accepted

## Context
Apex tests need a scratch org, which CI does not have. LWC and MCP server code can run without one.

## Decision
Apex tests (with `runAs` per user) run through `scripts/test-all.ps1` against the scratch org. Jest (LWC), vitest (MCP server, mocked fetch) and ESLint run in GitHub Actions. Tests are written before the code they cover.

## Consequences
- CI is green without org credentials; no secrets in GitHub.
- Apex coverage is checked locally, not in CI.
