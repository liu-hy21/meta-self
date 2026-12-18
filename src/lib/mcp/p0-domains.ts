import { randomUUID } from "node:crypto";
import type {
  ChoreCadence,
  DishDifficulty,
  FinanceLedgerCategory,
  FinanceLedgerKind,
  KitchenCleaningCadence,
  PlayOutingRange,
  PlayQuoteCategory,
  SeasoningUsageFrequency,
} from "@prisma/client";
import { prisma } from "@/lib/db";

// ============================================================================
// P0 High-Frequency Life & Work Domains — STRICTLY READ + WRITE (NO DELETE)
// ============================================================================

function clampLimit(limit?: number, fallback = 50, max = 200): number {
  if (typeof limit !== "number" || Number.isNaN(limit)) return fallback;
  return Math.min(max, Math.max(1, Math.floor(limit)));
}

function parseIsoDate(raw?: string): Date | null {
  if (!raw) return null;
  const d = new Date(raw);
  return Number.isNaN(d.getTime()) ? null : d;
}

function isValidDateKey(value: string): boolean {
  return /^\d{4}-\d{2}-\d{2}$/.test(value);
}

function todayDateKeyCN(): string {
  const cn = new Date(Date.now() + 8 * 60 * 60 * 1000);
  return cn.toISOString().slice(0, 10);
}

// MARK: 1. Work Daily Logs (工作日报 — max 1 per day, never deleted)

export async function listWorkDailyLogs(
  userId: string,
  params: { start_date?: string; end_date?: string; limit?: number } = {},
) {
  const where: { userId: string; dateKey?: { gte?: string; lte?: string } } = { userId };
  if (params.start_date || params.end_date) {
    where.dateKey = {};
    if (params.start_date && isValidDateKey(params.start_date)) where.dateKey.gte = params.start_date;
    if (params.end_date && isValidDateKey(params.end_date)) where.dateKey.lte = params.end_date;
  }
  const items = await prisma.workDailyLog.findMany({
    where,
    orderBy: { dateKey: "desc" },
    take: clampLimit(params.limit, 60),
  });
  return {
    total: items.length,
    items: items.map((r) => ({
      id: r.id,
      date_key: r.dateKey,
      content: r.content,
      created_at: r.createdAt.toISOString(),
      updated_at: r.updatedAt.toISOString(),
    })),
  };
}

export async function upsertWorkDailyLog(userId: string, params: { date_key?: string; content: string }) {
  const content = params.content?.trim();
  if (!content) throw new Error("content is required");
  const today = todayDateKeyCN();
  const dateKey = params.date_key?.trim() || today;
  if (!isValidDateKey(dateKey)) throw new Error("date_key must be YYYY-MM-DD");

  const saved = await prisma.workDailyLog.upsert({
    where: { userId_dateKey: { userId, dateKey } },
    create: { userId, dateKey, content },
    update: { content },
  });
  return {
    id: saved.id,
    date_key: saved.dateKey,
    content: saved.content,
    updated_at: saved.updatedAt.toISOString(),
  };
}

// MARK: 2. Saved Places (好吃加好玩: 好吃的店 & 好玩的地方)

export async function listSavedPlaces(
  userId: string,
  params: { kind?: "dining" | "outing" | "all"; travel_range?: "NEARBY" | "AWAY"; query?: string; limit?: number } = {},
) {
  const kind = params.kind ?? "all";
  const limit = clampLimit(params.limit, 50);
  const q = params.query?.trim().toLowerCase() ?? "";

  const [restaurants, outings] = await Promise.all([
    kind === "outing"
      ? Promise.resolve([])
      : prisma.playRestaurant.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: limit }),
    kind === "dining"
      ? Promise.resolve([])
      : prisma.playOuting.findMany({
          where: {
            userId,
            ...(params.travel_range ? { travelRange: params.travel_range as PlayOutingRange } : {}),
          },
          orderBy: { createdAt: "desc" },
          take: limit,
        }),
  ]);

  const filterMatch = (fields: Array<string | null | undefined>) =>
    !q || fields.some((f) => (f ?? "").toLowerCase().includes(q));

  return {
    dining: restaurants
      .filter((r) => filterMatch([r.name, r.dishes, r.location, r.note]))
      .map((r) => ({
        id: r.id,
        kind: "dining",
        name: r.name,
        recommendation: r.dishes,
        location: r.location,
        note: r.note,
        created_at: r.createdAt.toISOString(),
      })),
    outing: outings
      .filter((o) => filterMatch([o.name, o.activity, o.location, o.note]))
      .map((o) => ({
        id: o.id,
        kind: "outing",
        name: o.name,
        recommendation: o.activity,
        travel_range: o.travelRange,
        location: o.location,
        note: o.note,
        created_at: o.createdAt.toISOString(),
      })),
  };
}

