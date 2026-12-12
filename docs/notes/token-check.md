# Token check (spec risk 2)

Checked 2026-12-12 with Salesforce CLI 2.159.7 against scratch org `gcai`, users `rep-a` and `rep-b`.

## Result

| Question | `sf org display --target-org rep-a --json` | `sf org auth show-access-token --target-org rep-a --json` |
|---|---|---|
| `result.instanceUrl` present? | Yes (`https://<name>.scratch.my.salesforce.com`) | No (only `accessToken`) |
| `result.accessToken` present? | **No, redacted.** The value is the text `[REDACTED] Use 'sf org auth show-access-token' to view` (54 characters). Using it gives HTTP 401. | **Yes**, a real 112-character session token. |
| `result.apiVersion` present? | Yes (`68.0`) | No |

A REST call with the token from `show-access-token` and the `instanceUrl` from `display` returned HTTP 200 for both `rep-a` and `rep-b`. Generated users work without `sf org login web`.

## Method for ticket 6 (MCP server `auth.ts`)

Run both commands without a shell prompt, once per server start (and again after an HTTP 401, because the CLI refreshes the token when it needs to):

1. `sf org display --target-org <alias> --json` -> read `result.instanceUrl` and `result.apiVersion`.
2. `sf org auth show-access-token --target-org <alias> --json` -> read `result.accessToken`. The `--json` flag skips the confirmation prompt.
3. Call `POST {instanceUrl}/services/data/v{apiVersion}/actions/custom/apex/<Class>` with header `Authorization: Bearer <accessToken>`.

Rules: hold the token in memory only. Never log it, never write it to a file, never put it in a tool result. Do not use `sf org login web` or a stored password.

Use `execFile` with an argument array (`sf.cmd` on Windows) instead of a shell string.
