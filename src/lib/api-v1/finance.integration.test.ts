import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { financeHoldingConfigs } from "@/lib/finance-holdings";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";

test("mobile finance shares desktop records and keeps them account-scoped", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async (t) => {
  const { GET: read } = await import("@/app/api/v1/finance/route");
  const { POST: create } = await import("@/app/api/v1/finance/expenses/route");
  const { PATCH: edit } = await import("@/app/api/v1/finance/expenses/[id]/route");
  const { PUT: savePlan } = await import("@/app/api/v1/finance/plans/[kind]/route");
  const { GET: quotes, PUT: saveHoldings } = await import("@/app/api/v1/finance/holdings/route");
  const { POST: chat } = await import("@/app/api/v1/finance/expenses/chat/route");
  const { GET: modelStatus, PUT: saveModel } = await import("@/app/api/v1/finance/model/route");
  const { POST: listModels } = await import("@/app/api/v1/finance/model/models/route");
  const accounts = await Promise.all(Array.from({ length: 2 }, () => prisma.user.create({
    data: { email: `${randomUUID()}@example.com`, passwordHash: "disabled" },
  })));
  try {
    const access = createSessionToken();
    await prisma.mobileSession.create({
      data: {
        userId: accounts[0].id, accessTokenHash: hashSessionToken(access), refreshTokenHash: hashSessionToken(createSessionToken()),
        accessExpiresAt: new Date(Date.now() + 60_000), refreshExpiresAt: new Date(Date.now() + 60_000),
      },
    });
    const privateExpense = await prisma.financeLargeExpense.create({ data: {
      userId: accounts[1].id, title: "他人消费", amountMinor: 1000, occurredOn: new Date("2025-12-01"), type: "DAILY",
    } });
    function request(path = "", method = "GET", body?: object) {
      return new Request(`http://localhost/api/v1/finance${path}`, {
        method, headers: { Authorization: `Bearer ${access}`, "Content-Type": "application/json" },
        body: body && JSON.stringify(body),
      });
    }
    assert.equal((await read(new Request("http://localhost/api/v1/finance"))).status, 401);
    const draft = { title: "车票", amountYuan: "12.50", occurredOn: "2026-01-01", type: "TRAVEL" };
    assert.equal((await create(request("/expenses", "POST", { ...draft, occurredOn: "2026-02-30" }))).status, 400);
    const created = await create(request("/expenses", "POST", draft));
    assert.equal(created.status, 200);
    const { data: expense } = await created.json();
    assert.equal(expense.amountMinor, 1250);
    assert.equal((await edit(request("/expenses/private", "PATCH", draft), { params: Promise.resolve({ id: privateExpense.id }) })).status, 404);
    const changed = await edit(request("/expenses/owned", "PATCH", { ...draft, amountYuan: "15.00" }), { params: Promise.resolve({ id: expense.id }) });
    assert.equal(changed.status, 200);
    assert.equal((await prisma.financeLargeExpense.findUniqueOrThrow({ where: { id: expense.id } })).amountMinor, 1500);
    const plan = await savePlan(request("/plans/qqq", "PUT", { highPrice: "100", firstDrawdownPct: "10", fifthDrawdownPct: "40", cash: "1000" }), { params: Promise.resolve({ kind: "qqq" }) });
    assert.equal(plan.status, 200);
    const { data: savedPlan } = await plan.json();
    assert.equal(savedPlan.rows.length, 5);
    assert.equal(savedPlan.rows[0].triggerPrice, 90);
    const fields = Object.fromEntries(financeHoldingConfigs.map(({ formKey }) => [formKey, "1"]));
    assert.equal((await (await saveHoldings(request("/holdings", "PUT", { fields: {} }))).json()).data.code, "required");

    let quoteServiceOnline = true;
    let chatRequests = 0;
    await prisma.user.update({ where: { id: accounts[0].id }, data: {
      llmApiKey: "test-key-value", llmModel: "deepseek-flash", llmBaseUrl: "https://api.deepseek.com/v1",
    } });
    t.mock.method(globalThis, "fetch", async (input: URL | Request | string, init?: RequestInit) => {
      const url = String(input);
      if (url.endsWith("/models")) {
        assert.equal(new Headers(init?.headers).get("Authorization"), "Bearer test-key-value");
        return Response.json({ data: [{ id: "deepseek-flash" }, { id: "deepseek-pro" }, { id: "other-model" }] });
      }
      if (url.includes("deepseek.com")) {
        chatRequests++;
        const payload = JSON.parse(String(init?.body));
        if (chatRequests === 1) {
          assert.equal(payload.tool_choice, "required");
          return Response.json({ choices: [{ message: {
            tool_calls: [{ id: "mock-tool", type: "function", function: { name: "read_large_expenses", arguments: "{}" } }],
          } }] });
        }
        if (chatRequests === 2) {
          const tool = payload.messages.find((item: { role: string }) => item.role === "tool");
          assert.match(tool.content, /车票/);
          assert.doesNotMatch(tool.content, /他人消费/);
        }
        return new Response('data: {"choices":[{"delta":{"content":"样例"}}]}\n\ndata: [DONE]\n\n');
      }
      if (!quoteServiceOnline) return new Response(null, { status: 503 });
      if (url.includes("goldprice.dev")) {
        return Response.json({ currency: "CNY", price_gram_24k: "200.00", timestamp: "2026-09-20T22:08:01Z" });
      }
      assert.match(url, /qt\.gtimg\.cn/);
      const fields = Array<string>(38).fill("");
      fields[0] = "200";
      fields[3] = "100.00";
      fields[30] = "2026-09-20 16:00:04";
      fields[35] = "USD";
      return new Response(financeHoldingConfigs
        .filter(({ priceSymbol }) => priceSymbol)
        .map(({ priceSymbol }) => `v_us${priceSymbol}="${fields.join("~")}";`).join("\n"));
    });
    const quotePreview = await quotes(request("/holdings"));
    assert.equal(quotePreview.status, 200);
    const { data: preview } = await quotePreview.json();
    assert.equal(preview.find((item: { account: string }) => item.account === "GOLD").priceMinor, 20_000);
    const holdings = await saveHoldings(request("/holdings", "PUT", { fields }));
    assert.equal(holdings.status, 200);
    assert.deepEqual((await holdings.json()).data, { ok: true, fallbackAssets: [] });
    assert.equal(await prisma.financeHolding.count({ where: { userId: accounts[0].id } }), financeHoldingConfigs.length);
    assert.equal(await prisma.financeAssetSnapshot.count({ where: { userId: accounts[1].id } }), 0);
    quoteServiceOnline = false;
    const cached = await quotes(request("/holdings"));
    assert.ok((await cached.json()).data.every((item: { cached: boolean }) => item.cached));
    const fallback = await saveHoldings(request("/holdings", "PUT", { fields }));
    assert.ok((await fallback.json()).data.fallbackAssets.some((label: string) => label.includes("QQQ")));

    const masked = await (await modelStatus(request("/model"))).json();
    assert.equal(masked.data.configured, true);
    assert.notEqual(masked.data.apiKeyMasked, "test-key-value");
    const modelInput = { apiKey: "", baseUrl: "https://api.deepseek.com/v1" };
    const available = await (await listModels(request("/model/models", "POST", modelInput))).json();
    assert.deepEqual(available.data, { ok: true, models: ["deepseek-flash", "deepseek-pro"] });
    const setting = { ...modelInput, model: "deepseek-pro", reasoningEffort: "low", clearStoredKey: false };
    const saved = await (await saveModel(request("/model", "PUT", setting))).json();
    assert.equal(saved.data.ok, true);
    assert.equal(saved.data.status.model, "deepseek-pro");
    assert.equal(saved.data.status.reasoningEffort, "low");
    assert.equal((await prisma.user.findUniqueOrThrow({ where: { id: accounts[0].id } })).llmModel, "deepseek-pro");
    assert.equal((await prisma.user.findUniqueOrThrow({ where: { id: accounts[1].id } })).llmModel, null);
    const history = [{ role: "user", content: "请分析消费" }];
    assert.equal((await chat(request("/expenses/chat", "POST", { year: null, mode: "invalid", history }))).status, 400);
    const stream = await chat(request("/expenses/chat", "POST", { year: 2026, mode: "initial", history }));
    assert.equal(stream.headers.get("Content-Type"), "application/x-ndjson; charset=utf-8");
    assert.deepEqual((await stream.text()).trim().split("\n").map((line) => JSON.parse(line)), [
      { type: "delta", text: "样例" }, { type: "done", toolSteps: ["读取历史大额消费"] },
    ]);
    const followup = await chat(request("/expenses/chat", "POST", { year: 2026, mode: "followup", history }));
    assert.deepEqual((await followup.text()).trim().split("\n").map((line) => JSON.parse(line)), [
      { type: "delta", text: "样例" }, { type: "done", toolSteps: [] },
    ]);

    const result = await read(request("?year=2026"));
    assert.equal(result.status, 200);
    const { data } = await result.json();
    assert.deepEqual(data.expenses.records.map((item: { title: string }) => item.title), ["车票"]);
    assert.equal(data.expenses.selectedYearTotalMinor, 1500);
    assert.equal(data.plans.qqq.firstDrawdownPct, 10);
    assert.equal(data.snapshots.length, 1);
  } finally {
    await prisma.user.deleteMany({ where: { id: { in: accounts.map(({ id }) => id) } } });
    await prisma.$disconnect();
  }
});
