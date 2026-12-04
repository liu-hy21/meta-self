import { annualPlanUpdateSchema, getAnnualPlanForUser, saveAnnualPlanForUser } from "@/lib/annual-plan-service";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return getAnnualPlanForUser(user.id);
});

export const PUT = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const input = annualPlanUpdateSchema.safeParse(await readJson(request));
  if (!input.success) throw new ApiError("INVALID_REQUEST");

  const plan = await saveAnnualPlanForUser(user.id, input.data);
  if (!plan) throw new ApiError("VERSION_CONFLICT");
  return plan;
});
