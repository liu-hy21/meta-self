import { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";
import { lazyCategories, lazyMeal, normalizeShoppingName, parseIngredients, type LazyPlanView } from "@/lib/family-lazy";

const shoppingFields = { id: true, name: true, normalized: true, completedAt: true } as const;

export async function listFamilyShopping(userId: string, { includeCompleted = false } = {}) {
  return prisma.familyShoppingItem.findMany({
    where: includeCompleted ? { userId } : { userId, completedAt: null },
    orderBy: [{ updatedAt: "asc" }, { id: "asc" }],
    select: shoppingFields,
  });
}

export async function setShoppingItemCompleted(userId: string, id: string, completed: boolean) {
  return prisma.$transaction(async (tx) => {
    await tx.familyShoppingItem.updateMany({
      where: { id, userId, completedAt: completed ? null : { not: null } },
      data: { completedAt: completed ? new Date() : null },
    });
    return tx.familyShoppingItem.findFirst({ where: { id, userId }, select: shoppingFields });
  });
}

export async function getFamilyLazyPlans(userId: string): Promise<LazyPlanView[]> {
  await ensureLazyMeal(userId);
  const plans = await prisma.familyLazyPlan.findMany({
    where: { userId },
    include: { dish: true },
    orderBy: { createdAt: "asc" },
  });
  return plans.filter((plan) => plan.category !== "吃饭" || plan.dish).map(lazyPlanView);
}

function lazyPlanView(plan: Prisma.FamilyLazyPlanGetPayload<{ include: { dish: true } }>): LazyPlanView {
  return {
    id: plan.id, name: plan.dish?.name ?? plan.name, category: plan.category, dishId: plan.dishId,
    materials: plan.dish?.ingredients ?? plan.materials ?? "", steps: plan.dish?.cookingProcess ?? plan.steps ?? "",
  };
}

export function mobileLazyPlan(plan: LazyPlanView) {
  return {
    ...plan,
    ingredients: parseIngredients(plan.materials).map((item) => ({ ...item, normalized: normalizeShoppingName(item.name) })),
  };
}

type LazyPlanInput = { name: string; category: string; materials: string; steps: string };
type LazyPlanWrite = { plan: LazyPlanView } | { error: string; code: "INVALID_REQUEST" | "NOT_FOUND" };

export async function writeFamilyLazyPlan(userId: string, input: LazyPlanInput, id?: string): Promise<LazyPlanWrite> {
  const name = input.name.trim();
  const materials = input.materials.trim();
  const steps = input.steps.trim();
  const { category } = input;
  if (!name || name.length > 80) return { error: "名称需为 1–80 字", code: "INVALID_REQUEST" } as const;
  if (!(lazyCategories as readonly string[]).includes(category)) {
    return { error: "请选择场景", code: "INVALID_REQUEST" } as const;
  }
  if (Buffer.byteLength(materials) > 60000 || Buffer.byteLength(steps) > 60000) {
    return { error: "内容过长，请拆成多个方案", code: "INVALID_REQUEST" } as const;
  }

  return prisma.$transaction(async (tx) => {
    if (!id) {
      const created = await tx.familyLazyPlan.create({
        data: {
          user: { connect: { id: userId } }, name, category,
          ...(category === "吃饭"
            ? { dish: { create: { userId, name, ingredients: materials, cookingProcess: steps, difficulty: "LOW" as const } } }
            : { materials, steps }),
        },
        include: { dish: true },
      });
      return { plan: lazyPlanView(created) };
    }

    const plan = await tx.familyLazyPlan.findFirst({ where: { id, userId } });
    if (!plan || (plan.category === "吃饭" && !plan.dishId)) {
      return { error: "方案或关联菜品已不存在。", code: "NOT_FOUND" } as const;
    }
    if (plan.category !== category) return { error: "已有方案的场景不能修改。", code: "INVALID_REQUEST" } as const;
    if (plan.dishId) {
      const result = await tx.kitchenDish.updateMany({
        where: { id: plan.dishId, userId }, data: { name, ingredients: materials, cookingProcess: steps },
      });
      if (!result.count) return { error: "关联菜品已不存在。", code: "NOT_FOUND" } as const;
    }
    const updated = await tx.familyLazyPlan.update({
      where: { id, userId }, data: { name, materials: plan.dishId ? null : materials, steps: plan.dishId ? null : steps },
      include: { dish: true },
    });
    return { plan: lazyPlanView(updated) };
  });
}

export async function upsertFamilyShopping(userId: string, normalized: string, name: string) {
  const where = { userId_normalized: { userId, normalized } };
  try {
    return await prisma.familyShoppingItem.upsert({ where, create: { userId, normalized, name }, update: { completedAt: null }, select: shoppingFields });
  } catch (error) {
    if (!(error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002")) throw error;
    // MySQL may race on the initial insert; reconcile the winner as the same add.
    return prisma.familyShoppingItem.update({ where, data: { completedAt: null }, select: shoppingFields });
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
