import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";
import { financeHoldingConfigs, isMarketPricedHolding } from "@/lib/finance-holdings";
import { saveFinanceHoldings } from "@/lib/finance-holdings-store";
import { fetchFinanceMarketQuotes } from "@/lib/finance-market-quotes";

export const GET = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  const [quotes, holdings] = await Promise.all([fetchFinanceMarketQuotes(), prisma.financeHolding.findMany({ where: { userId } })]);
  const byAccount = new Map(holdings.map((item) => [item.account, item]));
  return financeHoldingConfigs.filter(isMarketPricedHolding).map((config) => {
    const saved = byAccount.get(config.account);
    const quoted = quotes.get(config.account);
    const cached = config.marketPriceCurrency === "CNY" ? saved?.priceCnyMinor : saved?.priceUsdMinor;
    return {
      account: config.account, priceMinor: quoted?.priceMinor ?? cached ?? null,
      day: quoted?.quotedAt ?? saved?.priceFetchedAt ?? null, cached: !quoted && cached != null,
    };
  });
});

export const PUT = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  const input = z.object({ fields: z.record(z.string(), z.string().max(40)) }).safeParse(await readJson(request));
  if (!input.success) throw new ApiError("INVALID_REQUEST");
  const form = new FormData();
  for (const { formKey } of financeHoldingConfigs) {
    const value = input.data.fields[formKey];
    if (value != null) form.set(formKey, value);
  }
  return saveFinanceHoldings(userId, form);
});
