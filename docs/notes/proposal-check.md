# Proposal check

Checked 2026-12-12 against scratch org `gcai` as `rep-a` (token from `sf org auth show-access-token`, see token-check.md). Seed data only.

Steps: query one Line A Opportunity, POST the propose tool, query the Opportunity again. Output of the run:

```
BEFORE {"Id": "006h9000002GahdAAC", "Name": "Opportunity 01 Line A", "StageName": "Prospecting"}
POST /actions/custom/apex/AiTool_ProposeOpportunityUpdate {"inputs": [{"opportunityId": "006h9000002GahdAAC", "field": "StageName", "newValue": "Qualification", "reason": "Customer asked for a quote (synthetic check)"}]}
[
  {
    "actionName": "AiTool_ProposeOpportunityUpdate",
    "errors": null,
    "expectedError": false,
    "invocationId": null,
    "isSuccess": true,
    "outcome": null,
    "outputValues": {
      "message": "Proposal created. The person must confirm it before anything changes.",
      "outcome": "Allowed",
      "proposalId": "a01h900000FIRXNAA5"
    },
    "sortOrder": 0,
    "version": 1
  }
]
AFTER "Prospecting" Id 006h9000002GahdAAC
PROPOSALS [
 {
  "Id": "a01h900000FIRXNAA5",
  "Name": "PROP-000077",
  "Status__c": "Pending",
  "Type__c": "Field Update",
  "Field__c": "StageName",
  "Old_Value__c": "Prospecting",
  "New_Value__c": "Qualification",
  "Expires_At__c": "2026-12-13T06:47:13.000+0000"
 }
]
```

The POST returned a `proposalId`. The Opportunity `StageName` is still `Prospecting` afterwards. Only the proposal row exists, in status `Pending`.

The Pending proposal `PROP-000077` stays in the org for ticket 5. It expires one day after creation (`Expires_At__c`). If it has expired, create a new one with the same POST.
