import {
  addOpsNote,
  aggregateOpsEvents,
  getOpsApiMetrics,
  getOpsDataInventory,
  getOpsLlmAndDotsMetrics,
  getOpsMcpMetrics,
  getOpsOverview,
  getOpsTimeseries,
  getOpsUsageAnalytics,
  listOpsAlertsAndNotes,
  queryOpsEvents,
  runOpsDiagnostics,
  upsertOpsAlert,
} from "@/lib/ops-analytics";
import { recordOpsEvent } from "@/lib/ops-telemetry";

export const OPS_MCP_RESOURCES: Record<string, unknown> = {
  "ops://schema": {
    models: {
      OpsEvent: {
        fields: ["id", "userId", "clientId", "source", "category", "name", "level", "module", "success", "durationMs", "statusCode", "errorCode", "sessionId", "requestId", "propsJson", "occurredAt"],
        sources: ["ios", "api", "mcp", "llm", "dots", "sync", "ops"],
        categories: ["lifecycle", "navigation", "action", "network", "tool", "inference", "error", "system"],
        levels: ["info", "warn", "error"],
        redaction: "Forbidden keys (password, token, apiKey, secret, authorization, content, body, remark, prompt, imageBase64, email, phone) are stripped automatically before persistence.",
      },
      OpsAlert: {
        fields: ["id", "code", "severity", "title", "detail", "source", "status", "occurrenceCount", "firstSeenAt", "lastSeenAt", "resolvedAt"],
        severities: ["info", "warn", "critical"],
        statuses: ["open", "acknowledged", "resolved"],
      },
      OpsNote: {
        fields: ["id", "title", "content", "tag", "author", "createdAt"],
      },
    },
    policy: "STRICT NO-DELETE: Ops MCP exposes zero delete tools. Alerts transition to acknowledged/resolved; events are append-only.",
  },
  "ops://taxonomy": {
    ios: ["app.launch", "app.foreground", "app.background", "tab.switch", "card.open", "mode.navigation_switch", "mode.presentation_switch", "network.status_change", "sync.completed", "dot.message_sent", "dot.skill_triggered", "dot.approval_tap"],
    api: ["api.request"],
    mcp: ["mcp.initialize", "mcp.tools_list", "mcp.tool_call", "mcp.resource_read", "mcp.ping"],
    llm: ["llm.completion"],
    dots: ["dot.turn", "dot.skill_run", "dot.approval_requested", "dot.approval_decided"],
    ops: ["ops.diagnostics_run", "ops.custom"],
  },
};

export const OPS_MCP_RESOURCE_LIST = [
  { uri: "ops://schema", name: "Ops Telemetry Schema", description: "Schema, enums, and privacy redaction rules for OpsEvent, OpsAlert, and OpsNote.", mimeType: "application/json" },
  { uri: "ops://taxonomy", name: "Ops Event Taxonomy", description: "Canonical dot-separated telemetry event names across iOS, API, MCP, LLM, and Dots.", mimeType: "application/json" },
];