export async function upsertSavedPlace(
  userId: string,
  params: {
    id?: string;
    kind: "dining" | "outing";
    name?: string;
    recommendation?: string | null;
    location?: string | null;
    note?: string | null;
    travel_range?: "NEARBY" | "AWAY" | null;
  },
) {
  if (params.kind === "dining") {
    if (params.id) {
      const existing = await prisma.playRestaurant.findFirst({ where: { id: params.id, userId } });
      if (!existing) throw new Error("Restaurant not found");
      const updated = await prisma.playRestaurant.update({
        where: { id: existing.id },
        data: {
          ...(params.name !== undefined ? { name: params.name.trim() } : {}),
          ...(params.recommendation !== undefined ? { dishes: params.recommendation?.trim() || null } : {}),
          ...(params.location !== undefined ? { location: params.location?.trim() || null } : {}),
          ...(params.note !== undefined ? { note: params.note?.trim() || null } : {}),
        },
      });
      return { status: "updated", kind: "dining", item: updated };
    }
    if (!params.name?.trim()) throw new Error("name is required when creating a dining place");
    const created = await prisma.playRestaurant.create({
      data: {
        userId,
        name: params.name.trim(),
        dishes: params.recommendation?.trim() || null,
        location: params.location?.trim() || null,
        note: params.note?.trim() || null,
      },
    });
    return { status: "created", kind: "dining", item: created };
  }
  if (params.kind !== "outing") {
    throw new Error("kind must be 'dining' or 'outing'");
  }

  if (params.id) {
    const existing = await prisma.playOuting.findFirst({ where: { id: params.id, userId } });
    if (!existing) throw new Error("Outing place not found");
    const updated = await prisma.playOuting.update({
      where: { id: existing.id },
      data: {
        ...(params.name !== undefined ? { name: params.name.trim() } : {}),
        ...(params.recommendation !== undefined ? { activity: params.recommendation?.trim() || null } : {}),
        ...(params.travel_range !== undefined ? { travelRange: (params.travel_range as PlayOutingRange) ?? null } : {}),
        ...(params.location !== undefined ? { location: params.location?.trim() || null } : {}),
        ...(params.note !== undefined ? { note: params.note?.trim() || null } : {}),
      },
    });
    return { status: "updated", kind: "outing", item: updated };
  }
  if (!params.name?.trim()) throw new Error("name is required when creating an outing place");
  const created = await prisma.playOuting.create({
    data: {
      userId,
      name: params.name.trim(),
      activity: params.recommendation?.trim() || null,
      travelRange: (params.travel_range as PlayOutingRange) ?? "NEARBY",
      location: params.location?.trim() || null,
      note: params.note?.trim() || null,
    },
  });
  return { status: "created", kind: "outing", item: created };
}

// MARK: 3. Kitchen & Chores (厨房 & 家务)

