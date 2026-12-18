import type { Prisma, TechStackStatus } from "@prisma/client";
import {
  loadBodyWorkspace,
  saveBodyDiet,
  saveBodyIdentity,
  saveBodySleep,
  saveBodyVisit,
} from "@/lib/body-workspace-store";
import { prisma } from "@/lib/db";

// ============================================================================
// P2 Domain Completion — STRICTLY SAFE READ + WRITE (NO DELETE, NO FINANCE WRITE)
// ============================================================================

function clampLimit(limit?: number, fallback = 50, max = 200): number {
  if (typeof limit !== "number" || Number.isNaN(limit)) return fallback;
  return Math.min(max, Math.max(1, Math.floor(limit)));
}

function parseIsoDate(raw?: string | null): Date | null {
  if (!raw) return null;
  const trimmed = raw.trim();
  if (/^\d{4}-\d{2}-\d{2}$/.test(trimmed)) {
    const d = new Date(`${trimmed}T00:00:00Z`);
    return Number.isNaN(d.getTime()) ? null : d;
  }
  const d = new Date(trimmed);
  return Number.isNaN(d.getTime()) ? null : d;
}

function todayUtcDateCN(): Date {
  const now = new Date();
  const cn = new Date(now.getTime() + 8 * 3600 * 1000);
  return new Date(`${cn.toISOString().slice(0, 10)}T00:00:00Z`);
}

function cleanText(value?: string | null, max = 10000): string | null {
  if (value === undefined || value === null) return null;
  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed.slice(0, max) : null;
}

// MARK: 1. Body (身体 — 睡眠 / 日志 / 看病 / 档案 / 饮食 / 睡眠习惯)

export async function getBodyProfile(userId: string) {
  const [workspace, sleepHabit, reimbursements, infoLogs] = await Promise.all([
    loadBodyWorkspace(userId, false),
    prisma.bodySleepHabit.findUnique({ where: { userId } }),
    prisma.bodyReimbursement.findMany({
      where: { userId },
      orderBy: [{ day: "desc" }, { createdAt: "desc" }],
      take: 20,
      select: { id: true, day: true, _count: { select: { images: true } } },
    }),
    prisma.bodyInfoLog.findMany({
      where: { userId },
      orderBy: [{ writtenOn: "desc" }, { createdAt: "desc" }],
      take: 20,
    }),
  ]);
  return {
    ...workspace,
    sleepHabit,
    reimbursements: reimbursements.map((r) => ({
      id: r.id,
      day: r.day.toISOString().slice(0, 10),
      imageCount: r._count.images,
    })),
    infoLogs,
  };
}

export async function addSleepLog(
  userId: string,
  params: { sleep_start: string; wake_time: string; log_date?: string },
) {
  const clock = /^(?:[01]\d|2[0-3]):[0-5]\d$/;
  if (!clock.test(params.sleep_start) || !clock.test(params.wake_time)) {
    throw new Error("sleep_start and wake_time must be HH:mm (24-hour, e.g. 23:30)");
  }
  const date = parseIsoDate(params.log_date) ?? todayUtcDateCN();
  const ok = await saveBodySleep(userId, date, params.sleep_start, params.wake_time);
  if (!ok) throw new Error("Invalid sleep duration");
  return {
    status: "created",
    log_date: date.toISOString().slice(0, 10),
    sleep_start: params.sleep_start,
    wake_time: params.wake_time,
  };
}

export async function addBodyInfoLog(
  userId: string,
  params: {
    written_on?: string;
    body?: string | null;
    diet?: string | null;
    sleep?: string | null;
    exam?: string | null;
  },
) {
  const body = cleanText(params.body);
  const diet = cleanText(params.diet);
  const sleep = cleanText(params.sleep);
  const exam = cleanText(params.exam);
  if (!body && !diet && !sleep && !exam) {
    throw new Error("At least one of body, diet, sleep, or exam is required");
  }
  const writtenOn = parseIsoDate(params.written_on) ?? new Date();
  const created = await prisma.bodyInfoLog.create({
    data: { userId, writtenOn, body, diet, sleep, exam },
  });
  return { status: "created", log: created };
}

