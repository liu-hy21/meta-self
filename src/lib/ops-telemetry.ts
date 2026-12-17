import { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";

const FORBIDDEN_KEYS = new Set([
  "password",
  "pass",
  "pwd",
  "token",
  "accesstoken",
  "refreshtoken",
  "apikey",
  "api_key",
  "secret",
  "authorization",
  "cookie",
  "set-cookie",
  "content",
  "body",
  "remark",
  "note",
  "instructions",
  "prompt",
  "imagebase64",
  "image_base64",
  "filebase64",
  "email",
  "phone",
]);

const requestUserMap = new WeakMap<Request, string>();

export function bindRequestUserId(request: Request, userId: string): void {
  requestUserMap.set(request, userId);
}

export function getRequestUserId(request: Request): string | null {
  return requestUserMap.get(request) ?? null;
}

export function sanitizeProps(raw: unknown, depth = 0): Record<string, unknown> | null {
  if (!raw || typeof raw !== "object" || Array.isArray(raw) || depth > 3) return null;
  const out: Record<string, unknown> = {};
  let count = 0;
  for (const [key, val] of Object.entries(raw as Record<string, unknown>)) {
    if (count >= 24) break;
    const lower = key.toLowerCase();
    if (FORBIDDEN_KEYS.has(lower) || lower.includes("token") || lower.includes("secret") || lower.includes("password")) {
      continue;
    }
    if (val === null || val === undefined) continue;
    if (typeof val === "string") {
      out[key.slice(0, 48)] = val.slice(0, 160);
      count++;
    } else if (typeof val === "number" && Number.isFinite(val)) {
      out[key.slice(0, 48)] = val;
      count++;
    } else if (typeof val === "boolean") {
      out[key.slice(0, 48)] = val;
      count++;
    } else if (Array.isArray(val)) {
      out[key.slice(0, 48)] = val
        .slice(0, 20)
        .filter((v) => typeof v === "string" || typeof v === "number" || typeof v === "boolean")
        .map((v) => (typeof v === "string" ? v.slice(0, 64) : v));
      count++;
    } else if (typeof val === "object") {
      const nested = sanitizeProps(val, depth + 1);
      if (nested && Object.keys(nested).length > 0) {
        out[key.slice(0, 48)] = nested;
        count++;
      }
    }
  }
  return count > 0 ? out : null;
}

export function normalizeApiRoute(pathname: string): string {
  return pathname
    .split("/")
    .map((seg) => {
      if (!seg) return seg;
      if (/^[0-9]+$/.test(seg)) return ":id";
      if (/^c[a-z0-9]{20,30}$/i.test(seg)) return ":id";
      if (/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(seg)) return ":id";
      if (/^[A-Za-z0-9_-]{32,}$/.test(seg)) return ":id";
      return seg;
    })
    .join("/");
}

export function inferModuleFromRoute(route: string): string {
  if (route.startsWith("/api/v1/dots")) return "dots";
  if (route.startsWith("/api/v1/today")) return "today";
  if (route.startsWith("/api/v1/ops")) return "ops";
  if (route.startsWith("/api/v1/finance")) return "finance";
  if (route.startsWith("/api/v1/play/events")) return "places";
  if (route.startsWith("/api/v1/play")) return "play";
  if (route.startsWith("/api/v1/family/chores")) return "chores";
  if (route.startsWith("/api/v1/family")) return "family";
  if (route.startsWith("/api/v1/kitchen")) return "kitchen";
  if (route.startsWith("/api/v1/work")) return "work";
  if (route.startsWith("/api/v1/body")) return "body";
  if (route.startsWith("/api/v1/mind")) return "mind";
  if (route.startsWith("/api/v1/wardrobe")) return "wardrobe";
  if (route.startsWith("/api/v1/relation")) return "relation";
  if (route.startsWith("/api/v1/auth") || route.startsWith("/api/v1/me")) return "auth";
  return "core";
}

export interface OpsEventInput {
  userId?: string | null;
  clientId?: string | null;
  source: "ios" | "api" | "mcp" | "llm" | "dots" | "sync" | "ops";
  category: "lifecycle" | "navigation" | "action" | "network" | "tool" | "inference" | "error" | "system";
  name: string;
  level?: "info" | "warn" | "error";
  module?: string | null;
  success?: boolean;
  durationMs?: number | null;
  statusCode?: number | null;
  errorCode?: string | null;
  sessionId?: string | null;
  requestId?: string | null;
  props?: Record<string, unknown> | null;
  occurredAt?: Date | string | null;
}

const VALID_SOURCES = new Set(["ios", "api", "mcp", "llm", "dots", "sync", "ops"]);
const VALID_CATEGORIES = new Set(["lifecycle", "navigation", "action", "network", "tool", "inference", "error", "system"]);
const VALID_LEVELS = new Set(["info", "warn", "error"]);

function toCreateInput(input: OpsEventInput): Prisma.OpsEventCreateManyInput {
  const cleanProps = sanitizeProps(input.props);
  let occurredAt = new Date();
  if (input.occurredAt instanceof Date && !Number.isNaN(input.occurredAt.getTime())) {
    occurredAt = input.occurredAt;
  } else if (typeof input.occurredAt === "string") {
    const parsed = new Date(input.occurredAt);
    if (!Number.isNaN(parsed.getTime())) occurredAt = parsed;
  }
  const duration =
    typeof input.durationMs === "number" && Number.isFinite(input.durationMs)
      ? Math.max(0, Math.min(3_600_000, Math.round(input.durationMs)))
      : null;
  const status =
    typeof input.statusCode === "number" && Number.isFinite(input.statusCode)
      ? Math.max(100, Math.min(599, Math.round(input.statusCode)))
      : null;

  return {
    userId: input.userId ?? null,
    clientId: input.clientId ? input.clientId.slice(0, 64) : null,
    source: VALID_SOURCES.has(input.source) ? input.source : "ops",
    category: VALID_CATEGORIES.has(input.category) ? input.category : "system",
    name: input.name.trim().slice(0, 80) || "unknown",
    level: input.level && VALID_LEVELS.has(input.level) ? input.level : "info",
    module: input.module ? input.module.trim().slice(0, 40) : null,
    success: input.success ?? true,
    durationMs: duration,
    statusCode: status,
    errorCode: input.errorCode ? input.errorCode.trim().slice(0, 60) : null,
    sessionId: input.sessionId ? input.sessionId.trim().slice(0, 64) : null,
    requestId: input.requestId ? input.requestId.trim().slice(0, 64) : null,
    propsJson: cleanProps ? (cleanProps as unknown as Prisma.InputJsonValue) : Prisma.JsonNull,
    occurredAt,
  };
}

/** Non-blocking fire-and-forget telemetry recording. Never throws. */
export function recordOpsEvent(input: OpsEventInput): void {
  const row = toCreateInput(input);
  void prisma.opsEvent.create({ data: row as Prisma.OpsEventUncheckedCreateInput }).catch(() => {
    // Telemetry must never break or block primary business logic.
  });
}

export async function recordOpsEventBatch(userId: string, rawEvents: unknown[]): Promise<{ accepted: number }> {
  const slice = rawEvents.slice(0, 100);
  const rows: Prisma.OpsEventCreateManyInput[] = [];
  for (const item of slice) {
    if (!item || typeof item !== "object" || Array.isArray(item)) continue;
    const e = item as Record<string, unknown>;
    if (typeof e.name !== "string" || !e.name.trim()) continue;
    rows.push(
      toCreateInput({
        userId,
        clientId: typeof e.clientId === "string" ? e.clientId : null,
        source: (typeof e.source === "string" ? e.source : "ios") as OpsEventInput["source"],
        category: (typeof e.category === "string" ? e.category : "action") as OpsEventInput["category"],
        name: e.name,
        level: (typeof e.level === "string" ? e.level : "info") as OpsEventInput["level"],
        module: typeof e.module === "string" ? e.module : null,
        success: typeof e.success === "boolean" ? e.success : true,
        durationMs: typeof e.durationMs === "number" ? e.durationMs : null,
        statusCode: typeof e.statusCode === "number" ? e.statusCode : null,
        errorCode: typeof e.errorCode === "string" ? e.errorCode : null,
        sessionId: typeof e.sessionId === "string" ? e.sessionId : null,
        requestId: typeof e.requestId === "string" ? e.requestId : null,
        props: e.props && typeof e.props === "object" ? (e.props as Record<string, unknown>) : null,
        occurredAt: typeof e.occurredAt === "string" ? e.occurredAt : null,
      }),
    );
  }
  if (rows.length === 0) return { accepted: 0 };
  const result = await prisma.opsEvent.createMany({ data: rows, skipDuplicates: true });
  return { accepted: result.count };
}
