import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute, readJson } from "@/lib/api-v1/response";
import { generateMcpToken, getMcpTokenStatus, revokeMcpToken } from "@/lib/mcp/token-store";

const createInput = z.object({
  ttlDays: z.number().int().min(1).max(30).optional(),
});

export const GET = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  return getMcpTokenStatus(user.id);
});

export const POST = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  const raw = await readJson(request).catch(() => ({}));
  const parsed = createInput.safeParse(raw);
  const ttlDays = parsed.success ? (parsed.data.ttlDays ?? 3) : 3;
  return generateMcpToken(user.id, ttlDays);
});

export const DELETE = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  return revokeMcpToken(user.id);
});