export async function addMedicalVisit(
  userId: string,
  params: {
    visited_on?: string;
    hospital?: string | null;
    department?: string | null;
    note?: string | null;
  },
) {
  const hospital = cleanText(params.hospital, 191);
  const department = cleanText(params.department, 191);
  const note = cleanText(params.note, 10000);
  if (!hospital && !department && !note) {
    throw new Error("At least one of hospital, department, or note is required");
  }
  const date = parseIsoDate(params.visited_on) ?? todayUtcDateCN();
  const ok = await saveBodyVisit(userId, date, { hospital, department, note });
  if (!ok) throw new Error("Failed to save medical visit");
  return {
    status: "created",
    visited_on: date.toISOString().slice(0, 10),
    hospital,
    department,
    note,
  };
}

export async function updateBodyProfile(
  userId: string,
  params: {
    height_cm?: number | null;
    birth_date?: string | null;
    gender?: string | null;
    blood_type?: string | null;
  },
) {
  const existing = await prisma.bodyProfile.findUnique({ where: { userId } });
  const heightCm = params.height_cm !== undefined ? params.height_cm : (existing?.heightCm ?? null);
  let birthDate: Date | null = existing?.birthDate ?? null;
  if (params.birth_date !== undefined) {
    if (params.birth_date === null || params.birth_date.trim() === "") {
      birthDate = null;
    } else {
      const parsed = parseIsoDate(params.birth_date);
      if (!parsed) throw new Error("birth_date must be a valid ISO date string (YYYY-MM-DD)");
      birthDate = parsed;
    }
  }
  const gender = params.gender !== undefined ? cleanText(params.gender, 191) : (existing?.gender ?? null);
  const bloodType = params.blood_type !== undefined ? cleanText(params.blood_type, 191) : (existing?.bloodType ?? null);
  await saveBodyIdentity(userId, { heightCm, birthDate, gender, bloodType });
  return {
    status: "updated",
    identity: {
      heightCm,
      birthDate: birthDate ? birthDate.toISOString().slice(0, 10) : null,
      gender,
      bloodType,
    },
  };
}

export async function updateBodyDiet(
  userId: string,
  params: {
    protein_foods?: string | null;
    fat_foods?: string | null;
    carb_foods?: string | null;
    vitamin_foods?: string | null;
  },
) {
  const existing = await prisma.bodyDiet.findUnique({ where: { userId } });
  const data = {
    proteinFoods: params.protein_foods !== undefined ? cleanText(params.protein_foods) : (existing?.proteinFoods ?? null),
    fatFoods: params.fat_foods !== undefined ? cleanText(params.fat_foods) : (existing?.fatFoods ?? null),
    carbFoods: params.carb_foods !== undefined ? cleanText(params.carb_foods) : (existing?.carbFoods ?? null),
    vitaminFoods: params.vitamin_foods !== undefined ? cleanText(params.vitamin_foods) : (existing?.vitaminFoods ?? null),
  };
  await saveBodyDiet(userId, data);
  return { status: "updated", diet: data };
}

export async function updateBodySleepHabit(
  userId: string,
  params: {
    duration_hours?: number | null;
    bedtime?: string | null;
    wake_time?: string | null;
    quality?: string | null;
  },
) {
  const existing = await prisma.bodySleepHabit.findUnique({ where: { userId } });
  const data = {
    durationHours: params.duration_hours !== undefined ? params.duration_hours : (existing?.durationHours ?? null),
    bedtime: params.bedtime !== undefined ? cleanText(params.bedtime, 64) : (existing?.bedtime ?? null),
    wakeTime: params.wake_time !== undefined ? cleanText(params.wake_time, 64) : (existing?.wakeTime ?? null),
    quality: params.quality !== undefined ? cleanText(params.quality, 191) : (existing?.quality ?? null),
  };
  const updated = await prisma.bodySleepHabit.upsert({
    where: { userId },
    create: { userId, ...data },
    update: data,
  });
  return { status: "updated", sleepHabit: updated };
}

