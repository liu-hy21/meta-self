import { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";

// MARK: - Canonical Dictionaries (V1.0)

export const EVENT_CATEGORIES = [
  { id: "music", name: "音乐演出", shortName: "演出", examples: "演唱会、音乐节、Livehouse、交响乐、音乐会" },
  { id: "art", name: "艺术展览", shortName: "展览", examples: "美术展、摄影展、设计展、沉浸式艺术展" },
  { id: "theater", name: "戏剧演艺", shortName: "戏剧", examples: "话剧、音乐剧、舞剧、脱口秀、喜剧表演" },
  { id: "market", name: "创意市集", shortName: "市集", examples: "文创市集、咖啡节、美食节、手作市集" },
  { id: "festival", name: "城市节庆", shortName: "节庆", examples: "跨年活动、灯会、烟花秀、节日庆典" },
  { id: "outdoor", name: "体育户外", shortName: "户外", examples: "马拉松、体育赛事、骑行、徒步、户外体验" },
  { id: "commercial", name: "商业活动", shortName: "商业", examples: "品牌快闪、特色开业、商圈主题活动" },
  { id: "culture", name: "文化体验", shortName: "文化", examples: "博物馆特展、文化讲座、手工体验、主题沙龙" },
  { id: "tech", name: "科技展会", shortName: "展会", examples: "汽车展、科技展、消费电子展、科技体验活动" },
] as const;

export const EVENT_CATEGORY_IDS = EVENT_CATEGORIES.map((c) => c.id);
const CATEGORY_NAME_TO_ID = new Map<string, string>(
  EVENT_CATEGORIES.flatMap((c) => [
    [c.id, c.id],
    [c.name, c.id],
    [c.shortName, c.id],
  ]),
);

export const CHONGQING_DISTRICTS = [
  "渝中区",
  "江北区",
  "渝北区",
  "南岸区",
  "沙坪坝区",
  "九龙坡区",
  "大渡口区",
  "北碚区",
  "巴南区",
] as const;

export const PRICE_TYPES = ["free", "paid", "unknown"] as const;
export const PARTICIPATION_TYPES = ["walk_in", "reservation", "ticket"] as const;
export const EVENT_STATUSES = ["normal", "cancelled", "postponed"] as const;
export const SOURCE_TYPES = ["official", "ticketing", "media", "social"] as const;
export const VERIFICATION_STATUSES = ["pending", "verified", "doubtful"] as const;

export type EventCategoryId = (typeof EVENT_CATEGORIES)[number]["id"];
export type ChongqingDistrict = (typeof CHONGQING_DISTRICTS)[number];
export type PriceType = (typeof PRICE_TYPES)[number];
export type ParticipationType = (typeof PARTICIPATION_TYPES)[number];
export type EventStatus = (typeof EVENT_STATUSES)[number];
export type SourceType = (typeof SOURCE_TYPES)[number];
export type VerificationStatus = (typeof VERIFICATION_STATUSES)[number];
export type EventLifecycle = "upcoming" | "ongoing" | "ended";

export interface CityEventSourceInput {
  source_name: string;
  source_type: string;
  source_url?: string | null;
  published_at?: string | null;
  verified_at?: string | null;
  verification_status?: string;
}

export interface CityEventCreateInput {
  title: string;
  category: string;
  description: string;
  cover_url?: string | null;
  start_time: string;
  end_time?: string | null;
  venue: string;
  district: string;
  address?: string | null;
  organizer?: string | null;
  price_min?: number | null;
  price_max?: number | null;
  price_type: string;
  participation_type?: string | null;
  registration_url?: string | null;
  tags?: string[] | null;
  status?: string;
  sources?: CityEventSourceInput[];
}

export interface CityEventUpdateInput {
  event_id: string;
  title?: string;
  category?: string;
  description?: string;
  cover_url?: string | null;
  start_time?: string;
  end_time?: string | null;
  venue?: string;
  district?: string;
  address?: string | null;
  organizer?: string | null;
  price_min?: number | null;
  price_max?: number | null;
  price_type?: string;
  participation_type?: string | null;
  registration_url?: string | null;
  tags?: string[] | null;
  status?: string;
  sources?: CityEventSourceInput[];
}

type FullEventRecord = Prisma.CityEventGetPayload<{
  include: { sources: true; favorite: true };
}>;

// MARK: - Helpers

function normalizeCategory(raw: string): EventCategoryId | null {
  const key = raw.trim().toLowerCase();
  const mapped = CATEGORY_NAME_TO_ID.get(raw.trim()) ?? CATEGORY_NAME_TO_ID.get(key);
  return (mapped as EventCategoryId) ?? null;
}

function normalizeDistrict(raw: string): ChongqingDistrict | null {
  const trimmed = raw.trim();
  const exact = CHONGQING_DISTRICTS.find((d) => d === trimmed || d === `${trimmed}区`);
  return exact ?? null;
}

function normalizePriceType(raw: string): PriceType | null {
  const v = raw.trim().toLowerCase();
  if (v === "free" || v === "免费") return "free";
  if (v === "paid" || v === "付费") return "paid";
  if (v === "unknown" || v === "未知") return "unknown";
  return null;
}

function normalizeParticipationType(raw?: string | null): ParticipationType | null {
  if (!raw) return null;
  const v = raw.trim().toLowerCase();
  if (v === "walk_in" || v === "直接前往") return "walk_in";
  if (v === "reservation" || v === "预约") return "reservation";
  if (v === "ticket" || v === "购票") return "ticket";
  return null;
}

function normalizeEventStatus(raw?: string): EventStatus {
  const v = (raw ?? "normal").trim().toLowerCase();
  if (v === "cancelled" || v === "canceled" || v === "取消") return "cancelled";
  if (v === "postponed" || v === "延期") return "postponed";
  return "normal";
}

function normalizeSourceType(raw: string): SourceType {
  const v = raw.trim().toLowerCase();
  if (v === "official" || v === "官方") return "official";
  if (v === "ticketing" || v === "票务平台") return "ticketing";
  if (v === "media" || v === "媒体") return "media";
  return "social";
}

function normalizeVerificationStatus(raw?: string): VerificationStatus {
  const v = (raw ?? "pending").trim().toLowerCase();
  if (v === "verified" || v === "已核实") return "verified";
  if (v === "doubtful" || v === "存疑") return "doubtful";
  return "pending";
}

function parseDate(raw?: string | null): Date | null {
  if (!raw) return null;
  const d = new Date(raw);
  return Number.isNaN(d.getTime()) ? null : d;
}

export function computeLifecycle(startTime: Date, endTime: Date | null, now = new Date()): EventLifecycle {
  const effectiveEnd = endTime ?? new Date(startTime.getTime() + 3 * 60 * 60 * 1000);
  if (now.getTime() > effectiveEnd.getTime()) return "ended";
  if (now.getTime() >= startTime.getTime()) return "ongoing";
  return "upcoming";
}

function normalizeText(value: string): string {
  return value.toLowerCase().replace(/[\s\-_·•()（）【】\[\]《》"'’‘.,，。:：!?！？]/g, "");
}

function titleSimilarity(a: string, b: string): number {
  const na = normalizeText(a);
  const nb = normalizeText(b);
  if (!na || !nb) return 0;
  if (na === nb) return 1;
  if (na.includes(nb) || nb.includes(na)) return 0.85;
  const setA = new Set(na.split(""));
  const setB = new Set(nb.split(""));
  let overlap = 0;
  for (const ch of setA) if (setB.has(ch)) overlap += 1;
  return (2 * overlap) / (setA.size + setB.size);
}

export function serializeEvent(row: FullEventRecord, now = new Date()) {
  const tags = Array.isArray(row.tags) ? row.tags.filter((t): t is string => typeof t === "string") : [];
  const priceMin = row.priceMin !== null ? Number(row.priceMin) : null;
  const priceMax = row.priceMax !== null ? Number(row.priceMax) : null;
  return {
    id: row.id,
    title: row.title,
    category: row.category,
    description: row.description,
    coverUrl: row.coverUrl,
    startTime: row.startTime.toISOString(),
    endTime: row.endTime ? row.endTime.toISOString() : null,
    venue: row.venue,
    district: row.district,
    address: row.address,
    organizer: row.organizer,
    priceMin,
    priceMax,
    priceType: row.priceType,
    participationType: row.participationType,
    registrationUrl: row.registrationUrl,
    tags,
    status: row.status,
    lifecycle: computeLifecycle(row.startTime, row.endTime, now),
    isFavorite: Boolean(row.favorite?.isFavorite),
    favoritedAt: row.favorite?.isFavorite ? row.favorite.favoritedAt.toISOString() : null,
    sources: row.sources.map((s) => ({
      id: s.id,
      sourceName: s.sourceName,
      sourceType: s.sourceType,
      sourceUrl: s.sourceUrl,
      publishedAt: s.publishedAt ? s.publishedAt.toISOString() : null,
      collectedAt: s.collectedAt.toISOString(),
      verifiedAt: s.verifiedAt ? s.verifiedAt.toISOString() : null,
      verificationStatus: s.verificationStatus,
    })),
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

// MARK: - Duplicate Detection

export async function checkEventDuplicate(
  userId: string,
  candidate: {
    title: string;
    start_time: string;
    venue: string;
    organizer?: string | null;
    registration_url?: string | null;
  },
) {
  const startTime = parseDate(candidate.start_time);
  if (!startTime) {
    return { isDuplicate: false, candidates: [], reason: "invalid_start_time" };
  }

  // Search within ±18 hours to catch same-day duplicates while allowing multi-day / different-session shows
  const windowStart = new Date(startTime.getTime() - 18 * 60 * 60 * 1000);
  const windowEnd = new Date(startTime.getTime() + 18 * 60 * 60 * 1000);

  const nearby = await prisma.cityEvent.findMany({
    where: {
      userId,
      startTime: { gte: windowStart, lte: windowEnd },
    },
    include: { sources: true, favorite: true },
  });

  const matches: Array<{ eventId: string; title: string; startTime: string; venue: string; score: number; reason: string }> = [];

  for (const row of nearby) {
    const tSim = titleSimilarity(candidate.title, row.title);
    const vSim = titleSimilarity(candidate.venue, row.venue);
    const minutesDiff = Math.abs(row.startTime.getTime() - startTime.getTime()) / 60000;
    const sameUrl = Boolean(
      candidate.registration_url &&
        row.registrationUrl &&
        candidate.registration_url.trim() === row.registrationUrl.trim(),
    );

    // Same show different session check: identical title & venue but > 60 min apart is a separate session, not duplicate
    if (tSim >= 0.85 && vSim >= 0.7 && minutesDiff > 60 && !sameUrl) {
      continue;
    }

    let score = 0;
    const reasons: string[] = [];
    if (tSim >= 0.8) {
      score += 45;
      reasons.push("title_match");
    }
    if (minutesDiff <= 60) {
      score += 30;
      reasons.push("start_time_match");
    }
    if (vSim >= 0.7) {
      score += 25;
      reasons.push("venue_match");
    }
    if (sameUrl) {
      score += 35;
      reasons.push("registration_url_match");
    }
    if (
      candidate.organizer &&
      row.organizer &&
      titleSimilarity(candidate.organizer, row.organizer) >= 0.8
    ) {
      score += 10;
      reasons.push("organizer_match");
    }

    if (score >= 70) {
      matches.push({
        eventId: row.id,
        title: row.title,
        startTime: row.startTime.toISOString(),
        venue: row.venue,
        score,
        reason: reasons.join("+"),
      });
    }
  }

  matches.sort((a, b) => b.score - a.score);
  return {
    isDuplicate: matches.length > 0,
    matchedEventId: matches[0]?.eventId ?? null,
    candidates: matches,
  };
}

// MARK: - Validation & Write Operations (No Physical Delete)

function validateCreateInput(input: CityEventCreateInput) {
  const missing: string[] = [];
  if (!input.title?.trim()) missing.push("title");
  if (!input.category?.trim()) missing.push("category");
  if (!input.description?.trim()) missing.push("description");
  if (!input.start_time?.trim()) missing.push("start_time");
  if (!input.venue?.trim()) missing.push("venue");
  if (!input.district?.trim()) missing.push("district");
  if (!input.price_type?.trim()) missing.push("price_type");
  if (missing.length > 0) {
    return { kind: "incomplete" as const, errors: [`缺少必填字段: ${missing.join(", ")}`] };
  }

  const errors: string[] = [];
  const category = normalizeCategory(input.category);
  if (!category) errors.push(`无效活动分类: ${input.category}`);

  const district = normalizeDistrict(input.district);
  if (!district) errors.push(`不在重庆主城九区收录范围内: ${input.district}`);

  const priceType = normalizePriceType(input.price_type);
  if (!priceType) errors.push(`无效费用类型: ${input.price_type}`);

  const startTime = parseDate(input.start_time);
  if (!startTime) errors.push(`无效开始时间: ${input.start_time}`);

  const endTime = input.end_time ? parseDate(input.end_time) : null;
  if (input.end_time && !endTime) errors.push(`无效结束时间: ${input.end_time}`);
  if (startTime && endTime && endTime.getTime() < startTime.getTime()) {
    errors.push("结束时间不能早于开始时间");
  }

  if (input.price_min != null && input.price_min < 0) errors.push("price_min 不能为负数");
  if (input.price_max != null && input.price_max < 0) errors.push("price_max 不能为负数");
  if (input.price_min != null && input.price_max != null && input.price_max < input.price_min) {
    errors.push("price_max 不能小于 price_min");
  }

  if (errors.length > 0) {
    return { kind: "validation_failed" as const, errors };
  }

  return {
    kind: "ok" as const,
    parsed: {
      title: input.title.trim(),
      category: category!,
      description: input.description.trim(),
      coverUrl: input.cover_url?.trim() || null,
      startTime: startTime!,
      endTime,
      venue: input.venue.trim(),
      district: district!,
      address: input.address?.trim() || null,
      organizer: input.organizer?.trim() || null,
      priceMin: input.price_min ?? (priceType === "free" ? 0 : null),
      priceMax: input.price_max ?? (priceType === "free" ? 0 : null),
      priceType: priceType!,
      participationType: normalizeParticipationType(input.participation_type),
      registrationUrl: input.registration_url?.trim() || null,
      tags: Array.isArray(input.tags)
        ? Array.from(new Set(input.tags.map((t) => t.trim()).filter(Boolean)))
        : [],
      status: normalizeEventStatus(input.status),
      sources: (input.sources ?? [])
        .filter((s) => s.source_name?.trim())
        .map((s) => ({
          sourceName: s.source_name.trim(),
          sourceType: normalizeSourceType(s.source_type ?? "official"),
          sourceUrl: s.source_url?.trim() || null,
          publishedAt: parseDate(s.published_at),
          verifiedAt: parseDate(s.verified_at),
          verificationStatus: normalizeVerificationStatus(s.verification_status),
        })),
    },
  };
}

export async function createCityEvent(userId: string, input: CityEventCreateInput) {
  const checked = validateCreateInput(input);
  if (checked.kind !== "ok") {
    return {
      status: checked.kind,
      event_id: null,
      errors: checked.errors,
    };
  }

  const dup = await checkEventDuplicate(userId, {
    title: checked.parsed.title,
    start_time: checked.parsed.startTime.toISOString(),
    venue: checked.parsed.venue,
    organizer: checked.parsed.organizer,
    registration_url: checked.parsed.registrationUrl,
  });
  if (dup.isDuplicate && dup.matchedEventId) {
    return {
      status: "duplicate" as const,
      event_id: dup.matchedEventId,
      errors: ["检测到疑似重复活动，已返回已有活动 ID，可改用 update_event 补充信息或来源"],
      duplicate_candidates: dup.candidates,
    };
  }

  const created = await prisma.cityEvent.create({
    data: {
      userId,
      title: checked.parsed.title,
      category: checked.parsed.category,
      description: checked.parsed.description,
      coverUrl: checked.parsed.coverUrl,
      startTime: checked.parsed.startTime,
      endTime: checked.parsed.endTime,
      venue: checked.parsed.venue,
      district: checked.parsed.district,
      address: checked.parsed.address,
      organizer: checked.parsed.organizer,
      priceMin: checked.parsed.priceMin !== null ? new Prisma.Decimal(checked.parsed.priceMin) : null,
      priceMax: checked.parsed.priceMax !== null ? new Prisma.Decimal(checked.parsed.priceMax) : null,
      priceType: checked.parsed.priceType,
      participationType: checked.parsed.participationType,
      registrationUrl: checked.parsed.registrationUrl,
      tags: checked.parsed.tags,
      status: checked.parsed.status,
      sources: checked.parsed.sources.length > 0 ? { create: checked.parsed.sources } : undefined,
    },
    include: { sources: true, favorite: true },
  });

  return {
    status: "created" as const,
    event_id: created.id,
    event: serializeEvent(created),
    errors: [],
  };
}

export async function batchCreateCityEvents(userId: string, events: CityEventCreateInput[]) {
  const summary = {
    total: events.length,
    created: 0,
    duplicate: 0,
    incomplete: 0,
    validation_failed: 0,
  };
  const results: Array<{ index: number; title: string; status: string; event_id: string | null; errors: string[] }> = [];

  for (let i = 0; i < events.length; i += 1) {
    const item = events[i];
    try {
      const outcome = await createCityEvent(userId, item);
      summary[outcome.status] += 1;
      results.push({
        index: i,
        title: item.title ?? "",
        status: outcome.status,
        event_id: outcome.event_id,
        errors: outcome.errors,
      });
    } catch (error) {
      summary.validation_failed += 1;
      results.push({
        index: i,
        title: item.title ?? "",
        status: "validation_failed",
        event_id: null,
        errors: [error instanceof Error ? error.message : "写入失败"],
      });
    }
  }

  return { summary, results };
}

export async function updateCityEvent(userId: string, input: CityEventUpdateInput) {
  const existing = await prisma.cityEvent.findFirst({
    where: { id: input.event_id, userId },
    include: { sources: true, favorite: true },
  });
  if (!existing) {
    return { status: "not_found" as const, event_id: input.event_id, errors: ["活动不存在"] };
  }

  const data: Prisma.CityEventUpdateInput = {};
  if (input.title !== undefined) data.title = input.title.trim();
  if (input.category !== undefined) {
    const cat = normalizeCategory(input.category);
    if (!cat) return { status: "validation_failed" as const, event_id: existing.id, errors: [`无效分类: ${input.category}`] };
    data.category = cat;
  }
  if (input.description !== undefined) data.description = input.description.trim();
  if (input.cover_url !== undefined) data.coverUrl = input.cover_url?.trim() || null;
  if (input.start_time !== undefined) {
    const d = parseDate(input.start_time);
    if (!d) return { status: "validation_failed" as const, event_id: existing.id, errors: ["无效 start_time"] };
    data.startTime = d;
  }
  if (input.end_time !== undefined) {
    data.endTime = input.end_time ? parseDate(input.end_time) : null;
  }
  if (input.venue !== undefined) data.venue = input.venue.trim();
  if (input.district !== undefined) {
    const dist = normalizeDistrict(input.district);
    if (!dist) return { status: "validation_failed" as const, event_id: existing.id, errors: [`无效行政区: ${input.district}`] };
    data.district = dist;
  }
  if (input.address !== undefined) data.address = input.address?.trim() || null;
  if (input.organizer !== undefined) data.organizer = input.organizer?.trim() || null;
  if (input.price_min !== undefined) {
    data.priceMin = input.price_min !== null ? new Prisma.Decimal(input.price_min) : null;
  }
  if (input.price_max !== undefined) {
    data.priceMax = input.price_max !== null ? new Prisma.Decimal(input.price_max) : null;
  }
  if (input.price_type !== undefined) {
    const pt = normalizePriceType(input.price_type);
    if (!pt) return { status: "validation_failed" as const, event_id: existing.id, errors: [`无效费用类型: ${input.price_type}`] };
    data.priceType = pt;
  }
  if (input.participation_type !== undefined) {
    data.participationType = normalizeParticipationType(input.participation_type);
  }
  if (input.registration_url !== undefined) data.registrationUrl = input.registration_url?.trim() || null;
  if (input.tags !== undefined) {
    data.tags = Array.isArray(input.tags)
      ? Array.from(new Set(input.tags.map((t) => t.trim()).filter(Boolean)))
      : [];
  }
  if (input.status !== undefined) data.status = normalizeEventStatus(input.status);

  if (input.sources && input.sources.length > 0) {
    const newSources = input.sources
      .filter((s) => s.source_name?.trim())
      .map((s) => ({
        sourceName: s.source_name.trim(),
        sourceType: normalizeSourceType(s.source_type ?? "official"),
        sourceUrl: s.source_url?.trim() || null,
        publishedAt: parseDate(s.published_at),
        verifiedAt: parseDate(s.verified_at),
        verificationStatus: normalizeVerificationStatus(s.verification_status),
      }));
    if (newSources.length > 0) {
      data.sources = { create: newSources };
    }
  }

  const updated = await prisma.cityEvent.update({
    where: { id: existing.id },
    data,
    include: { sources: true, favorite: true },
  });

  return {
    status: "updated" as const,
    event_id: updated.id,
    event: serializeEvent(updated),
    errors: [],
  };
}

export async function cancelCityEvent(userId: string, eventId: string) {
  return updateCityEvent(userId, { event_id: eventId, status: "cancelled" });
}

// MARK: - Read & Aggregation Operations (Full History Available for MCP)

export async function getCityEvent(userId: string, eventId: string) {
  const row = await prisma.cityEvent.findFirst({
    where: { id: eventId, userId },
    include: { sources: true, favorite: true },
  });
  return row ? serializeEvent(row) : null;
}

export async function getCityEventSources(userId: string, eventId: string) {
  const row = await prisma.cityEvent.findFirst({
    where: { id: eventId, userId },
    include: { sources: true },
  });
  if (!row) return null;
  return row.sources.map((s) => ({
    id: s.id,
    event_id: s.eventId,
    source_name: s.sourceName,
    source_type: s.sourceType,
    source_url: s.sourceUrl,
    published_at: s.publishedAt ? s.publishedAt.toISOString() : null,
    collected_at: s.collectedAt.toISOString(),
    verified_at: s.verifiedAt ? s.verifiedAt.toISOString() : null,
    verification_status: s.verificationStatus,
  }));
}

export interface ListEventsQuery {
  start_date?: string;
  end_date?: string;
  categories?: string[];
  districts?: string[];
  price_min?: number;
  price_max?: number;
  price_type?: string;
  status?: string;
  verification_status?: string;
  tags?: string[];
  favorite_only?: boolean;
  sort_by?: "start_time" | "created_at" | "price_min";
  sort_order?: "asc" | "desc";
  page?: number;
  page_size?: number;
}

export async function listCityEvents(userId: string, query: ListEventsQuery = {}) {
  const where: Prisma.CityEventWhereInput = { userId };

  const startDate = parseDate(query.start_date);
  const endDate = parseDate(query.end_date);
  if (startDate || endDate) {
    where.startTime = {};
    if (startDate) where.startTime.gte = startDate;
    if (endDate) where.startTime.lte = endDate;
  }

  if (query.categories && query.categories.length > 0) {
    const normalized = query.categories.map(normalizeCategory).filter((c): c is EventCategoryId => Boolean(c));
    if (normalized.length > 0) where.category = { in: normalized };
  }
  if (query.districts && query.districts.length > 0) {
    const normalized = query.districts.map(normalizeDistrict).filter((d): d is ChongqingDistrict => Boolean(d));
    if (normalized.length > 0) where.district = { in: normalized };
  }
  if (query.price_type) {
    const pt = normalizePriceType(query.price_type);
    if (pt) where.priceType = pt;
  }
  if (query.price_min !== undefined || query.price_max !== undefined) {
    where.priceMin = {};
    if (query.price_min !== undefined) where.priceMin.gte = new Prisma.Decimal(query.price_min);
    if (query.price_max !== undefined) where.priceMin.lte = new Prisma.Decimal(query.price_max);
  }
  if (query.status) {
    where.status = normalizeEventStatus(query.status);
  }
  if (query.verification_status) {
    where.sources = { some: { verificationStatus: normalizeVerificationStatus(query.verification_status) } };
  }
  if (query.favorite_only) {
    where.favorite = { isFavorite: true };
  }

  const sortOrder = query.sort_order === "desc" ? "desc" : "asc";
  const orderBy: Prisma.CityEventOrderByWithRelationInput =
    query.sort_by === "created_at"
      ? { createdAt: sortOrder }
      : query.sort_by === "price_min"
        ? { priceMin: sortOrder }
        : { startTime: sortOrder };

  const allMatching = await prisma.cityEvent.findMany({
    where,
    include: { sources: true, favorite: true },
    orderBy,
  });

  const requiredTags = (query.tags ?? []).map((t) => t.trim().toLowerCase()).filter(Boolean);
  const tagFiltered = requiredTags.length === 0
    ? allMatching
    : allMatching.filter((row) => {
        const rowTags = (Array.isArray(row.tags) ? row.tags : [])
          .filter((t): t is string => typeof t === "string")
          .map((t) => t.toLowerCase());
        return requiredTags.every((t) => rowTags.includes(t));
      });

  const page = Math.max(1, query.page ?? 1);
  const pageSize = Math.min(200, Math.max(1, query.page_size ?? 50));
  const start = (page - 1) * pageSize;
  const paged = tagFiltered.slice(start, start + pageSize);

  return {
    total: tagFiltered.length,
    page,
    page_size: pageSize,
    items: paged.map((row) => serializeEvent(row)),
  };
}

export async function searchCityEvents(userId: string, keyword: string, limit = 50) {
  const q = keyword.trim().toLowerCase();
  if (!q) return { total: 0, items: [] };

  const rows = await prisma.cityEvent.findMany({
    where: { userId },
    include: { sources: true, favorite: true },
    orderBy: { startTime: "asc" },
  });

  const matched = rows.filter((row) => {
    const tags = Array.isArray(row.tags) ? row.tags.filter((t): t is string => typeof t === "string").join(" ") : "";
    const haystack = [row.title, row.description, row.venue, row.district, row.address ?? "", row.organizer ?? "", tags]
      .join(" ")
      .toLowerCase();
    return haystack.includes(q);
  });

  return {
    total: matched.length,
    items: matched.slice(0, Math.min(200, Math.max(1, limit))).map((row) => serializeEvent(row)),
  };
}

export async function aggregateCityEvents(
  userId: string,
  groupBy: "date" | "weekday" | "month" | "district" | "category" | "price_bucket" | "tag",
  query: ListEventsQuery = {},
) {
  const { items } = await listCityEvents(userId, { ...query, page: 1, page_size: 200 });
  const buckets = new Map<string, typeof items>();

  const push = (key: string, item: (typeof items)[number]) => {
    const arr = buckets.get(key) ?? [];
    arr.push(item);
    buckets.set(key, arr);
  };

  for (const item of items) {
    const d = new Date(item.startTime);
    switch (groupBy) {
      case "date":
        push(item.startTime.slice(0, 10), item);
        break;
      case "month":
        push(item.startTime.slice(0, 7), item);
        break;
      case "weekday": {
        const names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"];
        push(names[d.getDay()], item);
        break;
      }
      case "district":
        push(item.district, item);
        break;
      case "category":
        push(item.category, item);
        break;
      case "price_bucket": {
        if (item.priceType === "free") push("免费", item);
        else if (item.priceType === "unknown" || item.priceMin === null) push("未知", item);
        else if (item.priceMin <= 100) push("1-100元", item);
        else if (item.priceMin <= 300) push("101-300元", item);
        else if (item.priceMin <= 500) push("301-500元", item);
        else push("500元以上", item);
        break;
      }
      case "tag":
        if (item.tags.length === 0) push("无标签", item);
        else for (const t of item.tags) push(t, item);
        break;
    }
  }

  return Array.from(buckets.entries()).map(([dimension, group]) => {
    const count = group.length;
    const freeCount = group.filter((e) => e.priceType === "free").length;
    const favoriteCount = group.filter((e) => e.isFavorite).length;
    const paidPrices = group.map((e) => e.priceMin).filter((p): p is number => p !== null && p > 0);
    const avgPriceMin = paidPrices.length > 0
      ? Number((paidPrices.reduce((a, b) => a + b, 0) / paidPrices.length).toFixed(2))
      : null;
    return {
      dimension,
      count,
      free_count: freeCount,
      free_ratio: count > 0 ? Number((freeCount / count).toFixed(3)) : 0,
      avg_price_min: avgPriceMin,
      favorite_count: favoriteCount,
      favorite_ratio: count > 0 ? Number((favoriteCount / count).toFixed(3)) : 0,
    };
  });
}

// MARK: - Mobile API Helpers (Rolling Next 30 Days)

export async function listMobileCityEvents(userId: string) {
  const now = new Date();
  const in30Days = new Date(now.getTime() + 30 * 24 * 60 * 60 * 1000);

  // Pull events that start before +30 days (including ongoing multi-day exhibitions that started earlier)
  const rows = await prisma.cityEvent.findMany({
    where: {
      userId,
      startTime: { lte: in30Days },
    },
    include: { sources: true, favorite: true },
    orderBy: { startTime: "asc" },
  });

  // Only return not-yet-ended events for the mobile 30-day rolling feed (history stays intact in DB)
  return rows
    .filter((row) => computeLifecycle(row.startTime, row.endTime, now) !== "ended")
    .map((row) => serializeEvent(row, now));
}

export async function setCityEventFavorite(userId: string, eventId: string, isFavorite: boolean) {
  const existing = await prisma.cityEvent.findFirst({ where: { id: eventId, userId }, select: { id: true } });
  if (!existing) return null;

  const fav = await prisma.cityEventFavorite.upsert({
    where: { eventId },
    create: { userId, eventId, isFavorite, favoritedAt: new Date() },
    update: { isFavorite, favoritedAt: isFavorite ? new Date() : undefined },
  });
  return {
    eventId: fav.eventId,
    isFavorite: fav.isFavorite,
    favoritedAt: fav.favoritedAt.toISOString(),
  };
}

// MARK: - MCP Resources Payloads

export const EVENT_MCP_RESOURCES = {
  "event://schema": {
    entity: "CityEvent",
    required: ["title", "category", "description", "start_time", "venue", "district", "price_type"],
    optional: [
      "cover_url",
      "end_time",
      "address",
      "organizer",
      "price_min",
      "price_max",
      "participation_type",
      "registration_url",
      "tags",
      "status",
      "sources",
    ],
    source_fields: [
      "source_name",
      "source_type",
      "source_url",
      "published_at",
      "verified_at",
      "verification_status",
    ],
    notes: "price_min/price_max 必须为数值；未知价格请设 price_type='unknown' 且价格留空，不可推测；物理删除接口不开放。",
  },
  "event://categories": EVENT_CATEGORIES,
  "event://districts": {
    city: "重庆市",
    scope: "主城九区",
    districts: CHONGQING_DISTRICTS,
    note: "两江新区、高新区等功能区按实际地理位置归入对应行政区。",
  },
  "event://data-dictionary": {
    price_type: { free: "免费", paid: "付费", unknown: "未知（严禁把未知当免费）" },
    participation_type: { walk_in: "直接前往", reservation: "预约", ticket: "购票" },
    status: { normal: "正常", cancelled: "取消", postponed: "延期" },
    source_type: { official: "官方", ticketing: "票务平台", media: "媒体", social: "社交平台" },
    verification_status: { pending: "待核实", verified: "已核实", doubtful: "存疑" },
    lifecycle: "由系统按当前时间与 start_time/end_time 自动推算 upcoming/ongoing/ended，不人工维护。",
  },
  "event://quality-rules": {
    scope: "重庆主城九区未来30天内公开活动（支持提前录入超过30天的活动，前端仅展示未来30天未结束活动）。",
    excluded: [
      "普通景区介绍",
      "常驻商业设施",
      "日常商场促销",
      "普通餐饮探店",
      "没有明确举办时间的营销活动",
      "真实性无法确认的活动",
    ],
    rules: [
      "不允许虚构活动，不允许推测未知时间或未知价格。",
      "每条活动必须保留至少一条可追溯信息来源（优先官方文旅、场馆、主办方、大麦/猫眼票务）。",
      "写入前先用 check_event_duplicate 去重；已存在则用 update_event 补充信息与来源。",
      "同一演出的不同场次（时间不同）视为独立活动，不要误判为重复。",
      "历史已结束活动数据库永久保留，第一版不提供物理删除。",
    ],
  },
} as const;
