import { prisma } from "@/lib/db";

export type OpsWindow = "24h" | "7d" | "30d" | "90d";

const WINDOW_MS: Record<OpsWindow, number> = {
  "24h": 24 * 3600 * 1000,
  "7d": 7 * 24 * 3600 * 1000,
  "30d": 30 * 24 * 3600 * 1000,
  "90d": 90 * 24 * 3600 * 1000,
};

export function resolveWindow(windowParam?: string | null, fromStr?: string | null, toStr?: string | null) {
  const now = new Date();
  if (fromStr) {
    const from = new Date(fromStr);
    const to = toStr ? new Date(toStr) : now;
    if (!Number.isNaN(from.getTime()) && !Number.isNaN(to.getTime()) && to > from) {
      const span = to.getTime() - from.getTime();
      return { window: "custom", from, to, prevFrom: new Date(from.getTime() - span), prevTo: from };
    }
  }
  const win: OpsWindow = windowParam === "24h" || windowParam === "30d" || windowParam === "90d" ? windowParam : "7d";
  const span = WINDOW_MS[win];
  const from = new Date(now.getTime() - span);
  return { window: win, from, to: now, prevFrom: new Date(from.getTime() - span), prevTo: from };
}

function percentile(sorted: number[], p: number): number {
  if (sorted.length === 0) return 0;
  const idx = Math.min(sorted.length - 1, Math.max(0, Math.ceil((p / 100) * sorted.length) - 1));
  return sorted[idx];
}

function avg(nums: number[]): number {
  if (nums.length === 0) return 0;
  return Math.round(nums.reduce((a, b) => a + b, 0) / nums.length);
}

function pct(num: number, den: number): number {
  if (den <= 0) return 100;
  return Number(((num / den) * 100).toFixed(2));
}

function deltaPct(curr: number, prev: number): number | null {
  if (prev === 0) return curr === 0 ? 0 : null;
  return Number((((curr - prev) / prev) * 100).toFixed(1));
}

function readProp(props: unknown, key: string): unknown {
  if (!props || typeof props !== "object" || Array.isArray(props)) return undefined;
  return (props as Record<string, unknown>)[key];
}

export function serializeAlert(row: {
  id: string;
  code: string;
  severity: string;
  title: string;
  detail: string;
  source: string;
  status: string;
  occurrenceCount: number;
  firstSeenAt: Date;
  lastSeenAt: Date;
  resolvedAt: Date | null;
}) {
  return {
    id: row.id,
    code: row.code,
    severity: row.severity,
    title: row.title,
    detail: row.detail,
    source: row.source,
    status: row.status,
    occurrenceCount: row.occurrenceCount,
    firstSeenAt: row.firstSeenAt.toISOString(),
    lastSeenAt: row.lastSeenAt.toISOString(),
    resolvedAt: row.resolvedAt ? row.resolvedAt.toISOString() : null,
  };
}

export function serializeNote(row: {
  id: string;
  title: string;
  content: string;
  tag: string;
  author: string;
  createdAt: Date;
}) {
  return {
    id: row.id,
    title: row.title,
    content: row.content,
    tag: row.tag,
    author: row.author,
    createdAt: row.createdAt.toISOString(),
  };
}

export function serializeEvent(row: {
  id: string;
  source: string;
  category: string;
  name: string;
  level: string;
  module: string | null;
  success: boolean;
  durationMs: number | null;
  statusCode: number | null;
  errorCode: string | null;
  sessionId: string | null;
  requestId: string | null;
  propsJson: unknown;
  occurredAt: Date;
}) {
  return {
    id: row.id,
    source: row.source,
    category: row.category,
    name: row.name,
    level: row.level,
    module: row.module,
    success: row.success,
    durationMs: row.durationMs,
    statusCode: row.statusCode,
    errorCode: row.errorCode,
    sessionId: row.sessionId,
    requestId: row.requestId,
    props: row.propsJson && typeof row.propsJson === "object" ? (row.propsJson as Record<string, unknown>) : {},
    occurredAt: row.occurredAt.toISOString(),
  };
}