// MARK: 2. Shopping List (购物清单 — 读 / 勾选完成)

export async function listShoppingItems(
  userId: string,
  params: { include_completed?: boolean; limit?: number } = {},
) {
  const items = await prisma.familyShoppingItem.findMany({
    where: {
      userId,
      ...(params.include_completed ? {} : { completedAt: null }),
    },
    orderBy: [{ completedAt: "asc" }, { createdAt: "desc" }],
    take: clampLimit(params.limit, 100),
  });
  return { total: items.length, items };
}

export async function completeShoppingItem(
  userId: string,
  params: { id?: string; name?: string; completed?: boolean },
) {
  const completed = params.completed ?? true;
  let existing = null;
  if (params.id) {
    existing = await prisma.familyShoppingItem.findFirst({ where: { id: params.id, userId } });
  } else if (params.name?.trim()) {
    const normalized = params.name.trim().toLowerCase();
    existing = await prisma.familyShoppingItem.findFirst({ where: { userId, normalized } });
  }
  if (!existing) throw new Error("Shopping item not found");
  const updated = await prisma.familyShoppingItem.update({
    where: { id: existing.id },
    data: { completedAt: completed ? new Date() : null },
  });
  return { status: "updated", item: updated };
}

// MARK: 3. Family Support Contacts (客服联系方式 — 读 / 写)

export async function listSupportContacts(userId: string, params: { query?: string; limit?: number } = {}) {
  const rows = await prisma.familySupportContact.findMany({
    where: { userId },
    orderBy: { createdAt: "desc" },
    take: clampLimit(params.limit, 100),
  });
  const q = params.query?.trim().toLowerCase() ?? "";
  const items = q
    ? rows.filter((r) => `${r.device} ${r.contact ?? ""}`.toLowerCase().includes(q))
    : rows;
  return { total: items.length, items };
}

export async function upsertSupportContact(
  userId: string,
  params: { id?: string; device: string; contact?: string | null },
) {
  const device = params.device?.trim();
  if (!device) throw new Error("device is required");
  const hasContact = params.contact !== undefined;
  const contact = hasContact ? cleanText(params.contact, 4000) : undefined;
  if (params.id) {
    const existing = await prisma.familySupportContact.findFirst({ where: { id: params.id, userId } });
    if (!existing) throw new Error("Support contact not found");
    const updated = await prisma.familySupportContact.update({
      where: { id: existing.id },
      data: { device, ...(hasContact ? { contact } : {}) },
    });
    return { status: "updated", item: updated };
  }
  const byDevice = await prisma.familySupportContact.findFirst({ where: { userId, device } });
  if (byDevice) {
    const updated = await prisma.familySupportContact.update({
      where: { id: byDevice.id },
      data: { ...(hasContact ? { contact } : {}) },
    });
    return { status: "updated", item: updated };
  }
  const created = await prisma.familySupportContact.create({
    data: { userId, device, contact: contact ?? null },
  });
  return { status: "created", item: created };
}

// MARK: 4. Work Info Logs & Tech Stack (工作 — 复盘日志 / 技术栈)

export async function listWorkInfoLogs(userId: string, params: { limit?: number } = {}) {
  const items = await prisma.workInfoLog.findMany({
    where: { userId },
    orderBy: [{ writtenOn: "desc" }, { createdAt: "desc" }],
    take: clampLimit(params.limit, 50),
  });
  return { total: items.length, items };
}

