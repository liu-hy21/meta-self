import { speakingTools } from "@/lib/speaking/contracts";
import { createHash, timingSafeEqual } from "node:crypto";
import { readFile } from "node:fs/promises";
import { z } from "zod";
import { handleMcpRequest } from "@/lib/mcp/protocol";

export const runtime = "nodejs";

const access = z.object({
  userId: z.string().min(1),
  digest: z.string().regex(/^[a-f0-9]{64}$/),
  expiresAt: z.iso.datetime(),
});
const call = z.strictObject({
  name: z.string().regex(/^[a-zA-Z0-9_-]{1,100}$/),
  arguments: z.record(z.string(), z.unknown()).optional(),
});

function json(body: unknown, status = 200) {
  return Response.json(body, { status, headers: { "Cache-Control": "private, no-store" } });
}

// Separate from mobile sessions and the read-only ideas credential.
// Only allow single MCP tool operations, never raw SQL, resources or arbitrary RPC.
export async function POST(request: Request) {
  const token = request.headers.get("authorization")?.match(/^Bearer ((?:hub|speak)_[a-f0-9]{64})$/)?.[1];
  if (!token) return json({ error: "Unauthorized" }, 401);
  const scoped = token.startsWith("speak_");
  const key = await readFile(scoped ? "storage/chatgpt-speaking.json" : "storage/chatgpt-hub.json", "utf8")
    .then(raw => access.parse(JSON.parse(raw))).catch(() => null);
  if (!key || Date.parse(key.expiresAt) <= Date.now() ||
      !timingSafeEqual(createHash("sha256").update(token).digest(), Buffer.from(key.digest, "hex"))) {
    return json({ error: "Unauthorized" }, 401);
  }
  const body = await request.json().catch(() => null);
  const listing = z.strictObject({ list: z.literal(true) }).safeParse(body);
  const action = call.safeParse(body);
  if (!listing.success && !action.success) return json({ error: "Invalid request" }, 400);
  if (scoped) {
    if (listing.success) return json({ tools: speakingTools });
    if (!speakingTools.some(t => t.name === action.data?.name)) return json({error: "Forbidden"}, 403);
  }
  const result = await handleMcpRequest({
    jsonrpc: "2.0", id: 1, method: listing.success ? "tools/list" : "tools/call",
    params: action.data,
  }, key.userId);
  if (!result || result.error) return json({ error: "Invalid tool request" }, 400);
  return json(result.result);
}
