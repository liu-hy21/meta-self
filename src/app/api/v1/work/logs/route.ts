import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { appendWorkLog } from "@/lib/work-store";

const logField = z.string().trim().refine((value) => Buffer.byteLength(value, "utf8") <= 65_535).optional();
const logInput = z.object({ occasion: logField, outcome: logField, nextChange: logField }).strict();

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const result = logInput.safeParse(await readJson(request));
  if (!result.success || !Object.values(result.data).some(Boolean)) throw new ApiError("INVALID_REQUEST");
  const { occasion, outcome, nextChange } = result.data;
  return appendWorkLog(id, { occasion: occasion || null, outcome: outcome || null, nextChange: nextChange || null });
});