export async function getOpsOverview(userId: string, windowParam?: string | null) {
  const range = resolveWindow(windowParam);
  const [currEvents, prevEvents, openAlerts] = await Promise.all([
    prisma.opsEvent.findMany({
      where: { userId, occurredAt: { gte: range.from, lte: range.to } },
      select: { source: true, success: true, level: true, durationMs: true, propsJson: true },
    }),
    prisma.opsEvent.findMany({
      where: { userId, occurredAt: { gte: range.prevFrom, lt: range.prevTo } },
      select: { source: true, success: true, level: true },
    }),
    prisma.opsAlert.findMany({
      where: { userId, status: { in: ["open", "acknowledged"] } },
      orderBy: { lastSeenAt: "desc" },
    }),
  ]);

  const apiCurr = currEvents.filter((e) => e.source === "api");
  const apiPrev = prevEvents.filter((e) => e.source === "api");
  const mcpCurr = currEvents.filter((e) => e.source === "mcp");
  const mcpPrev = prevEvents.filter((e) => e.source === "mcp");
  const llmCurr = currEvents.filter((e) => e.source === "llm");
  const iosCurr = currEvents.filter((e) => e.source === "ios");

  const apiOk = apiCurr.filter((e) => e.success).length;
  const mcpOk = mcpCurr.filter((e) => e.success).length;
  const llmOk = llmCurr.filter((e) => e.success).length;
  const apiErrorRate = apiCurr.length ? ((apiCurr.length - apiOk) / apiCurr.length) * 100 : 0;
  const mcpErrorRate = mcpCurr.length ? ((mcpCurr.length - mcpOk) / mcpCurr.length) * 100 : 0;

  const apiDurations = apiCurr.map((e) => e.durationMs).filter((d): d is number => d !== null).sort((a, b) => a - b);
  const apiP95 = percentile(apiDurations, 95);

  const totalTokens = llmCurr.reduce((sum, e) => {
    const t = readProp(e.propsJson, "totalTokens");
    return sum + (typeof t === "number" ? t : 0);
  }, 0);

  const criticalCount = openAlerts.filter((a) => a.status === "open" && a.severity === "critical").length;
  const warnCount = openAlerts.filter((a) => a.status === "open" && a.severity === "warn").length;

  const deductions: Array<{ reason: string; points: number }> = [];
  if (apiErrorRate > 0) {
    deductions.push({ reason: `API 错误率 ${apiErrorRate.toFixed(1)}%`, points: Math.min(30, Math.round(apiErrorRate * 4)) });
  }
  if (mcpErrorRate > 0) {
    deductions.push({ reason: `MCP 错误率 ${mcpErrorRate.toFixed(1)}%`, points: Math.min(25, Math.round(mcpErrorRate * 3)) });
  }
  if (apiP95 >= 3000) {
    deductions.push({ reason: `API P95 延迟 ${apiP95}ms`, points: 20 });
  } else if (apiP95 >= 1500) {
    deductions.push({ reason: `API P95 延迟 ${apiP95}ms`, points: 10 });
  }
  if (criticalCount > 0) {
    deductions.push({ reason: `${criticalCount} 条严重告警`, points: criticalCount * 10 });
  }
  if (warnCount > 0) {
    deductions.push({ reason: `${warnCount} 条警告告警`, points: warnCount * 4 });
  }
  const healthScore = Math.max(0, 100 - deductions.reduce((s, d) => s + d.points, 0));

  return {
    window: range.window,
    from: range.from.toISOString(),
    to: range.to.toISOString(),
    healthScore,
    deductions,
    kpis: {
      totalEvents: currEvents.length,
      totalEventsDeltaPct: deltaPct(currEvents.length, prevEvents.length),
      iosEvents: iosCurr.length,
      apiCalls: apiCurr.length,
      apiCallsDeltaPct: deltaPct(apiCurr.length, apiPrev.length),
      apiSuccessRate: pct(apiOk, apiCurr.length),
      apiP95Ms: apiP95,
      mcpCalls: mcpCurr.length,
      mcpCallsDeltaPct: deltaPct(mcpCurr.length, mcpPrev.length),
      mcpSuccessRate: pct(mcpOk, mcpCurr.length),
      llmCalls: llmCurr.length,
      llmSuccessRate: pct(llmOk, llmCurr.length),
      llmTotalTokens: totalTokens,
      errorEvents: currEvents.filter((e) => e.level === "error" || !e.success).length,
      openAlerts: openAlerts.filter((a) => a.status === "open").length,
    },
    activeAlerts: openAlerts.slice(0, 10).map(serializeAlert),
  };
}

