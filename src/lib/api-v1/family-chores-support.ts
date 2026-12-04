import { z } from "zod";
import { ApiError, readJson } from "@/lib/api-v1/response";

const bytesFit = (text: string) => Buffer.byteLength(text, "utf8") <= 65535;
export const choreInput = z.object({
  cadence: z.enum(["DAILY", "WEEKLY", "MONTHLY"]),
  text: z.string().trim().min(1).refine(bytesFit),
});

export const supportInput = z.object({
  device: z.string().trim().min(1).max(191),
  contact: z.string().trim().refine(bytesFit).nullish().transform((value) => value || null),
});

export async function familyInput<T>(request: Request, schema: z.ZodType<T>) {
  const result = schema.safeParse(await readJson(request));
  if (!result.success) throw new ApiError("INVALID_REQUEST");
  return result.data;
}

export function requireFamilyRecordID(id: string) {
  if (!id || id.length > 191) throw new ApiError("INVALID_REQUEST");
}
