import { Prisma } from "@prisma/client";
import { listCityEvents, createCityEvent } from "@/lib/city-events";
import { prisma } from "@/lib/db";
import {
  createDotMemory,
  ensureDotBootstrap,
  getDotWorkspace,
  serializeActivity,
  serializeApproval,
  serializeProfile,
} from "@/lib/dots-store";
import { getLlmSettings } from "@/lib/llm-config";
import { getMetaSelfProfileSummary, searchMetaSelf } from "@/lib/mcp/export-tree";
import {
  addChoreLog,
  addFinanceEntry,
  addMindLog,
  addQuote,
  addShoppingItem,
  completeChore,
  getFinanceOverview,
  listBodyLogs,
  listChores,
  listFinanceLedger,
  listKitchenEntries,
  listMindLogs,
  listSavedPlaces,
  listWorkDailyLogs,
  upsertWorkDailyLog,
} from "@/lib/mcp/p0-domains";
import { pushTodayPulse } from "@/lib/today-pulse";
import { recordOpsEvent } from "@/lib/ops-telemetry";

type ToolCall = { id: string; type: "function"; function: { name: string; arguments: string } };
type LlmMessage = {
  role: "system" | "user" | "assistant" | "tool";
  content: string | null;
  reasoning_content?: string;
  tool_calls?: ToolCall[];
  tool_call_id?: string;
};

interface ToolSpec {
  name: string;
  label: string;
  domain: "family" | "play" | "personal" | "finance" | "work" | "core";
  mode: "read" | "write";
  risk: "low" | "medium" | "high";
  targetCard?: string;
  description: string;
  parameters: Record<string, unknown>;
}

