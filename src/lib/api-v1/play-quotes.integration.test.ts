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
    function request(account: number, body?: object) {
      return new Request("http://localhost/api/v1/play/quotes", {
        headers: { Authorization: `Bearer ${tokens[account]}`, "Content-Type": "application/json" },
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

    const offline = {
      id: randomUUID(),
      path: "/play/quotes",
      method: "POST",
      body: JSON.stringify({ category: "OTHER", text: "离线新增的测试正文", author: " 测试作者 " }),
      createdAt: new Date(Date.now() + 1_000).toISOString(),
    };
    assert.deepEqual(await acceptOfflineOperation(ids[0], offline), { accepted: true });
    assert.deepEqual(await acceptOfflineOperation(ids[0], offline), { accepted: true });
    const { data: quotes } = await (await GET(request(0))).json();
    assert.deepEqual(quotes.map(({ id }: { id: string }) => id), [offline.id, fixedQuote.id]);
    assert.equal(quotes[0].author, "测试作者");
    assert.equal(quotes[0].createdAt, offline.createdAt);
    assert.deepEqual((await (await GET(request(1))).json()).data, []);
  } finally {
    await prisma.mobileSyncOperation.deleteMany({ where: { userId: { in: ids } } });
    await prisma.user.deleteMany({ where: { id: { in: ids } } });
    await prisma.$disconnect();
  }
});
