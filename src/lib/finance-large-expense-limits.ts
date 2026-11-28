import type { FinanceLargeExpense } from "@prisma/client";

type LargeExpenseType = FinanceLargeExpense["type"];
export type FinanceLargeExpenseCategoryStatus = "normal" | "over" | null;

export const FINANCE_LARGE_EXPENSE_LIMIT_MINOR: Partial<Record<LargeExpenseType, number>> = {
  TRAVEL: 3_000_000,
  ITEM: 1_000_000,
  OUTFIT: 700_000,
  DATE: 700_000,
  DAILY: 3_000_000,
};

export function financeLargeExpenseCategoryLimitMinor(type: LargeExpenseType) {
  return FINANCE_LARGE_EXPENSE_LIMIT_MINOR[type] ?? null;
}

export function isFinanceLargeExpenseCategoryOverLimit(type: LargeExpenseType, categoryTotalMinor: number) {
  const limitMinor = financeLargeExpenseCategoryLimitMinor(type);
  return limitMinor != null && categoryTotalMinor > limitMinor;
}

export function financeLargeExpenseCategoryStatus(type: LargeExpenseType, categoryTotalMinor: number): FinanceLargeExpenseCategoryStatus {
  const limitMinor = financeLargeExpenseCategoryLimitMinor(type);
  if (limitMinor == null) return null;
  return categoryTotalMinor > limitMinor ? "over" : "normal";
}
