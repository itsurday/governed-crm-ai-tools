# 0006 - Stack and structure: SFDX project, PowerShell scripts, Node tooling

Status: Accepted

## Context
The project is Salesforce metadata plus a TypeScript MCP server, built and run on a Windows machine.

## Decision
One repo: a Salesforce DX project in `force-app`, `mcp-server/` as a separate Node package, PowerShell scripts for setup, ESLint 9 flat config and Jest at the root for LWC. Source API 68.0.

## Consequences
- One command (`scripts/setup.ps1`) rebuilds the org from source.
- Scripts are Windows-first; CI only runs Node jobs.
