import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { financeExpenseChatResponse } from "@/lib/finance-expense-stream";

export const POST = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  return financeExpenseChatResponse(userId, request, () => { throw new ApiError("INVALID_REQUEST"); });
});