export async function listKitchenEntries(
  userId: string,
  params: { kind?: "dish" | "seasoning" | "vegetable" | "meat" | "cleaning" | "shopping" | "all"; limit?: number } = {},
) {
  const kind = params.kind ?? "all";
  const take = clampLimit(params.limit, 60);
  const want = (k: string) => kind === "all" || kind === k;

  const [dishes, seasonings, vegetables, meats, cleanings, shopping] = await Promise.all([
    want("dish") ? prisma.kitchenDish.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take }) : Promise.resolve([]),
    want("seasoning") ? prisma.kitchenSeasoning.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take }) : Promise.resolve([]),
    want("vegetable") ? prisma.kitchenVegetable.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take }) : Promise.resolve([]),
    want("meat") ? prisma.kitchenMeat.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take }) : Promise.resolve([]),
    want("cleaning") ? prisma.kitchenCleaning.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take }) : Promise.resolve([]),
    want("shopping") ? prisma.familyShoppingItem.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take }) : Promise.resolve([]),
  ]);

  return { dishes, seasonings, vegetables, meats, cleanings, shopping };
}

export async function upsertKitchenEntry(
  userId: string,
  params: {
    id?: string;
    kind: "dish" | "seasoning" | "vegetable" | "meat" | "cleaning";
    name?: string;
    difficulty?: "LOW" | "MEDIUM" | "HIGH";
    usage_frequency?: "HIGH" | "MEDIUM" | "LOW";
    cadence?: "DAILY" | "WEEKLY" | "MONTHLY";
    description?: string | null;
    ingredients?: string | null;
    cooking_process?: string | null;
  },
) {
  if (params.kind === "dish") {
    if (params.id) {
      const existing = await prisma.kitchenDish.findFirst({ where: { id: params.id, userId } });
      if (!existing) throw new Error("Dish not found");
      return prisma.kitchenDish.update({
        where: { id: existing.id },
        data: {
          ...(params.name !== undefined ? { name: params.name.trim() } : {}),
          ...(params.difficulty !== undefined ? { difficulty: params.difficulty as DishDifficulty } : {}),
          ...(params.ingredients !== undefined ? { ingredients: params.ingredients?.trim() || null } : {}),
          ...(params.cooking_process !== undefined ? { cookingProcess: params.cooking_process?.trim() || null } : {}),
        },
      });
    }
    if (!params.name?.trim()) throw new Error("name is required");
    return prisma.kitchenDish.create({
      data: {
        userId,
        name: params.name.trim(),
        difficulty: (params.difficulty as DishDifficulty) ?? "MEDIUM",
        ingredients: params.ingredients?.trim() || null,
        cookingProcess: params.cooking_process?.trim() || null,
      },
    });
  }

  if (params.kind === "cleaning") {
    if (params.id) {
      const existing = await prisma.kitchenCleaning.findFirst({ where: { id: params.id, userId } });
      if (!existing) throw new Error("Cleaning item not found");
      return prisma.kitchenCleaning.update({
        where: { id: existing.id },
        data: {
          ...(params.name !== undefined ? { name: params.name.trim() } : {}),
          ...(params.cadence !== undefined ? { cadence: params.cadence as KitchenCleaningCadence } : {}),
          ...(params.description !== undefined ? { description: params.description?.trim() || null } : {}),
        },
      });
    }
    if (!params.name?.trim()) throw new Error("name is required");
    return prisma.kitchenCleaning.create({
      data: {
        userId,
        name: params.name.trim(),
        cadence: (params.cadence as KitchenCleaningCadence) ?? "WEEKLY",
        description: params.description?.trim() || null,
      },
    });
  }

  const updateFields = {
    ...(params.name !== undefined ? { name: params.name.trim() } : {}),
    ...(params.usage_frequency !== undefined ? { usageFrequency: params.usage_frequency as SeasoningUsageFrequency } : {}),
    ...(params.description !== undefined ? { description: params.description?.trim() || null } : {}),
  };
  const createFields = {
    userId,
    name: params.name?.trim() ?? "",
    usageFrequency: (params.usage_frequency as SeasoningUsageFrequency) ?? "MEDIUM",
    description: params.description?.trim() || null,
  };

  if (params.kind === "seasoning") {
    if (params.id) {
      const existing = await prisma.kitchenSeasoning.findFirst({ where: { id: params.id, userId } });
      if (!existing) throw new Error("Seasoning not found");
      return prisma.kitchenSeasoning.update({ where: { id: existing.id }, data: updateFields });
    }
    if (!createFields.name) throw new Error("name is required");
    return prisma.kitchenSeasoning.create({ data: createFields });
  }
  if (params.kind === "vegetable") {
    if (params.id) {
      const existing = await prisma.kitchenVegetable.findFirst({ where: { id: params.id, userId } });
      if (!existing) throw new Error("Vegetable not found");
      return prisma.kitchenVegetable.update({ where: { id: existing.id }, data: updateFields });
    }
    if (!createFields.name) throw new Error("name is required");
    return prisma.kitchenVegetable.create({ data: createFields });
  }
  if (params.kind !== "meat") {
    throw new Error("kind must be one of dish, seasoning, vegetable, meat, cleaning");
  }

  if (params.id) {
    const existing = await prisma.kitchenMeat.findFirst({ where: { id: params.id, userId } });
    if (!existing) throw new Error("Meat not found");
    return prisma.kitchenMeat.update({ where: { id: existing.id }, data: updateFields });
  }
  if (!createFields.name) throw new Error("name is required");
  return prisma.kitchenMeat.create({ data: createFields });
}

