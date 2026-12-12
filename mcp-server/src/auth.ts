import { execFile } from "node:child_process";

export interface Credentials {
  instanceUrl: string;
  accessToken: string;
}

const ALIAS = /^[A-Za-z0-9_.@-]+$/;

function runSf(args: string[]): Promise<string> {
  return new Promise((resolve, reject) => {
    // shell is needed on Windows, where the CLI is sf.cmd. Arguments are fixed and the alias is validated.
    execFile("sf", args, { shell: process.platform === "win32", maxBuffer: 10_000_000 }, (err, stdout) => {
      if (err) reject(new Error(`sf ${args[0]} ${args[1]} failed`));
      else resolve(String(stdout));
    });
  });
}

/**
 * Gets the session of the signed-in user from the Salesforce CLI (see docs/notes/token-check.md).
 * `org display` gives the instance URL; `auth show-access-token` gives the real token.
 * The token is kept in memory only and is never logged.
 */
export async function getCredentials(alias: string): Promise<Credentials> {
  if (!ALIAS.test(alias)) throw new Error("Invalid --target-org alias");
  const display = JSON.parse(await runSf(["org", "display", "--target-org", alias, "--json"]));
  const tokenOut = JSON.parse(await runSf(["org", "auth", "show-access-token", "--target-org", alias, "--json"]));
  const instanceUrl: string | undefined = display?.result?.instanceUrl;
  const accessToken: string | undefined = tokenOut?.result?.accessToken;
  if (!instanceUrl || !accessToken) throw new Error(`No session for org alias "${alias}"`);
  return { instanceUrl, accessToken };
}
