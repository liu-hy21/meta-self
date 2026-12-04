import { requireMobileUser } from "@/lib/api-v1/auth";
import { expenseView, readExpenseDraft } from "@/lib/api-v1/finance";
import { apiRoute } from "@/lib/api-v1/response";
import { createFinanceExpense } from "@/lib/finance-expenses-store";

export const POST = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  return expenseView(await createFinanceExpense(userId, await readExpenseDraft(request)));
});