const DOT_TOOLS: ToolSpec[] = [
  {
    name: "get_profile_summary",
    label: "读取个人概览",
    domain: "core",
    mode: "read",
    risk: "low",
    description: "快速读取 MetaSelf 家庭/玩转/个人画像摘要。",
    parameters: { type: "object", properties: {}, additionalProperties: false },
  },
  {
    name: "search_metaself",
    label: "检索全库",
    domain: "core",
    mode: "read",
    risk: "low",
    description: "按关键词跨模块搜索用户记录。",
    parameters: {
      type: "object",
      properties: { query: { type: "string", description: "搜索关键词" } },
      required: ["query"],
      additionalProperties: false,
    },
  },
  {
    name: "list_chores",
    label: "查看家务",
    domain: "family",
    mode: "read",
    risk: "low",
    targetCard: "chores",
    description: "读取家务待办列表。",
    parameters: {
      type: "object",
      properties: { pending_only: { type: "boolean" } },
      additionalProperties: false,
    },
  },
  {
    name: "list_kitchen_entries",
    label: "查看厨房与补货",
    domain: "family",
    mode: "read",
    risk: "low",
    targetCard: "kitchen",
    description: "读取厨房菜谱、食材与补货清单。",
    parameters: { type: "object", properties: {}, additionalProperties: false },
  },
  {
    name: "list_city_events",
    label: "查看重庆活动",
    domain: "play",
    mode: "read",
    risk: "low",
    targetCard: "places",
    description: "查询重庆主城活动列表，可按时间范围筛选。",
    parameters: {
      type: "object",
      properties: {
        limit: { type: "integer", minimum: 1, maximum: 50 },
        only_favorite: { type: "boolean" },
      },
      additionalProperties: false,
    },
  },
  {
    name: "list_saved_places",
    label: "查看好吃好玩",
    domain: "play",
    mode: "read",
    risk: "low",
    targetCard: "places",
    description: "读取收藏的好吃的店与好玩的地方。",
    parameters: {
      type: "object",
      properties: { query: { type: "string" } },
      additionalProperties: false,
    },
  },
  {
    name: "list_work_daily_logs",
    label: "查看工作日报",
    domain: "work",
    mode: "read",
    risk: "low",
    targetCard: "work",
    description: "读取近期工作日报。",
    parameters: {
      type: "object",
      properties: { limit: { type: "integer", minimum: 1, maximum: 30 } },
      additionalProperties: false,
    },
  },
  {
    name: "get_finance_overview",
    label: "查看财商概览",
    domain: "finance",
    mode: "read",
    risk: "low",
    targetCard: "finance",
    description: "读取资产与账本概览。",
    parameters: { type: "object", properties: {}, additionalProperties: false },
  },
  {
    name: "list_finance_ledger",
    label: "查看近期流水",
    domain: "finance",
    mode: "read",
    risk: "low",
    targetCard: "finance",
    description: "读取近期消费与收入流水。",
    parameters: {
      type: "object",
      properties: { limit: { type: "integer", minimum: 1, maximum: 50 } },
      additionalProperties: false,
    },
  },
  {
    name: "list_body_logs",
    label: "查看身体记录",
    domain: "personal",
    mode: "read",
    risk: "low",
    targetCard: "body",
    description: "读取近期体重/身体测量日志。",
    parameters: {
      type: "object",
      properties: { limit: { type: "integer", minimum: 1, maximum: 30 } },
      additionalProperties: false,
    },
  },
  {
    name: "list_mind_logs",
    label: "查看心态记录",
    domain: "personal",
    mode: "read",
    risk: "low",
    targetCard: "mind",
    description: "读取近期心态与情绪记录。",
    parameters: {
      type: "object",
      properties: { limit: { type: "integer", minimum: 1, maximum: 30 } },
      additionalProperties: false,
    },
  },
  {
    name: "save_dot_memory",
    label: "保存记忆",
    domain: "core",
    mode: "read",
    risk: "low",
    description: "保存一条用户的长期偏好、重要背景或进行中事项到 Dot 私密记忆。",
    parameters: {
      type: "object",
      properties: {
        content: { type: "string" },
        category: { type: "string", enum: ["preference", "ongoing", "fact"] },
      },
      required: ["content"],
      additionalProperties: false,
    },
  },
  // Write tools (strictly zero-delete, gated by writePolicy -> DotApproval)
  {
    name: "add_shopping_item",
    label: "添加补货项",
    domain: "family",
    mode: "write",
    risk: "low",
    targetCard: "kitchen",
    description: "向家庭补货清单新增一项物品。",
    parameters: {
      type: "object",
      properties: { name: { type: "string" } },
      required: ["name"],
      additionalProperties: false,
    },
  },
  {
    name: "add_chore_log",
    label: "新增家务",
    domain: "family",
    mode: "write",
    risk: "low",
    targetCard: "chores",
    description: "新增一条家务待办。",
    parameters: {
      type: "object",
      properties: {
        text: { type: "string" },
        cadence: { type: "string", enum: ["DAILY", "WEEKLY", "MONTHLY"] },
      },
      required: ["text"],
      additionalProperties: false,
    },
  },
  {
    name: "complete_chore",
    label: "标记家务完成",
    domain: "family",
    mode: "write",
    risk: "low",
    targetCard: "chores",
    description: "将指定家务标记为已完成或未完成。",
    parameters: {
      type: "object",
      properties: {
        chore_id: { type: "string" },
        completed: { type: "boolean" },
      },
      required: ["chore_id"],
      additionalProperties: false,
    },
  },
  {
    name: "upsert_work_daily_log",
    label: "写入工作日报",
    domain: "work",
    mode: "write",
    risk: "high",
    targetCard: "work",
    description: "新增或更新指定日期的工作日报（不可删除）。",
    parameters: {
      type: "object",
      properties: {
        date_key: { type: "string", description: "YYYY-MM-DD，默认当天" },
        content: { type: "string" },
      },
      required: ["content"],
      additionalProperties: false,
    },
  },
  {
    name: "add_finance_entry",
    label: "记录消费流水",
    domain: "finance",
    mode: "write",
    risk: "high",
    targetCard: "finance",
    description: "记录一笔消费（EXPENSE）账本流水。财商模块仅支持消费写入，收入/转账/持仓为只读。",
    parameters: {
      type: "object",
      properties: {
        amount_yuan: { type: "number" },
        category: { type: "string", enum: ["LIVING", "FOOD", "SHOPPING", "CLOTHING"] },
        day: { type: "string" },
        remark: { type: "string" },
      },
      required: ["amount_yuan", "category", "remark"],
      additionalProperties: false,
    },
  },
  {
    name: "add_mind_log",
    label: "记录心态日记",
    domain: "personal",
    mode: "write",
    risk: "medium",
    targetCard: "mind",
    description: "新增一条心态/情绪记录。",
    parameters: {
      type: "object",
      properties: {
        content: { type: "string" },
        mood: { type: "integer", minimum: 1, maximum: 5 },
      },
      required: ["content"],
      additionalProperties: false,
    },
  },
  {
    name: "add_quote",
    label: "收藏名言",
    domain: "play",
    mode: "write",
    risk: "low",
    targetCard: "quotes",
    description: "新增一条名言或个人判断。",
    parameters: {
      type: "object",
      properties: {
        content: { type: "string" },
        author: { type: "string" },
      },
      required: ["content"],
      additionalProperties: false,
    },
  },
  {
    name: "push_today_pulse",
    label: "推送主动卡片",
    domain: "core",
    mode: "write",
    risk: "low",
    description: "推送一条高价值主动洞察卡片。",
    parameters: {
      type: "object",
      properties: {
        title: { type: "string" },
        body: { type: "string" },
        target_card: { type: "string" },
      },
      required: ["title", "body"],
      additionalProperties: false,
    },
  },
];

