import { LazyWorld } from "@/components/family/lazy-world";
import { prisma } from "@/lib/db";
import { ensureLazyMeal } from "@/lib/family-lazy-store";
import { getAppUserId } from "@/lib/user";

export default async function FamilyLazyPage() {
  const userId = await getAppUserId();
  await ensureLazyMeal(userId);
  const [plans, shopping] = await Promise.all([
    prisma.familyLazyPlan.findMany({ where: { userId }, include: { dish: true }, orderBy: { createdAt: "asc" } }),
    prisma.familyShoppingItem.findMany({ where: { userId, completedAt: null }, orderBy: { updatedAt: "asc" }, select: { id: true, name: true, normalized: true } }),
  ]);
  return <LazyWorld plans={plans.filter((plan) => plan.category !== "吃饭" || plan.dish).map((plan) => ({
    id: plan.id, name: plan.dish?.name ?? plan.name, category: plan.category, dishId: plan.dishId,
    materials: plan.dish?.ingredients ?? plan.materials ?? "", steps: plan.dish?.cookingProcess ?? plan.steps ?? "",
  }))} shopping={shopping} />;
}
