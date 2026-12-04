import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";
import { startOfWeekMondayInTimezone } from "@/lib/dates";
import { starterSupportDevices } from "@/lib/family-support";

test("chores and support share account-owned desktop records and default device initialization", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const chores = await import("@/app/api/v1/family/chores/route");
  const chore = await import("@/app/api/v1/family/chores/[id]/route");
  const completion = await import("@/app/api/v1/family/chores/[id]/completion/route");
  const support = await import("@/app/api/v1/family/support/route");
  const contact = await import("@/app/api/v1/family/support/[id]/route");
  const [user, other] = await Promise.all([1, 2].map(() => prisma.user.create({
    data: { email: `${randomUUID()}@example.com`, passwordHash: "unused" },
  })));
  const token = createSessionToken();
  const deadline = new Date(Date.now() + 60_000);
  function request(path: string, method = "GET", body?: object) {
    return new Request("http://localhost/api/v1/family/" + path, {
      method, body: body && JSON.stringify(body),
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    });
  }
  const params = (id: string) => ({ params: Promise.resolve({ id }) });

  try {
    await prisma.mobileSession.create({ data: {
      userId: user.id, accessTokenHash: hashSessionToken(token), refreshTokenHash: hashSessionToken(createSessionToken()),
      accessExpiresAt: deadline, refreshExpiresAt: deadline,
    } });
    const foreign = await prisma.choreLog.create({ data: { userId: other.id, cadence: "WEEKLY", text: "隔离" } });
    const foreignContact = await prisma.familySupportContact.create({ data: { userId: other.id, device: "隔离" } });
    assert.equal((await chores.GET(new Request("http://localhost/api/v1/family/chores"))).status, 401);
    const created = await chores.POST(request("chores", "POST", { cadence: "WEEKLY", text: "擦玻璃" }));
    assert.equal(created.status, 200);
    const { data: { id } } = await created.json();
    assert.equal((await chore.PATCH(request("chores/id", "PATCH", { cadence: "WEEKLY", text: "擦窗" }), params(id))).status, 200);
    await prisma.choreLog.update({ where: { id }, data: { completedAt: new Date(startOfWeekMondayInTimezone().getTime() - 1_000) } });
    const { data: initial } = await (await chores.GET(request("chores"))).json();
    assert.equal(initial.items.length, 1);
    assert.equal(initial.items[0].text, "擦窗");
    assert.equal(initial.items[0].completedThisWeek, false);
    const set = (id: string, completed: boolean) => completion.PUT(request("chores/id/completion", "PUT", { completed }), params(id));
    assert.equal((await set(foreign.id, true)).status, 404);
    const done = await set(id, true);
    assert.equal(done.status, 200);
    const { data: checked } = await done.json();
    assert.equal(checked.completedThisWeek, true);
    const { data: repeated } = await (await set(id, true)).json();
    assert.equal(repeated.completedAt, checked.completedAt);
    const { data: undone } = await (await set(id, false)).json();
    assert.equal(undone.completedAt, null);

    const lists = await Promise.all([1, 2].map(async () => (await support.GET(request("support"))).json()));
    assert.deepEqual(lists.map(({ data }) => data.map((item: { device: string }) => item.device).sort()), [
      [...starterSupportDevices].sort(), [...starterSupportDevices].sort(),
    ]);
    const added = await support.POST(request("support", "POST", { device: "烤箱", contact: " " }));
    assert.equal(added.status, 200);
    const { data: newContact } = await added.json();
    assert.equal(newContact.contact, null);
    const patch = request("support/id", "PATCH", { device: "烤箱", contact: "服务平台" });
    assert.equal((await contact.PATCH(patch, params(newContact.id))).status, 200);
    assert.equal((await prisma.familySupportContact.findUniqueOrThrow({ where: { id: newContact.id } })).contact, "服务平台");
    assert.equal((await contact.PATCH(request("support/id", "PATCH", { device: "更新" }), params(foreignContact.id))).status, 404);
  } finally {
    await prisma.user.deleteMany({ where: { id: { in: [user.id, other.id] } } });
    await prisma.$disconnect();
  }
});