export async function getOpsSummaryForMobile(userId: string, windowParam?: string | null) {
  const [overview, notes] = await Promise.all([
    getOpsOverview(userId, windowParam),
    prisma.opsNote.findMany({
      where: { userId },
      orderBy: { createdAt: "desc" },
      take: 5,
    }),
  ]);
  return {
    window: overview.window,
    healthScore: overview.healthScore,
    totalEvents: overview.kpis.totalEvents,
    apiSuccessRate: overview.kpis.apiSuccessRate,
    mcpCalls: overview.kpis.mcpCalls,
    openAlerts: overview.kpis.openAlerts,
    apiP95Ms: overview.kpis.apiP95Ms,
    llmCalls: overview.kpis.llmCalls,
    alerts: overview.activeAlerts,
    notes: notes.map(serializeNote),
  };
}

export async function queryOpsEvents(
  userId: string,
  filter: {
    source?: string;
    category?: string;
    level?: string;
    name?: string;
    module?: string;
    success?: boolean;
    requestId?: string;
    sessionId?: string;
    from?: string;
    to?: string;
    limit?: number;
  },
) {
  const take = Math.min(200, Math.max(1, Math.floor(filter.limit ?? 60)));
  const range = resolveWindow("30d", filter.from, filter.to);
  const rows = await prisma.opsEvent.findMany({
    where: {
      userId,
      occurredAt: { gte: range.from, lte: range.to },
      ...(filter.source ? { source: filter.source } : {}),
      ...(filter.category ? { category: filter.category } : {}),
      ...(filter.level ? { level: filter.level } : {}),
      ...(filter.name ? { name: { contains: filter.name } } : {}),
      ...(filter.module ? { module: filter.module } : {}),
      ...(typeof filter.success === "boolean" ? { success: filter.success } : {}),
      ...(filter.requestId ? { requestId: filter.requestId } : {}),
      ...(filter.sessionId ? { sessionId: filter.sessionId } : {}),
    },
    orderBy: { occurredAt: "desc" },
    take,
  });
  return { total: rows.length, items: rows.map(serializeEvent) };
}

export async function aggregateOpsEvents(
  userId: string,
  params: {
    groupBy: "source" | "category" | "name" | "module" | "level" | "hour" | "day" | "status_code" | "error_code";
    window?: string;
    source?: string;
    level?: string;
    limit?: number;
  },
) {
  const range = resolveWindow(params.window);
  const rows = await prisma.opsEvent.findMany({
    where: {
      userId,
      occurredAt: { gte: range.from, lte: range.to },
      ...(params.source ? { source: params.source } : {}),
      ...(params.level ? { level: params.level } : {}),
    },
    select: {
      source: true,
      category: true,
      name: true,
      module: true,
      level: true,
      statusCode: true,
      errorCode: true,
      success: true,
      durationMs: true,
      occurredAt: true,
    },
  });

  const buckets = new Map<string, { count: number; errors: number; durations: number[] }>();
  for (const r of rows) {
    let key = "unknown";
    switch (params.groupBy) {
      case "source": key = r.source; break;
      case "category": key = r.category; break;
      case "name": key = r.name; break;
      case "module": key = r.module ?? "none"; break;
      case "level": key = r.level; break;
      case "status_code": key = r.statusCode ? String(r.statusCode) : "none"; break;
      case "error_code": key = r.errorCode ?? "none"; break;
      case "hour": key = String(r.occurredAt.getHours()).padStart(2, "0"); break;
      case "day": key = r.occurredAt.toISOString().slice(0, 10); break;
    }
    const b = buckets.get(key) ?? { count: 0, errors: 0, durations: [] };
    b.count++;
    if (!r.success || r.level === "error") b.errors++;
    if (r.durationMs !== null) b.durations.push(r.durationMs);
    buckets.set(key, b);
  }

  const limit = Math.min(100, Math.max(1, Math.floor(params.limit ?? 30)));
  const items = [...buckets.entries()]
    .map(([key, b]) => {
      b.durations.sort((a, c) => a - c);
      return {
        key,
        count: b.count,
        errors: b.errors,
        errorRate: Number(((b.errors / b.count) * 100).toFixed(2)),
        avgDurationMs: avg(b.durations),
        p95DurationMs: percentile(b.durations, 95),
      };
    })
    .sort((a, b) => b.count - a.count)
    .slice(0, limit);

  return { window: range.window, groupBy: params.groupBy, totalEvents: rows.length, items };
}