export const OPS_MCP_TOOLS = [
  // 10 Read Tools (Agent-First Deep Observability)
  {
    name: "ops_get_overview",
    description: "Get MetaSelf system health score (0-100), deduction breakdown, current vs previous period KPI deltas (%), and active alerts.",
    inputSchema: {
      type: "object",
      properties: { window: { type: "string", enum: ["24h", "7d", "30d", "90d"], default: "7d" } },
      additionalProperties: false,
    },
  },
  {
    name: "ops_query_events",
    description: "Query raw sanitized telemetry events across iOS, API, MCP, LLM, Dots, and Sync with flexible filters.",
    inputSchema: {
      type: "object",
      properties: {
        source: { type: "string", enum: ["ios", "api", "mcp", "llm", "dots", "sync", "ops"] },
        category: { type: "string" },
        level: { type: "string", enum: ["info", "warn", "error"] },
        name: { type: "string" },
        module: { type: "string" },
        success: { type: "boolean" },
        request_id: { type: "string" },
        session_id: { type: "string" },
        from: { type: "string", description: "ISO-8601 start timestamp" },
        to: { type: "string", description: "ISO-8601 end timestamp" },
        limit: { type: "integer", minimum: 1, maximum: 200, default: 60 },
      },
      additionalProperties: false,
    },
  },
  {
    name: "ops_aggregate_events",
    description: "Free-form multi-dimensional aggregation over telemetry events (count, errors, errorRate, avg/P95 duration).",
    inputSchema: {
      type: "object",
      properties: {
        group_by: { type: "string", enum: ["source", "category", "name", "module", "level", "hour", "day", "status_code", "error_code"] },
        window: { type: "string", enum: ["24h", "7d", "30d", "90d"], default: "7d" },
        source: { type: "string" },
        level: { type: "string" },
        limit: { type: "integer", minimum: 1, maximum: 100, default: 30 },
      },
      required: ["group_by"],
      additionalProperties: false,
    },
  },
  {
    name: "ops_get_timeseries",
    description: "Get hourly or daily bucketed timeseries of event volume, error rate, and average latency to detect spikes or trends.",
    inputSchema: {
      type: "object",
      properties: {
        window: { type: "string", enum: ["24h", "7d", "30d", "90d"], default: "7d" },
        interval: { type: "string", enum: ["hour", "day"] },
        source: { type: "string" },
      },
      additionalProperties: false,
    },
  },
  {
    name: "ops_get_api_metrics",
    description: "Get per-route backend API metrics: request count, success rate, P50/P90/P95/P99/max/avg latency, error codes, and slowest samples.",
    inputSchema: {
      type: "object",
      properties: { window: { type: "string", enum: ["24h", "7d", "30d", "90d"], default: "7d" } },
      additionalProperties: false,
    },
  },
  {
    name: "ops_get_mcp_metrics",
    description: "Get per-tool MCP metrics: call volume, success rate, P50/P95 latency, last errors, and resource read distribution.",
    inputSchema: {
      type: "object",
      properties: { window: { type: "string", enum: ["24h", "7d", "30d", "90d"], default: "7d" } },
      additionalProperties: false,
    },
  },
  {
    name: "ops_get_llm_and_dots_metrics",
    description: "Get LLM model call volume, prompt/completion/total token usage, latency, failure rates, plus Dots skill runs and approval rates.",
    inputSchema: {
      type: "object",
      properties: { window: { type: "string", enum: ["24h", "7d", "30d", "90d"], default: "7d" } },
      additionalProperties: false,
    },
  },
  {
    name: "ops_get_usage_analytics",
    description: "Get iOS module/card open ranking, tab distribution, session count & avg duration, 24h activity heatmap, and dormant modules.",
    inputSchema: {
      type: "object",
      properties: { window: { type: "string", enum: ["24h", "7d", "30d", "90d"], default: "7d" } },
      additionalProperties: false,
    },
  },
  {
    name: "ops_get_data_inventory",
    description: "Get real-time record counts and 7-day growth across MetaSelf database tables.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
  },
  {
    name: "ops_list_alerts_and_notes",
    description: "List operational alerts (open/acknowledged/resolved) and past agent inspection notes.",
    inputSchema: {
      type: "object",
      properties: { status: { type: "string", enum: ["open", "acknowledged", "resolved", "all"], default: "all" } },
      additionalProperties: false,
    },
  },
  // 4 Write Tools (Strictly Zero-Delete)
  {
    name: "ops_track_event",
    description: "Record a custom sanitized operational or collector event from an external agent or cron script.",
    inputSchema: {
      type: "object",
      properties: {
        name: { type: "string" },
        level: { type: "string", enum: ["info", "warn", "error"], default: "info" },
        module: { type: "string" },
        success: { type: "boolean", default: true },
        duration_ms: { type: "integer" },
        error_code: { type: "string" },
        props: { type: "object" },
      },
      required: ["name"],
      additionalProperties: false,
    },
  },
  {
    name: "ops_run_diagnostics",
    description: "Run automated SRE diagnostics across the last 24h (API errors, slow routes, failing MCP tools, LLM failures, approval backlog) and optionally upsert alerts.",
    inputSchema: {
      type: "object",
      properties: { create_alerts: { type: "boolean", default: true } },
      additionalProperties: false,
    },
  },
  {
    name: "ops_upsert_alert",
    description: "Create/deduplicate an operational alert by code, or update an existing alert status to acknowledged/resolved.",
    inputSchema: {
      type: "object",
      properties: {
        code: { type: "string" },
        severity: { type: "string", enum: ["info", "warn", "critical"], default: "warn" },
        title: { type: "string" },
        detail: { type: "string" },
        status: { type: "string", enum: ["open", "acknowledged", "resolved"], default: "open" },
      },
      required: ["code", "title", "detail"],
      additionalProperties: false,
    },
  },
  {
    name: "ops_add_note",
    description: "Save a concise operational inspection report, root-cause note, or optimization suggestion visible inside iOS Settings -> Ops Center.",
    inputSchema: {
      type: "object",
      properties: {
        title: { type: "string" },
        content: { type: "string" },
        tag: { type: "string", default: "review" },
      },
      required: ["title", "content"],
      additionalProperties: false,
    },
  },
] as const;

