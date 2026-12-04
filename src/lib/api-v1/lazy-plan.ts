import { z } from "zod";
import { mobileLazyPlan, writeFamilyLazyPlan } from "@/lib/family-lazy-store";
import { ApiError, readJson } from "./response";

const draft = z.object({
  name: z.string(), category: z.string(), materials: z.string(), steps: z.string(),
});

export async function saveMobileLazyPlan(userId: string, request: Request, id?: string) {
  const input = draft.safeParse(await readJson(request));
  if (!input.success) throw new ApiError("INVALID_REQUEST");
  const result = await writeFamilyLazyPlan(userId, input.data, id);
  if ("error" in result) throw new ApiError(result.code);
  return mobileLazyPlan(result.plan);
}
