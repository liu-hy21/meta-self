export const lazyCategories = ["吃饭", "清洁", "洗衣", "补货", "其他"] as const;

export function normalizeShoppingName(name: string) {
  return name.normalize("NFKC").trim().replace(/\s+/g, " ").toLowerCase();
}

export function parseShoppingName(value: unknown) {
  if (typeof value !== "string") return null;
  const name = value.trim();
  const normalized = normalizeShoppingName(name);
  if (!normalized || name.length > 120 || normalized.length > 120) return null;
  return { name, normalized };
}

export function parseIngredients(text: string) {
  const seen = new Set<string>();
  return text.split(/[\n、，,；;]/).map((line) => {
    const clean = line.trim().replace(/^[-•]\s*/, "");
    const match = clean.match(/^(.*?)\s+(\d.*)$/);
    return { name: match ? match[1] : clean, amount: match ? match[2] : "" };
  }).filter(({ name }) => {
    const key = normalizeShoppingName(name);
    if (!key || seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

export const lazyMeal = {
  name: "懒人 A 套餐",
  ingredients: "娃娃菜 0.5个/次\n香菇 5个/次\n番茄 1个/次\n葱\n蒜\n姜\n加鲜耗油\n芝麻香油\n玉米油\n生抽\n豆豉\n澳洲嫩滑牛肉片 25元/次\n罗勒风味鸡腿排 14元/次",
  cookingProcess: "娃娃菜、香菇、番茄、葱、蒜、姜用小苏打泡，洗净后切好。\n准备葱、蒜、姜和加鲜耗油、芝麻香油、玉米油、生抽、豆豉。\n放入素菜和佐料煮沸，火力 4 档，煮 8 分钟。\n将牛肉片放入沸水，煮 3 分钟。",
};

export type LazyPlanView = { id: string; name: string; category: string; materials: string; steps: string; dishId: string | null };
export type ShoppingView = { id: string; name: string; normalized: string };
