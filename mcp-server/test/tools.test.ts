import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const { getCredentials } = vi.hoisted(() => ({ getCredentials: vi.fn() }));
vi.mock("../src/auth.js", () => ({ getCredentials }));

import { SalesforceClient } from "../src/salesforce.js";
import { TOOLS, runTool } from "../src/tools.js";

const OPP = "006000000000001AAA";
const TOKEN = "SECRET-TOKEN-123";
const tool = (n: string) => TOOLS.find((t) => t.name === n)!;
const ok = (out: object) => new Response(JSON.stringify([{ isSuccess: true, outputValues: out }]), { status: 200 });

let fetchMock: ReturnType<typeof vi.fn>;
let stderr: string[];
beforeEach(() => {
  getCredentials.mockReset().mockResolvedValue({ instanceUrl: "https://x.my.salesforce.com", accessToken: TOKEN });
  fetchMock = vi.fn();
  vi.stubGlobal("fetch", fetchMock);
  stderr = [];
  vi.spyOn(console, "error").mockImplementation((...a) => void stderr.push(a.join(" ")));
});
afterEach(() => vi.restoreAllMocks());

const client = () => new SalesforceClient("rep-a", "68.0");

describe("tools", () => {
  it("lists exactly the 5 tools", () => {
    expect(TOOLS.map((t) => t.name)).toEqual(["search_accounts", "get_opportunity_summary", "list_renewals_due", "propose_opportunity_update", "propose_renewal"]);
  });

  it.each([
    ["search_accounts", { query: "Acme" }, "AiTool_SearchAccounts"],
    ["get_opportunity_summary", { opportunityId: OPP }, "AiTool_GetOpportunitySummary"],
    ["list_renewals_due", { daysAhead: 90 }, "AiTool_ListRenewalsDue"],
    ["propose_opportunity_update", { opportunityId: OPP, field: "StageName", newValue: "Closed Won", reason: "r" }, "AiTool_ProposeOpportunityUpdate"],
    ["propose_renewal", { contractId: "800000000000001AAA", reason: "r" }, "AiTool_ProposeRenewal"],
  ])("%s posts to the right Apex action", async (name, args, cls) => {
    fetchMock.mockResolvedValue(ok({ outcome: "Success", resultJson: "[]" }));
    const res = await runTool(client(), tool(name), args);
    const [url, init] = fetchMock.mock.calls[0];
    expect(url).toBe(`https://x.my.salesforce.com/services/data/v68.0/actions/custom/apex/${cls}`);
    expect(JSON.parse(init.body)).toEqual({ inputs: [args] });
    expect(init.headers.Authorization).toBe(`Bearer ${TOKEN}`);
    expect(res.isError).toBeUndefined();
  });

  it("list_renewals_due accepts no input and rejects a window outside 1..365", async () => {
    fetchMock.mockResolvedValue(ok({ outcome: "Allowed", resultJson: "[]" }));
    expect((await runTool(client(), tool("list_renewals_due"), {})).isError).toBeUndefined();
    expect(JSON.parse(fetchMock.mock.calls[0][1].body)).toEqual({ inputs: [{}] });
    for (const daysAhead of [0, 366, 1.5]) {
      expect((await runTool(client(), tool("list_renewals_due"), { daysAhead })).isError).toBe(true);
    }
  });

  it("returns resultJson as text", async () => {
    fetchMock.mockResolvedValue(ok({ outcome: "Success", resultJson: '[{"Name":"A"}]' }));
    const res = await runTool(client(), tool("search_accounts"), { query: "ab" });
    expect(res.content[0]).toEqual({ type: "text", text: '[{"Name":"A"}]' });
  });

  it("rejects a bad id and a field outside the enum without calling Salesforce", async () => {
    const a = await runTool(client(), tool("get_opportunity_summary"), { opportunityId: "bad" });
    const b = await runTool(client(), tool("propose_opportunity_update"), { opportunityId: OPP, field: "OwnerId", newValue: "x", reason: "r" });
    expect(a.isError).toBe(true);
    expect(b.isError).toBe(true);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("rejects a query shorter than 2 and a reason over 255", async () => {
    expect((await runTool(client(), tool("search_accounts"), { query: "a" })).isError).toBe(true);
    expect((await runTool(client(), tool("propose_renewal"), { contractId: "800000000000001AAA", reason: "x".repeat(256) })).isError).toBe(true);
  });

  it("propose tools say nothing changes until the user confirms", () => {
    for (const n of ["propose_opportunity_update", "propose_renewal"]) {
      expect(tool(n).description).toContain("Creates a proposal only. Nothing changes until the user confirms it in Salesforce.");
    }
  });

  it("turns a Denied outcome into isError", async () => {
    fetchMock.mockResolvedValue(ok({ outcome: "Denied", message: "Not found" }));
    const res = await runTool(client(), tool("get_opportunity_summary"), { opportunityId: OPP });
    expect(res.isError).toBe(true);
    expect(res.content[0].text).toContain("Not found");
  });

  it("turns isSuccess false and HTTP errors into isError", async () => {
    fetchMock.mockResolvedValueOnce(new Response(JSON.stringify([{ isSuccess: false, errors: [{ message: "boom" }] }]), { status: 200 }));
    expect((await runTool(client(), tool("search_accounts"), { query: "ab" })).isError).toBe(true);
    fetchMock.mockResolvedValueOnce(new Response("{}", { status: 500 }));
    const res = await runTool(client(), tool("search_accounts"), { query: "ab" });
    expect(res.isError).toBe(true);
    expect(res.content[0].text).toContain("500");
  });

  it("refreshes the token once on 401 and retries once", async () => {
    getCredentials
      .mockResolvedValueOnce({ instanceUrl: "https://x.my.salesforce.com", accessToken: "old" })
      .mockResolvedValueOnce({ instanceUrl: "https://x.my.salesforce.com", accessToken: "new" });
    fetchMock.mockResolvedValueOnce(new Response("[]", { status: 401 })).mockResolvedValueOnce(ok({ outcome: "Success", resultJson: "[]" }));
    const res = await runTool(client(), tool("search_accounts"), { query: "ab" });
    expect(res.isError).toBeUndefined();
    expect(getCredentials).toHaveBeenCalledTimes(2);
    expect(fetchMock).toHaveBeenCalledTimes(2);
    expect(fetchMock.mock.calls[1][1].headers.Authorization).toBe("Bearer new");
  });

  it("gives up after one retry on repeated 401", async () => {
    fetchMock.mockResolvedValue(new Response("[]", { status: 401 }));
    const res = await runTool(client(), tool("search_accounts"), { query: "ab" });
    expect(res.isError).toBe(true);
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("never writes the token to stderr", async () => {
    fetchMock.mockResolvedValue(new Response("[]", { status: 401 }));
    const res = await runTool(client(), tool("search_accounts"), { query: "ab" });
    expect(stderr.join("\n")).not.toContain(TOKEN);
    expect(JSON.stringify(res)).not.toContain(TOKEN);
  });
});
