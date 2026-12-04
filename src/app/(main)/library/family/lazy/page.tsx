import { LazyWorld } from "@/components/family/lazy-world";
import { getFamilyLazyPlans, listFamilyShopping } from "@/lib/family-lazy-store";
import { getAppUserId } from "@/lib/user";

export default async function FamilyLazyPage() {
  const userId = await getAppUserId();
  const [plans, shopping] = await Promise.all([getFamilyLazyPlans(userId), listFamilyShopping(userId)]);
  return <LazyWorld plans={plans} shopping={shopping.map(({ id, name, normalized }) => ({ id, name, normalized }))} />;
}
