# 0003 - Per-channel field allowlist in Custom Metadata on top of FLS

Status: Accepted

## Context
Some fields are fine for a rep to see in the UI but should not be sent to an external AI model, for example free-text notes and internal pricing comments.

## Decision
Keep an allowlist per tool in `AI_Field_Allowlist__mdt`. Any field that is not listed is dropped from tool results.

## Consequences
- Admins change the allowlist without a code deployment.
- Two places to keep in step: a test checks that the allowlist never names a field the rep permission set cannot read.
