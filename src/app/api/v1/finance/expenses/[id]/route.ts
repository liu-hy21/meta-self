import { requireMobileUser } from "@/lib/api-v1/auth";
import { expenseView, readExpenseDraft } from "@/lib/api-v1/finance";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { updateFinanceExpense } from "@/lib/finance-expenses-store";

export const PATCH = apiRoute(async (request, { params }: { params: Promise<{ id: string }> }) => {
  const { id: userId } = await requireMobileUser(request);
  const { id } = await params;
  if (id.length > 191) throw new ApiError("INVALID_REQUEST");
  const result = await updateFinanceExpense(userId, id, await readExpenseDraft(request));
  if (!result) throw new ApiError("NOT_FOUND");
  return expenseView(result);
});