export async function getOpsTimeseries(
  userId: string,
  params: { window?: string; interval?: "hour" | "day"; source?: string },
) {
  const range = resolveWindow(params.window);
  const interval = params.interval === "hour" || range.window === "24h" ? "hour" : "day";
  const rows = await prisma.opsEvent.findMany({
    where: {
      userId,
      occurredAt: { gte: range.from, lte: range.to },
      ...(params.source ? { source: params.source } : {}),
    },
    select: { occurredAt: true, success: true, level: true, durationMs: true },
  });

  const map = new Map<string, { count: number; errors: number; durations: number[] }>();
  for (const r of rows) {
    const iso = r.occurredAt.toISOString();
    const bucket = interval === "hour" ? iso.slice(0, 13) + ":00:00Z" : iso.slice(0, 10);
    const b = map.get(bucket) ?? { count: 0, errors: 0, durations: [] };
    b.count++;
    if (!r.success || r.level === "error") b.errors++;
    if (r.durationMs !== null) b.durations.push(r.durationMs);
    map.set(bucket, b);
  }

  const series = [...map.entries()]
    .sort((a, b) => a[0].localeCompare(b[0]))
    .map(([bucket, b]) => ({
      bucket,
      count: b.count,
      errors: b.errors,
      errorRate: Number(((b.errors / b.count) * 100).toFixed(2)),
      avgDurationMs: avg(b.durations),
    }));

  return { window: range.window, interval, series };
}

export async function getOpsApiMetrics(userId: string, windowParam?: string | null) {
  const range = resolveWindow(windowParam);
  const rows = await prisma.opsEvent.findMany({
    where: { userId, source: "api", occurredAt: { gte: range.from, lte: range.to } },
    select: { success: true, durationMs: true, statusCode: true, errorCode: true, propsJson: true, occurredAt: true, requestId: true },
  });

  const routeMap = new Map<string, { count: number; errors: number; durations: number[]; errorCodes: Record<string, number> }>();
  for (const r of rows) {
    const method = String(readProp(r.propsJson, "method") ?? "GET");
    const route = String(readProp(r.propsJson, "route") ?? "unknown");
    const key = `${method} ${route}`;
    const b = routeMap.get(key) ?? { count: 0, errors: 0, durations: [], errorCodes: {} };
    b.count++;
    if (!r.success) {
      b.errors++;
      const ec = r.errorCode ?? String(r.statusCode ?? "ERR");
      b.errorCodes[ec] = (b.errorCodes[ec] ?? 0) + 1;
    }
    if (r.durationMs !== null) b.durations.push(r.durationMs);
    routeMap.set(key, b);
  }

  const routes = [...routeMap.entries()]
    .map(([route, b]) => {
      b.durations.sort((a, c) => a - c);
      return {
        route,
        count: b.count,
        errors: b.errors,
        successRate: pct(b.count - b.errors, b.count),
        avgMs: avg(b.durations),
        p50Ms: percentile(b.durations, 50),
        p90Ms: percentile(b.durations, 90),
        p95Ms: percentile(b.durations, 95),
        p99Ms: percentile(b.durations, 99),
        maxMs: b.durations[b.durations.length - 1] ?? 0,
        errorCodes: b.errorCodes,
      };
    })
    .sort((a, b) => b.count - a.count);

  const slowest = rows
    .filter((r) => (r.durationMs ?? 0) >= 800)
    .sort((a, b) => (b.durationMs ?? 0) - (a.durationMs ?? 0))
    .slice(0, 10)
    .map((r) => ({
      route: `${String(readProp(r.propsJson, "method") ?? "")} ${String(readProp(r.propsJson, "route") ?? "")}`,
      durationMs: r.durationMs,
      statusCode: r.statusCode,
      requestId: r.requestId,
      occurredAt: r.occurredAt.toISOString(),
    }));

  return { window: range.window, totalRequests: rows.length, routes, slowest };
}