export async function addShoppingItem(userId: string, params: { name: string }) {
  const name = params.name?.trim();
  if (!name) throw new Error("name is required");
  const normalized = name.toLowerCase();
  return prisma.familyShoppingItem.upsert({
    where: { userId_normalized: { userId, normalized } },
    create: { userId, name, normalized, completedAt: null },
    update: { name, completedAt: null },
  });
}

export async function listChores(
  userId: string,
  params: { cadence?: "DAILY" | "WEEKLY" | "MONTHLY"; pending_only?: boolean; limit?: number } = {},
) {
  const items = await prisma.choreLog.findMany({
    where: {
      userId,
      ...(params.cadence ? { cadence: params.cadence as ChoreCadence } : {}),
      ...(params.pending_only ? { completedAt: null } : {}),
    },
    orderBy: { createdAt: "desc" },
    take: clampLimit(params.limit, 60),
  });
  return { total: items.length, items };
}

export async function addChoreLog(
  userId: string,
  params: { cadence: "DAILY" | "WEEKLY" | "MONTHLY"; text: string; done_on?: string },
) {
  const text = params.text?.trim();
  if (!text) throw new Error("text is required");
  const doneOn = parseIsoDate(params.done_on) ?? new Date();
  return prisma.choreLog.create({
    data: {
      userId,
      cadence: params.cadence as ChoreCadence,
      text,
      doneOn,
    },
  });
}

export async function completeChore(userId: string, params: { chore_id: string; completed?: boolean }) {
  const existing = await prisma.choreLog.findFirst({ where: { id: params.chore_id, userId } });
  if (!existing) throw new Error("Chore not found");
  const completed = params.completed ?? true;
  return prisma.choreLog.update({
    where: { id: existing.id },
    data: { completedAt: completed ? new Date() : null },
  });
}

// MARK: 4. Quotes & Ideas (名言 & 想法资产)

export async function listQuotes(
  userId: string,
  params: { category?: "WANG_CHUAN" | "OTHER" | "OWN" | "JUDGMENT"; query?: string; limit?: number } = {},
) {
  const rows = await prisma.playQuote.findMany({
    where: {
      userId,
      ...(params.category ? { category: params.category as PlayQuoteCategory } : {}),
    },
    orderBy: { createdAt: "desc" },
    take: clampLimit(params.limit, 60),
  });
  const q = params.query?.trim().toLowerCase() ?? "";
  const items = q
    ? rows.filter((r) => `${r.text} ${r.author ?? ""}`.toLowerCase().includes(q))
    : rows;
  return { total: items.length, items };
}

export async function addQuote(
  userId: string,
  params: { category: "WANG_CHUAN" | "OTHER" | "OWN" | "JUDGMENT"; text: string; author?: string | null; summary_day?: string | null },
) {
  const text = params.text?.trim();
  if (!text) throw new Error("text is required");
  return prisma.playQuote.create({
    data: {
      userId,
      category: params.category as PlayQuoteCategory,
      text,
      author: params.author?.trim() || null,
      summaryDay: params.summary_day?.trim() || null,
    },
  });
}

