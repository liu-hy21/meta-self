import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { saveMindProfile } from "@/lib/mind-workspace";

const text = z.string().trim().refine((value) => Buffer.byteLength(value, "utf8") <= 60_000)
  .transform((value) => value || null).nullable().optional();
const patch = z.object({
  emotionWords: text,
  emotionLevel: z.number().int().min(1).max(5).nullable().optional(),
  psycheNote: text,
  stressNote: text,
});

export const PATCH = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const input = patch.safeParse(await readJson(request));
  if (!input.success || !Object.keys(input.data).length) throw new ApiError("INVALID_REQUEST");
  return saveMindProfile(id, input.data);
});