export async function getOpsMcpMetrics(userId: string, windowParam?: string | null) {
  const range = resolveWindow(windowParam);
  const rows = await prisma.opsEvent.findMany({
    where: { userId, source: "mcp", occurredAt: { gte: range.from, lte: range.to } },
    select: { name: true, success: true, durationMs: true, errorCode: true, propsJson: true, occurredAt: true },
  });

  const toolMap = new Map<string, { count: number; errors: number; durations: number[]; lastError?: string }>();
  const resourceMap = new Map<string, number>();

  for (const r of rows) {
    if (r.name === "mcp.resource_read") {
      const uri = String(readProp(r.propsJson, "uri") ?? "unknown");
      resourceMap.set(uri, (resourceMap.get(uri) ?? 0) + 1);
      continue;
    }
    const tool = String(readProp(r.propsJson, "tool") ?? r.name);
    const b = toolMap.get(tool) ?? { count: 0, errors: 0, durations: [] };
    b.count++;
    if (!r.success) {
      b.errors++;
      b.lastError = r.errorCode ?? "error";
    }
    if (r.durationMs !== null) b.durations.push(r.durationMs);
    toolMap.set(tool, b);
  }

  const tools = [...toolMap.entries()]
    .map(([tool, b]) => {
      b.durations.sort((a, c) => a - c);
      return {
        tool,
        count: b.count,
        errors: b.errors,
        successRate: pct(b.count - b.errors, b.count),
        p50Ms: percentile(b.durations, 50),
        p95Ms: percentile(b.durations, 95),
        lastError: b.lastError ?? null,
      };
    })
    .sort((a, b) => b.count - a.count);

  const resources = [...resourceMap.entries()]
    .map(([uri, count]) => ({ uri, count }))
    .sort((a, b) => b.count - a.count);

  return { window: range.window, totalCalls: rows.length, tools, resources };
}

export async function getOpsLlmAndDotsMetrics(userId: string, windowParam?: string | null) {
  const range = resolveWindow(windowParam);
  const [llmRows, dotRows, approvals] = await Promise.all([
    prisma.opsEvent.findMany({
      where: { userId, source: "llm", occurredAt: { gte: range.from, lte: range.to } },
      select: { success: true, durationMs: true, propsJson: true },
    }),
    prisma.opsEvent.findMany({
      where: { userId, source: "dots", occurredAt: { gte: range.from, lte: range.to } },
      select: { name: true, success: true, propsJson: true },
    }),
    prisma.dotApproval.findMany({
      where: { userId, createdAt: { gte: range.from, lte: range.to } },
      select: { status: true, actionTool: true },
    }),
  ]);

  const modelMap = new Map<string, { calls: number; errors: number; promptTokens: number; completionTokens: number; totalTokens: number; durations: number[] }>();
  for (const r of llmRows) {
    const model = String(readProp(r.propsJson, "model") ?? "unknown");
    const b = modelMap.get(model) ?? { calls: 0, errors: 0, promptTokens: 0, completionTokens: 0, totalTokens: 0, durations: [] };
    b.calls++;
    if (!r.success) b.errors++;
    b.promptTokens += Number(readProp(r.propsJson, "promptTokens") ?? 0) || 0;
    b.completionTokens += Number(readProp(r.propsJson, "completionTokens") ?? 0) || 0;
    b.totalTokens += Number(readProp(r.propsJson, "totalTokens") ?? 0) || 0;
    if (r.durationMs !== null) b.durations.push(r.durationMs);
    modelMap.set(model, b);
  }

  const models = [...modelMap.entries()].map(([model, b]) => {
    b.durations.sort((a, c) => a - c);
    return {
      model,
      calls: b.calls,
      errors: b.errors,
      successRate: pct(b.calls - b.errors, b.calls),
      promptTokens: b.promptTokens,
      completionTokens: b.completionTokens,
      totalTokens: b.totalTokens,
      avgMs: avg(b.durations),
      p95Ms: percentile(b.durations, 95),
    };
  });

  const skillCounts = new Map<string, number>();
  for (const r of dotRows) {
    if (r.name === "dot.skill_run") {
      const s = String(readProp(r.propsJson, "skillName") ?? "skill");
      skillCounts.set(s, (skillCounts.get(s) ?? 0) + 1);
    }
  }

  const approvalCounts = {
    total: approvals.length,
    pending: approvals.filter((a) => a.status === "pending").length,
    executed: approvals.filter((a) => a.status === "executed").length,
    approved: approvals.filter((a) => a.status === "approved").length,
    rejected: approvals.filter((a) => a.status === "rejected").length,
    failed: approvals.filter((a) => a.status === "failed").length,
  };
  const decided = approvalCounts.executed + approvalCounts.approved + approvalCounts.rejected + approvalCounts.failed;

  return {
    window: range.window,
    models,
    dots: {
      turns: dotRows.filter((r) => r.name === "dot.turn").length,
      skillRuns: [...skillCounts.entries()].map(([name, count]) => ({ name, count })).sort((a, b) => b.count - a.count),
      approvals: {
        ...approvalCounts,
        approvalRate: pct(approvalCounts.executed + approvalCounts.approved + approvalCounts.failed, decided),
      },
    },
  };
}

