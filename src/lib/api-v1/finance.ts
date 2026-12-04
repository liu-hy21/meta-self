import { FinanceLargeExpenseType } from "@prisma/client";
import { z } from "zod";
import { ApiError, readJson } from "@/lib/api-v1/response";
import { financeLargeExpenseCategoryStatus } from "@/lib/finance-large-expense-limits";

const expenseInput = z.object({
  title: z.string().trim().min(1),
  occurredOn: z.iso.date(),
  amountYuan: z.string().trim().regex(/^\d+(?:\.\d{1,2})?$/),
  type: z.enum(FinanceLargeExpenseType),
});

export async function readExpenseDraft(request: Request) {
  const result = expenseInput.safeParse(await readJson(request));
  if (!result.success) throw new ApiError("INVALID_REQUEST");
  const amountMinor = Math.round(Number(result.data.amountYuan) * 100);
  if (!Number.isSafeInteger(amountMinor) || amountMinor <= 0 || amountMinor > 2_147_483_647) {
    throw new ApiError("INVALID_REQUEST");
  }
  return {
    title: result.data.title.slice(0, 120), amountMinor, type: result.data.type,
    occurredOn: new Date(result.data.occurredOn + "T00:00:00.000Z"),
  };
}

export function expenseView(item: { id: string; title: string; type: FinanceLargeExpenseType; amountMinor: number; occurredOn: Date }) {
  return {
    id: item.id, title: item.title, type: item.type, amountMinor: item.amountMinor,
    occurredOn: item.occurredOn.toISOString().slice(0, 10),
  };
}

export function expenseTypeTotal(item: { type: FinanceLargeExpenseType; amountMinor: number }) {
  return { ...item, status: financeLargeExpenseCategoryStatus(item.type, item.amountMinor) };
}
