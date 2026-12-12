# Read tools check

Checked 2026-12-12 against scratch org `gcai` as `rep-a` (token from `sf org auth show-access-token`, see token-check.md).

`POST /services/data/v68.0/actions/custom/apex/AiTool_SearchAccounts` with body `{"inputs":[{"query":"Adatum Energy 06"}]}`

Response:

```json
[
  {
    "actionName": "AiTool_SearchAccounts",
    "errors": null,
    "expectedError": false,
    "invocationId": null,
    "isSuccess": true,
    "outcome": null,
    "outputValues": {
      "message": "1 account(s) found",
      "outcome": "Allowed",
      "resultJson": "[{\"Name\":\"Adatum Energy 06\",\"Industry\":null,\"Id\":\"001h900000FI0PmAAL\",\"BillingCity\":\"Milan\"}]",
      "rowCount": 1
    },
    "sortOrder": 0,
    "version": 1
  }
]
```

Only the 4 allowlisted keys (`Id`, `Name`, `BillingCity`, `Industry`) are returned. The call is in the `AI Tool Calls` report (folder `AI Tool Reports`) as Called By = rep-a, seen as `revops`.

## Report check (revops)

Run as `revops` through the Analytics REST API, report `AI Tool Calls` (folder `AI Tool Reports`, shared with role `Revenue_Ops`): 1 row in the last 7 days. Called By = Rep A, Tool = search_accounts, Outcome = Allowed, Row Count = 1, Input Hash = 64 hex characters. `Description` and the raw query are not stored.
