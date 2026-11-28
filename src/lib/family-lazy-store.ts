import { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";
import { lazyMeal } from "@/lib/family-lazy";

export async function upsertFamilyShopping(userId: string, normalized: string, name: string) {
  const where = { userId_normalized: { userId, normalized } };
  try {
    return await prisma.familyShoppingItem.upsert({ where, create: { userId, normalized, name }, update: { completedAt: null } });
  } catch (error) {
    if (!(error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002")) throw error;
    // MySQL may race on the initial insert; reconcile the winner as the same add.
    return prisma.familyShoppingItem.update({ where, data: { completedAt: null } });
  }
}

export async function ensureLazyMeal(userId: string) {
  const where = { userId_seedKey: { userId, seedKey: "meal-a" } };
  if (await prisma.familyLazyPlan.findUnique({ where })) return;
  try {
    await prisma.familyLazyPlan.create({ data: {
      user: { connect: { id: userId } }, seedKey: "meal-a", category: "吃饭", name: lazyMeal.name,
      dish: { create: { userId, ...lazyMeal, difficulty: "LOW" } },
    } });
  } catch (error) {
    // A concurrent page load may have seeded it; the nested create rolls back atomically.
    if (!(error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002")) throw error;
    if (!await prisma.familyLazyPlan.findUnique({ where })) throw error;
  }
}
