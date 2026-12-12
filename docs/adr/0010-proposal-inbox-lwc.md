# 0010. AI Proposals inbox as one LWC on Home and Opportunity pages

Status: accepted

## Decision
- One LWC, `aiProposalInbox`, wires `AiProposalService.listMyPending` and calls `confirm` / `reject` imperatively. It then toasts the returned status and calls `refreshApex`.
- The wire sends `recordId: null` on Home. An undefined reactive parameter stops an Apex wire from running, so the component maps `undefined` to `null` (found while testing as rep-a).
- Only standard base components. No custom styling beyond SLDS utility classes.
- FlexiPages `AI_Sales_Home` and `AI_Opportunity_Record_Page` are in source. The Opportunity page is the org default through an `actionOverrides` entry in `Opportunity.object-meta.xml`.

## Consequences
- Home page activation cannot be deployed from source. After the first deploy, an admin runs Lightning App Builder > AI Sales Home > Activation > Assign as Org Default, and also assigns it as App Default for Sales, because the Sales app has its own default Home that overrides the org default. This was done once in the `gcai` scratch org.
- The proposal object stores the target record Id, not its name. The link text is the Id. Showing the name needs an Apex change (out of scope for this ticket).