export async function addWorkInfoLog(
  userId: string,
  params: { written_on?: string; occasion?: string | null; outcome?: string | null; next_change?: string | null },
) {
  const occasion = cleanText(params.occasion);
  const outcome = cleanText(params.outcome);
  const nextChange = cleanText(params.next_change);
  if (!occasion && !outcome && !nextChange) {
    throw new Error("At least one of occasion, outcome, or next_change is required");
  }
  const writtenOn = parseIsoDate(params.written_on) ?? new Date();
  const created = await prisma.workInfoLog.create({
    data: { userId, writtenOn, occasion, outcome, nextChange },
  });
  return { status: "created", log: created };
}

export async function listTechStack(userId: string) {
  const items = await prisma.techStackItem.findMany({
    where: { userId },
    orderBy: [{ status: "asc" }, { name: "asc" }],
  });
  return { total: items.length, items };
}

export async function upsertTechStackItem(
  userId: string,
  params: { name: string; status: TechStackStatus; note?: string | null },
) {
  const name = params.name?.trim();
  if (!name) throw new Error("name is required");
  const note = cleanText(params.note, 4000);
  const item = await prisma.techStackItem.upsert({
    where: { userId_name: { userId, name } },
    create: { userId, name, status: params.status, note },
    update: { status: params.status, ...(params.note !== undefined ? { note } : {}) },
  });
  // Sync aggregated tech stack into WorkProfile so iOS Work -> Tech Stack reflects MCP updates immediately.
  const all = await prisma.techStackItem.findMany({ where: { userId }, orderBy: { name: "asc" } });
  const joinBy = (st: TechStackStatus) => {
    const names = all.filter((x) => x.status === st).map((x) => x.name);
    return names.length > 0 ? names.join("、") : null;
  };
  await prisma.workProfile.upsert({
    where: { userId },
    create: {
      userId,
      proficient: joinBy("PROFICIENT"),
      learning: joinBy("LEARNING"),
      retired: joinBy("DEPRECATED"),
    },
    update: {
      proficient: joinBy("PROFICIENT"),
      learning: joinBy("LEARNING"),
      retired: joinBy("DEPRECATED"),
    },
  });
  return { status: "upserted", item };
}

// MARK: 5. Wardrobe Item Metadata Update (衣橱 — 仅局部更新名称/分类/属性，不改图片)

const ALLOWED_WARDROBE_CATEGORIES = new Set(["outerwear", "top", "trousers", "shoes", "hat", "accessories", "other"]);

export async function updateWardrobeItem(
  userId: string,
  params: { id: string; name?: string | null; category?: string; attributes?: Record<string, unknown> },
) {
  const existing = await prisma.wardrobeItem.findUnique({ where: { userId_id: { userId, id: params.id } } });
  if (!existing) throw new Error("Wardrobe item not found");
  let nextCategory: string | undefined;
  if (params.category !== undefined) {
    const normalized = params.category.trim().toLowerCase();
    if (!ALLOWED_WARDROBE_CATEGORIES.has(normalized)) {
      throw new Error(`category must be one of: ${Array.from(ALLOWED_WARDROBE_CATEGORIES).join(", ")}`);
    }
    nextCategory = normalized;
  }
  const mergedAttrs =
    params.attributes !== undefined
      ? {
          ...((existing.attributes && typeof existing.attributes === "object" ? existing.attributes : {}) as Record<string, unknown>),
          ...params.attributes,
        }
      : undefined;
  const updated = await prisma.wardrobeItem.update({
    where: { userId_id: { userId, id: params.id } },
    data: {
      ...(params.name !== undefined ? { name: cleanText(params.name, 60) } : {}),
      ...(nextCategory !== undefined ? { category: nextCategory } : {}),
      ...(mergedAttrs !== undefined ? { attributes: mergedAttrs as unknown as Prisma.InputJsonValue } : {}),
    },
    select: { id: true, name: true, category: true, attributes: true, createdAt: true },
  });
  return { status: "updated", item: updated };
}
