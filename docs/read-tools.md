# Read tools

Two read tools run in Apex as the calling user. They return only fields from the allowlist.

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

## Never returned

- Opportunity.Description is never on the allowlist.

## Audit

Every call writes one AI_Tool_Call__c row. The row stores a SHA-256 hash of the input, never the raw input.
