import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { acceptOfflineOperation } from "@/lib/mobile-offline-sync";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";

test("household assets keep exact RMB cents, protect ownership and synchronize edits", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET, POST } = await import("@/app/api/v1/family/assets/route");
  const { PATCH } = await import("@/app/api/v1/family/assets/[id]/route");
  const users = await Promise.all([1, 2].map(() => prisma.user.create({
    data: { email: `${randomUUID()}@example.test`, passwordHash: "unused" },
  })));
  const ids = users.map(({ id }) => id);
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
    const endpoint = "http://localhost/api/v1/family/assets";
    const request = (owner: number, method: string, body?: object) => new Request(endpoint, {
      method, headers: { Authorization: `Bearer ${tokens[owner]}`, "Content-Type": "application/json" },
      body: body ? JSON.stringify(body) : undefined,
    });
    assert.equal((await GET(new Request(endpoint))).status, 401);
    const saved = await POST(request(0, "POST", { name: " 相机 ", valueFen: 525099 }));
    assert.equal(saved.status, 200);
    const { data: camera } = await saved.json();
    assert.equal(camera.name, "相机");
    assert.equal(camera.valueFen, 525099);
    assert.equal((await POST(request(0, "POST", { name: "钱包", valueFen: -1 }))).status, 400);
    assert.equal((await POST(request(0, "POST", { name: "钱包", valueFen: 1.3 }))).status, 400);
    const context = { params: Promise.resolve({ id: camera.id }) };
    assert.equal((await PATCH(request(1, "PATCH", { valueFen: 0 }), context)).status, 404);
    assert.equal((await PATCH(request(0, "PATCH", { name: "备用相机" }), context)).status, 200);

    const operation = {
      id: randomUUID(),
      path: `/family/assets/${camera.id}`,
      method: "PATCH",
      body: JSON.stringify({ valueFen: 0 }),
      base: JSON.stringify(camera),
      createdAt: new Date().toISOString(),
    };
    await acceptOfflineOperation(ids[0], operation);
    await acceptOfflineOperation(ids[0], operation);
    assert.deepEqual((await (await GET(request(0, "GET"))).json()).data, [
      { id: camera.id, name: "备用相机", valueFen: 0 },
    ]);
    assert.deepEqual((await (await GET(request(1, "GET"))).json()).data, []);
  } finally {
    await prisma.mobileSyncOperation.deleteMany({ where: { userId: { in: ids } } });
    await prisma.user.deleteMany({ where: { id: { in: ids } } });
    await prisma.$disconnect();
  }
});
