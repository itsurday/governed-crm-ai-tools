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
