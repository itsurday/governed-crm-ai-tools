# 0007 - Contract stays Private; peer read is checked outside Apex tests

Status: Accepted

## Context
The spec asked for Contract `ControlledByParent`. The org rejects that value for Contract ("not a valid sharing model") and does not allow Contract sharing rules. Also, Apex tests do not create criteria-based sharing rows, so a test cannot prove that a Line A rep reads a peer's Line A opportunity.

## Decision
- Contract uses the platform default, Private (not set in source). Seed Contracts are owned by the rep of their line, so reps and the line manager (role hierarchy) read them.
- Revenue Ops does not read Contracts through sharing. `View All` on Contract needs `View All` on Account, which would break the separation. Renewal tools run as the rep, so this is not needed for the MVP.
- `AccessModelTest` proves the cases that Apex can prove. `scripts/verify-access.ps1` proves the peer read against the seeded org as the real users.
- The `Admin` profile is deployed with record type access, `Account.AccountNumber` and Delete Activated Contracts, so the seed script can run and re-run as the admin.

## Consequences
- The security model document lists Contract as Private.
- Contract visibility for Revenue Ops is a known gap to revisit if a ticket needs it.
