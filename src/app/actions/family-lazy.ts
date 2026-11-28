"use server";

import { revalidatePath } from "next/cache";
import { prisma } from "@/lib/db";
import { getAppUserId } from "@/lib/user";
import { lazyCategories, normalizeShoppingName } from "@/lib/family-lazy";
import { upsertFamilyShopping } from "@/lib/family-lazy-store";

type Result = { ok: boolean; error?: string };
function refresh() {
  revalidatePath("/library/family/lazy");
  revalidatePath("/library/family/kitchen");
}

export async function addFamilyShopping(name: string): Promise<Result> {
  if (typeof name !== "string") return { ok: false, error: "请填写物品名称" };
  const normalized = normalizeShoppingName(name);
  if (!normalized || normalized.length > 120 || name.trim().length > 120) return { ok: false, error: "物品名称需为 1–120 字" };
  try {
    const userId = await getAppUserId();
    await upsertFamilyShopping(userId, normalized, name.trim());
    refresh();
    return { ok: true };
  } catch { return { ok: false, error: "未能加入补货，请重试" }; }
}

export async function setFamilyShoppingCompleted(id: string, completed: boolean): Promise<Result> {
  if (typeof id !== "string" || typeof completed !== "boolean") return { ok: false, error: "无效操作" };
  try {
    const userId = await getAppUserId();
    const result = await prisma.familyShoppingItem.updateMany({ where: { id, userId }, data: { completedAt: completed ? new Date() : null } });
    if (!result.count) return { ok: false, error: "物品已不存在，请刷新" };
    refresh();
    return { ok: true };
  } catch { return { ok: false, error: "保存失败，请重试" }; }
}

export async function saveFamilyLazyPlan(form: FormData): Promise<Result> {
  const name = String(form.get("name") ?? "").trim();
  const category = String(form.get("category") ?? "");
  const materials = String(form.get("materials") ?? "").trim();
  const steps = String(form.get("steps") ?? "").trim();
  const id = String(form.get("id") ?? "");
  if (!name || name.length > 80) return { ok: false, error: "名称需为 1–80 字" };
  if (!(lazyCategories as readonly string[]).includes(category)) return { ok: false, error: "请选择场景" };
  if (Buffer.byteLength(materials) > 60000 || Buffer.byteLength(steps) > 60000) return { ok: false, error: "内容过长，请拆成多个方案" };
  try {
    const userId = await getAppUserId();
    await prisma.$transaction(async (tx) => {
      if (id) {
        const plan = await tx.familyLazyPlan.findFirst({ where: { id, userId } });
        if (!plan) throw new Error("missing");
        if (plan.category !== category) throw new Error("category");
        if (plan.dishId) {
          const result = await tx.kitchenDish.updateMany({ where: { id: plan.dishId, userId }, data: { name, ingredients: materials, cookingProcess: steps } });
          if (!result.count) throw new Error("missing");
        } else if (category === "吃饭") throw new Error("deleted");
        await tx.familyLazyPlan.update({ where: { id }, data: { name, materials: plan.dishId ? null : materials, steps: plan.dishId ? null : steps } });
      } else {
        await tx.familyLazyPlan.create({ data: {
          user: { connect: { id: userId } }, name, category,
          ...(category === "吃饭" ? { dish: { create: { userId, name, ingredients: materials, cookingProcess: steps, difficulty: "LOW" as const } } } : { materials, steps }),
        } });
      }
    });
    refresh();
    return { ok: true };
  } catch { return { ok: false, error: "保存失败，内容已保留；若做法已被删除，请新增方案" }; }
}