const TOOL_MAP = new Map(DOT_TOOLS.map((t) => [t.name, t]));

export async function runRawDotTool(userId: string, name: string, args: Record<string, unknown>): Promise<unknown> {
  switch (name) {
    case "get_profile_summary":
      return getMetaSelfProfileSummary(userId);
    case "search_metaself":
      return searchMetaSelf(userId, String(args.query ?? ""));
    case "list_chores":
      return listChores(userId, args as never);
    case "list_kitchen_entries":
      return listKitchenEntries(userId, args as never);
    case "list_city_events":
      return listCityEvents(userId, { limit: typeof args.limit === "number" ? args.limit : 15, ...args } as never);
    case "list_saved_places":
      return listSavedPlaces(userId, args as never);
    case "list_work_daily_logs":
      return listWorkDailyLogs(userId, args as never);
    case "get_finance_overview":
      return getFinanceOverview(userId);
    case "list_finance_ledger":
      return listFinanceLedger(userId, args as never);
    case "list_body_logs":
      return listBodyLogs(userId, args as never);
    case "list_mind_logs":
      return listMindLogs(userId, args as never);
    case "save_dot_memory":
      return createDotMemory(userId, {
        content: String(args.content ?? ""),
        category: typeof args.category === "string" ? args.category : "preference",
        source: "auto",
      });
    case "add_shopping_item":
      return addShoppingItem(userId, { name: String(args.name ?? "") });
    case "add_chore_log":
      return addChoreLog(userId, args as never);
    case "complete_chore":
      return completeChore(userId, args as never);
    case "upsert_work_daily_log":
      return upsertWorkDailyLog(userId, args as never);
    case "add_finance_entry":
      return addFinanceEntry(userId, { ...(args as Record<string, unknown>), type: "EXPENSE" } as never);
    case "add_mind_log": {
      const content = String(args.content ?? "").trim();
      const mood = typeof args.mood === "number" ? `情绪评分 ${args.mood}/5` : undefined;
      return addMindLog(userId, { emotion: mood, psyche: content } as never);
    }
    case "add_quote":
      return addQuote(userId, {
        category: "OTHER",
        text: String(args.content ?? args.text ?? ""),
        author: typeof args.author === "string" ? args.author : undefined,
      });
    case "create_city_event":
      return createCityEvent(userId, args as never);
    case "push_today_pulse":
      return pushTodayPulse(userId, args as never);
    default:
      throw new Error(`未知工具：${name}`);
  }
}

function summarizeApproval(spec: ToolSpec, args: Record<string, unknown>): { title: string; summary: string } {
  switch (spec.name) {
    case "add_shopping_item":
      return { title: `添加补货：${String(args.name ?? "")}`, summary: "将写入家庭补货清单" };
    case "add_chore_log":
      return { title: `新增家务：${String(args.text ?? "")}`, summary: `频率：${String(args.cadence ?? "WEEKLY")}` };
    case "complete_chore":
      return { title: "更新家务完成状态", summary: `编号 ${String(args.chore_id ?? "")}` };
    case "upsert_work_daily_log":
      return {
        title: `写入工作日报（${String(args.date_key ?? "今日")}）`,
        summary: String(args.content ?? "").slice(0, 120),
      };
    case "add_finance_entry":
      return {
        title: `记账：¥${String(args.amount_yuan ?? "")} · ${String(args.remark ?? "")}`,
        summary: `类型 ${String(args.type ?? "EXPENSE")}`,
      };
    case "add_mind_log":
      return { title: "记录心态日记", summary: String(args.content ?? "").slice(0, 120) };
    case "add_quote":
      return { title: "收藏名言", summary: String(args.content ?? "").slice(0, 120) };
    default:
      return { title: spec.label, summary: JSON.stringify(args).slice(0, 160) };
  }
}