export async function getOpsUsageAnalytics(userId: string, windowParam?: string | null) {
  const range = resolveWindow(windowParam);
  const rows = await prisma.opsEvent.findMany({
    where: { userId, source: "ios", occurredAt: { gte: range.from, lte: range.to } },
    select: { name: true, module: true, sessionId: true, durationMs: true, occurredAt: true, propsJson: true },
  });

  const cardCounts = new Map<string, number>();
  const tabCounts = new Map<string, number>();
  const hourHeatmap = new Array<number>(24).fill(0);
  const sessions = new Set<string>();
  const sessionDurations: number[] = [];
  let modeSwitches = 0;

  for (const r of rows) {
    hourHeatmap[r.occurredAt.getHours()]++;
    if (r.sessionId) sessions.add(r.sessionId);
    if (r.name === "card.open" && r.module) {
      cardCounts.set(r.module, (cardCounts.get(r.module) ?? 0) + 1);
    } else if (r.name === "tab.switch" && r.module) {
      tabCounts.set(r.module, (tabCounts.get(r.module) ?? 0) + 1);
    } else if (r.name === "app.background" && r.durationMs !== null) {
      sessionDurations.push(r.durationMs);
    } else if (r.name === "mode.navigation_switch") {
      modeSwitches++;
    }
  }

  const knownCards = [
    "厨房", "家务", "客服", "我的住宅", "礼物", "家庭资产",
    "财商", "全流程", "英语与旅行", "好吃加好玩", "名言",
    "衣橱", "身体", "心态", "工作", "想法", "数字资产", "人际",
  ];
  const cardRanking = knownCards
    .map((name) => ({ card: name, opens: cardCounts.get(name) ?? 0 }))
    .sort((a, b) => b.opens - a.opens);
  const dormantCards = cardRanking.filter((c) => c.opens === 0).map((c) => c.card);

  return {
    window: range.window,
    totalIosEvents: rows.length,
    uniqueSessions: sessions.size,
    avgSessionMs: avg(sessionDurations),
    modeSwitches,
    tabDistribution: [...tabCounts.entries()].map(([tab, count]) => ({ tab, count })).sort((a, b) => b.count - a.count),
    cardRanking,
    dormantCards,
    hourHeatmap,
  };
}

