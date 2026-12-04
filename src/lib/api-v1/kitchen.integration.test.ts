import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { prisma } from "@/lib/db";
import { createSessionToken, hashSessionToken } from "@/lib/session-token";

test("mobile kitchen shares desktop records, validates categories, and scopes every write", {
  skip: process.env.METASELF_RUN_DB_TESTS !== "1",
}, async () => {
  const collection = await import("@/app/api/v1/family/kitchen/route");
  const detail = await import("@/app/api/v1/family/kitchen/[kind]/[id]/route");
  const users = await Promise.all([1, 2].map(() => prisma.user.create({
    data: { email: `${randomUUID()}@example.com`, passwordHash: "test" },
  })));
  const [user, other] = users;
  const token = createSessionToken();
  const expiry = new Date(Date.now() + 60000);
  const url = "http://localhost/api/v1/family/kitchen";
  function request(method = "GET", body?: object) {
    return new Request(url, {
      method,
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: body && JSON.stringify(body),
    });
  }
  function context(kind: string, id: string) {
    return { params: Promise.resolve({ kind, id }) };
  }

  try {
    await prisma.mobileSession.create({
      data: {
        userId: user.id, accessTokenHash: hashSessionToken(token), refreshTokenHash: hashSessionToken(createSessionToken()),
        accessExpiresAt: expiry, refreshExpiresAt: expiry,
      },
    });
    const foreignDish = await prisma.kitchenDish.create({ data: { userId: other.id, name: "隐藏菜品", difficulty: "LOW" } });
    const ownCleaning = await prisma.kitchenCleaning.create({ data: { userId: user.id, name: "擦灶台", cadence: "DAILY" } });

    assert.equal((await collection.GET(new Request(url))).status, 401);
    assert.equal((await detail.DELETE(request("DELETE"), context("dish", foreignDish.id))).status, 404);
    assert.equal((await detail.PATCH(request("PATCH", { name: "未知", difficulty: "HIGH" }), context("dish", foreignDish.id))).status, 404);
    assert.equal((await collection.POST(request("POST", { kind: "dish", name: "苹果", difficulty: "DAILY" }))).status, 400);

    const added = await collection.POST(request("POST", { kind: "dish", name: " 胡椒炒蛋 ", difficulty: "LOW", ingredients: "鸡蛋", cookingProcess: "炒" }));
    assert.equal(added.status, 200);
    const { data: dish } = await added.json();
    assert.equal(dish.name, "胡椒炒蛋");
    assert.equal((await prisma.kitchenDish.findUniqueOrThrow({ where: { id: dish.id } })).ingredients, "鸡蛋");
    const linked = await prisma.familyLazyPlan.create({ data: {
      userId: user.id, name: "原菜名", category: "吃饭", dishId: dish.id,
    } });
    const updated = await detail.PATCH(request("PATCH", { name: "煮蛋", difficulty: "HIGH", ingredients: "鸡蛋", cookingProcess: "煮" }), context("dish", dish.id));
    assert.equal((await updated.json()).data.cookingProcess, "煮");
    assert.equal((await prisma.familyLazyPlan.findUniqueOrThrow({
      where: { id: linked.id }, include: { dish: true },
    })).dish?.name, "煮蛋");
    const cleaning = await detail.PATCH(request("PATCH", { name: "擦灶台", cadence: "WEEKLY" }), context("cleaning", ownCleaning.id));
    assert.equal((await cleaning.json()).data.cadence, "WEEKLY");

    for (const kind of ["seasoning", "vegetable", "meat"]) {
      const result = await collection.POST(request("POST", { kind, name: kind, usageFrequency: "HIGH", description: "少量" }));
      assert.equal(result.status, 200);
      assert.equal((await result.json()).data.description, "少量");
    }

    const overview = await collection.GET(request());
    assert.equal(overview.status, 200);
    const { data } = await overview.json();
    assert.equal(data.items.length, 5);
    assert.ok(data.items.some((item: { id: string }) => item.id === ownCleaning.id));
    assert.ok(!JSON.stringify(data).includes("隐藏菜品"));
    assert.equal((await detail.DELETE(request("DELETE"), context("dish", dish.id))).status, 200);
    assert.equal(await prisma.kitchenDish.findUnique({ where: { id: dish.id } }), null);
    assert.equal((await prisma.familyLazyPlan.findUniqueOrThrow({ where: { id: linked.id } })).dishId, null);
  } finally {
    await prisma.user.deleteMany({ where: { id: { in: users.map(({ id }) => id) } } });
    await prisma.$disconnect();
  }
});
