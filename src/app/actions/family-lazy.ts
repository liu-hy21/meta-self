"use server";

import { revalidatePath } from "next/cache";
import { getAppUserId } from "@/lib/user";
import { parseShoppingName } from "@/lib/family-lazy";
import { setShoppingItemCompleted, upsertFamilyShopping, writeFamilyLazyPlan } from "@/lib/family-lazy-store";

type Result = { ok: boolean; error?: string };
function refresh() {
  revalidatePath("/library/family/lazy");
  revalidatePath("/library/family/kitchen");
}

export async function addFamilyShopping(name: string): Promise<Result> {
  if (typeof name !== "string") return { ok: false, error: "请填写物品名称" };
  const item = parseShoppingName(name);
  if (!item) return { ok: false, error: "物品名称需为 1–120 字" };
  const userId = await getAppUserId();
  try {
    await upsertFamilyShopping(userId, item.normalized, item.name);
    refresh();
    return { ok: true };
  } catch { return { ok: false, error: "未能加入补货，请重试" }; }
}

export async function setFamilyShoppingCompleted(id: string, completed: boolean): Promise<Result> {
  if (typeof id !== "string" || typeof completed !== "boolean") return { ok: false, error: "无效操作" };
  const userId = await getAppUserId();
  try {
    const result = await setShoppingItemCompleted(userId, id, completed);
    if (!result) return { ok: false, error: "物品已不存在，请刷新" };
    refresh();
    return { ok: true };
  } catch { return { ok: false, error: "保存失败，请重试" }; }
}

export async function saveFamilyLazyPlan(form: FormData): Promise<Result> {
  const userId = await getAppUserId();
  try {
    const result = await writeFamilyLazyPlan(userId, {
      name: String(form.get("name") ?? ""),
      category: String(form.get("category") ?? ""),
      materials: String(form.get("materials") ?? ""),
      steps: String(form.get("steps") ?? ""),
    }, String(form.get("id") ?? "") || undefined);
    if ("error" in result) return { ok: false, error: result.error };
    refresh();
    return { ok: true };
  } catch { return { ok: false, error: "保存失败，内容已保留；若做法已被删除，请新增方案" }; }
}
