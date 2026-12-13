# 0012 - list_renewals_due scopes Contracts to the caller's role tree

Status: Accepted

## Context
Contract is Private ([ADR 0007](0007-contract-private-and-test-limits.md)), yet in the scratch org a rep who can read an Account also reads that Account's Contracts, even when a rep of the other line owns them. `rep-a` read all 12 seed Contracts, so `USER_MODE` alone did not give "my contracts". The spec needs a Line A rep to see Line A renewals only.

## Decision
`AiTool_ListRenewalsDue` adds a filter: the Contract owner is the caller, or holds the caller's role or a role below it. Peers share a role, as they share Opportunities. `USER_MODE` stays on, so the filter can only narrow the result.

## Consequences
- Reps see their line, managers see their reps, a user with no role sees only own Contracts. Revenue Ops (no Contract owner in its tree) gets none, the known gap in ADR 0007.
- The rule lives in Apex, not in sharing settings. It is one more thing to keep in step with the role tree.
- `AiListRenewalsDueTest` covers both lines.
