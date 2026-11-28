import assert from "node:assert/strict";
import { prisma } from "../src/lib/db";
import { ensureLazyMeal, upsertFamilyShopping } from "../src/lib/family-lazy-store";

async function main() {
  const user = await prisma.user.create({ data: { email: `lazy-test-${Date.now()}@test.local`, passwordHash: "test" } });
  try {
    await Promise.all(Array.from({ length: 6 }, () => ensureLazyMeal(user.id)));
    assert.equal(await prisma.familyLazyPlan.count({ where: { userId: user.id } }), 1);
    assert.equal(await prisma.kitchenDish.count({ where: { userId: user.id } }), 1);
    const plan = await prisma.familyLazyPlan.findFirstOrThrow({ where: { userId: user.id } });
    await prisma.kitchenDish.update({ where: { id: plan.dishId! }, data: { name: "用户改过的套餐" } });
    await ensureLazyMeal(user.id);
    assert.equal((await prisma.kitchenDish.findUniqueOrThrow({ where: { id: plan.dishId! } })).name, "用户改过的套餐");
    await prisma.kitchenDish.delete({ where: { id: plan.dishId! } });
    await ensureLazyMeal(user.id);
    assert.equal(await prisma.kitchenDish.count({ where: { userId: user.id } }), 0);
    for (const normalized of ["cafe", "café"]) {
      await prisma.familyShoppingItem.upsert({ where: { userId_normalized: { userId: user.id, normalized } }, create: { userId: user.id, normalized, name: normalized }, update: {} });
    }
    assert.equal(await prisma.familyShoppingItem.count({ where: { userId: user.id } }), 2, "database must use the same exact normalized-name equality as the UI");
    await Promise.all(Array.from({ length: 8 }, () => upsertFamilyShopping(user.id, "玉米油", "玉米油")));
    assert.equal(await prisma.familyShoppingItem.count({ where: { userId: user.id, normalized: "玉米油" } }), 1);
    console.log("PASS: concurrent seed once, preserve edits, no resurrection, exact name equality, concurrent shopping dedupe");
  } finally {
    await prisma.user.delete({ where: { id: user.id } });
    await prisma.$disconnect();
  }
}
main().catch((error) => { console.error(error); process.exitCode = 1; });
