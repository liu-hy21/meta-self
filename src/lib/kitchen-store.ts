import { Prisma, type DishDifficulty, type KitchenCleaningCadence, type SeasoningUsageFrequency } from "@prisma/client";
import { z } from "zod";
import { prisma } from "@/lib/db";
import { compareKitchenPantryItems } from "@/lib/kitchen";
import { dishDifficulties, compareKitchenDishes } from "@/lib/kitchen-dish";
import { cleaningCadences, compareKitchenCleanings } from "@/lib/kitchen-cleaning";

const name = z.string().trim().min(1).max(191);
const note = z.string().trim().refine((value) => Buffer.byteLength(value, "utf8") <= 65_535)
  .nullish().transform((value) => value || null);
const usageFrequency = z.enum(["HIGH", "MEDIUM", "LOW"]);
const pantryFields = { name, usageFrequency, description: note };

export const kitchenKind = z.enum(["dish", "seasoning", "vegetable", "meat", "cleaning"]);
export const kitchenDraft = z.discriminatedUnion("kind", [
  z.object({ kind: z.literal("dish"), name, difficulty: z.enum(["LOW", "MEDIUM", "HIGH"]), ingredients: note, cookingProcess: note }),
  z.object({ kind: z.literal("seasoning"), ...pantryFields }),
  z.object({ kind: z.literal("vegetable"), ...pantryFields }),
  z.object({ kind: z.literal("meat"), ...pantryFields }),
  z.object({ kind: z.literal("cleaning"), name, cadence: z.enum(["DAILY", "WEEKLY", "MONTHLY"]), description: note }),
]);

type KitchenKind = z.infer<typeof kitchenKind>;
type KitchenDraft = z.infer<typeof kitchenDraft>;
const common = { id: true, name: true } as const;
const dishFields = { ...common, difficulty: true, ingredients: true, cookingProcess: true } as const;
const cleaningFields = { ...common, cadence: true, description: true } as const;
const ingredientFields = { ...common, usageFrequency: true, description: true } as const;

type PantryRecord = Prisma.KitchenSeasoningGetPayload<{ select: typeof ingredientFields }>;
type PantryValues = Omit<PantryRecord, "id">;
type PantryDelegate = {
  create(args: { data: PantryValues & { userId: string }; select: typeof ingredientFields }): PromiseLike<PantryRecord>;
  update(args: { where: { userId: string; id: string }; data: PantryValues; select: typeof ingredientFields }): PromiseLike<PantryRecord>;
};
type KitchenDeleteDelegate = {
  deleteMany(args: { where: { userId: string; id: string } }): PromiseLike<{ count: number }>;
};

const difficulties = dishDifficulties.map(({ value }) => value);
const cadences = cleaningCadences.map(({ value }) => value);
const dishOrder = (a: { name: string; difficulty: DishDifficulty }, b: typeof a) =>
  difficulties.indexOf(a.difficulty) - difficulties.indexOf(b.difficulty) || compareKitchenDishes(a, b);
const cleaningOrder = (a: { name: string; cadence: KitchenCleaningCadence }, b: typeof a) =>
  cadences.indexOf(a.cadence) - cadences.indexOf(b.cadence) || compareKitchenCleanings(a, b);

export async function listKitchenEntries(userId: string) {
  const where = { userId };
  const [dishes, seasonings, vegetables, meats, cleanings] = await Promise.all([
    prisma.kitchenDish.findMany({ where, select: dishFields }),
    prisma.kitchenSeasoning.findMany({ where, select: ingredientFields }),
    prisma.kitchenVegetable.findMany({ where, select: ingredientFields }),
    prisma.kitchenMeat.findMany({ where, select: ingredientFields }),
    prisma.kitchenCleaning.findMany({ where, select: cleaningFields }),
  ]);
  const pantry = (kind: KitchenKind, items: Array<{ id: string; name: string; usageFrequency: SeasoningUsageFrequency; description: string | null }>) =>
    items.sort(compareKitchenPantryItems).map((item) => ({ kind, ...item }));
  return [
    ...dishes.sort(dishOrder).map((item) => ({ kind: "dish", ...item })),
    ...pantry("seasoning", seasonings),
    ...pantry("vegetable", vegetables),
    ...pantry("meat", meats),
    ...cleanings.sort(cleaningOrder).map((item) => ({ kind: "cleaning", ...item })),
  ];
}

export async function saveKitchenEntry(userId: string, draft: KitchenDraft, id?: string) {
  async function save() {
    const where = id ? { userId, id } : null;
    if (draft.kind === "dish") {
      const { kind, ...data } = draft;
      const item = where
        ? await prisma.kitchenDish.update({ where, data, select: dishFields })
        : await prisma.kitchenDish.create({ data: { userId, ...data }, select: dishFields });
      return { kind, ...item };
    }
    if (draft.kind === "cleaning") {
      const { kind, ...data } = draft;
      const item = where
        ? await prisma.kitchenCleaning.update({ where, data, select: cleaningFields })
        : await prisma.kitchenCleaning.create({ data: { userId, ...data }, select: cleaningFields });
      return { kind, ...item };
    }
    const { kind, ...data } = draft;
    const ingredient: PantryDelegate = {
      seasoning: prisma.kitchenSeasoning,
      vegetable: prisma.kitchenVegetable,
      meat: prisma.kitchenMeat,
    }[kind];
    const item = where
      ? await ingredient.update({ where, data, select: ingredientFields })
      : await ingredient.create({ data: { userId, ...data }, select: ingredientFields });
    return { kind, ...item };
  }

  try {
    return await save();
  } catch (error) {
    if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2025") return null;
    throw error;
  }
}

export async function deleteKitchenEntry(userId: string, kind: KitchenKind, id: string) {
  const model: KitchenDeleteDelegate = {
    dish: prisma.kitchenDish,
    seasoning: prisma.kitchenSeasoning,
    vegetable: prisma.kitchenVegetable,
    meat: prisma.kitchenMeat,
    cleaning: prisma.kitchenCleaning,
  }[kind];
  const { count } = await model.deleteMany({ where: { userId, id } });
  return count > 0;
}
