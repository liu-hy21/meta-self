import { prisma } from "@/lib/db";
import {
  computeTotalCnyMinor,
  financeHoldingConfigs,
  holdingAccountLabel,
  holdingsMapToJson,
  isMarketPricedHolding,
  shanghaiCalendarDate,
  validateFinanceHoldingsForm,
} from "@/lib/finance-holdings";
import type { FinanceHoldingAccount } from "@prisma/client";
import { fetchFinanceMarketQuotes } from "@/lib/finance-market-quotes";
import { resolveFinancePricesForSave, sharesToAmountMinor } from "@/lib/finance-prices";

type SaveHoldingsResult =
  | { ok: false; code: "required" | "invalid" | "price-unavailable"; assets: string[] }
  | { ok: true; fallbackAssets: string[] };

export async function saveFinanceHoldings(userId: string, formData: FormData): Promise<SaveHoldingsResult> {
  const validated = validateFinanceHoldingsForm(formData);
  if (!validated.ok) {
    const code =
      validated.missingLabels.length > 0
        ? "required"
        : "invalid";
    return { ok: false, code, assets: [] };
  }

  const maxMinor = 2_147_483_647;
  const outsideStorage = (value: number) => !Number.isSafeInteger(value) || value > maxMinor;
  if ([...validated.amounts.values(), ...validated.quantities.values()].some(outsideStorage)) {
    return { ok: false, code: "invalid", assets: [] };
  }

  const marketQuotes = await fetchFinanceMarketQuotes();
  return prisma.$transaction<SaveHoldingsResult>(async (tx) => {
    // Serialize a user's balance and history changes without keeping a lock during quote requests.
    await tx.$queryRaw`SELECT id FROM User WHERE id = ${userId} FOR UPDATE`;
    const existing = await tx.financeHolding.findMany({ where: { userId } });
    const byAccount = new Map(existing.map((row) => [row.account, row]));
    const newAmounts = new Map(validated.amounts);
    const prepared = new Map<
      FinanceHoldingAccount,
      {
        amountMinor: number;
        quantityMinor: number | null;
        priceUsdMinor: number | null;
        priceCnyMinor: number | null;
        priceFetchedAt: Date | null;
      }
    >();
    const marketPriceResolution = await resolveFinancePricesForSave(
      financeHoldingConfigs
        .filter(isMarketPricedHolding)
        .map((config) => {
          const prev = byAccount.get(config.account);
          const priceCurrency = config.marketPriceCurrency ?? "USD";
          return {
            key: config.account,
            label: holdingAccountLabel(config.account),
            cachedPriceMinor: priceCurrency === "CNY" ? prev?.priceCnyMinor ?? null : prev?.priceUsdMinor ?? null,
            cachedFetchedAt: prev?.priceFetchedAt ?? null,
            fetchPrice: async () => {
              const quote = marketQuotes.get(config.account);
              if (!quote) throw new Error("Market quote unavailable");
              return quote.priceMinor;
            },
          };
        }),
    );
    if (marketPriceResolution.unavailableLabels.length > 0) {
      return { ok: false, code: "price-unavailable", assets: marketPriceResolution.unavailableLabels };
    }
    const fallbackAssets = marketPriceResolution.fallbackLabels;

    for (const config of financeHoldingConfigs) {
      if (!isMarketPricedHolding(config)) {
        prepared.set(config.account, {
          amountMinor: newAmounts.get(config.account)!,
          quantityMinor: null,
          priceUsdMinor: null,
          priceCnyMinor: null,
          priceFetchedAt: null,
        });
        continue;
      }

      const quantityMinor = validated.quantities.get(config.account)!;
      const priceCurrency = config.marketPriceCurrency ?? "USD";
      const price = marketPriceResolution.prices.get(config.account)!;
      if (price.unavailable || price.priceUsdMinor == null) {
        return { ok: false, code: "price-unavailable", assets: [holdingAccountLabel(config.account)] };
      }
      const amountMinor = sharesToAmountMinor(quantityMinor, price.priceUsdMinor);
      newAmounts.set(config.account, amountMinor);
      prepared.set(config.account, {
        amountMinor,
        quantityMinor,
        priceUsdMinor: priceCurrency === "USD" ? price.priceUsdMinor : null,
        priceCnyMinor: priceCurrency === "CNY" ? price.priceUsdMinor : null,
        priceFetchedAt: marketQuotes.get(config.account)?.quotedAt ?? price.fetchedAt,
      });
    }

    const totalCnyMinor = computeTotalCnyMinor(newAmounts);
    if (outsideStorage(totalCnyMinor) || [...newAmounts.values()].some(outsideStorage)) {
      return { ok: false, code: "invalid", assets: [] };
    }

    for (const config of financeHoldingConfigs) {
      const next = prepared.get(config.account)!;
      const prev = byAccount.get(config.account);
      const previousMinor = prev?.amountMinor ?? null;
      const changed =
        !prev ||
        previousMinor !== next.amountMinor ||
        prev.quantityMinor !== next.quantityMinor ||
        prev.priceUsdMinor !== next.priceUsdMinor ||
        prev.priceCnyMinor !== next.priceCnyMinor ||
        prev.priceFetchedAt?.getTime() !== next.priceFetchedAt?.getTime();
      if (!changed) continue;

      await tx.financeHolding.upsert({
        where: { userId_account: { userId, account: config.account } },
        create: {
          userId,
          account: config.account,
          amountMinor: next.amountMinor,
          quantityMinor: next.quantityMinor,
          priceUsdMinor: next.priceUsdMinor,
          priceCnyMinor: next.priceCnyMinor,
          priceFetchedAt: next.priceFetchedAt,
        },
        update: {
          amountMinor: next.amountMinor,
          quantityMinor: next.quantityMinor,
          priceUsdMinor: next.priceUsdMinor,
          priceCnyMinor: next.priceCnyMinor,
          priceFetchedAt: next.priceFetchedAt,
        },
      });

      await tx.financeHoldingLog.create({
        data: {
          userId,
          account: config.account,
          previousAmountMinor: prev ? previousMinor : null,
          newAmountMinor: next.amountMinor,
          totalCnyMinor,
        },
      });
    }

    const asOfDate = shanghaiCalendarDate();
    await tx.financeAssetSnapshot.upsert({
      where: { userId_asOfDate: { userId, asOfDate } },
      create: {
        userId,
        asOfDate,
        totalCnyMinor,
        holdingsJson: holdingsMapToJson(newAmounts),
      },
      update: {
        totalCnyMinor,
        holdingsJson: holdingsMapToJson(newAmounts),
      },
    });
    return { ok: true, fallbackAssets };
  });
}