export async function listIdeas(userId: string, params: { query?: string; limit?: number } = {}) {
  const rows = await prisma.ideaAsset.findMany({
    where: { userId },
    select: { id: true, text: true, mime: true, sizeBytes: true, attributes: true, createdAt: true },
    orderBy: { createdAt: "desc" },
    take: clampLimit(params.limit, 50),
  });
  const q = params.query?.trim().toLowerCase() ?? "";
  const items = q ? rows.filter((r) => r.text.toLowerCase().includes(q)) : rows;
  return { total: items.length, items };
}

// MARK: 5. Body & Mind (身体 & 心态)

export async function listBodyLogs(
  userId: string,
  params: { start_date?: string; end_date?: string; limit?: number } = {},
) {
  const where: { userId: string; logDate?: { gte?: Date; lte?: Date } } = { userId };
  const start = parseIsoDate(params.start_date);
  const end = parseIsoDate(params.end_date);
  if (start || end) {
    where.logDate = {};
    if (start) where.logDate.gte = start;
    if (end) where.logDate.lte = end;
  }
  const [measures, infoLogs] = await Promise.all([
    prisma.bodyMeasureLog.findMany({ where, orderBy: { logDate: "desc" }, take: clampLimit(params.limit, 50) }),
    prisma.bodyInfoLog.findMany({ where: { userId }, orderBy: { createdAt: "desc" }, take: 20 }),
  ]);
  return { measures, info_logs: infoLogs };
}

export async function addBodyMeasureLog(
  userId: string,
  params: {
    log_date?: string;
    weight_kg?: number | null;
    body_fat_pct?: number | null;
    chest_cm?: number | null;
    waist_cm?: number | null;
    thigh_cm?: number | null;
  },
) {
  const logDate = parseIsoDate(params.log_date) ?? new Date();
  return prisma.bodyMeasureLog.create({
    data: {
      userId,
      logDate,
      weightKg: params.weight_kg ?? null,
      bodyFatPct: params.body_fat_pct ?? null,
      chestCm: params.chest_cm ?? null,
      waistCm: params.waist_cm ?? null,
      thighCm: params.thigh_cm ?? null,
    },
  });
}

export async function listMindLogs(userId: string, params: { limit?: number } = {}) {
  const [mindLogs, moodLogs] = await Promise.all([
    prisma.mindInfoLog.findMany({ where: { userId }, orderBy: { writtenOn: "desc" }, take: clampLimit(params.limit, 50) }),
    prisma.moodLog.findMany({ where: { userId }, orderBy: { calendarDate: "desc" }, take: clampLimit(params.limit, 30) }),
  ]);
  return { mind_logs: mindLogs, mood_logs: moodLogs };
}

export async function addMindLog(
  userId: string,
  params: { emotion?: string | null; psyche?: string | null; written_on?: string },
) {
  if (!params.emotion?.trim() && !params.psyche?.trim()) {
    throw new Error("At least one of emotion or psyche is required");
  }
  return prisma.mindInfoLog.create({
    data: {
      userId,
      emotion: params.emotion?.trim() || null,
      psyche: params.psyche?.trim() || null,
      writtenOn: parseIsoDate(params.written_on) ?? new Date(),
    },
  });
}

// MARK: 6. Finance Ledger & Overview (财商账本)

export async function getFinanceOverview(userId: string) {
  const [profile, holdings, book, latestEntries] = await Promise.all([
    prisma.financeProfile.findUnique({ where: { userId } }),
    prisma.financeHolding.findMany({ where: { userId }, orderBy: { updatedAt: "desc" } }),
    prisma.financeLedgerBook.findUnique({ where: { userId } }),
    prisma.financeLedgerEntry.findMany({ where: { userId }, orderBy: { day: "desc" }, take: 20 }),
  ]);
  return {
    profile,
    holdings,
    ledger_book: book
      ? {
          revision: book.revision,
          salary_opening_yuan: Number(book.salaryOpeningMinor) / 100,
          savings_opening_yuan: Number(book.savingsOpeningMinor) / 100,
        }
      : null,
    recent_entries: latestEntries.map((e) => ({
      id: e.id,
      type: e.type,
      amount_yuan: Number(e.amountMinor) / 100,
      category: e.category,
      is_salary: e.isSalary,
      day: e.day,
      remark: e.remark,
    })),
  };
}

