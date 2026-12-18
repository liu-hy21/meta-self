import { randomUUID } from "node:crypto";
import type { GiftRecipient, Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";

// ============================================================================
// P1 Assets & Deep Archive Domains — STRICTLY READ + WRITE (NO DELETE)
// Large binary files (WorkAsset / DigitalAsset) are READ-ONLY metadata in MCP.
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

// MARK: 1. Household Assets & Gifts (家庭资产 & 礼物)

export async function listHouseholdAssets(userId: string, params: { query?: string; limit?: number } = {}) {
  const rows = await prisma.householdAsset.findMany({
    where: { userId },
    orderBy: [{ valueFen: "desc" }, { id: "asc" }],
    take: clampLimit(params.limit, 100),
  });
  const q = params.query?.trim().toLowerCase() ?? "";
  const matched = q ? rows.filter((r) => r.name.toLowerCase().includes(q)) : rows;
  const totalFen = matched.reduce((acc, r) => acc + r.valueFen, BigInt(0));
  return {
    total_count: matched.length,
    total_value_yuan: Number(totalFen) / 100,
    items: matched.map((r) => ({
      id: r.id,
      name: r.name,
      value_yuan: Number(r.valueFen) / 100,
      created_at: r.createdAt.toISOString(),
      updated_at: r.updatedAt.toISOString(),
    })),
  };
}

export async function upsertHouseholdAsset(
  userId: string,
  params: { id?: string; name?: string; value_yuan?: number },
) {
  if (params.id) {
    const existing = await prisma.householdAsset.findFirst({ where: { id: params.id, userId } });
    if (!existing) throw new Error("Household asset not found");
    const data: { name?: string; valueFen?: bigint } = {};
    if (params.name !== undefined) {
      const trimmed = params.name.trim();
      if (!trimmed) throw new Error("name cannot be empty");
      data.name = trimmed;
    }
    if (params.value_yuan !== undefined) {
      if (!Number.isFinite(params.value_yuan) || params.value_yuan < 0) throw new Error("value_yuan must be >= 0");
      data.valueFen = BigInt(Math.round(params.value_yuan * 100));
    }
    const updated = await prisma.householdAsset.update({ where: { id: existing.id }, data });
    return { status: "updated", id: updated.id, name: updated.name, value_yuan: Number(updated.valueFen) / 100 };
  }

  const name = params.name?.trim();
  if (!name) throw new Error("name is required when creating a household asset");
  if (typeof params.value_yuan !== "number" || !Number.isFinite(params.value_yuan) || params.value_yuan < 0) {
    throw new Error("value_yuan (>= 0) is required");
  }
  const created = await prisma.householdAsset.create({
    data: { userId, name, valueFen: BigInt(Math.round(params.value_yuan * 100)) },
  });
  return { status: "created", id: created.id, name: created.name, value_yuan: Number(created.valueFen) / 100 };
}

export async function listGifts(
  userId: string,
  params: { recipient?: "ELDERS" | "PARTNER"; limit?: number } = {},
) {
  const items = await prisma.familyGift.findMany({
    where: {
      userId,
      ...(params.recipient ? { recipient: params.recipient as GiftRecipient } : {}),
    },
    orderBy: { createdAt: "desc" },
    take: clampLimit(params.limit, 60),
  });
  return {
    total: items.length,
    items: items.map((g) => ({
      id: g.id,
      recipient: g.recipient,
      name: g.name,
      occasion: g.occasion,
      note: g.note,
      created_at: g.createdAt.toISOString(),
    })),
  };
}

export async function addGift(
  userId: string,
  params: { recipient: "ELDERS" | "PARTNER"; name: string; occasion?: string | null; note?: string | null },
) {
  const name = params.name?.trim();
  if (!name) throw new Error("name is required");
  const created = await prisma.familyGift.create({
    data: {
      userId,
      recipient: params.recipient as GiftRecipient,
      name,
      occasion: params.occasion?.trim() || null,
      note: params.note?.trim() || null,
    },
  });
  return {
    id: created.id,
    recipient: created.recipient,
    name: created.name,
    occasion: created.occasion,
    note: created.note,
    created_at: created.createdAt.toISOString(),
  };
}

// MARK: 2. Relation / BC (亲密关系 — Read Profiles + Append Interaction Only)

export async function listRelationPeople(userId: string, params: { query?: string; limit?: number } = {}) {
  const rows = await prisma.relationPerson.findMany({
    where: { userId },
    include: {
      kinds: true,
      _count: { select: { interactions: true, archives: true, photos: true } },
    },
    orderBy: { createdAt: "desc" },
    take: clampLimit(params.limit, 60),
  });
  const q = params.query?.trim().toLowerCase() ?? "";
  const matched = q
    ? rows.filter((p) => `${p.name} ${p.company ?? ""} ${p.note ?? ""}`.toLowerCase().includes(q))
    : rows;
  return {
    total: matched.length,
    items: matched.map((p) => ({
      id: p.id,
      name: p.name,
      kinds: p.kinds.map((k) => k.kind),
      zodiac: p.zodiac,
      mbti: p.mbti,
      company: p.company,
      job_title: p.jobTitle,
      interactions_count: p._count.interactions,
      chat_archives_count: p._count.archives,
      photos_count: p._count.photos,
    })),
  };
}

export async function getRelationPerson(userId: string, params: { person_id: string; interaction_limit?: number }) {
  const person = await prisma.relationPerson.findFirst({
    where: { id: params.person_id, userId },
    include: {
      kinds: true,
      interactions: {
        orderBy: { occurredAt: "desc" },
        take: clampLimit(params.interaction_limit, 25, 100),
      },
      aiReports: {
        orderBy: { createdAt: "desc" },
        take: 5,
        select: { id: true, periodStart: true, periodEnd: true, status: true, createdAt: true },
      },
    },
  });
  if (!person) return { error: "not_found" };
  return {
    id: person.id,
    name: person.name,
    kinds: person.kinds.map((k) => k.kind),
    birth_date: person.birthDate ? person.birthDate.toISOString().slice(0, 10) : null,
    zodiac: person.zodiac,
    mbti: person.mbti,
    height_cm: person.heightCm,
    weight_kg: person.weightKg,
    hometown: person.hometown,
    family_situation: person.familySituation,
    undergraduate: person.undergraduate,
    graduate: person.graduate,
    major: person.major,
    company: person.company,
    job_title: person.jobTitle,
    phone: person.phone,
    douyin: person.douyin,
    xiaohongshu: person.xiaohongshu,
    weibo: person.weibo,
    note: person.note,
    recent_interactions: person.interactions.map((i) => ({
      id: i.id,
      occurred_at: i.occurredAt.toISOString(),
      note: i.note,
      feeling_score: i.feelingScore,
    })),
    recent_reports: person.aiReports.map((r) => ({
      id: r.id,
      period_start: r.periodStart.toISOString(),
      period_end: r.periodEnd.toISOString(),
      status: r.status,
      created_at: r.createdAt.toISOString(),
    })),
  };
}

export async function addRelationInteraction(
  userId: string,
  params: { person_id: string; note: string; feeling_score: number; occurred_at?: string },
) {
  const person = await prisma.relationPerson.findFirst({
    where: { id: params.person_id, userId },
    select: { id: true, name: true },
  });
  if (!person) throw new Error("Person not found");
  const note = params.note?.trim();
  if (!note) throw new Error("note is required");
  const score = Math.min(10, Math.max(1, Math.round(params.feeling_score)));
  const created = await prisma.relationInteraction.create({
    data: {
      userId,
      personId: person.id,
      note,
      feelingScore: score,
      occurredAt: parseIsoDate(params.occurred_at) ?? new Date(),
    },
  });
  return {
    id: created.id,
    person_id: person.id,
    person_name: person.name,
    occurred_at: created.occurredAt.toISOString(),
    feeling_score: created.feelingScore,
    note: created.note,
  };
}

const VALID_RELATION_KINDS = new Set(["FRIEND", "ROMANCE", "FAMILY", "OTHER"]);

export async function upsertRelationPerson(
  userId: string,
  params: {
    person_id?: string;
    name?: string;
    kinds?: string[];
    birth_date?: string | null;
    zodiac?: string | null;
    mbti?: string | null;
    height_cm?: number | null;
    weight_kg?: number | null;
    hometown?: string | null;
    family_situation?: string | null;
    undergraduate?: string | null;
    graduate?: string | null;
    major?: string | null;
    company?: string | null;
    job_title?: string | null;
    phone?: string | null;
    douyin?: string | null;
    xiaohongshu?: string | null;
    weibo?: string | null;
    note?: string | null;
  },
) {
  let existing = params.person_id
    ? await prisma.relationPerson.findFirst({ where: { id: params.person_id, userId } })
    : null;

  const trimmedName = typeof params.name === "string" ? params.name.trim() : "";
  if (!existing && trimmedName) {
    const all = await prisma.relationPerson.findMany({ where: { userId }, select: { id: true, name: true } });
    const match = all.find((p) => p.name.trim().toLowerCase() === trimmedName.toLowerCase());
    if (match) {
      existing = await prisma.relationPerson.findUnique({ where: { id: match.id } });
    }
  }

  const kinds = Array.isArray(params.kinds)
    ? Array.from(new Set(params.kinds.filter((k) => VALID_RELATION_KINDS.has(k)))) as Array<"FRIEND" | "ROMANCE" | "FAMILY" | "OTHER">
    : undefined;

  const strField = (v: string | null | undefined) => (v === undefined ? undefined : v === null || !v.trim() ? null : v.trim());
  const numField = (v: number | null | undefined) =>
    v === undefined ? undefined : v === null ? null : (typeof v === "number" && Number.isFinite(v) ? v : undefined);

  let birthDate: Date | null | undefined = undefined;
  if (params.birth_date !== undefined) {
    if (params.birth_date === null || !params.birth_date.trim()) {
      birthDate = null;
    } else {
      const parsed = new Date(`${params.birth_date.trim().slice(0, 10)}T00:00:00Z`);
      if (Number.isNaN(parsed.getTime())) throw new Error("birth_date must be YYYY-MM-DD");
      birthDate = parsed;
    }
  }

  const profileData = {
    ...(trimmedName ? { name: trimmedName } : {}),
    ...(birthDate !== undefined ? { birthDate } : {}),
    ...(strField(params.zodiac) !== undefined ? { zodiac: strField(params.zodiac) } : {}),
    ...(strField(params.mbti) !== undefined ? { mbti: strField(params.mbti) } : {}),
    ...(numField(params.height_cm) !== undefined ? { heightCm: numField(params.height_cm) } : {}),
    ...(numField(params.weight_kg) !== undefined ? { weightKg: numField(params.weight_kg) } : {}),
    ...(strField(params.hometown) !== undefined ? { hometown: strField(params.hometown) } : {}),
    ...(strField(params.family_situation) !== undefined ? { familySituation: strField(params.family_situation) } : {}),
    ...(strField(params.undergraduate) !== undefined ? { undergraduate: strField(params.undergraduate) } : {}),
    ...(strField(params.graduate) !== undefined ? { graduate: strField(params.graduate) } : {}),
    ...(strField(params.major) !== undefined ? { major: strField(params.major) } : {}),
    ...(strField(params.company) !== undefined ? { company: strField(params.company) } : {}),
    ...(strField(params.job_title) !== undefined ? { jobTitle: strField(params.job_title) } : {}),
    ...(strField(params.phone) !== undefined ? { phone: strField(params.phone) } : {}),
    ...(strField(params.douyin) !== undefined ? { douyin: strField(params.douyin) } : {}),
    ...(strField(params.xiaohongshu) !== undefined ? { xiaohongshu: strField(params.xiaohongshu) } : {}),
    ...(strField(params.weibo) !== undefined ? { weibo: strField(params.weibo) } : {}),
    ...(strField(params.note) !== undefined ? { note: strField(params.note) } : {}),
  };

  let targetId: string;
  let action: "created" | "updated";

  if (existing) {
    await prisma.relationPerson.update({
      where: { id: existing.id },
      data: {
        ...profileData,
        ...(kinds && kinds.length > 0 ? { kinds: { deleteMany: {}, create: kinds.map((kind) => ({ kind })) } } : {}),
      },
    });
    targetId = existing.id;
    action = "updated";
  } else {
    if (!trimmedName) throw new Error("name is required when creating a new person");
    const created = await prisma.relationPerson.create({
      data: {
        userId,
        ...profileData,
        name: trimmedName,
        kinds: { create: (kinds && kinds.length > 0 ? kinds : ["OTHER"] as const).map((kind) => ({ kind })) },
      },
    });
    targetId = created.id;
    action = "created";
  }

  const full = await getRelationPerson(userId, { person_id: targetId });
  return { action, person: full };
}

// MARK: 3. Wardrobe Metadata Read (衣橱只读列表，不含大图二进制)

export async function listWardrobeItems(
  userId: string,
  params: { category?: string; query?: string; limit?: number } = {},
) {
  const rows = await prisma.wardrobeItem.findMany({
    where: {
      userId,
      ...(params.category ? { category: params.category } : {}),
    },
    select: {
      id: true,
      category: true,
      name: true,
      mime: true,
      sizeBytes: true,
      attributes: true,
      createdAt: true,
    },
    orderBy: { createdAt: "desc" },
    take: clampLimit(params.limit, 100),
  });
  const q = params.query?.trim().toLowerCase() ?? "";
  const matched = q
    ? rows.filter((r) => `${r.name ?? ""} ${r.category} ${JSON.stringify(r.attributes ?? {})}`.toLowerCase().includes(q))
    : rows;
  return {
    total: matched.length,
    items: matched.map((r) => ({
      id: r.id,
      category: r.category,
      name: r.name,
      mime: r.mime,
      size_bytes: r.sizeBytes,
      attributes: r.attributes,
      created_at: r.createdAt.toISOString(),
    })),
  };
}

// MARK: 4. Large File Assets — STRICTLY READ-ONLY METADATA (App Upload Only)

export async function listWorkAssetsMetadata(userId: string, params: { query?: string; limit?: number } = {}) {
  const rows = await prisma.workAsset.findMany({
    where: { userId },
    select: { id: true, originalName: true, sizeBytes: true, sha256: true, createdAt: true },
    orderBy: { createdAt: "desc" },
    take: clampLimit(params.limit, 100),
  });
  const q = params.query?.trim().toLowerCase() ?? "";
  const matched = q ? rows.filter((r) => r.originalName.toLowerCase().includes(q)) : rows;
  return {
    read_only_note: "Large work files can only be uploaded inside the MetaSelf App; MCP provides metadata read only.",
    total: matched.length,
    total_bytes: matched.reduce((sum, r) => sum + r.sizeBytes, 0),
    items: matched.map((r) => ({
      id: r.id,
      original_name: r.originalName,
      size_bytes: r.sizeBytes,
      sha256: r.sha256,
      created_at: r.createdAt.toISOString(),
    })),
  };
}

export async function listDigitalAssetsMetadata(userId: string, params: { query?: string; limit?: number } = {}) {
  const rows = await prisma.digitalAsset.findMany({
    where: { userId },
    select: { id: true, originalName: true, sizeBytes: true, sha256: true, createdAt: true },
    orderBy: { createdAt: "desc" },
    take: clampLimit(params.limit, 100),
  });
  const q = params.query?.trim().toLowerCase() ?? "";
  const matched = q ? rows.filter((r) => r.originalName.toLowerCase().includes(q)) : rows;
  return {
    read_only_note: "Large digital assets (up to 500 MB) can only be uploaded inside the MetaSelf App; MCP provides metadata read only.",
    total: matched.length,
    total_bytes: matched.reduce((sum, r) => sum + r.sizeBytes, 0),
    items: matched.map((r) => ({
      id: r.id,
      original_name: r.originalName,
      size_bytes: r.sizeBytes,
      sha256: r.sha256,
      created_at: r.createdAt.toISOString(),
    })),
  };
}

// MARK: 5. My Home Digital Twin (我的住宅)

interface HomeTwinJson {
  updatedAt?: string;
  profile: Record<string, unknown>;
  rooms: Array<Record<string, unknown>>;
  assets: Array<Record<string, unknown>>;
  designPrinciples: Array<Record<string, unknown>>;
  livingReviews: Array<Record<string, unknown>>;
  checklist: Array<Record<string, unknown>>;
}

function defaultHomeTwinJson(): HomeTwinJson {
  return {
    profile: { name: "我的家", areaSummary: "约 140 m²", styleName: "现代暖调极简主义" },
    rooms: [],
    assets: [],
    designPrinciples: [],
    livingReviews: [],
    checklist: [],
  };
}

function isoNowSeconds(): string {
  return new Date().toISOString().replace(/\.\d{3}Z$/, "Z");
}

async function readHomeTwinPayload(userId: string): Promise<HomeTwinJson> {
  const doc = await prisma.homeTwinDocument.findUnique({ where: { userId } });
  if (!doc || !doc.payload || typeof doc.payload !== "object") return defaultHomeTwinJson();
  const base = defaultHomeTwinJson();
  const raw = doc.payload as Record<string, unknown>;
  return {
    ...raw,
    profile: (raw.profile as Record<string, unknown>) ?? base.profile,
    rooms: Array.isArray(raw.rooms) ? (raw.rooms as Array<Record<string, unknown>>) : [],
    assets: Array.isArray(raw.assets) ? (raw.assets as Array<Record<string, unknown>>) : [],
    designPrinciples: Array.isArray(raw.designPrinciples) ? (raw.designPrinciples as Array<Record<string, unknown>>) : [],
    livingReviews: Array.isArray(raw.livingReviews) ? (raw.livingReviews as Array<Record<string, unknown>>) : [],
    checklist: Array.isArray(raw.checklist) ? (raw.checklist as Array<Record<string, unknown>>) : [],
  };
}

export async function getHomeTwin(userId: string) {
  return readHomeTwinPayload(userId);
}

export async function upsertHomeAsset(
  userId: string,
  params: {
    id?: string;
    name?: string;
    category?: string;
    room_id?: string;
    brand?: string;
    model?: string;
    dimensions?: string;
    price?: string;
    material?: string;
    color?: string;
    experience?: string;
    relocation_reuse?: string;
    reuse_verdict?: string;
  },
) {
  const doc = await readHomeTwinPayload(userId);
  const idx = params.id ? doc.assets.findIndex((a) => a.id === params.id) : -1;

  if (idx >= 0) {
    const existing = doc.assets[idx];
    const updated = {
      ...existing,
      ...(params.name !== undefined ? { name: params.name.trim() } : {}),
      ...(params.category !== undefined ? { category: params.category } : {}),
      ...(params.room_id !== undefined ? { roomID: params.room_id } : {}),
      ...(params.brand !== undefined ? { brand: params.brand } : {}),
      ...(params.model !== undefined ? { model: params.model } : {}),
      ...(params.dimensions !== undefined ? { dimensions: params.dimensions } : {}),
      ...(params.price !== undefined ? { price: params.price } : {}),
      ...(params.material !== undefined ? { material: params.material } : {}),
      ...(params.color !== undefined ? { color: params.color } : {}),
      ...(params.experience !== undefined ? { experience: params.experience } : {}),
      ...(params.relocation_reuse !== undefined ? { relocationReuse: params.relocation_reuse } : {}),
      ...(params.reuse_verdict !== undefined ? { reuseVerdict: params.reuse_verdict } : {}),
    };
    doc.assets[idx] = updated;
    doc.updatedAt = isoNowSeconds();
    await prisma.homeTwinDocument.upsert({
      where: { userId },
      create: { userId, payload: doc as unknown as Prisma.InputJsonValue },
      update: { payload: doc as unknown as Prisma.InputJsonValue },
    });
    return { status: "updated", asset: updated };
  }

  if (!params.name?.trim()) throw new Error("name is required when creating a home asset");
  const created = {
    id: params.id ?? `asset-${randomUUID().slice(0, 8)}`,
    name: params.name.trim(),
    category: params.category ?? "furniture",
    roomID: params.room_id ?? "living",
    brand: params.brand ?? "",
    model: params.model ?? "",
    dimensions: params.dimensions ?? "",
    price: params.price ?? "",
    material: params.material ?? "",
    color: params.color ?? "",
    experience: params.experience ?? "",
    relocationReuse: params.relocation_reuse ?? "",
    reuseVerdict: params.reuse_verdict ?? "pending",
    dataState: "pending",
    purchaseChannel: "",
    linkedDesignIDs: [],
    photoFilenames: [],
  };
  doc.assets.unshift(created);
  doc.updatedAt = isoNowSeconds();
  await prisma.homeTwinDocument.upsert({
    where: { userId },
    create: { userId, payload: doc as unknown as Prisma.InputJsonValue },
    update: { payload: doc as unknown as Prisma.InputJsonValue },
  });
  return { status: "created", asset: created };
}

export async function addHomeDesignExperience(
  userId: string,
  params: {
    title: string;
    summary?: string;
    principle: string;
    applicable_condition?: string;
    pros?: string;
    cons?: string;
    reuse_intent?: string;
  },
) {
  if (!params.title?.trim() || !params.principle?.trim()) {
    throw new Error("title and principle are required");
  }
  const doc = await readHomeTwinPayload(userId);
  const created = {
    id: `design-${randomUUID().slice(0, 8)}`,
    title: params.title.trim(),
    summary: params.summary?.trim() ?? "",
    principle: params.principle.trim(),
    applicableCondition: params.applicable_condition?.trim() ?? "",
    pros: params.pros?.trim() ?? "",
    cons: params.cons?.trim() ?? "",
    reuseIntent: params.reuse_intent ?? "keepUsing",
    linkedRoomIDs: [],
    linkedAssetIDs: [],
    photoFilenames: [],
  };
  doc.designPrinciples.unshift(created);
  doc.updatedAt = isoNowSeconds();
  await prisma.homeTwinDocument.upsert({
    where: { userId },
    create: { userId, payload: doc as unknown as Prisma.InputJsonValue },
    update: { payload: doc as unknown as Prisma.InputJsonValue },
  });
  return { status: "created", design: created };
}

// MARK: 6. Showcase Management & Issues (全流程 · 展示面)

interface ShowcaseJson {
  version?: number;
  updatedAt?: string;
  profiles: Array<Record<string, unknown>>;
  posts: Array<Record<string, unknown>>;
  copies: Array<Record<string, unknown>>;
  music: Array<Record<string, unknown>>;
  experiences: Array<Record<string, unknown>>;
  rewardGoal?: Record<string, unknown>;
  issues: Array<Record<string, unknown>>;
}

async function readShowcasePayload(userId: string): Promise<ShowcaseJson> {
  const doc = await prisma.showcaseDocument.findUnique({ where: { userId } });
  const raw = (doc?.payload && typeof doc.payload === "object" ? doc.payload : {}) as Record<string, unknown>;
  return {
    ...raw,
    version: typeof raw.version === "number" ? raw.version : 1,
    updatedAt: typeof raw.updatedAt === "string" ? raw.updatedAt : undefined,
    profiles: Array.isArray(raw.profiles) ? (raw.profiles as Array<Record<string, unknown>>) : [],
    posts: Array.isArray(raw.posts) ? (raw.posts as Array<Record<string, unknown>>) : [],
    copies: Array.isArray(raw.copies) ? (raw.copies as Array<Record<string, unknown>>) : [],
    music: Array.isArray(raw.music) ? (raw.music as Array<Record<string, unknown>>) : [],
    experiences: Array.isArray(raw.experiences) ? (raw.experiences as Array<Record<string, unknown>>) : [],
    rewardGoal: raw.rewardGoal && typeof raw.rewardGoal === "object" ? (raw.rewardGoal as Record<string, unknown>) : undefined,
    issues: Array.isArray(raw.issues) ? (raw.issues as Array<Record<string, unknown>>) : [],
  };
}

async function saveShowcasePayload(userId: string, doc: ShowcaseJson) {
  doc.updatedAt = isoNowSeconds();
  await prisma.showcaseDocument.upsert({
    where: { userId },
    create: { userId, payload: doc as unknown as Prisma.InputJsonValue },
    update: { payload: doc as unknown as Prisma.InputJsonValue },
  });
}

export async function getShowcaseOverview(userId: string) {
  const doc = await readShowcasePayload(userId);
  const published = doc.posts.filter((p) => p.status === "published");
  const sceneryCount = published.filter((p) => p.contentType === "scenery").length;
  const sceneryPct = published.length > 0 ? Math.round((sceneryCount / published.length) * 100) : 85;
  return {
    ratio_health: {
      published_count: published.length,
      scenery_percent: sceneryPct,
      portrait_percent: 100 - sceneryPct,
      healthy: 100 - sceneryPct <= 20,
    },
    ...doc,
  };
}

export async function upsertShowcasePost(
  userId: string,
  params: {
    id?: string;
    platform?: "wechat" | "xiaohongshu" | "douyin";
    content_type?: "scenery" | "portrait";
    status?: "draft" | "published";
    title?: string;
    caption?: string;
    single_signal?: string;
    availability_hook?: string;
    retouch_notes?: string;
  },
) {
  const doc = await readShowcasePayload(userId);
  const idx = params.id ? doc.posts.findIndex((p) => p.id === params.id) : -1;

  if (idx >= 0) {
    const existing = doc.posts[idx];
    const updated = {
      ...existing,
      ...(params.platform !== undefined ? { platform: params.platform } : {}),
      ...(params.content_type !== undefined ? { contentType: params.content_type } : {}),
      ...(params.status !== undefined ? { status: params.status } : {}),
      ...(params.title !== undefined ? { title: params.title.trim() } : {}),
      ...(params.caption !== undefined ? { caption: params.caption } : {}),
      ...(params.single_signal !== undefined ? { singleSignal: params.single_signal } : {}),
      ...(params.availability_hook !== undefined ? { availabilityHook: params.availability_hook } : {}),
      ...(params.retouch_notes !== undefined ? { retouchNotes: params.retouch_notes } : {}),
    };
    doc.posts[idx] = updated;
    await saveShowcasePayload(userId, doc);
    return { status: "updated", post: updated };
  }

  if (!params.title?.trim()) throw new Error("title is required");
  const created = {
    id: `post-${randomUUID().slice(0, 8)}`,
    platform: params.platform ?? "xiaohongshu",
    contentType: params.content_type ?? "scenery",
    status: params.status ?? "draft",
    title: params.title.trim(),
    caption: params.caption ?? "",
    singleSignal: params.single_signal ?? "",
    availabilityHook: params.availability_hook ?? "",
    retouchNotes: params.retouch_notes ?? "",
    dmCount: 0,
    isMaskedConfirmed: false,
    isRetouchedConfirmed: false,
    isNonCommercialConfirmed: false,
    createdAt: isoNowSeconds(),
  };
  doc.posts.unshift(created);
  await saveShowcasePayload(userId, doc);
  return { status: "created", post: created };
}

export async function upsertShowcaseIssue(
  userId: string,
  params: {
    id?: string;
    title?: string;
    detail?: string;
    platform?: "wechat" | "xiaohongshu" | "douyin" | null;
    status?: "open" | "resolved";
  },
) {
  const doc = await readShowcasePayload(userId);
  const now = isoNowSeconds();
  const idx = params.id ? doc.issues.findIndex((i) => i.id === params.id) : -1;

  if (idx >= 0) {
    const existing = doc.issues[idx];
    const updated: Record<string, unknown> = {
      ...existing,
      ...(params.title !== undefined ? { title: params.title.trim() } : {}),
      ...(params.detail !== undefined ? { detail: params.detail.trim() } : {}),
      ...(params.platform !== undefined ? { platform: params.platform } : {}),
      ...(params.status !== undefined ? { status: params.status } : {}),
      updatedAt: now,
    };
    doc.issues[idx] = updated;
    await saveShowcasePayload(userId, doc);
    return { status: "updated", issue: updated };
  }

  if (!params.title?.trim()) throw new Error("title is required when creating a showcase issue");
  const created: Record<string, unknown> = {
    id: randomUUID(),
    title: params.title.trim(),
    detail: params.detail?.trim() ?? "",
    ...(params.platform ? { platform: params.platform } : {}),
    status: params.status ?? "open",
    createdAt: now,
    updatedAt: now,
  };
  doc.issues.unshift(created);
  await saveShowcasePayload(userId, doc);
  return { status: "created", issue: created };
}

export async function upsertShowcaseProfile(
  userId: string,
  params: {
    platform: "wechat" | "xiaohongshu" | "douyin";
    nickname?: string;
    bio?: string;
    tone_notes?: string;
  },
) {
  const doc = await readShowcasePayload(userId);
  const idx = doc.profiles.findIndex((p) => p.platform === params.platform);
  if (idx >= 0) {
    const updated = {
      ...doc.profiles[idx],
      ...(params.nickname !== undefined ? { nickname: params.nickname.trim() } : {}),
      ...(params.bio !== undefined ? { bio: params.bio.trim() } : {}),
      ...(params.tone_notes !== undefined ? { toneNotes: params.tone_notes.trim() } : {}),
    };
    doc.profiles[idx] = updated;
    await saveShowcasePayload(userId, doc);
    return { status: "updated", profile: updated };
  }
  const created = {
    platform: params.platform,
    nickname: params.nickname?.trim() ?? "",
    bio: params.bio?.trim() ?? "",
    toneNotes: params.tone_notes?.trim() ?? "",
  };
  doc.profiles.push(created);
  await saveShowcasePayload(userId, doc);
  return { status: "created", profile: created };
}
