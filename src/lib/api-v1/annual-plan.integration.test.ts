import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import bcrypt from "bcryptjs";
import { emptyAnnualPlan } from "@/lib/annual-plan";
import { prisma } from "@/lib/db";
import { POST as login } from "@/app/api/v1/auth/login/route";

test("annual plan reads and writes use the signed-in account and reject stale versions", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET, PUT } = await import("@/app/api/v1/annual-plan/2027/route");
  const { GET: dashboard } = await import("@/app/api/v1/dashboard/route");
  const { getAnnualPlanForUser, saveAnnualPlanForUser } = await import("@/lib/annual-plan-service");

  const password = "annual-plan-test-passphrase";
  const passwordHash = await bcrypt.hash(password, 10);
  const email = `api-test-${randomUUID()}@example.com`;
  const otherEmail = `api-test-${randomUUID()}@example.com`;
  const user = await prisma.user.create({ data: { email, passwordHash } });
  const otherUser = await prisma.user.create({ data: { email: otherEmail, passwordHash } });

  try {
    const signedIn = await login(new Request("http://localhost/api/v1/auth/login", {
      method: "POST",
      body: JSON.stringify({ email, password }),
    }));
    assert.equal(signedIn.status, 200);
    const { data: { accessToken } } = await signedIn.json();
    const url = `http://localhost/api/v1/annual-plan/2027?userId=${otherUser.id}`;
    const headers = { Authorization: `Bearer ${accessToken}` };

    function put(version: number, name: string) {
      const content = emptyAnnualPlan();
      content[0].name = name;
      return PUT(new Request(url, {
        method: "PUT",
        headers,
        body: JSON.stringify({ content, version, userId: otherUser.id }),
      }));
    }

    const legacyContent = Array.from({ length: 3 }, () => ({ name: "另一个用户", tasks: ["旧任务", "", ""] }));
    await prisma.annualPlan.create({
      data: { userId: otherUser.id, year: 2027, updatedBy: otherUser.id, content: legacyContent },
    });
    const legacyPlan = await getAnnualPlanForUser(otherUser.id);
    assert.deepEqual(legacyPlan.content[0].tasks[0], { title: "旧任务", steps: ["", "", ""] });

    assert.equal((await GET(new Request(url))).status, 401);
    assert.equal((await PUT(new Request(url, { method: "PUT", body: "{}" }))).status, 401);
    const fresh = await GET(new Request(url, { headers }));
    assert.equal(fresh.status, 200);
    assert.deepEqual((await fresh.json()).data, {
      version: 0,
      year: 2027,
      content: emptyAnnualPlan(),
      updatedAt: null,
      updatedBy: null,
    });

    assert.equal((await put(-1, "无效")).status, 400);
    const creates = await Promise.all([put(0, "第一次写入"), put(0, "同时写入")]);
    assert.deepEqual(creates.map(({ status }) => status).sort(), [200, 409]);
    const { data: created } = await creates.find((response) => response.ok)!.json();
    assert.equal(created.version, 1);
    assert.equal(created.updatedBy, user.id);
    assert.ok(Number.isFinite(Date.parse(created.updatedAt)));

    const updates = await Promise.all([put(1, "第二次写入"), put(1, "同时更新")]);
    assert.deepEqual(updates.map(({ status }) => status).sort(), [200, 409]);
    const { data: updated } = await updates.find((response) => response.ok)!.json();
    assert.equal(updated.version, 2);
    const stale = await put(1, "过期草稿");
    assert.equal(stale.status, 409);
    assert.equal((await stale.json()).error.code, "VERSION_CONFLICT");

    const boardUrl = "http://localhost/api/v1/dashboard";
    assert.equal((await dashboard(new Request(boardUrl))).status, 401);
    const board = await dashboard(new Request(boardUrl, { headers }));
    assert.equal(board.status, 200);
    assert.deepEqual((await board.json()).data, {
      annualPlan: { year: 2027, version: 2, updatedAt: updated.updatedAt },
    });

    const webPlan = await getAnnualPlanForUser(user.id);
    assert.deepEqual(webPlan.content, updated.content);
    const savedOnWeb = await saveAnnualPlanForUser(user.id, {
      version: webPlan.version,
      content: created.content,
    });
    assert.equal(savedOnWeb?.version, 3);
    const refreshed = await GET(new Request(url, { headers }));
    assert.deepEqual((await refreshed.json()).data.content, created.content);
    assert.equal((await getAnnualPlanForUser(otherUser.id)).content[0].name, "另一个用户");
  } finally {
    await prisma.user.deleteMany({ where: { id: { in: [user.id, otherUser.id] } } });
    await prisma.$disconnect();
  }
});
