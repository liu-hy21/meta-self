import type { FinanceLargeExpense } from "@prisma/client";
import { prisma } from "@/lib/db";
import { FINANCE_LARGE_EXPENSES_PAGE_SIZE } from "@/lib/finance-large-expenses";

export async function getFinanceExpenses(userId: string, expenseYear?: number | string, expensePage?: number | string) {
  const largeExpenseYearRows = await prisma.financeLargeExpense.findMany({
    where: { userId },
    orderBy: { occurredOn: "desc" },
    select: { occurredOn: true, amountMinor: true, type: true },
  });
  const yearTotals = new Map<number, number>();
  const yearTypeTotals = new Map<number, Map<FinanceLargeExpense["type"], number>>();
  for (const row of largeExpenseYearRows) {
    const year = row.occurredOn.getUTCFullYear();
    yearTotals.set(year, (yearTotals.get(year) ?? 0) + row.amountMinor);
    const typeTotals = yearTypeTotals.get(year) ?? new Map<FinanceLargeExpense["type"], number>();
    typeTotals.set(row.type, (typeTotals.get(row.type) ?? 0) + row.amountMinor);
    yearTypeTotals.set(year, typeTotals);
  }
  const expenseYears = [...yearTotals.keys()].sort((a, b) => b - a);
  const requestedExpenseYear = Number.parseInt(String(expenseYear ?? ""), 10);
  const selectedExpenseYear = expenseYears.includes(requestedExpenseYear) ? requestedExpenseYear : null;
  const expenseWhere = {
    userId,
    ...(selectedExpenseYear != null
      ? {
          occurredOn: {
            gte: new Date(Date.UTC(selectedExpenseYear, 0, 1)),
            lt: new Date(Date.UTC(selectedExpenseYear + 1, 0, 1)),
          },
        }
      : {}),
  };
  const largeExpenseTotal = await prisma.financeLargeExpense.count({ where: expenseWhere });
  const expensePageCount = Math.max(1, Math.ceil(largeExpenseTotal / FINANCE_LARGE_EXPENSES_PAGE_SIZE));
  const requestedExpensePage = Math.max(1, Number.parseInt(String(expensePage ?? 1), 10) || 1);
  const currentExpensePage = Math.min(requestedExpensePage, expensePageCount);
  const selectedYearTypeTotals = selectedExpenseYear == null
    ? []
    : [...(yearTypeTotals.get(selectedExpenseYear) ?? new Map<FinanceLargeExpense["type"], number>())].map(([type, amountMinor]) => ({
        type,
        amountMinor,
      }));
  const largeExpenses = await prisma.financeLargeExpense.findMany({
    where: expenseWhere,
    orderBy: [{ occurredOn: "desc" }, { createdAt: "desc" }, { id: "desc" }],
    skip: (currentExpensePage - 1) * FINANCE_LARGE_EXPENSES_PAGE_SIZE,
    take: FINANCE_LARGE_EXPENSES_PAGE_SIZE,
  });

  return {
    records: largeExpenses,
    total: largeExpenseTotal,
    page: currentExpensePage,
    pageCount: expensePageCount,
    years: expenseYears.map((year) => ({ year, totalMinor: yearTotals.get(year) ?? 0 })),
    selectedYear: selectedExpenseYear,
    selectedYearTotalMinor: selectedExpenseYear == null ? null : yearTotals.get(selectedExpenseYear) ?? 0,
    selectedYearTypeTotals,
  };
}

export type ExpenseDraft = Pick<FinanceLargeExpense, "title" | "amountMinor" | "occurredOn" | "type">;

export function createFinanceExpense(userId: string, draft: ExpenseDraft) {
  return prisma.financeLargeExpense.create({ data: { userId, ...draft } });
}

export async function updateFinanceExpense(userId: string, id: string, draft: ExpenseDraft) {
  const { count } = await prisma.financeLargeExpense.updateMany({ where: { userId, id }, data: draft });
  return count > 0 ? { id, ...draft } : null;
}
