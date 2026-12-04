import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { getLlmSettingsStatus, saveLlmSettings } from "@/lib/llm-config";

const settings = z.object({
  apiKey: z.string().max(512), baseUrl: z.string().max(2048), model: z.string().max(120),
  reasoningEffort: z.enum(["auto", "none", "low", "high", "max"]),
  clearStoredKey: z.boolean(),
});

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return getLlmSettingsStatus(id);
});

export const PUT = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const input = settings.safeParse(await readJson(request));
  if (!input.success) throw new ApiError("INVALID_REQUEST");
  const { clearStoredKey, ...config } = input.data;
  try {
    await saveLlmSettings(id, config, clearStoredKey);
    return { ok: true, status: await getLlmSettingsStatus(id) };
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : "保存失败，请稍后重试。" };
  }
});
