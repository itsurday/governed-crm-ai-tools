# 0002 - Writes are proposals that the same person confirms

Status: Accepted

## Context
User accountability is a requirement for AI-assisted workflows. Prompt injection can steer an agent, so an agent must not change records on its own.

## Decision
No tool writes CRM records directly. A write tool creates an `AI_Action_Proposal__c`. The person confirms in the LWC inbox. Confirm applies the change as the confirming user, after a stale check on the target's last-modified time.

## Consequences
- One extra click per change.
- No bulk AI writes.
- The audit trail names the person who decided (`Decided_By__c`).
- Validation rules and sharing still apply, because the change runs as the user.