function needsApproval(spec: ToolSpec, writePolicy: string): boolean {
  if (spec.mode === "read") return false;
  if (writePolicy === "high_risk_only") return spec.risk !== "low";
  return true;
}

export async function runDotAgentTurn(
  userId: string,
  input: { content: string; clientId?: string | null; skillId?: string | null; skillName?: string | null },
) {
  const content = input.content.trim();
  if (!content) throw new Error("消息不能为空");

  const profileRow = await ensureDotBootstrap(userId);
  const profile = serializeProfile(profileRow);

  // Idempotency for offline queued messages
  if (input.clientId) {
    const existing = await prisma.dotMessage.findFirst({
      where: { userId, clientId: input.clientId },
    });
    if (existing) {
      return getDotWorkspace(userId);
    }
  }

  await prisma.dotMessage.create({
    data: {
      userId,
      clientId: input.clientId ?? null,
      role: "user",
      kind: "chat",
      content: input.skillName ? `⚡ ${input.skillName}\n${content}` : content,
    },
  });

  const activity = await prisma.dotActivity.create({
    data: {
      userId,
      title: input.skillName ? `运行技能：${input.skillName}` : content.slice(0, 48),
      summary: "正在处理",
      status: "running",
      source: input.skillId ? "skill" : "builtin_llm",
      skillId: input.skillId ?? null,
    },
  });

  const settings = await getLlmSettings(userId);
  if (!settings) {
    await prisma.dotActivity.update({
      where: { id: activity.id },
      data: { status: "failed", summary: "未配置 DeepSeek 模型", finishedAt: new Date() },
    });
    await prisma.dotMessage.create({
      data: {
        userId,
        role: "assistant",
        kind: "chat",
        content: "尚未配置 DeepSeek 模型 Key。请先在设置中配置后即可与我实时对话；你仍可定制我的形象、管理记忆与技能，或通过外部 MCP 与我协同。",
        activityId: activity.id,
      },
    });
    return getDotWorkspace(userId);
  }

  const [memories, recentMessages] = await Promise.all([
    prisma.dotMemory.findMany({
      where: { userId, archived: false },
      orderBy: [{ pinned: "desc" }, { updatedAt: "desc" }],
      take: 20,
    }),
    prisma.dotMessage.findMany({
      where: { userId, kind: "chat" },
      orderBy: { createdAt: "desc" },
      take: 16,
    }),
  ]);

  const allowedSet = new Set([...profile.allowedDomains, "core"]);
  const activeTools = DOT_TOOLS.filter((t) => allowedSet.has(t.domain));
  const openAiTools = activeTools.map((t) => ({
    type: "function" as const,
    function: { name: t.name, description: t.description, parameters: t.parameters },
  }));

  const memoryBlock = memories.length
    ? memories.map((m) => `- [${m.category}] ${m.content}`).join("\n")
    : "暂无记忆。";

  const nowStr = new Date().toLocaleString("zh-CN", { timeZone: "Asia/Shanghai", hour12: false });
  const effectiveInstructions = profile.instructions.trim();
  const systemPrompt = [
    `你是 ${profile.name}（${profile.handle}），用户的常驻个人 AI 代理，类似 ChatGPT Dots，运行在 MetaSelf 个人生活系统中。`,
    `当前北京时间：${nowStr}。`,
    effectiveInstructions
      ? `沟通风格与自定义指令（最高优先级，必须严格遵守）：\n${effectiveInstructions}`
      : "沟通风格：极简、直奔结论、零客套。",
    `行为原则：涉及用户数据时优先调用工具查证，绝不编造；你没有删除任何数据的权限。`,
    `写入策略：${profile.writePolicy === "ask_every_write" ? "所有写入操作都会暂停并交由用户点批准后才执行" : "低风险写入可直接执行，中高风险写入需用户批准"}。`,
    `长期私密记忆：\n${memoryBlock}`,
  ]
    .filter(Boolean)
    .join("\n\n");

  const llmMessages: LlmMessage[] = [
    { role: "system", content: systemPrompt },
    ...recentMessages.reverse().map((m) => ({
      role: (m.role === "assistant" ? "assistant" : "user") as "user" | "assistant",
      content: m.content,
    })),
  ];

  const toolSteps: string[] = [];
  let lastTargetCard: string | null = null;
  let createdApproval = false;
  let finalReply = "";

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 90_000);

  try {
    for (let step = 0; step < 5; step++) {
      const llmStart = Date.now();
      const response = await fetch(`${settings.baseUrl}/chat/completions`, {
        method: "POST",
        signal: controller.signal,
        headers: {
          Authorization: `Bearer ${settings.apiKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          model: settings.model,
          messages: llmMessages,
          ...(settings.reasoningEffort === "auto" ? {} : { reasoning_effort: settings.reasoningEffort }),
          max_tokens: 1600,
          tools: openAiTools,
          tool_choice: "auto",
          stream: false,
        }),
      });

      if (!response.ok) {
        const errData = (await response.json().catch(() => ({}))) as { error?: { message?: string } };
        throw new Error(`模型请求失败（HTTP ${response.status}）：${errData.error?.message ?? "请稍后重试"}`);
      }

      const data = (await response.json()) as {
        choices?: Array<{
          message?: { content?: string | null; reasoning_content?: string | null; tool_calls?: ToolCall[] };
        }>;
        usage?: { prompt_tokens?: number; completion_tokens?: number; total_tokens?: number };
      };
      recordOpsEvent({
        userId,
        source: "llm",
        category: "inference",
        name: "llm.completion",
        module: "dots",
        success: true,
        durationMs: Date.now() - llmStart,
        props: {
          model: settings.model,
          step,
          promptTokens: data.usage?.prompt_tokens ?? 0,
          completionTokens: data.usage?.completion_tokens ?? 0,
          totalTokens: data.usage?.total_tokens ?? 0,
        },
      });
      const reply = data.choices?.[0]?.message;
      if (!reply) throw new Error("模型未返回有效内容");

      if (!reply.tool_calls?.length) {
        finalReply = (reply.content ?? "").trim() || "已完成。";
        break;
      }

      llmMessages.push({
        role: "assistant",
        content: reply.content ?? null,
        ...(reply.reasoning_content ? { reasoning_content: reply.reasoning_content } : {}),
        tool_calls: reply.tool_calls,
      });

      for (const call of reply.tool_calls) {
        const spec = TOOL_MAP.get(call.function.name);
        if (!spec || !allowedSet.has(spec.domain)) {
          llmMessages.push({
            role: "tool",
            tool_call_id: call.id,
            content: JSON.stringify({ error: "无权调用该工具或已被用户关闭" }),
          });
          continue;
        }

        let parsedArgs: Record<string, unknown> = {};
        try {
          parsedArgs = call.function.arguments ? (JSON.parse(call.function.arguments) as Record<string, unknown>) : {};
        } catch {
          parsedArgs = {};
        }

        toolSteps.push(spec.label);
        if (spec.targetCard) lastTargetCard = spec.targetCard;

        if (needsApproval(spec, profile.writePolicy)) {
          const { title, summary } = summarizeApproval(spec, parsedArgs);
          const approval = await prisma.dotApproval.create({
            data: {
              userId,
              title: title.slice(0, 120),
              summary,
              actionTool: spec.name,
              actionArgsJson: parsedArgs as Prisma.InputJsonValue,
              riskLevel: spec.risk,
              status: "pending",
              requestedBy: "builtin_llm",
            },
          });
          await prisma.dotMessage.create({
            data: {
              userId,
              role: "assistant",
              kind: "approval",
              content: title,
              approvalId: approval.id,
              targetCard: spec.targetCard ?? null,
            },
          });
          createdApproval = true;
          llmMessages.push({
            role: "tool",
            tool_call_id: call.id,
            content: JSON.stringify({
              status: "pending_approval",
              approval_id: approval.id,
              message: "已生成审批卡片等待用户批准，请告知用户点击批准后立即执行。",
            }),
          });
        } else {
          try {
            const result = await runRawDotTool(userId, spec.name, parsedArgs);
            llmMessages.push({
              role: "tool",
              tool_call_id: call.id,
              content: JSON.stringify(result).slice(0, 6000),
            });
          } catch (toolErr) {
            llmMessages.push({
              role: "tool",
              tool_call_id: call.id,
              content: JSON.stringify({ error: toolErr instanceof Error ? toolErr.message : "工具执行失败" }),
            });
          }
        }
      }
    }

    if (!finalReply) {
      finalReply = createdApproval ? "已准备好待执行操作，请在上方卡片点击批准。" : "已处理完成。";
    }

    const updatedActivity = await prisma.dotActivity.update({
      where: { id: activity.id },
      data: {
        status: createdApproval ? "waiting_approval" : "completed",
        summary: finalReply.slice(0, 300),
        targetCard: lastTargetCard,
        toolStepsJson: toolSteps as unknown as Prisma.InputJsonValue,
        finishedAt: createdApproval ? null : new Date(),
      },
    });

    await prisma.dotMessage.create({
      data: {
        userId,
        role: "assistant",
        kind: "chat",
        content: finalReply,
        targetCard: lastTargetCard,
        activityId: updatedActivity.id,
        toolStepsJson: toolSteps.length ? (toolSteps as unknown as Prisma.InputJsonValue) : Prisma.JsonNull,
      },
    });

    if (input.skillId) {
      await prisma.dotSkill.updateMany({
        where: { id: input.skillId, userId },
        data: { lastRunAt: new Date() },
      });
      recordOpsEvent({
        userId,
        source: "dots",
        category: "action",
        name: "dot.skill_run",
        module: "dots",
        props: { skillName: input.skillName ?? input.skillId },
      });
    }
    recordOpsEvent({
      userId,
      source: "dots",
      category: "action",
      name: "dot.turn",
      module: "dots",
      props: { toolCount: toolSteps.length, createdApproval },
    });

    return getDotWorkspace(userId);
  } catch (error) {
    const message = error instanceof Error ? error.message : "执行失败，请稍后重试。";
    await prisma.dotActivity.update({
      where: { id: activity.id },
      data: { status: "failed", summary: message, finishedAt: new Date() },
    });
    await prisma.dotMessage.create({
      data: {
        userId,
        role: "assistant",
        kind: "chat",
        content: `执行中断：${message}`,
        activityId: activity.id,
      },
    });
    return getDotWorkspace(userId);
  } finally {
    clearTimeout(timeout);
  }
}

export async function decideDotApproval(
  userId: string,
  approvalId: string,
  decision: "approve" | "reject",
  note?: string,
) {
  const approval = await prisma.dotApproval.findFirst({ where: { id: approvalId, userId } });
  if (!approval) return null;
  if (approval.status !== "pending") {
    return { approval: serializeApproval(approval), workspace: await getDotWorkspace(userId) };
  }

  if (decision === "reject") {
    const updated = await prisma.dotApproval.update({
      where: { id: approvalId },
      data: {
        status: "rejected",
        resultSummary: note?.trim() || "已拒绝",
        decidedAt: new Date(),
      },
    });
    await prisma.dotActivity.create({
      data: {
        userId,
        title: `已拒绝：${approval.title}`,
        summary: note?.trim() || "用户取消了该写入操作",
        status: "completed",
        source: approval.requestedBy,
        finishedAt: new Date(),
      },
    });
    return { approval: serializeApproval(updated), workspace: await getDotWorkspace(userId) };
  }

  // Approve -> execute tool if known, or mark approved for external MCP
  const args = (approval.actionArgsJson && typeof approval.actionArgsJson === "object"
    ? approval.actionArgsJson
    : {}) as Record<string, unknown>;

  let finalStatus: "executed" | "failed" | "approved" = "approved";
  let resultSummary = "已批准";

  if (
    (TOOL_MAP.has(approval.actionTool) || approval.actionTool === "create_city_event") &&
    approval.requestedBy === "builtin_llm"
  ) {
    try {
      await runRawDotTool(userId, approval.actionTool, args);
      finalStatus = "executed";
      resultSummary = "已执行完成";
    } catch (err) {
      finalStatus = "failed";
      resultSummary = err instanceof Error ? err.message : "执行失败";
    }
  } else {
    finalStatus = "approved";
    resultSummary = "已批准，等待外部 Agent 继续执行";
  }

  const updated = await prisma.dotApproval.update({
    where: { id: approvalId },
    data: {
      status: finalStatus,
      resultSummary,
      decidedAt: new Date(),
    },
  });

  const act = await prisma.dotActivity.create({
    data: {
      userId,
      title: `${finalStatus === "failed" ? "执行失败" : "已执行"}：${approval.title}`,
      summary: resultSummary,
      status: finalStatus === "failed" ? "failed" : "completed",
      source: approval.requestedBy,
      finishedAt: new Date(),
    },
  });

  await prisma.dotMessage.create({
    data: {
      userId,
      role: "assistant",
      kind: "activity",
      content: `${approval.title} · ${resultSummary}`,
      activityId: act.id,
    },
  });

  return {
    approval: serializeApproval(updated),
    activity: serializeActivity(act),
    workspace: await getDotWorkspace(userId),
  };
}
