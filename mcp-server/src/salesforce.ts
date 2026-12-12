import { readFileSync } from "node:fs";
import { getCredentials, type Credentials } from "./auth.js";

export class SalesforceError extends Error {
  constructor(
    message: string,
    readonly kind: "http" | "action",
    readonly status?: number,
  ) {
    super(message);
    this.name = "SalesforceError";
  }
}

export function readApiVersion(): string {
  const url = new URL("../../sfdx-project.json", import.meta.url);
  return JSON.parse(readFileSync(url, "utf8")).sourceApiVersion as string;
}

export interface ActionOutput {
  outcome?: string;
  message?: string;
  resultJson?: string;
  proposalId?: string;
  rowCount?: number;
  [key: string]: unknown;
}

export class SalesforceClient {
  private creds?: Credentials;
  constructor(
    private readonly alias: string,
    private readonly apiVersion: string = readApiVersion(),
  ) {}

  async invokeAction(className: string, inputs: Record<string, unknown>): Promise<ActionOutput> {
    let res = await this.post(className, inputs, false);
    if (res.status === 401) res = await this.post(className, inputs, true);
    if (!res.ok) throw new SalesforceError(`Salesforce returned HTTP ${res.status}`, "http", res.status);
    const body = (await res.json()) as Array<{ isSuccess: boolean; outputValues?: ActionOutput; errors?: Array<{ message: string }> }>;
    const first = body[0];
    if (!first || !first.isSuccess) {
      throw new SalesforceError(first?.errors?.[0]?.message ?? "Action failed", "action");
    }
    return first.outputValues ?? {};
  }

  private async post(className: string, inputs: Record<string, unknown>, refresh: boolean): Promise<Response> {
    if (!this.creds || refresh) this.creds = await getCredentials(this.alias);
    const { instanceUrl, accessToken } = this.creds;
    return fetch(`${instanceUrl}/services/data/v${this.apiVersion}/actions/custom/apex/${className}`, {
      method: "POST",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
      body: JSON.stringify({ inputs: [inputs] }),
    });
  }
}
