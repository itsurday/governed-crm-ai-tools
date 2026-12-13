import { z } from "zod";
import { SalesforceClient, SalesforceError } from "./salesforce.js";

const sfId = z.string().regex(/^[a-zA-Z0-9]{15}([a-zA-Z0-9]{3})?$/, "Must be a 15 or 18 character Salesforce id");
const PROPOSE_NOTE = "Creates a proposal only. Nothing changes until the user confirms it in Salesforce.";

export interface ToolDef {
  name: string;
  description: string;
  apexClass: string;
  schema: z.ZodObject<z.ZodRawShape>;
}

export const TOOLS: ToolDef[] = [
  {
    name: "search_accounts",
    description: "Search the Accounts the signed-in user can see, by name or billing city.",
    apexClass: "AiTool_SearchAccounts",
    schema: z.object({ query: z.string().min(2) }),
  },
  {
    name: "get_opportunity_summary",
    description: "Get a summary of one Opportunity the signed-in user can see.",
    apexClass: "AiTool_GetOpportunitySummary",
    schema: z.object({ opportunityId: sfId }),
  },
  {
    name: "list_renewals_due",
    description: "List the signed-in user's Activated Contracts that end within the next N days (default 120).",
    apexClass: "AiTool_ListRenewalsDue",
    schema: z.object({ daysAhead: z.number().int().min(1).max(365).optional() }),
  },
  {
    name: "propose_opportunity_update",
    description: `Propose a change to one field of an Opportunity. ${PROPOSE_NOTE}`,
    apexClass: "AiTool_ProposeOpportunityUpdate",
    schema: z.object({
      opportunityId: sfId,
      field: z.enum(["StageName", "CloseDate", "NextStep", "Amount"]),
      newValue: z.string(),
      reason: z.string().max(255),
    }),
  },
  {
    name: "propose_renewal",
    description: `Propose a renewal for a Contract that ends soon. ${PROPOSE_NOTE}`,
    apexClass: "AiTool_ProposeRenewal",
    schema: z.object({ contractId: sfId, reason: z.string().max(255) }),
  },
];

export interface ToolResult {
  [key: string]: unknown;
  content: Array<{ type: "text"; text: string }>;
  isError?: boolean;
}

const text = (t: string, isError = false): ToolResult => ({ content: [{ type: "text", text: t }], ...(isError ? { isError } : {}) });

/** Calls the Apex action and returns its text. No business rules live here. */
export async function runTool(client: SalesforceClient, tool: ToolDef, args: unknown): Promise<ToolResult> {
  const parsed = tool.schema.safeParse(args);
  if (!parsed.success) return text(`Invalid input: ${parsed.error.issues.map((i) => `${i.path.join(".")}: ${i.message}`).join("; ")}`, true);
  try {
    const out = await client.invokeAction(tool.apexClass, parsed.data);
    const body = out.resultJson ?? out.message ?? JSON.stringify(out);
    const bad = out.outcome === "Denied" || out.outcome === "Error";
    return text(bad ? `${out.outcome}: ${out.message ?? body}` : body, bad);
  } catch (e) {
    return text(e instanceof SalesforceError ? e.message : "Unexpected error", true);
  }
}
