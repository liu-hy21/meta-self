import assert from "node:assert/strict";
import { test } from "node:test";

import { fetchFinanceMarketQuotes } from "./finance-market-quotes";

test("loads fresh stock and gold quotes in two requests and skips missing symbols", async () => {
  const requests: string[] = [];
  const fields = Array<string>(38).fill("");
  fields[0] = "200";
  fields[2] = "QQQ.OQ";
  fields[3] = "608.45";
  fields[30] = "2026-11-20 16:00:04";
  fields[35] = "USD";
  const quotes = await fetchFinanceMarketQuotes(async (input, init) => {
    const url = String(input);
    requests.push(url);
    assert.equal(init?.cache, "no-store");
    if (url.includes("qt.gtimg.cn")) {
      assert.match(url, /usQQQ.*usVOO/);
      return new Response(`v_usQQQ="${fields.join("~")}";`);
    }
    return Response.json({ currency: "CNY", price_gram_24k: "759.37", timestamp: "2026-11-20T22:08:01Z" });
  });
  assert.equal(requests.length, 2);
  assert.deepEqual(quotes.get("SCHWAB_QQQ"), { priceMinor: 60845, quotedAt: new Date("2026-11-20T21:00:04Z") });
  assert.deepEqual(quotes.get("GOLD"), { priceMinor: 75937, quotedAt: new Date("2026-11-20T22:08:01Z") });
  assert.equal(quotes.has("SCHWAB_VOO"), false);
  assert.equal(quotes.has("BANK_CARD"), false);
});