export async function getOpsDataInventory(userId: string) {
  const since7d = new Date(Date.now() - 7 * 24 * 3600 * 1000);
  const [
    speakingMaterials, speakingSessions, speakingSessions7d, speakingPending, speakingAssessed,
    workDailyLogs,
    cityEvents,
    cityEventFavorites,
    todayPulses,
    dotMessages,
    dotMemories,
    dotSkills,
    dotApprovals,
    dotActivities,
    opsEvents,
    opsAlerts,
    opsNotes,
    workDailyLogs7d,
    dotMessages7d,
    opsEvents7d,
  ] = await Promise.all([
    prisma.speakingMaterial.count({ where: { userId } }),
    prisma.speakingSession.count({ where: { userId } }),
    prisma.speakingSession.count({ where: { userId, startedAt: { gte: since7d } } }),
    prisma.speakingSession.count({ where: { userId, status: "pending" } }),
    prisma.speakingSession.count({ where: { userId, status: "assessed" } }),
    prisma.workDailyLog.count({ where: { userId } }),
    prisma.cityEvent.count({ where: { userId } }),
    prisma.cityEventFavorite.count({ where: { userId, isFavorite: true } }),
    prisma.todayPulseCard.count({ where: { userId } }),
    prisma.dotMessage.count({ where: { userId } }),
    prisma.dotMemory.count({ where: { userId, archived: false } }),
    prisma.dotSkill.count({ where: { userId } }),
    prisma.dotApproval.count({ where: { userId } }),
    prisma.dotActivity.count({ where: { userId } }),
    prisma.opsEvent.count({ where: { userId } }),
    prisma.opsAlert.count({ where: { userId } }),
    prisma.opsNote.count({ where: { userId } }),
    prisma.workDailyLog.count({ where: { userId, createdAt: { gte: since7d } } }),
    prisma.dotMessage.count({ where: { userId, createdAt: { gte: since7d } } }),
    prisma.opsEvent.count({ where: { userId, occurredAt: { gte: since7d } } }),
  ]);

  return {
    generatedAt: new Date().toISOString(),
    tables: [
      { name: "speaking_material_versions", total: speakingMaterials },
      { name: "speaking_sessions", total: speakingSessions, added7d: speakingSessions7d },
      { name: "speaking_pending", total: speakingPending },
      { name: "speaking_assessed", total: speakingAssessed },
      { name: "work_daily_logs", total: workDailyLogs, added7d: workDailyLogs7d },
      { name: "city_events", total: cityEvents },
      { name: "city_event_favorites", total: cityEventFavorites },
      { name: "today_pulses", total: todayPulses },
      { name: "dot_messages", total: dotMessages, added7d: dotMessages7d },
      { name: "dot_memories", total: dotMemories },
      { name: "dot_skills", total: dotSkills },
      { name: "dot_approvals", total: dotApprovals },
      { name: "dot_activities", total: dotActivities },
      { name: "ops_events", total: opsEvents, added7d: opsEvents7d },
      { name: "ops_alerts", total: opsAlerts },
      { name: "ops_notes", total: opsNotes },
    ],
  };
}

export async function listOpsAlertsAndNotes(userId: string, status = "all") {
  const [alerts, notes] = await Promise.all([
    prisma.opsAlert.findMany({
      where: { userId, ...(status === "all" ? {} : { status }) },
      orderBy: { lastSeenAt: "desc" },
      take: 50,
    }),
    prisma.opsNote.findMany({
      where: { userId },
      orderBy: { createdAt: "desc" },
      take: 30,
    }),
  ]);
  return { alerts: alerts.map(serializeAlert), notes: notes.map(serializeNote) };
}

export async function upsertOpsAlert(
  userId: string,
  input: { code: string; severity?: string; title: string; detail: string; source?: string; status?: string },
) {
  const code = input.code.trim().slice(0, 60);
  const title = input.title.trim().slice(0, 120);
  if (!code || !title) throw new Error("code and title are required");
  const severity = ["info", "warn", "critical"].includes(input.severity ?? "") ? (input.severity as string) : "warn";
  const status = ["open", "acknowledged", "resolved"].includes(input.status ?? "") ? (input.status as string) : "open";
  const source = (input.source?.trim() || "system").slice(0, 24);

  const existing = await prisma.opsAlert.findFirst({
    where: { userId, code, status: { in: ["open", "acknowledged"] } },
  });
  if (existing) {
    const updated = await prisma.opsAlert.update({
      where: { id: existing.id },
      data: {
        severity,
        title,
        detail: input.detail.slice(0, 2000),
        status,
        occurrenceCount: { increment: status === "open" ? 1 : 0 },
        lastSeenAt: new Date(),
        resolvedAt: status === "resolved" ? new Date() : null,
      },
    });
    return serializeAlert(updated);
  }
  const created = await prisma.opsAlert.create({
    data: {
      userId,
      code,
      severity,
      title,
      detail: input.detail.slice(0, 2000),
      source,
      status,
      resolvedAt: status === "resolved" ? new Date() : null,
    },
  });
  return serializeAlert(created);
}

