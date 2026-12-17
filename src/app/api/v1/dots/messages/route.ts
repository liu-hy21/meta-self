import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { runDotAgentTurn } from "@/lib/dots-agent";

export const runtime = "nodejs";

export const POST = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  const body = await readJson(request);
  if (!body || typeof body !== "object") throw new ApiError("INVALID_REQUEST");
  const { content, clientId } = body as { content?: unknown; clientId?: unknown };
  if (typeof content !== "string" || !content.trim()) throw new ApiError("INVALID_REQUEST");
  return runDotAgentTurn(user.id, {
    content,
    clientId: typeof clientId === "string" ? clientId : null,
  });
});
