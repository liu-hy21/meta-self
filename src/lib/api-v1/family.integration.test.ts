import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import bcrypt from "bcryptjs";
import { prisma } from "@/lib/db";
import { POST as login } from "@/app/api/v1/auth/login/route";

test("family API shares recipes and shopping state with the web and keeps writes account-scoped", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const { GET: world } = await import("@/app/api/v1/family/lazy-world/route");
  const { POST: createPlan } = await import("@/app/api/v1/family/lazy-plans/route");
  const { PATCH: editPlan } = await import("@/app/api/v1/family/lazy-plans/[id]/route");
  const { POST: add } = await import("@/app/api/v1/family/shopping-items/route");
  const { PATCH: toggle } = await import("@/app/api/v1/family/shopping-items/[id]/route");
  const { getFamilyLazyPlans, listFamilyShopping, upsertFamilyShopping } = await import("@/lib/family-lazy-store");
  const password = "family-mobile-test";
  const passwordHash = await bcrypt.hash(password, 10);
  const user = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
  const other = await prisma.user.create({ data: { email: `${randomUUID()}@example.com`, passwordHash } });
  const base = "http://localhost/api/v1";

  function json(path: string, method: string, body: unknown, accessToken?: string) {
    const headers = new Headers({ "Content-Type": "application/json" });
    if (accessToken) headers.set("Authorization", `Bearer ${accessToken}`);
    return new Request(base + path, { method, headers, body: JSON.stringify(body) });
  }

  try {
    const remoteItem = await upsertFamilyShopping(other.id, "secret", "别的账号");
    const loginResponse = await login(json("/auth/login", "POST", { email: user.email, password }));
    assert.equal(loginResponse.status, 200);
    const { data: { accessToken } } = await loginResponse.json();
    const requestWorld = () => new Request(base + "/family/lazy-world", { headers: { Authorization: `Bearer ${accessToken}` } });
    const setCompleted = (id: string, completed: unknown) =>
      toggle(json(`/family/shopping-items/${id}`, "PATCH", { completed, userId: other.id }, accessToken), {
        params: Promise.resolve({ id }),
      });

    assert.equal((await world(new Request(base + "/family/lazy-world"))).status, 401);
    assert.equal((await add(json("/family/shopping-items", "POST", { name: "鸡蛋" }))).status, 401);
    const initial = await world(requestWorld());
    assert.equal(initial.status, 200);
    const { data: initialData } = await initial.json();
    assert.deepEqual(initialData.plans.map(({ ingredients, ...plan }: Record<string, unknown>) => {
      assert.ok(Array.isArray(ingredients));
      return plan;
    }), await getFamilyLazyPlans(user.id));
    assert.equal(initialData.plans[0].name, "懒人 A 套餐");
    assert.match(initialData.plans[0].steps, /煮/);
    assert.deepEqual(initialData.shopping, []);
    const draft = { name: "早餐", category: "吃饭", materials: "牛奶 250ml", steps: "加热" };
    const created = await createPlan(json("/family/lazy-plans", "POST", draft, accessToken));
    assert.equal(created.status, 200);
    const { data: saved } = await created.json();
    assert.deepEqual(saved.ingredients, [{ name: "牛奶", amount: "250ml", normalized: "牛奶" }]);
    const edit = (token: string, category: string) => editPlan(
      json(`/family/lazy-plans/${saved.id}`, "PATCH", { ...draft, category, steps: "煮好" }, token),
      { params: Promise.resolve({ id: saved.id }) },
    );
    const signedOther = await login(json("/auth/login", "POST", { email: other.email, password }));
    const { data: { accessToken: otherToken } } = await signedOther.json();
    assert.equal((await edit(otherToken, draft.category)).status, 404);
    assert.equal((await edit(accessToken, "清洁")).status, 400);
    assert.equal((await edit(accessToken, draft.category)).status, 200);
    const dish = await prisma.kitchenDish.findFirstOrThrow({ where: { id: saved.dishId, userId: user.id } });
    assert.equal(dish.cookingProcess, "煮好");


    assert.equal((await add(json("/family/shopping-items", "POST", { name: "   " }, accessToken))).status, 400);
    const requests = await Promise.all([
      add(json("/family/shopping-items", "POST", { name: " 牛奶 " }, accessToken)),
      add(json("/family/shopping-items", "POST", { name: "牛奶" }, accessToken)),
    ]);
    assert.deepEqual(requests.map((value) => value.status), [200, 200]);
    const [{ data: item }, { data: duplicate }] = await Promise.all(requests.map((value) => value.json()));
    assert.equal(item.id, duplicate.id);
    assert.equal(item.name, "牛奶");
    assert.equal(item.completedAt, null);
    assert.deepEqual((await listFamilyShopping(user.id)).map(({ id }) => id), [item.id]);

    assert.equal((await setCompleted(remoteItem.id, true)).status, 404);
    assert.equal((await setCompleted(item.id, "true")).status, 400);
    const completed = await setCompleted(item.id, true);
    assert.equal(completed.status, 200);
    const { data: done } = await completed.json();
    assert.ok(Number.isFinite(Date.parse(done.completedAt)));
    const again = await setCompleted(item.id, true);
    assert.equal((await again.json()).data.completedAt, done.completedAt);
    assert.deepEqual(await listFamilyShopping(user.id), []);
    assert.equal((await (await world(requestWorld())).json()).data.shopping[0].completedAt, done.completedAt);

    const undone = await setCompleted(item.id, false);
    assert.equal(undone.status, 200);
    assert.equal((await undone.json()).data.completedAt, null);
    assert.equal((await listFamilyShopping(user.id))[0].name, "牛奶");
    assert.equal((await listFamilyShopping(other.id))[0].name, "别的账号");
  } finally {
    await prisma.user.deleteMany({ where: { id: { in: [user.id, other.id] } } });
    await prisma.$disconnect();
  }
});
