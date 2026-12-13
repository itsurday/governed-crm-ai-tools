// Smoke test: run the built MCP server as one scratch-org user and call two tools.
// Usage: node scripts/smoke-mcp.mjs --as rep-a|rep-b
// Exit 0 when rep-a gets the Line A opportunity and rep-b gets "Not found"; exit 1 otherwise.
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { Client } from "../mcp-server/node_modules/@modelcontextprotocol/sdk/dist/esm/client/index.js";
import { StdioClientTransport } from "../mcp-server/node_modules/@modelcontextprotocol/sdk/dist/esm/client/stdio.js";

const EXPECTED = ["search_accounts", "get_opportunity_summary", "list_renewals_due", "propose_opportunity_update", "propose_renewal"];
const as = process.argv[process.argv.indexOf("--as") + 1];
if (process.argv.indexOf("--as") < 0 || !["rep-a", "rep-b"].includes(as)) {
  console.error("Usage: node scripts/smoke-mcp.mjs --as rep-a|rep-b");
  process.exit(1);
}

// Admin lookup: a Line A opportunity on an Account that also has a Line B opportunity.
const soql = "SELECT Id, Name, AccountId, Account.Name, RecordType.DeveloperName FROM Opportunity ORDER BY Name";
const sf = process.platform === "win32" ? "sf.cmd" : "sf";
let q;
try {
  q = JSON.parse(execFileSync(sf, ["data", "query", "--target-org", "gcai", "--json", "--query", process.platform === "win32" ? `"${soql}"` : soql], { encoding: "utf8", shell: process.platform === "win32", stdio: ["ignore", "pipe", "ignore"] }));
} catch (e) {
  console.error("Admin query on org gcai failed");
  process.exit(1);
}
const rows = q.result.records;
const lineB = new Set(rows.filter((r) => r.RecordType?.DeveloperName === "Line_B").map((r) => r.AccountId));
const opp = rows.find((r) => r.RecordType?.DeveloperName === "Line_A" && lineB.has(r.AccountId));
if (!opp) { console.error("No shared-Account Line A opportunity found"); process.exit(1); }
console.log(`Opportunity: ${opp.Id} (${opp.Name}) on Account "${opp.Account.Name}"`);

// Admin lookup: which product line each Contract belongs to, to check that the reps see only their own.
let lineOf;
try {
  const cq = "SELECT ContractNumber, Product_Line__c FROM Contract";
  const c = JSON.parse(execFileSync(sf, ["data", "query", "--target-org", "gcai", "--json", "--query", process.platform === "win32" ? `"${cq}"` : cq], { encoding: "utf8", shell: process.platform === "win32", stdio: ["ignore", "pipe", "ignore"] }));
  lineOf = new Map(c.result.records.map((r) => [r.ContractNumber, r.Product_Line__c]));
} catch (e) {
  console.error("Admin Contract query on org gcai failed");
  process.exit(1);
}

const transport = new StdioClientTransport({
  command: process.execPath,
  args: [fileURLToPath(new URL("../mcp-server/dist/index.js", import.meta.url)), "--target-org", as],
  stderr: "inherit",
});
const client = new Client({ name: "smoke", version: "0.1.0" });
let exit = 1;
try {
  await client.connect(transport);
  const names = (await client.listTools()).tools.map((t) => t.name);
  console.log(`listTools(): ${names.join(", ")}`);
  const toolsOk = names.length === 5 && EXPECTED.every((n) => names.includes(n));

  const search = await client.callTool({ name: "search_accounts", arguments: { query: opp.Account.Name } });
  console.log(`search_accounts as ${as} (isError=${!!search.isError}):\n${search.content[0].text}`);
  const summary = await client.callTool({ name: "get_opportunity_summary", arguments: { opportunityId: opp.Id } });
  const text = summary.content[0].text;
  console.log(`get_opportunity_summary as ${as} (isError=${!!summary.isError}):\n${text}`);

  const renewals = await client.callTool({ name: "list_renewals_due", arguments: { daysAhead: 120 } });
  console.log(`list_renewals_due(120) as ${as} (isError=${!!renewals.isError}):\n${renewals.content[0].text}`);
  let renewalsOk = !renewals.isError;
  if (renewalsOk) {
    const mine = JSON.parse(renewals.content[0].text).map((r) => r.ContractNumber);
    console.log(`Contract numbers as ${as}: ${mine.join(", ") || "(none)"}`);
    renewalsOk = mine.length > 0 && mine.every((n) => lineOf.get(n) === (as === "rep-a" ? "Line A" : "Line B"));
  }

  // An Opportunity the user cannot see is denied and logged as Outcome Denied (feeds the dashboard).
  const denied = await client.callTool({ name: "propose_opportunity_update", arguments: { opportunityId: "006000000000000AAA", field: "NextStep", newValue: "x", reason: "Smoke test: expected denial" } });
  console.log(`propose_opportunity_update(unknown opportunity) as ${as} (isError=${!!denied.isError}):\n${denied.content[0].text}`);

  const denied2 = await client.callTool({ name: "propose_renewal", arguments: { contractId: "800000000000000AAA", reason: "Smoke test: expected denial" } });
  console.log(`propose_renewal(unknown contract) as ${as} (isError=${!!denied2.isError}):\n${denied2.content[0].text}`);

  const gotIt = !summary.isError && text.includes(opp.Id);
  const notFound = /not found/i.test(text);
  const behaves = as === "rep-a" ? gotIt : notFound;
  console.log(`RESULT as ${as}: ${behaves && toolsOk && renewalsOk ? "PASS" : "FAIL"} (expected ${as === "rep-a" ? "the opportunity" : "Not found"})`);
  exit = behaves && toolsOk && renewalsOk ? 0 : 1;
} catch (e) {
  console.error(`Smoke failed: ${e.message}`);
} finally {
  await client.close().catch(() => {});
}
process.exit(exit);
