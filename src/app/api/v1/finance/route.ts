import { requireMobileUser } from "@/lib/api-v1/auth";
import { expenseTypeTotal, expenseView } from "@/lib/api-v1/finance";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";
import { FINANCE_IDEAL_ASSET_STRUCTURE, buildFinanceAssetMetrics } from "@/lib/finance-asset-metrics";
import { getFinanceExpenses } from "@/lib/finance-expenses-store";
import { financeGoldAverage2018To2021, financeGoldMetrics } from "@/lib/finance-gold-metrics";
import {
  accountAllocation, financeHoldingConfigs, holdingConfig, holdingToCnyMinor, isConsumerDefenseHolding,
  isTechDefenseHolding, schwabTotalUsdMinor,
} from "@/lib/finance-holdings";
import { formatFinancePlan } from "@/lib/finance-plans-store";

export const GET = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  const query = new URL(request.url).searchParams;
  const offline = query.get("offline") === "1";
  const year = query.has("year") ? Number(query.get("year")) : undefined;
  const page = query.has("page") ? Number(query.get("page")) : undefined;
  if ((year != null && (!Number.isInteger(year) || year < 1900 || year > 2200)) ||
      (page != null && (!Number.isSafeInteger(page) || page < 1))) throw new ApiError("INVALID_REQUEST");

  const [rows, logs, snapshots, qqq, gold, expenses] = await Promise.all([
    prisma.financeHolding.findMany({ where: { userId } }),
    prisma.financeHoldingLog.findMany({
      where: { userId }, orderBy: [{ createdAt: "desc" }, { id: "desc" }], take: offline ? undefined : 80,
      select: { id: true, account: true, previousAmountMinor: true, newAmountMinor: true, totalCnyMinor: true, createdAt: true },
    }),
    prisma.financeAssetSnapshot.findMany({
      where: { userId }, orderBy: { asOfDate: "asc" }, select: { asOfDate: true, totalCnyMinor: true },
    }),
    prisma.financeQqqPlan.findUnique({ where: { userId } }),
    prisma.financeGoldPlan.findUnique({ where: { userId } }),
    getFinanceExpenses(userId, year, page),
  ]);
  const saved = new Map(rows.map((row) => [row.account, row]));
  const amounts = new Map(rows.map((row) => [row.account, row.amountMinor]));
  const holdings = financeHoldingConfigs.map((config) => {
    const row = saved.get(config.account);
    const amountMinor = row?.amountMinor ?? 0;
    const { key: allocationKey, label: allocationLabel, color: allocationColor } = accountAllocation(config.account);
    return {
      account: config.account, label: config.label, region: config.region, currency: config.currency,
      allocationKey, allocationLabel, allocationColor,
      currencyLabel: config.currencyLabel, inputKind: config.inputKind, formKey: config.formKey, decimals: config.decimals,
      schwabGroup: config.schwabGroup ?? false, rateToCny: config.rateToCny,
      subgroup: isTechDefenseHolding(config) ? "科技防守层" : isConsumerDefenseHolding(config) ? "消费防守层" : null,
      amountMinor, cnyMinor: holdingToCnyMinor(amountMinor, config), quantityMinor: row?.quantityMinor ?? null,
      priceMinor: (config.marketPriceCurrency === "CNY" ? row?.priceCnyMinor : row?.priceUsdMinor) ?? null,
      priceFetchedAt: row?.priceFetchedAt ?? null,
    };
  });

  return {
    holdings,
    logs: logs.map((log) => ({ ...log, label: holdingConfig(log.account).label, currency: holdingConfig(log.account).currency })),
    snapshots: snapshots.map(({ asOfDate, totalCnyMinor }) => ({ day: asOfDate.toISOString().slice(0, 10), totalCnyMinor })),
    metrics: buildFinanceAssetMetrics(amounts),
    ideal: FINANCE_IDEAL_ASSET_STRUCTURE,
    schwabTotalUsdMinor: schwabTotalUsdMinor(amounts),
    goldMetrics: [...financeGoldMetrics, { label: "2018—2021 年平均价格", value: financeGoldAverage2018To2021 }],
    plans: {
      qqq: qqq ? formatFinancePlan("qqq", { highPrice: qqq.highPriceUsd, cash: qqq.cashUsd,
        firstDrawdownPct: qqq.firstDrawdownPct, fifthDrawdownPct: qqq.fifthDrawdownPct }) : null,
      gold: gold ? formatFinancePlan("gold", { highPrice: gold.highPriceCny, cash: gold.cashCny,
        firstDrawdownPct: gold.firstDrawdownPct, fifthDrawdownPct: gold.fifthDrawdownPct }) : null,
    },
    expenses: { ...expenses, records: expenses.records.map(expenseView), selectedYearTypeTotals: expenses.selectedYearTypeTotals.map(expenseTypeTotal) },
  };
});