export async function listFinanceLedger(
  userId: string,
  params: {
    start_day?: string;
    end_day?: string;
    type?: "INCOME" | "EXPENSE" | "TRANSFER";
    category?: "LIVING" | "FOOD" | "SHOPPING" | "CLOTHING";
    limit?: number;
  } = {},
) {
  const where: {
    userId: string;
    day?: { gte?: string; lte?: string };
    type?: FinanceLedgerKind;
    category?: FinanceLedgerCategory;
  } = { userId };

  if (params.start_day || params.end_day) {
    where.day = {};
    if (params.start_day && isValidDateKey(params.start_day)) where.day.gte = params.start_day;
    if (params.end_day && isValidDateKey(params.end_day)) where.day.lte = params.end_day;
  }
  if (params.type) where.type = params.type as FinanceLedgerKind;
  if (params.category) where.category = params.category as FinanceLedgerCategory;

  const entries = await prisma.financeLedgerEntry.findMany({
    where,
    orderBy: [{ day: "desc" }, { createdAt: "desc" }],
    take: clampLimit(params.limit, 60),
  });
  return {
    total: entries.length,
    items: entries.map((e) => ({
      id: e.id,
      type: e.type,
      amount_yuan: Number(e.amountMinor) / 100,
      category: e.category,
      is_salary: e.isSalary,
      day: e.day,
      remark: e.remark,
      created_at: e.createdAt.toISOString(),
    })),
  };
}

const ALLOWED_EXPENSE_CATEGORIES = new Set(["LIVING", "FOOD", "SHOPPING", "CLOTHING"]);
const MAX_AMOUNT_MINOR = BigInt("99999999999");

export async function addFinanceEntry(
  userId: string,
  params: {
    type?: "INCOME" | "EXPENSE" | "TRANSFER";
    amount_yuan: number;
    category?: "LIVING" | "FOOD" | "SHOPPING" | "CLOTHING" | null;
    day?: string;
    remark?: string;
    is_salary?: boolean;
  },
) {
  if (params.type !== undefined && params.type !== "EXPENSE") {
    throw new Error("Finance MCP write is restricted to EXPENSE (消费) only; INCOME and TRANSFER are read-only.");
  }
  if (typeof params.amount_yuan !== "number" || !Number.isFinite(params.amount_yuan) || params.amount_yuan <= 0) {
    throw new Error("amount_yuan must be a positive number");
  }
  const amountMinor = BigInt(Math.round(params.amount_yuan * 100));
  if (amountMinor < BigInt(1) || amountMinor > MAX_AMOUNT_MINOR) {
    throw new Error("amount_yuan must be between 0.01 and 999999999.99");
  }
  const category = typeof params.category === "string" ? params.category.trim().toUpperCase() : "";
  if (!ALLOWED_EXPENSE_CATEGORIES.has(category)) {
    throw new Error("category is required for EXPENSE and must be one of LIVING, FOOD, SHOPPING, CLOTHING");
  }
  const day = params.day?.trim() || todayDateKeyCN();
  if (!isValidDateKey(day)) throw new Error("day must be YYYY-MM-DD");
  const remark = (params.remark?.trim() ?? "").slice(0, 240);

  const created = await prisma.$transaction(async (tx) => {
    await tx.financeLedgerBook.upsert({
      where: { userId },
      create: { userId, revision: 1 },
      update: { revision: { increment: 1 } },
    });

    return tx.financeLedgerEntry.create({
      data: {
        userId,
        id: randomUUID().toUpperCase(),
        type: "EXPENSE" as FinanceLedgerKind,
        amountMinor,
        category: category as FinanceLedgerCategory,
        isSalary: false,
        day,
        remark,
      },
    });
  });

  return {
    id: created.id,
    type: created.type,
    amount_yuan: Number(created.amountMinor) / 100,
    category: created.category,
    day: created.day,
    remark: created.remark,
  };
}
