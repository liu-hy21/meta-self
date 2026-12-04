import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { saveWorkProfile } from "@/lib/work-store";

const shortField = z.string().trim().max(191).transform((value) => value || null).nullable().optional();
const longField = z.string().trim().refine((value) => Buffer.byteLength(value, "utf8") <= 65_535)
  .transform((value) => value || null).nullable().optional();
const patch = z.object({
  companyName: shortField, department: shortField, role: shortField, joinedOn: shortField,
  proficient: longField, learning: longField, retired: longField, studyHistory: longField,
}).strict();

export const PATCH = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const result = patch.safeParse(await readJson(request));
  if (!result.success || Object.keys(result.data).length === 0) throw new ApiError("INVALID_REQUEST");
  return saveWorkProfile(id, result.data);
});
