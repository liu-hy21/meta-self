import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { saveFinancePlan } from "@/lib/finance-plans-store";

export const PUT = apiRoute(async (request, { params }: { params: Promise<{ kind: string }> }) => {
  const { id: userId } = await requireMobileUser(request);
  const { kind } = await params;
  if (kind !== "qqq" && kind !== "gold") throw new ApiError("NOT_FOUND");
  const decimal = z.string().max(40);
  const result = z.object({ highPrice: decimal, firstDrawdownPct: decimal, fifthDrawdownPct: decimal, cash: decimal })
    .safeParse(await readJson(request));
  if (!result.success) throw new ApiError("INVALID_REQUEST");
  return saveFinancePlan(userId, kind, result.data);
});