export async function updateOpsAlertStatus(userId: string, id: string, status: "open" | "acknowledged" | "resolved") {
  const existing = await prisma.opsAlert.findFirst({ where: { id, userId } });
  if (!existing) return null;
  const updated = await prisma.opsAlert.update({
    where: { id },
    data: {
      status,
      resolvedAt: status === "resolved" ? new Date() : null,
    },
  });
  return serializeAlert(updated);
}

export async function addOpsNote(
  userId: string,
  input: { title: string; content: string; tag?: string; author?: string },
) {
  const title = input.title.trim().slice(0, 120);
  const content = input.content.trim().slice(0, 4000);
  if (!title || !content) throw new Error("title and content are required");
  const row = await prisma.opsNote.create({
    data: {
      userId,
      title,
      content,
      tag: (input.tag?.trim() || "review").slice(0, 24),
      author: (input.author?.trim() || "agent").slice(0, 24),
    },
  });
  return serializeNote(row);
}

export async function runOpsDiagnostics(userId: string, createAlerts = true) {
  const [overview, api, mcp, llm, pendingApprovals] = await Promise.all([
    getOpsOverview(userId, "24h"),
    getOpsApiMetrics(userId, "24h"),
    getOpsMcpMetrics(userId, "24h"),
    getOpsLlmAndDotsMetrics(userId, "24h"),
    prisma.dotApproval.count({ where: { userId, status: "pending" } }),
  ]);

  const findings: Array<{ code: string; severity: "info" | "warn" | "critical"; title: string; detail: string }> = [];

  if (overview.kpis.apiCalls >= 10 && overview.kpis.apiSuccessRate < 95) {
    const errRate = (100 - overview.kpis.apiSuccessRate).toFixed(1);
    findings.push({
      code: "api_error_rate_high",
      severity: overview.kpis.apiSuccessRate < 85 ? "critical" : "warn",
      title: `API 错误率偏高（${errRate}%）`,
      detail: `近 24h 共 ${overview.kpis.apiCalls} 次请求，成功率 ${overview.kpis.apiSuccessRate}%。`,
    });
  }

  const slowRoutes = api.routes.filter((r) => r.count >= 3 && r.p95Ms >= 1500);
  if (slowRoutes.length > 0) {
    const top = slowRoutes[0];
    findings.push({
      code: "api_latency_slow",
      severity: top.p95Ms >= 3000 ? "critical" : "warn",
      title: `存在慢接口（P95 ${top.p95Ms}ms）`,
      detail: slowRoutes.slice(0, 3).map((r) => `${r.route} P95=${r.p95Ms}ms`).join("；"),
    });
  }

  const failingTools = mcp.tools.filter((t) => t.errors >= 3 || (t.count >= 5 && t.successRate < 80));
  if (failingTools.length > 0) {
    findings.push({
      code: "mcp_tool_failures",
      severity: "warn",
      title: `${failingTools.length} 个 MCP 工具频繁失败`,
      detail: failingTools.slice(0, 3).map((t) => `${t.tool} 失败 ${t.errors}/${t.count}`).join("；"),
    });
  }

  const badModels = llm.models.filter((m) => m.calls >= 3 && m.successRate < 85);
  if (badModels.length > 0) {
    findings.push({
      code: "llm_failure_high",
      severity: "warn",
      title: "LLM 调用成功率偏低",
      detail: badModels.map((m) => `${m.model} 成功率 ${m.successRate}%`).join("；"),
    });
  }

  if (pendingApprovals >= 5) {
    findings.push({
      code: "dot_approvals_backlog",
      severity: "info",
      title: `Dots 有 ${pendingApprovals} 项待审批`,
      detail: "建议提醒用户尽快处理挂起的 Dot 写入审批。",
    });
  }

  const alerts = [];
  if (createAlerts) {
    for (const f of findings) {
      alerts.push(await upsertOpsAlert(userId, { ...f, source: "diagnostics" }));
    }
  }

  return {
    checkedAt: new Date().toISOString(),
    healthScore: overview.healthScore,
    findingCount: findings.length,
    findings,
    alerts,
  };
}
