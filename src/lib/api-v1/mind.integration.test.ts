import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";

test("mobile mind shares desktop records while preserving other sections and account isolation", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET } = await import("@/app/api/v1/mind/route");
  const { PATCH } = await import("@/app/api/v1/mind/profile/route");
  const { POST } = await import("@/app/api/v1/mind/logs/route");
  const users = await Promise.all([1, 2].map(() => prisma.user.create({
    data: { email: `${randomUUID()}@example.com`, passwordHash: "test" },
  })));
  const [user, other] = users;
  const token = createSessionToken();
  const deadline = new Date(Date.now() + 60000);
  function request(path = "", method = "GET", payload?: object) {
    return new Request("http://localhost/api/v1/mind" + path, {
      method,
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: payload && JSON.stringify(payload),
    });
  }

  try {
    await prisma.mobileSession.create({ data: {
      userId: user.id, accessTokenHash: hashSessionToken(token), refreshTokenHash: hashSessionToken(createSessionToken()),
      accessExpiresAt: deadline, refreshExpiresAt: deadline,
    } });
    assert.equal((await GET(new Request("http://localhost/api/v1/mind"))).status, 401);
    await prisma.mindProfile.create({ data: { userId: user.id, psycheNote: "桌面状态", stressNote: "项目交付" } });
    await prisma.mindInfoLog.create({ data: { userId: other.id, emotion: "其他账号的日志" } });

    const changed = await PATCH(request("/profile", "PATCH", { emotionWords: "平静", emotionLevel: 3 }));
    assert.equal(changed.status, 200);
    assert.equal((await changed.json()).data.psycheNote, "桌面状态");
    assert.equal((await PATCH(request("/profile", "PATCH", { emotionLevel: 6 }))).status, 400);
    assert.equal((await POST(request("/logs", "POST", { emotion: "  " }))).status, 400);
    const entry = await POST(request("/logs", "POST", { emotion: "感到轻松" }));
    assert.equal(entry.status, 200);
    const overview = await GET(request());
    assert.equal(overview.status, 200);
    const { data } = await overview.json();
    assert.equal(data.profile.emotionWords, "平静");
    assert.deepEqual(data.logs.map((entry: { emotion: string }) => entry.emotion), ["感到轻松"]);
    assert.equal((await prisma.mindInfoLog.findFirstOrThrow({ where: { userId: user.id } })).emotion, "感到轻松");
  } finally {
    await prisma.user.deleteMany({ where: { id: { in: users.map(({ id }) => id) } } });
    await prisma.$disconnect();
  }
});
