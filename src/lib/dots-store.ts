import { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";
import { listTodayPulsesForMobile } from "@/lib/today-pulse";
import { getLatestWeekendWeather, scheduleLazyWeekendWeatherCheck } from "@/lib/dots-weekend-weather";

export const DOT_SHAPES = ["cloud", "pebble", "blob", "star", "clover"] as const;
export const DOT_COLORS = ["cloudWhite", "violet", "ink", "amber", "mint", "coral", "dataPink", "info"] as const;
export const DOT_EYES = ["happy", "dot", "star", "wink", "calm"] as const;
export const DOT_ACCESSORIES = ["none", "glasses", "shades", "headphones", "halo"] as const;
export const DOT_WRITE_POLICIES = ["ask_every_write", "high_risk_only"] as const;
export const DOT_DOMAINS = ["family", "play", "personal", "finance", "work"] as const;
export const DOT_SCHEDULES = ["manual", "daily", "weekly", "monthly"] as const;
export const DOT_MEMORY_CATEGORIES = ["preference", "ongoing", "fact"] as const;

export interface DotQuietHours {
  enabled: boolean;
  startHour: number;
  endHour: number;
}

export interface DotProfileDTO {
  id: string;
  name: string;
  handle: string;
  shape: string;
  color: string;
  eyes: string;
  accessory: string;
  instructions: string;
  writePolicy: string;
  quietHours: DotQuietHours;
  allowedDomains: string[];
  status: string;
  updatedAt: string;
}

export interface DotMessageDTO {
  id: string;
  clientId: string | null;
  role: string;
  kind: string;
  content: string;
  targetCard: string | null;
  approvalId: string | null;
  activityId: string | null;
  toolSteps: string[];
  createdAt: string;
}

export interface DotActivityDTO {
  id: string;
  title: string;
  summary: string;
  status: string;
  source: string;
  skillId: string | null;
  targetCard: string | null;
  toolSteps: string[];
  startedAt: string;
  finishedAt: string | null;
}

export interface DotApprovalDTO {
  id: string;
  title: string;
  summary: string;
  actionTool: string;
  actionArgs: Record<string, unknown>;
  riskLevel: string;
  status: string;
  resultSummary: string | null;
  requestedBy: string;
  decidedAt: string | null;
  createdAt: string;
}

export interface DotMemoryDTO {
  id: string;
  content: string;
  category: string;
  source: string;
  pinned: boolean;
  archived: boolean;
  createdAt: string;
  updatedAt: string;
}

export interface DotSkillDTO {
  id: string;
  name: string;
  prompt: string;
  schedule: string;
  enabled: boolean;
  builtinKey: string | null;
  lastRunAt: string | null;
  createdAt: string;
  updatedAt: string;
}

const DEFAULT_QUIET_HOURS: DotQuietHours = { enabled: false, startHour: 23, endHour: 8 };
const DEFAULT_ALLOWED_DOMAINS = [...DOT_DOMAINS];
export const DEFAULT_DOT_INSTRUCTIONS = [
  "沟通风格：极简、直奔结论、零客套。",
  "- 先给结论，不复述问题，不写「好的」「总结如下」「如需更多请告诉我」等套话。",
  "- 能用 1～3 句话或短列表说清的绝不写长段；除非明确要求展开，否则只给最关键的 Top 3 要点。",
].join("\n");

const BUILTIN_SKILLS = [
  {
    builtinKey: "weekly_chores_shopping",
    name: "本周家务与补货梳理",
    prompt: "查看我的家务列表和厨房补货清单，列出最需要优先处理的 3 项未完成家务和当前待补货物品，给出简洁行动建议。",
    schedule: "weekly",
  },
  {
    builtinKey: "weekend_cq_events",
    name: "周末重庆活动精选",
    prompt: "查询未来 7 天重庆主城九区的活动，优先关注免费或高性价比且我收藏过的活动，推荐 2-3 个最值得去的选项。",
    schedule: "weekly",
  },
  {
    builtinKey: "monthly_finance_check",
    name: "月度消费核对",
    prompt: "查看我的财商概览与近期账本流水，汇总本月收支重点和值得注意的大额开销，给出极简复盘结论。",
    schedule: "monthly",
  },
  {
    builtinKey: "daily_work_review",
    name: "工作日报复盘",
    prompt: "查看我最近 5 条工作日报，提炼核心推进事项与尚未收尾的要点，如今日尚未填写日报则提醒我并帮我起草提纲。",
    schedule: "daily",
  },
] as const;

export function buildDotHandle(name: string, username = "metaself"): string {
  const cleanUser = username.toLowerCase().replace(/[^a-z0-9]/g, "") || "metaself";
  const cleanName = name.toLowerCase().replace(/[^a-z0-9\u4e00-\u9fa5]/g, "") || "dot";
  const asciiName = cleanName.replace(/[^a-z0-9]/g, "") || "dot";
  return `@${cleanUser}-${asciiName}`.slice(0, 60);
}

function parseQuietHours(raw: unknown): DotQuietHours {
  if (!raw || typeof raw !== "object") return DEFAULT_QUIET_HOURS;
  const obj = raw as Record<string, unknown>;
  return {
    enabled: Boolean(obj.enabled),
    startHour: typeof obj.startHour === "number" ? Math.max(0, Math.min(23, Math.floor(obj.startHour))) : 23,
    endHour: typeof obj.endHour === "number" ? Math.max(0, Math.min(23, Math.floor(obj.endHour))) : 8,
  };
}

function parseStringArray(raw: unknown, fallback: string[] = []): string[] {
  if (!Array.isArray(raw)) return fallback;
  return raw.filter((item): item is string => typeof item === "string");
}

function parseRecord(raw: unknown): Record<string, unknown> {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return {};
  return raw as Record<string, unknown>;
}

export function serializeProfile(row: {
  id: string;
  name: string;
  handle: string;
  shape: string;
  color: string;
  eyes: string;
  accessory: string;
  instructions: string | null;
  writePolicy: string;
  quietHoursJson: unknown;
  allowedDomainsJson: unknown;
  status: string;
  updatedAt: Date;
}): DotProfileDTO {
  return {
    id: row.id,
    name: row.name,
    handle: row.handle,
    shape: row.shape,
    color: row.color,
    eyes: row.eyes,
    accessory: row.accessory,
    instructions: row.instructions ?? "",
    writePolicy: row.writePolicy,
    quietHours: parseQuietHours(row.quietHoursJson),
    allowedDomains: parseStringArray(row.allowedDomainsJson, DEFAULT_ALLOWED_DOMAINS),
    status: row.status,
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function serializeMessage(row: {
  id: string;
  clientId: string | null;
  role: string;
  kind: string;
  content: string;
  targetCard: string | null;
  approvalId: string | null;
  activityId: string | null;
  toolStepsJson: unknown;
  createdAt: Date;
}): DotMessageDTO {
  return {
    id: row.id,
    clientId: row.clientId,
    role: row.role,
    kind: row.kind,
    content: row.content,
    targetCard: row.targetCard,
    approvalId: row.approvalId,
    activityId: row.activityId,
    toolSteps: parseStringArray(row.toolStepsJson),
    createdAt: row.createdAt.toISOString(),
  };
}

export function serializeActivity(row: {
  id: string;
  title: string;
  summary: string;
  status: string;
  source: string;
  skillId: string | null;
  targetCard: string | null;
  toolStepsJson: unknown;
  startedAt: Date;
  finishedAt: Date | null;
}): DotActivityDTO {
  return {
    id: row.id,
    title: row.title,
    summary: row.summary,
    status: row.status,
    source: row.source,
    skillId: row.skillId,
    targetCard: row.targetCard,
    toolSteps: parseStringArray(row.toolStepsJson),
    startedAt: row.startedAt.toISOString(),
    finishedAt: row.finishedAt ? row.finishedAt.toISOString() : null,
  };
}

export function serializeApproval(row: {
  id: string;
  title: string;
  summary: string;
  actionTool: string;
  actionArgsJson: unknown;
  riskLevel: string;
  status: string;
  resultSummary: string | null;
  requestedBy: string;
  decidedAt: Date | null;
  createdAt: Date;
}): DotApprovalDTO {
  return {
    id: row.id,
    title: row.title,
    summary: row.summary,
    actionTool: row.actionTool,
    actionArgs: parseRecord(row.actionArgsJson),
    riskLevel: row.riskLevel,
    status: row.status,
    resultSummary: row.resultSummary,
    requestedBy: row.requestedBy,
    decidedAt: row.decidedAt ? row.decidedAt.toISOString() : null,
    createdAt: row.createdAt.toISOString(),
  };
}

export function serializeMemory(row: {
  id: string;
  content: string;
  category: string;
  source: string;
  pinned: boolean;
  archived: boolean;
  createdAt: Date;
  updatedAt: Date;
}): DotMemoryDTO {
  return {
    id: row.id,
    content: row.content,
    category: row.category,
    source: row.source,
    pinned: row.pinned,
    archived: row.archived,
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export function serializeSkill(row: {
  id: string;
  name: string;
  prompt: string;
  schedule: string;
  enabled: boolean;
  builtinKey: string | null;
  lastRunAt: Date | null;
  createdAt: Date;
  updatedAt: Date;
}): DotSkillDTO {
  return {
    id: row.id,
    name: row.name,
    prompt: row.prompt,
    schedule: row.schedule,
    enabled: row.enabled,
    builtinKey: row.builtinKey,
    lastRunAt: row.lastRunAt ? row.lastRunAt.toISOString() : null,
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  };
}

export async function ensureDotBootstrap(userId: string) {
  let profile = await prisma.dotProfile.findUnique({ where: { userId } });
  if (!profile) {
    profile = await prisma.dotProfile.create({
      data: {
        userId,
        name: "Dot",
        handle: "@metaself-dot",
        shape: "cloud",
        color: "violet",
        eyes: "happy",
        accessory: "none",
        instructions: DEFAULT_DOT_INSTRUCTIONS,
        writePolicy: "ask_every_write",
        quietHoursJson: DEFAULT_QUIET_HOURS as unknown as Prisma.InputJsonValue,
        allowedDomainsJson: DEFAULT_ALLOWED_DOMAINS as unknown as Prisma.InputJsonValue,
        status: "idle",
      },
    });
  }

  const skillCount = await prisma.dotSkill.count({ where: { userId } });
  if (skillCount === 0) {
    await prisma.dotSkill.createMany({
      data: BUILTIN_SKILLS.map((skill) => ({
        userId,
        name: skill.name,
        prompt: skill.prompt,
        schedule: skill.schedule,
        enabled: true,
        builtinKey: skill.builtinKey,
      })),
      skipDuplicates: true,
    });
  }

  return profile;
}

export async function getDotWorkspace(userId: string) {
  const profile = await ensureDotBootstrap(userId);
  scheduleLazyWeekendWeatherCheck(userId);
  const [messages, activities, approvals, memories, skills, pulses, weekendWeather] = await Promise.all([
    prisma.dotMessage.findMany({
      where: { userId },
      orderBy: { createdAt: "desc" },
      take: 60,
    }),
    prisma.dotActivity.findMany({
      where: { userId },
      orderBy: { createdAt: "desc" },
      take: 40,
    }),
    prisma.dotApproval.findMany({
      where: { userId },
      orderBy: [{ status: "asc" }, { createdAt: "desc" }],
      take: 40,
    }),
    prisma.dotMemory.findMany({
      where: { userId },
      orderBy: [{ archived: "asc" }, { pinned: "desc" }, { updatedAt: "desc" }],
      take: 100,
    }),
    prisma.dotSkill.findMany({
      where: { userId },
      orderBy: [{ createdAt: "asc" }],
    }),
    listTodayPulsesForMobile(userId),
    getLatestWeekendWeather(userId),
  ]);

  const pendingApprovals = approvals.filter((a) => a.status === "pending").length;
  const runningActivities = activities.filter((a) => a.status === "running").length;
  const computedStatus = pendingApprovals > 0 ? "waiting_approval" : runningActivities > 0 ? "working" : "idle";
  const serializedProfile = serializeProfile(profile);
  serializedProfile.status = computedStatus;

  return {
    profile: serializedProfile,
    messages: messages.reverse().map(serializeMessage),
    activities: activities.map(serializeActivity),
    approvals: approvals.map(serializeApproval),
    memories: memories.map(serializeMemory),
    skills: skills.map(serializeSkill),
    pulses,
    weekendWeather,
  };
}

export async function updateDotProfile(
  userId: string,
  input: {
    name?: string;
    shape?: string;
    color?: string;
    eyes?: string;
    accessory?: string;
    instructions?: string;
    writePolicy?: string;
    quietHours?: Partial<DotQuietHours>;
    allowedDomains?: string[];
  },
) {
  const existing = await ensureDotBootstrap(userId);
  const name = typeof input.name === "string" && input.name.trim() ? input.name.trim().slice(0, 40) : existing.name;
  const shape = input.shape && (DOT_SHAPES as readonly string[]).includes(input.shape) ? input.shape : existing.shape;
  const color = input.color && (DOT_COLORS as readonly string[]).includes(input.color) ? input.color : existing.color;
  const eyes = input.eyes && (DOT_EYES as readonly string[]).includes(input.eyes) ? input.eyes : existing.eyes;
  const accessory =
    input.accessory && (DOT_ACCESSORIES as readonly string[]).includes(input.accessory)
      ? input.accessory
      : existing.accessory;
  const writePolicy =
    input.writePolicy && (DOT_WRITE_POLICIES as readonly string[]).includes(input.writePolicy)
      ? input.writePolicy
      : existing.writePolicy;
  const instructions = typeof input.instructions === "string" ? input.instructions.slice(0, 4000) : existing.instructions;
  const prevQuiet = parseQuietHours(existing.quietHoursJson);
  const quietHours: DotQuietHours = input.quietHours
    ? {
        enabled: typeof input.quietHours.enabled === "boolean" ? input.quietHours.enabled : prevQuiet.enabled,
        startHour:
          typeof input.quietHours.startHour === "number"
            ? Math.max(0, Math.min(23, Math.floor(input.quietHours.startHour)))
            : prevQuiet.startHour,
        endHour:
          typeof input.quietHours.endHour === "number"
            ? Math.max(0, Math.min(23, Math.floor(input.quietHours.endHour)))
            : prevQuiet.endHour,
      }
    : prevQuiet;
  const allowedDomains = Array.isArray(input.allowedDomains)
    ? input.allowedDomains.filter((d): d is string => (DOT_DOMAINS as readonly string[]).includes(d))
    : parseStringArray(existing.allowedDomainsJson, DEFAULT_ALLOWED_DOMAINS);

  const handle = name !== existing.name ? buildDotHandle(name) : existing.handle;

  const updated = await prisma.dotProfile.update({
    where: { userId },
    data: {
      name,
      handle,
      shape,
      color,
      eyes,
      accessory,
      instructions,
      writePolicy,
      quietHoursJson: quietHours as unknown as Prisma.InputJsonValue,
      allowedDomainsJson: allowedDomains as unknown as Prisma.InputJsonValue,
    },
  });
  return serializeProfile(updated);
}

export async function createDotMemory(
  userId: string,
  input: { content: string; category?: string; source?: string; pinned?: boolean },
) {
  const content = input.content.trim();
  if (!content) throw new Error("记忆内容不能为空");
  const category =
    input.category && (DOT_MEMORY_CATEGORIES as readonly string[]).includes(input.category)
      ? input.category
      : "preference";
  const source = input.source === "auto" || input.source === "mcp" ? input.source : "user";
  const row = await prisma.dotMemory.create({
    data: {
      userId,
      content: content.slice(0, 1000),
      category,
      source,
      pinned: Boolean(input.pinned),
      archived: false,
    },
  });
  return serializeMemory(row);
}

export async function updateDotMemory(
  userId: string,
  id: string,
  input: { content?: string; category?: string; pinned?: boolean; archived?: boolean },
) {
  const existing = await prisma.dotMemory.findFirst({ where: { id, userId } });
  if (!existing) return null;
  const row = await prisma.dotMemory.update({
    where: { id },
    data: {
      ...(typeof input.content === "string" && input.content.trim() ? { content: input.content.trim().slice(0, 1000) } : {}),
      ...(input.category && (DOT_MEMORY_CATEGORIES as readonly string[]).includes(input.category)
        ? { category: input.category }
        : {}),
      ...(typeof input.pinned === "boolean" ? { pinned: input.pinned } : {}),
      ...(typeof input.archived === "boolean" ? { archived: input.archived } : {}),
    },
  });
  return serializeMemory(row);
}

export async function createDotSkill(
  userId: string,
  input: { name: string; prompt: string; schedule?: string; enabled?: boolean },
) {
  const name = input.name.trim();
  const prompt = input.prompt.trim();
  if (!name || !prompt) throw new Error("技能名称和执行指令不能为空");
  const schedule =
    input.schedule && (DOT_SCHEDULES as readonly string[]).includes(input.schedule) ? input.schedule : "manual";
  const row = await prisma.dotSkill.create({
    data: {
      userId,
      name: name.slice(0, 80),
      prompt: prompt.slice(0, 2000),
      schedule,
      enabled: input.enabled ?? true,
    },
  });
  return serializeSkill(row);
}

export async function updateDotSkill(
  userId: string,
  id: string,
  input: { name?: string; prompt?: string; schedule?: string; enabled?: boolean },
) {
  const existing = await prisma.dotSkill.findFirst({ where: { id, userId } });
  if (!existing) return null;
  const row = await prisma.dotSkill.update({
    where: { id },
    data: {
      ...(typeof input.name === "string" && input.name.trim() ? { name: input.name.trim().slice(0, 80) } : {}),
      ...(typeof input.prompt === "string" && input.prompt.trim() ? { prompt: input.prompt.trim().slice(0, 2000) } : {}),
      ...(input.schedule && (DOT_SCHEDULES as readonly string[]).includes(input.schedule)
        ? { schedule: input.schedule }
        : {}),
      ...(typeof input.enabled === "boolean" ? { enabled: input.enabled } : {}),
    },
  });
  return serializeSkill(row);
}
