import { redirect } from "next/navigation";

import { FinanceAssetsSection } from "@/components/finance/finance-assets-section";
import { pageWrap } from "@/components/ui/form-shell";
import { prisma } from "@/lib/db";
import { getFinanceExpenses } from "@/lib/finance-expenses-store";
import { getAppUser } from "@/lib/user";

export default async function FinanceProfilePage({
  searchParams,
}: {
    searchParams: Promise<{
      edit?: string;
      tab?: string;
      trip?: string;
      add?: string;
      assetsError?: string;
      assetsNotice?: string;
      asset?: string;
      expensePage?: string;
      expenseYear?: string;
      largeExpenseError?: string;
    }>;
}) {
  const user = await getAppUser();
  const [{ edit, tab, trip, add, assetsError, assetsNotice, asset, expensePage, expenseYear, largeExpenseError }, holdings, holdingLogs, assetSnapshots, qqqPlan, goldPlan] = await Promise.all([
    searchParams,
    prisma.financeHolding.findMany({ where: { userId: user.id } }),
    prisma.financeHoldingLog.findMany({
      where: { userId: user.id },
      orderBy: { createdAt: "desc" },
      take: 80,
    }),
    prisma.financeAssetSnapshot.findMany({
      where: { userId: user.id },
      orderBy: { asOfDate: "asc" },
      select: { asOfDate: true, totalCnyMinor: true },
    }),
    prisma.financeQqqPlan.findUnique({ where: { userId: user.id } }),
    prisma.financeGoldPlan.findUnique({ where: { userId: user.id } }),
  ]);

  const expenses = await getFinanceExpenses(user.id, expenseYear, expensePage);

  if (tab === "play") {
    const query = new URLSearchParams();
    if (edit) query.set("edit", edit);
    if (trip) query.set("trip", trip);
    if (add) query.set("add", add);
    const suffix = query.toString();
    redirect(suffix ? `/play?${suffix}` : "/play");
  }

  const assetsFormError =
    assetsError === "required" || assetsError === "invalid" || assetsError === "price-unavailable" ? assetsError : undefined;
  const assetsNoticeValue = assetsNotice === "stale-price" ? assetsNotice : undefined;
  const largeExpenseErrorValue = largeExpenseError === "required" ? largeExpenseError : undefined;

  return (
    <div className={pageWrap}>
      <FinanceAssetsSection
        holdings={holdings}
        logs={holdingLogs}
        trendPoints={assetSnapshots.map((s) => ({
          date: s.asOfDate.toISOString(),
          totalCnyMinor: s.totalCnyMinor,
        }))}
        editing={edit === "1"}
        assetsError={assetsFormError}
        assetsNotice={assetsNoticeValue}
        assetsNoticeAsset={asset}
        largeExpenses={expenses.records}
        largeExpenseTotal={expenses.total}
        largeExpensePage={expenses.page}
        largeExpensePageCount={expenses.pageCount}
        largeExpenseError={largeExpenseErrorValue}
        yearOptions={expenses.years}
        selectedYear={expenses.selectedYear}
        selectedYearTotalMinor={expenses.selectedYearTotalMinor}
        selectedYearTypeTotals={expenses.selectedYearTypeTotals}
        qqqPlan={qqqPlan ? {
          highPriceUsd: qqqPlan.highPriceUsd,
          firstDrawdownPct: qqqPlan.firstDrawdownPct,
          fifthDrawdownPct: qqqPlan.fifthDrawdownPct,
          cashUsd: qqqPlan.cashUsd,
        } : null}
        goldPlan={goldPlan ? {
          highPriceCny: goldPlan.highPriceCny,
          firstDrawdownPct: goldPlan.firstDrawdownPct,
          fifthDrawdownPct: goldPlan.fifthDrawdownPct,
          cashCny: goldPlan.cashCny,
        } : null}
      />
    </div>
  );
}
