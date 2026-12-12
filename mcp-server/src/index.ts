#!/usr/bin/env node
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { SalesforceClient } from "./salesforce.js";
import { TOOLS, runTool } from "./tools.js";

export function parseTargetOrg(argv: string[]): string | undefined {
  const i = argv.indexOf("--target-org");
  return i >= 0 ? argv[i + 1] : undefined;
}

const alias = parseTargetOrg(process.argv.slice(2));
if (!alias || alias.startsWith("--")) {
  console.error("Usage: node dist/index.js --target-org <sf-org-alias>");
  process.exit(1);
}

const client = new SalesforceClient(alias);
const server = new McpServer({ name: "governed-crm-tools", version: "0.1.0" });
for (const tool of TOOLS) {
  server.tool(tool.name, tool.description, tool.schema.shape, async (args) => runTool(client, tool, args));
}
await server.connect(new StdioServerTransport());
console.error(`governed-crm-tools ready as org alias ${alias}`);
