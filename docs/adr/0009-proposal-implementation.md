# 0009 - How proposals are stored, checked and applied

Status: Accepted

## Context
ADR 0002 says writes are proposals that the same person confirms. This ticket builds it. Several details needed a decision.

## Decision
- **Stale check by timestamp.** A Field Update proposal stores the target's `LastModifiedDate`. Confirm re-reads it. If it differs, the status is `Stale` and nothing changes. A new proposal is cheap, so refusing is safer than merging.
- **One field, user mode.** Confirm updates exactly one field with `Database.update(record, false, AccessLevel.USER_MODE)`. Validation rules, FLS and sharing apply as for the person. A validation error becomes `Failed` with the message in `Failure_Message__c`.
- **Renewal through a Flow.** `AI_Create_Renewal` creates the Opportunity. Admins can change the rules without code. Apex starts it with `Flow.Interview`, after checking that the person sees the Contract and that no renewal Opportunity exists yet.
- **Expiry in a before-save Flow.** `AI_Proposal_Set_Expiry` sets `Pending` and `Expires_At__c` = now + 1 day on create. Confirm checks the time, so no scheduled job is needed. Expired rows stay `Pending` until someone confirms; the list shows them and confirm marks them `Expired`.
- **Allowed edits come from the allowlist.** The propose tool reuses `AI_Field_Allowlist__mdt` (ADR 0003) with the tool name `propose_opportunity_update`.
- **Audit.** Propose tools audit like the read tools. `confirm_proposal` and `reject_proposal` are audited by `AiProposalService`. Audit outcomes stay `Allowed`, `Denied`, `Error`: Applied and Rejected map to `Allowed`, Failed to `Error`, everything else to `Denied`.
- **Duplicate renewals.** The duplicate check sees only what the person sees (Private sharing). A second user could propose the same renewal. Confirm checks again for an existing renewal Opportunity, so only one is created per person's view.
- **Tests.** `LastModifiedDate` has one-second precision, so the Stale test moves the stored timestamp back instead of editing the record twice in one second.

## Consequences
- Proposals older than a day cannot be confirmed.
- Revenue Ops reads proposals, but under Private sharing sees only its own; widening that is a later decision.
