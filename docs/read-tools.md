# Read tools

Three read tools run in Apex as the calling user. They return only fields from the allowlist.

## search_accounts

- Input: query (min 2 characters).
- Object: Account.
- Allowed fields: Id, Name, BillingCity, Industry.
- Row cap: 20.
- Output: outcome, message, rowCount, resultJson.

## get_opportunity_summary

- Input: opportunityId.
- Object: Opportunity.
- Allowed fields: Id, Name, StageName, Amount, CloseDate, NextStep, Product_Line__c, AccountId, Account.Name.
- Extra output: contractEndDate (latest Activated Contract on the same product line, only if the user can see it).
- Row cap: 1.
- A record the user cannot see returns outcome Allowed, rowCount 0, message "Not found".

## list_renewals_due

- Input: daysAhead (integer 1 to 365, optional, default 120). Outside the range the call is Denied with a reason.
- Object: Contract. Only Status Activated, EndDate from today to today + daysAhead, ordered by EndDate.
- Allowed fields: Id, ContractNumber, AccountId, Account.Name, EndDate, Product_Line__c.
- Row cap: 20.
- Scope: Contracts owned by the caller, or by a user in the caller's role or a role below it (see ADR 0012). Record access alone is not enough: a rep who reads an Account also reads its Contracts.
- Free-text fields (Description, SpecialTerms) are never on the allowlist.

## Never returned

- Opportunity.Description is never on the allowlist.

## Audit

Every call writes one AI_Tool_Call__c row. The row stores a SHA-256 hash of the input, never the raw input.
