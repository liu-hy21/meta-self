import { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";
import {
  createDotMemory,
  createDotSkill,
  ensureDotBootstrap,
  getDotWorkspace,
  serializeActivity,
  serializeApproval,
  serializeMemory,
  serializeMessage,
  serializeSkill,
  updateDotMemory,
  updateDotSkill,
} from "@/lib/dots-store";

export const DOT_MCP_TOOLS = [
  {
    name: "get_dot_workspace",
    description: "Read the user's Dot profile, recent thread messages, background activities, approvals, memories, and skills.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
  },
  {
    name: "list_dot_memories",
    description: "List the Dot's private persistent memory notes (preferences, ongoing items, facts).",
    inputSchema: {
      type: "object",
      properties: { include_archived: { type: "boolean", default: false } },
      additionalProperties: false,
    },
  },
  {
    name: "list_dot_skills",
    description: "List reusable Dot skills and schedules.",
    inputSchema: { type: "object", properties: {}, additionalProperties: false },
  },
  {
    name: "list_dot_approvals",
    description: "List pending and decided Dot approval requests (so external agents can check whether the user approved or rejected an action).",
    inputSchema: {
      type: "object",
      properties: { status: { type: "string", enum: ["pending", "approved", "rejected", "executed", "failed", "all"], default: "all" } },
      additionalProperties: false,
    },
  },
  {
    name: "list_dot_activities",
    description: "List Dot background activity timeline records.",
    inputSchema: {
      type: "object",
      properties: { limit: { type: "integer", minimum: 1, maximum: 100, default: 30 } },
      additionalProperties: false,
    },
  },
  {
    name: "post_dot_message",
    description: "Post a proactive assistant message or update card directly into the user's persistent Dot thread.",
    inputSchema: {
      type: "object",
      properties: {
        content: { type: "string", description: "Message text (concise, high-signal)." },
        target_card: { type: "string", description: "Optional MetaSelf card ID to deep-link (e.g. chores, finance, places, work)." },
        tool_steps: { type: "array", items: { type: "string" } },
      },
      required: ["content"],
      additionalProperties: false,
    },
  },
  {
    name: "log_dot_activity",
    description: "Record a background task run or milestone in the Dot's Activity timeline (and optionally update an existing activity by id).",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        title: { type: "string" },
        summary: { type: "string" },
        status: { type: "string", enum: ["running", "completed", "failed", "waiting_approval"], default: "completed" },
        target_card: { type: "string" },
      },
      required: ["title", "summary"],
      additionalProperties: false,
    },
  },
  {
    name: "request_dot_approval",
    description: "Pause an external agent workflow and send an interactive Approve/Reject card directly to the user's iOS Dot thread.",
    inputSchema: {
      type: "object",
      properties: {
        title: { type: "string" },
        summary: { type: "string" },
        action_tool: { type: "string" },
        action_args: { type: "object" },
        risk_level: { type: "string", enum: ["low", "medium", "high"], default: "medium" },
        target_card: { type: "string" },
      },
      required: ["title", "summary", "action_tool"],
      additionalProperties: false,
    },
  },
  {
    name: "upsert_dot_memory",
    description: "Create or update a private persistent memory note for the user's Dot (never deletes).",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        content: { type: "string" },
        category: { type: "string", enum: ["preference", "ongoing", "fact"], default: "fact" },
        pinned: { type: "boolean" },
        archived: { type: "boolean" },
      },
      required: ["content"],
      additionalProperties: false,
    },
  },
  {
    name: "upsert_dot_skill",
    description: "Create or update a reusable Dot skill workflow (never deletes).",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        name: { type: "string" },
        prompt: { type: "string" },
        schedule: { type: "string", enum: ["manual", "daily", "weekly", "monthly"], default: "manual" },
        enabled: { type: "boolean" },
      },
      required: ["name", "prompt"],
      additionalProperties: false,
    },
  },
] as const;

export const DOT_MCP_TOOL_NAMES = new Set<string>(DOT_MCP_TOOLS.map((t) => t.name));

