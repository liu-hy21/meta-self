import readline from "node:readline";
import { prisma } from "../src/lib/db";
import { handleMcpRequest, type JsonRpcRequest } from "../src/lib/mcp/protocol";

async function resolveLocalUserId(): Promise<string> {
  const email = process.env.METASELF_MCP_USER_EMAIL?.trim();
  const user = email
    ? await prisma.user.findUnique({ where: { email }, select: { id: true } })
    : await prisma.user.findFirst({ select: { id: true }, orderBy: { createdAt: "asc" } });
  if (!user) {
    throw new Error("No MetaSelf user found in database. Set METASELF_MCP_USER_EMAIL or seed the database.");
  }
  return user.id;
}

async function main() {
  const userId = await resolveLocalUserId();
  const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });

  rl.on("line", async (line) => {
    const trimmed = line.trim();
    if (!trimmed) return;
    try {
      const req = JSON.parse(trimmed) as JsonRpcRequest;
      const res = await handleMcpRequest(req, userId);
      if (res !== null) {
        process.stdout.write(JSON.stringify(res) + "\n");
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : "Parse error";
      process.stdout.write(
        JSON.stringify({ jsonrpc: "2.0", id: null, error: { code: -32700, message } }) + "\n",
      );
    }
  });
}

main().catch((error) => {
  process.stderr.write(`[metaself-mcp] fatal: ${error instanceof Error ? error.message : String(error)}\n`);
  process.exit(1);
});
