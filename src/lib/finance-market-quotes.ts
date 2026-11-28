import type { FinanceHoldingAccount } from "@prisma/client";

import { financeHoldingConfigs } from "./finance-holdings";
import { parseGoldPricePerGram } from "./finance-prices";

type MarketQuote = { priceMinor: number; quotedAt: Date };

const stockConfigs = financeHoldingConfigs.filter((config) => config.priceSymbol);
const exchangeOffset = new Intl.DateTimeFormat("en-US", {
  timeZone: "America/New_York",
  timeZoneName: "longOffset",
});

function parseStockTimestamp(value: string) {
  if (!/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/.test(value)) return null;
  const localTime = value.replace(" ", "T");
  const utcGuess = new Date(`${localTime}Z`);
  if (!Number.isFinite(utcGuess.getTime())) return null;
  const offset = exchangeOffset.formatToParts(utcGuess).find((part) => part.type === "timeZoneName")?.value.slice(3);
  return offset ? new Date(`${localTime}${offset}`) : null;
}

async function fetchStockQuotes(fetchImpl: typeof fetch) {
  const symbols = stockConfigs.map(({ priceSymbol }) => `us${priceSymbol}`).join(",");
  const response = await fetchImpl(`https://qt.gtimg.cn/q=${symbols}`, {
    cache: "no-store",
    signal: AbortSignal.timeout(5000),
  });
  if (!response.ok) throw new Error(`Stock quote request failed: ${response.status}`);
  const payload = new TextDecoder("gbk").decode(await response.arrayBuffer());
  const quotes = new Map<FinanceHoldingAccount, MarketQuote>();
  for (const match of payload.matchAll(/^v_us([A-Z]+)="([^"\r\n]*)";/gm)) {
    const config = stockConfigs.find(({ priceSymbol }) => priceSymbol === match[1]);
    const fields = match[2].split("~");
    const price = Number(fields[3]);
    const quotedAt = parseStockTimestamp(fields[30] ?? "");
    if (config && fields[0] === "200" && fields[35] === "USD" && quotedAt && Number.isFinite(price) && price > 0) {
      quotes.set(config.account, { priceMinor: Math.round(price * 100), quotedAt });
    }
  }
  return quotes;
}

async function fetchGoldQuote(fetchImpl: typeof fetch): Promise<MarketQuote> {
  const response = await fetchImpl("https://api.goldprice.dev/v1/carat?currency=CNY", {
    cache: "no-store",
    signal: AbortSignal.timeout(5000),
    headers: { accept: "application/json" },
  });
  if (!response.ok) throw new Error(`Gold quote request failed: ${response.status}`);
  const payload = await response.json();
  const priceMinor = parseGoldPricePerGram(payload);
  const quotedAt = new Date(typeof payload.timestamp === "string" ? payload.timestamp : NaN);
  if (!Number.isFinite(quotedAt.getTime())) throw new Error("Gold quote timestamp is unavailable");
  return { priceMinor, quotedAt };
}

export async function fetchFinanceMarketQuotes(fetchImpl: typeof fetch = fetch) {
  const [stocks, gold] = await Promise.allSettled([fetchStockQuotes(fetchImpl), fetchGoldQuote(fetchImpl)]);
  const quotes = stocks.status === "fulfilled" ? stocks.value : new Map<FinanceHoldingAccount, MarketQuote>();
  if (gold.status === "fulfilled") quotes.set("GOLD", gold.value);
  return quotes;
}
