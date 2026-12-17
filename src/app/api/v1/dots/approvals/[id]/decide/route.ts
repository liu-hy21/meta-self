import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { decideDotApproval } from "@/lib/dots-agent";

export const runtime = "nodejs";

export const POST = apiRoute(async (request: Request, context: { params: Promise<{ id: string }> }) => {
  const user = await requireMobileUser(request);
  const { id } = await context.params;
  const body = await readJson(request);
  if (!body || typeof body !== "object") throw new ApiError("INVALID_REQUEST");
  const { decision, note } = body as { decision?: unknown; note?: unknown };
  if (decision !== "approve" && decision !== "reject") throw new ApiError("INVALID_REQUEST");
  const result = await decideDotApproval(user.id, id, decision, typeof note === "string" ? note : undefined);
  if (!result) throw new ApiError("NOT_FOUND");
  return result.workspace;
});