export async function handleDotMcpTool(
  userId: string,
  name: string,
  args: Record<string, unknown>,
): Promise<unknown> {
  await ensureDotBootstrap(userId);
  switch (name) {
    case "get_dot_workspace":
      return getDotWorkspace(userId);
    case "list_dot_memories": {
      const includeArchived = Boolean(args.include_archived);
      const rows = await prisma.dotMemory.findMany({
        where: { userId, ...(includeArchived ? {} : { archived: false }) },
        orderBy: [{ pinned: "desc" }, { updatedAt: "desc" }],
      });
      return { total: rows.length, items: rows.map(serializeMemory) };
    }
    case "list_dot_skills": {
      const rows = await prisma.dotSkill.findMany({ where: { userId }, orderBy: { createdAt: "asc" } });
      return { total: rows.length, items: rows.map(serializeSkill) };
    }
    case "list_dot_approvals": {
      const status = typeof args.status === "string" ? args.status : "all";
      const rows = await prisma.dotApproval.findMany({
        where: { userId, ...(status === "all" ? {} : { status }) },
        orderBy: { createdAt: "desc" },
        take: 50,
      });
      return { total: rows.length, items: rows.map(serializeApproval) };
    }
    case "list_dot_activities": {
      const take = typeof args.limit === "number" ? Math.min(100, Math.max(1, Math.floor(args.limit))) : 30;
      const rows = await prisma.dotActivity.findMany({
        where: { userId },
        orderBy: { createdAt: "desc" },
        take,
      });
      return { total: rows.length, items: rows.map(serializeActivity) };
    }
    case "post_dot_message": {
      const content = String(args.content ?? "").trim();
      if (!content) throw new Error("content is required");
      const row = await prisma.dotMessage.create({
        data: {
          userId,
          role: "assistant",
          kind: "chat",
          content,
          targetCard: typeof args.target_card === "string" ? args.target_card.slice(0, 40) : null,
          toolStepsJson: Array.isArray(args.tool_steps)
            ? (args.tool_steps.filter((s): s is string => typeof s === "string") as unknown as Prisma.InputJsonValue)
            : Prisma.JsonNull,
        },
      });
      return serializeMessage(row);
    }
    case "log_dot_activity": {
      const title = String(args.title ?? "").trim();
      const summary = String(args.summary ?? "").trim();
      if (!title || !summary) throw new Error("title and summary are required");
      const status = ["running", "completed", "failed", "waiting_approval"].includes(String(args.status))
        ? String(args.status)
        : "completed";
      if (typeof args.id === "string" && args.id.trim()) {
        const existing = await prisma.dotActivity.findFirst({ where: { id: args.id.trim(), userId } });
        if (existing) {
          const updated = await prisma.dotActivity.update({
            where: { id: existing.id },
            data: {
              title: title.slice(0, 120),
              summary,
              status,
              finishedAt: status === "completed" || status === "failed" ? new Date() : null,
            },
          });
          return serializeActivity(updated);
        }
      }
      const created = await prisma.dotActivity.create({
        data: {
          userId,
          title: title.slice(0, 120),
          summary,
          status,
          source: "mcp",
          targetCard: typeof args.target_card === "string" ? args.target_card.slice(0, 40) : null,
          finishedAt: status === "completed" || status === "failed" ? new Date() : null,
        },
      });
      return serializeActivity(created);
    }
    case "request_dot_approval": {
      const title = String(args.title ?? "").trim();
      const summary = String(args.summary ?? "").trim();
      const actionTool = String(args.action_tool ?? "").trim();
      if (!title || !summary || !actionTool) throw new Error("title, summary, and action_tool are required");
      const riskLevel = ["low", "medium", "high"].includes(String(args.risk_level)) ? String(args.risk_level) : "medium";
      const rawActionArgs =
        args.action_args && typeof args.action_args === "object" && !Array.isArray(args.action_args)
          ? (args.action_args as Record<string, unknown>)
          : {};
      if (actionTool === "add_finance_entry" || actionTool === "add_finance_expense") {
        const entryType = rawActionArgs.type;
        if (entryType !== undefined && entryType !== "EXPENSE") {
          throw new Error("External MCP approval is restricted to EXPENSE (消费) only for finance.");
        }
      }
      const actionArgs = rawActionArgs as Prisma.InputJsonValue;
      const argsPreview = JSON.stringify(rawActionArgs).slice(0, 300);
      const safeSummary = `${summary}\n\n[工具: ${actionTool.slice(0, 80)}] 参数: ${argsPreview}`;
      const approval = await prisma.$transaction(async (tx) => {
        const created = await tx.dotApproval.create({
          data: {
            userId,
            title: title.slice(0, 120),
            summary: safeSummary,
            actionTool: actionTool.slice(0, 80),
            actionArgsJson: actionArgs,
            riskLevel,
            status: "pending",
            requestedBy: "mcp",
          },
        });
        await tx.dotMessage.create({
          data: {
            userId,
            role: "assistant",
            kind: "approval",
            content: title,
            approvalId: created.id,
            targetCard: typeof args.target_card === "string" ? args.target_card.slice(0, 40) : null,
          },
        });
        return created;
      });
      return serializeApproval(approval);
    }
    case "upsert_dot_memory": {
      if (typeof args.id === "string" && args.id.trim()) {
        const updated = await updateDotMemory(userId, args.id.trim(), {
          content: typeof args.content === "string" ? args.content : undefined,
          category: typeof args.category === "string" ? args.category : undefined,
          pinned: typeof args.pinned === "boolean" ? args.pinned : undefined,
          archived: typeof args.archived === "boolean" ? args.archived : undefined,
        });
        if (updated) return updated;
      }
      return createDotMemory(userId, {
        content: String(args.content ?? ""),
        category: typeof args.category === "string" ? args.category : "fact",
        source: "mcp",
        pinned: Boolean(args.pinned),
      });
    }
    case "upsert_dot_skill": {
      if (typeof args.id === "string" && args.id.trim()) {
        const updated = await updateDotSkill(userId, args.id.trim(), {
          name: typeof args.name === "string" ? args.name : undefined,
          prompt: typeof args.prompt === "string" ? args.prompt : undefined,
          schedule: typeof args.schedule === "string" ? args.schedule : undefined,
          enabled: typeof args.enabled === "boolean" ? args.enabled : undefined,
        });
        if (updated) return updated;
      }
      return createDotSkill(userId, {
        name: String(args.name ?? ""),
        prompt: String(args.prompt ?? ""),
        schedule: typeof args.schedule === "string" ? args.schedule : "manual",
        enabled: typeof args.enabled === "boolean" ? args.enabled : true,
      });
    }
    default:
      throw new Error(`Unknown dot MCP tool: ${name}`);
  }
}
