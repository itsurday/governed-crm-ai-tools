# 0010. AI Proposals inbox as one LWC on Home and Opportunity pages

Status: accepted

## Decision
- One LWC, `aiProposalInbox`, wires `AiProposalService.listMyPending` and calls `confirm` / `reject` imperatively. It then toasts the returned status and calls `refreshApex`.
- The wire sends `recordId: null` on Home. An undefined reactive parameter stops an Apex wire from running, so the component maps `undefined` to `null` (found while testing as rep-a).
- Only standard base components. No custom styling beyond SLDS utility classes.
- FlexiPages `AI_Sales_Home` and `AI_Opportunity_Record_Page` are in source. The Opportunity page is the org default through an `actionOverrides` entry in `Opportunity.object-meta.xml`.

## Consequences
- The Home page is the Sales app default through an `actionOverrides` entry (`pageOrSobjectType` standard-home) in `applications/standard__LightningSales.app-meta.xml`, so `scripts/setup.ps1` needs no manual Lightning App Builder step. This replaced a manual activation that the fresh-org check on 2026-12-12 showed was missing.
- The proposal object stores the target record Id, not its name. The link text is the Id. Showing the name needs an Apex change (out of scope for this ticket).
