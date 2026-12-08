import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { acceptOfflineOperation } from "@/lib/mobile-offline-sync";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";

test("quotes enforce groups, preserve offline additions, and isolate accounts", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET, POST } = await import("@/app/api/v1/play/quotes/route");
  const accounts = await Promise.all([0, 1].map(() => prisma.user.create({
    data: { email: `${randomUUID()}@example.test`, passwordHash: "disabled" },
  })));
  const ids = accounts.map(({ id }) => id);
  try {
    const tokens = await Promise.all(ids.map(async (userId) => {
      const token = createSessionToken();
      const expiry = new Date(Date.now() + 60_000);
      await prisma.mobileSession.create({ data: {
        userId, accessTokenHash: hashSessionToken(token), refreshTokenHash: hashSessionToken(createSessionToken()),
        accessExpiresAt: expiry, refreshExpiresAt: expiry,
      } });
      return token;
    }));
    function request(account: number, body?: object, includesOwn = false, includesJudgment = false) {
      return new Request("http://localhost/api/v1/play/quotes", {
        headers: {
          Authorization: `Bearer ${tokens[account]}`,
          "Content-Type": "application/json",
          ...(includesJudgment ? { "X-MetaSelf-Quote-Judgment": "1" } : {}),
          Accept: includesOwn ? 'application/json; profile="urn:metaself:play-quotes:v2"' : "application/json",
        },
        method: body ? "POST" : "GET",
        body: body ? JSON.stringify(body) : undefined,
      });
    }
    assert.equal((await GET(new Request("http://localhost/api/v1/play/quotes"))).status, 401);
    const fixed = await POST(request(0, { category: "WANG_CHUAN", text: "  固定分组测试正文  ", author: "其他名字" }));
    assert.equal(fixed.status, 200);
    const { data: fixedQuote } = await fixed.json();
    assert.equal(fixedQuote.text, "固定分组测试正文");
    assert.equal(fixedQuote.author, null);
    assert.equal((await POST(request(0, { category: "OTHER", text: " \n " }))).status, 400);
    assert.equal((await POST(request(0, { category: "INVALID", text: "测试" }))).status, 400);
    const own = await POST(request(0, { category: "OWN", text: " 自己的总结 " }));
    assert.equal(own.status, 200);
    const { data: ownQuote } = await own.json();
    assert.equal(ownQuote.category, "OWN");
    assert.equal(ownQuote.text, "自己的总结");
    assert.equal(ownQuote.author, null);

    const offline = {
      id: randomUUID(),
      path: "/play/quotes",
      method: "POST",
      body: JSON.stringify({ category: "OTHER", text: "离线新增的测试正文", author: " 测试作者 " }),
      createdAt: new Date(Date.now() + 1_000).toISOString(),
    };
    assert.deepEqual(await acceptOfflineOperation(ids[0], offline), { accepted: true });
    assert.deepEqual(await acceptOfflineOperation(ids[0], offline), { accepted: true });
    const offlineOwn = {
      ...offline,
      id: randomUUID(),
      body: JSON.stringify({ category: "OWN", text: "离线记录的总结", author: "应省略的名字" }),
      createdAt: new Date(Date.now() + 2_000).toISOString(),
    };
    assert.deepEqual(await acceptOfflineOperation(ids[0], offlineOwn), { accepted: true });
    assert.deepEqual(await acceptOfflineOperation(ids[0], offlineOwn), { accepted: true });
    const offlineJudgment = {
      ...offline,
      id: randomUUID(),
      body: JSON.stringify({ category: "JUDGMENT", text: "离线保存的判断" }),
      createdAt: new Date(Date.now() + 3_000).toISOString(),
    };
    assert.deepEqual(await acceptOfflineOperation(ids[0], offlineJudgment), { accepted: true });
    assert.deepEqual(await acceptOfflineOperation(ids[0], offlineJudgment), { accepted: true });
    const latest = await GET(request(0, undefined, true, true));
    assert.equal(latest.headers.get("X-MetaSelf-Quote-Judgment"), "1");
    const { data: allQuotes } = await latest.json();
    assert.deepEqual(allQuotes.filter(({ category }: { category: string }) => category === "JUDGMENT")
      .map(({ id }: { id: string }) => id), [offlineJudgment.id]);
    const { data: quotes } = await (await GET(request(0, undefined, true))).json();
    assert.deepEqual(quotes.slice(0, 2).map(({ id }: { id: string }) => id), [offlineOwn.id, offline.id]);
    assert.deepEqual(new Set(quotes.map(({ id }: { id: string }) => id)),
      new Set([offlineOwn.id, offline.id, ownQuote.id, fixedQuote.id]));
    assert.equal(quotes.length, 4);
    assert.equal(quotes[0].category, "OWN");
    assert.equal(quotes[0].author, null);
    assert.equal(quotes[1].author, "测试作者");
    assert.equal(quotes[1].createdAt, offline.createdAt);
    const { data: legacyQuotes } = await (await GET(request(0))).json();
    assert.deepEqual(legacyQuotes.map(({ id }: { id: string }) => id), [offline.id, fixedQuote.id]);
    assert.deepEqual((await (await GET(request(1, undefined, true))).json()).data, []);
    const edit = {
      ...offline,
      id: randomUUID(),
      method: "PATCH",
      path: "/play/quotes/" + offline.id,
      body: JSON.stringify({ category: "OTHER", text: "修订后的正文", author: null }),
      base: JSON.stringify({ text: "离线新增的测试正文", author: "测试作者" }),
    };
    await assert.rejects(acceptOfflineOperation(ids[1], edit), { code: "NOT_FOUND" });
    assert.deepEqual(await acceptOfflineOperation(ids[0], edit), { accepted: true });
    assert.deepEqual(await acceptOfflineOperation(ids[0], edit), { accepted: true });
    await assert.rejects(acceptOfflineOperation(ids[0], { ...edit, id: randomUUID() }), { code: "SYNC_CONFLICT" });
    const { data: updatedQuotes } = await (await GET(request(0))).json();
    const revised = updatedQuotes.find(({ id }: { id: string }) => id === offline.id);
    assert.equal(revised.text, "修订后的正文");
    assert.equal(revised.author, null);
    assert.equal(revised.createdAt, offline.createdAt);
  } finally {
    await prisma.mobileSyncOperation.deleteMany({ where: { userId: { in: ids } } });
    await prisma.user.deleteMany({ where: { id: { in: ids } } });
    await prisma.$disconnect();
  }
});
