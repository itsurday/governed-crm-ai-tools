import { spawnSync } from "node:child_process";
import { describe, expect, it } from "vitest";

describe("index", () => {
  it("exits non-zero with a usage message when --target-org is missing", () => {
    const r = spawnSync(process.execPath, ["dist/index.js"], { encoding: "utf8" });
    expect(r.status).not.toBe(0);
    expect(r.stderr).toContain("Usage");
    expect(r.stdout).toBe("");
  });
});