export const OPS_MCP_TOOL_NAMES = new Set<string>(OPS_MCP_TOOLS.map((t) => t.name));

export async function handleOpsMcpTool(
  userId: string,
  name: string,
  args: Record<string, unknown>,
): Promise<unknown> {
  switch (name) {
    case "ops_get_overview":
      return getOpsOverview(userId, typeof args.window === "string" ? args.window : undefined);
    case "ops_query_events":
      return queryOpsEvents(userId, {
        source: typeof args.source === "string" ? args.source : undefined,
        category: typeof args.category === "string" ? args.category : undefined,
        level: typeof args.level === "string" ? args.level : undefined,
        name: typeof args.name === "string" ? args.name : undefined,
        module: typeof args.module === "string" ? args.module : undefined,
        success: typeof args.success === "boolean" ? args.success : undefined,
        requestId: typeof args.request_id === "string" ? args.request_id : undefined,
        sessionId: typeof args.session_id === "string" ? args.session_id : undefined,
        from: typeof args.from === "string" ? args.from : undefined,
        to: typeof args.to === "string" ? args.to : undefined,
        limit: typeof args.limit === "number" ? args.limit : undefined,
      });
    case "ops_aggregate_events":
      return aggregateOpsEvents(userId, {
        groupBy: String(args.group_by) as never,
        window: typeof args.window === "string" ? args.window : undefined,
        source: typeof args.source === "string" ? args.source : undefined,
        level: typeof args.level === "string" ? args.level : undefined,
        limit: typeof args.limit === "number" ? args.limit : undefined,
      });
    case "ops_get_timeseries":
      return getOpsTimeseries(userId, {
        window: typeof args.window === "string" ? args.window : undefined,
        interval: args.interval === "hour" || args.interval === "day" ? args.interval : undefined,
        source: typeof args.source === "string" ? args.source : undefined,
      });
    case "ops_get_api_metrics":
      return getOpsApiMetrics(userId, typeof args.window === "string" ? args.window : undefined);
    case "ops_get_mcp_metrics":
      return getOpsMcpMetrics(userId, typeof args.window === "string" ? args.window : undefined);
    case "ops_get_llm_and_dots_metrics":
      return getOpsLlmAndDotsMetrics(userId, typeof args.window === "string" ? args.window : undefined);
    case "ops_get_usage_analytics":
      return getOpsUsageAnalytics(userId, typeof args.window === "string" ? args.window : undefined);
    case "ops_get_data_inventory":
      return getOpsDataInventory(userId);
    case "ops_list_alerts_and_notes":
      return listOpsAlertsAndNotes(userId, typeof args.status === "string" ? args.status : "all");
    case "ops_track_event": {
      recordOpsEvent({
        userId,
        source: "ops",
        category: "system",
        name: String(args.name ?? "ops.custom"),
        level: (typeof args.level === "string" ? args.level : "info") as "info" | "warn" | "error",
        module: typeof args.module === "string" ? args.module : "ops",
        success: typeof args.success === "boolean" ? args.success : true,
        durationMs: typeof args.duration_ms === "number" ? args.duration_ms : null,
        errorCode: typeof args.error_code === "string" ? args.error_code : null,
        props: args.props && typeof args.props === "object" ? (args.props as Record<string, unknown>) : null,
      });
      return { recorded: true };
    }
    case "ops_run_diagnostics":
      return runOpsDiagnostics(userId, args.create_alerts !== false);
    case "ops_upsert_alert":
      return upsertOpsAlert(userId, {
        code: String(args.code ?? ""),
        severity: typeof args.severity === "string" ? args.severity : "warn",
        title: String(args.title ?? ""),
        detail: String(args.detail ?? ""),
        source: "mcp",
        status: typeof args.status === "string" ? args.status : "open",
      });
    case "ops_add_note":
      return addOpsNote(userId, {
        title: String(args.title ?? ""),
        content: String(args.content ?? ""),
        tag: typeof args.tag === "string" ? args.tag : "review",
        author: "agent",
      });
    default:
      throw new Error(`Unknown ops MCP tool: ${name}`);
  }
}
