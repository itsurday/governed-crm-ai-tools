import { beforeEach, describe, expect, it, vi } from "vitest";

const { execFile } = vi.hoisted(() => ({ execFile: vi.fn() }));
vi.mock("node:child_process", () => ({ execFile }));

import { getCredentials } from "../src/auth.js";

beforeEach(() => {
  execFile.mockReset();
  execFile.mockImplementation((_cmd: string, args: string[], _opts: unknown, cb: (e: Error | null, out: string) => void) => {
    const json = args[1] === "display"
      ? { result: { instanceUrl: "https://x.my.salesforce.com", accessToken: "[REDACTED]" } }
      : { result: { accessToken: "REAL-TOKEN" } };
    cb(null, JSON.stringify(json));
  });
});

describe("getCredentials", () => {
  it("takes the url from org display and the token from show-access-token", async () => {
    await expect(getCredentials("rep-a")).resolves.toEqual({ instanceUrl: "https://x.my.salesforce.com", accessToken: "REAL-TOKEN" });
    expect(execFile.mock.calls[0][1]).toEqual(["org", "display", "--target-org", "rep-a", "--json"]);
    expect(execFile.mock.calls[1][1]).toEqual(["org", "auth", "show-access-token", "--target-org", "rep-a", "--json"]);
  });

  it("rejects an alias with shell characters before running anything", async () => {
    await expect(getCredentials("a; rm -rf /")).rejects.toThrow("Invalid");
    expect(execFile).not.toHaveBeenCalled();
  });

  it("does not put the CLI output in the error", async () => {
    execFile.mockImplementation((_c: string, _a: string[], _o: unknown, cb: (e: Error | null) => void) => cb(new Error("REAL-TOKEN leaked")));
    await expect(getCredentials("rep-a")).rejects.toThrow(/failed$/);
  });
});
