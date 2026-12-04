import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";

test("mobile knowledge keeps topic and account boundaries and uses desktop line ordering", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET, POST } = await import("@/app/api/v1/library/articles/[topic]/route");
  const { GET: exportContext } = await import("@/app/api/v1/context-export/route");
  const users = await Promise.all([1, 2].map(() => prisma.user.create({
    data: { email: `${randomUUID()}@example.com`, passwordHash: "test" },
  })));
  const [owner, other] = users;
  const token = createSessionToken();
  const expires = new Date(Date.now() + 60000);
  const ctx = (topic: string) => ({ params: Promise.resolve({ topic }) });
  function request(body?: object) {
    return new Request("http://localhost/api/v1/library/articles/ai", {
      method: body ? "POST" : "GET",
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: body && JSON.stringify(body),
    });
  }
  try {
    await prisma.mobileSession.create({ data: {
      userId: owner.id, accessTokenHash: hashSessionToken(token), refreshTokenHash: hashSessionToken(createSessionToken()),
      accessExpiresAt: expires, refreshExpiresAt: expires,
    } });
    await prisma.libraryArticleEntry.createMany({ data: [
      { userId: owner.id, topic: "ai", body: "Desktop\nTwo lines" },
      { userId: owner.id, topic: "business", body: "Different topic" },
      { userId: other.id, topic: "ai", body: "Different account" },
    ] });
    assert.equal((await GET(new Request("http://localhost"), ctx("ai"))).status, 401);
    assert.equal((await GET(request(), ctx("unknown"))).status, 404);
    assert.equal((await POST(request({ body: "  " }), ctx("ai"))).status, 400);
    assert.equal((await POST(request({ body: "  iOS entry  " }), ctx("ai"))).status, 200);
    const { data } = await (await GET(request(), ctx("ai"))).json();
    assert.deepEqual(data.map((item: { body: string }) => item.body), ["iOS entry", "Desktop\nTwo lines"]);
    assert.equal((await prisma.libraryArticleEntry.count({ where: { userId: owner.id, topic: "ai", body: "iOS entry" } })), 1);
    await prisma.mindProfile.createMany({ data: [
      { userId: owner.id, psycheNote: "Own context entry" },
      { userId: other.id, psycheNote: "Other context entry" },
    ] });
    assert.equal((await exportContext(new Request("http://localhost"))).status, 401);
    const exported = await exportContext(request());
    assert.equal(exported.status, 200);
    assert.match(exported.headers.get("Content-Type") ?? "", /^text\/markdown/);
    const markdown = await exported.text();
    assert.match(markdown, /Own context entry/);
    assert.doesNotMatch(markdown, /Other context entry/);

  } finally {
    await prisma.user.deleteMany({ where: { id: { in: users.map(({ id }) => id) } } });
    await prisma.$disconnect();
  }
});
