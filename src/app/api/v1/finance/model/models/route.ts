import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { listLlmModels } from "@/lib/llm-config";

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const input = z.object({ apiKey: z.string().max(512), baseUrl: z.string().max(2048) }).safeParse(await readJson(request));
  if (!input.success) throw new ApiError("INVALID_REQUEST");
  try {
    return { ok: true, models: await listLlmModels(id, input.data.baseUrl, input.data.apiKey) };
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : "获取模型失败，请稍后重试。" };
  }
});
