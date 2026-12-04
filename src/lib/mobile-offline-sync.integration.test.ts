import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { acceptOfflineOperation, assertOfflineBase } from "@/lib/mobile-offline-sync";

test("offline base comparison detects same-field changes and permits independent fields", () => {
  assert.doesNotThrow(() => assertOfflineBase({ a: "same", b: "new" }, { a: "same", b: "old" }, ["a"]));
  assert.throws(() => assertOfflineBase({ a: "new" }, { a: "old" }, ["a"]), /服务器已有其他修改/);
});

test("offline writes are transactional, idempotent, account-scoped and reject stale desktop edits", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const user = await prisma.user.create({ data: { email: `offline-test-${randomUUID()}@example.com`, passwordHash: "not-a-login-password" } });
  const other = await prisma.user.create({ data: { email: `offline-test-${randomUUID()}@example.com`, passwordHash: "not-a-login-password" } });
  try {
    const create = { id: randomUUID(), path: "/mind/logs", method: "POST", body: JSON.stringify({ emotion: "offline" }), base: null, createdAt: new Date().toISOString() };
    await Promise.all([acceptOfflineOperation(user.id, create), acceptOfflineOperation(user.id, create)]);
    assert.equal(await prisma.mindInfoLog.count({ where: { userId: user.id } }), 1);
    await assert.rejects(acceptOfflineOperation(user.id, { ...create, body: JSON.stringify({ emotion: "changed" }) }), /操作编号/);
    await prisma.workProfile.create({ data: { userId: user.id, companyName: "desktop-new" } });
    const stale = { ...create, id: randomUUID(), path: "/work/profile", method: "PATCH", body: JSON.stringify({ companyName: "phone" }), base: JSON.stringify({ companyName: "desktop-old" }) };
    await assert.rejects(acceptOfflineOperation(user.id, stale), /服务器已有其他修改/);
    assert.equal(await prisma.mobileSyncOperation.count({ where: { userId: user.id, operationId: stale.id } }), 0);
    assert.equal((await prisma.workProfile.findUnique({ where: { userId: user.id } }))?.companyName, "desktop-new");
    await acceptOfflineOperation(user.id, { ...stale, base: JSON.stringify({ companyName: "desktop-new" }) });
    assert.equal((await prisma.workProfile.findUnique({ where: { userId: user.id } }))?.companyName, "phone");
    const contact = await prisma.familySupportContact.create({ data: { userId: other.id, device: "other device" } });
    await assert.rejects(acceptOfflineOperation(user.id, { ...stale, id: randomUUID(), path: `/family/support/${contact.id}`,
      body: JSON.stringify({ device: "stolen", contact: "no" }), base: JSON.stringify(contact) }), /找不到/);
    assert.equal((await prisma.familySupportContact.findUnique({ where: { id: contact.id } }))?.device, "other device");
    const invalid = { ...create, id: randomUUID(), path: "/work/logs", body: JSON.stringify({ occasion: "" }) };
    await assert.rejects(acceptOfflineOperation(user.id, invalid), /格式无效/);
    assert.equal(await prisma.mobileSyncOperation.count({ where: { operationId: invalid.id } }), 0);
  } finally {
    await prisma.mobileSyncOperation.deleteMany({ where: { userId: { in: [user.id, other.id] } } });
    await prisma.user.deleteMany({ where: { id: { in: [user.id, other.id] } } });
    await prisma.$disconnect();
  }
});
