import { prisma } from "@/lib/db";
import {
  buildFinanceExpenseFollowupSystemPrompt,
  buildFinanceExpenseSystemPrompt,
} from "@/lib/finance-expense-prompt";
import { getLlmSettings } from "@/lib/llm-config";

export type ExpenseChatMessage = { role: "user" | "assistant"; content: string };
export type ExpenseAgentReply = { content: string; model: string; toolSteps: string[] };
export type ExpenseChatMode = "initial" | "followup";

const labels: Record<string, string> = {
  TRAVEL: "旅游", ITEM: "物件", OUTFIT: "穿搭", DATE: "约会", MEDICAL: "医疗", DAILY: "基本日常",
};

const tool = {
  type: "function",
  function: {
    name: "read_large_expenses",
    description: "读取当前选定年份的历史大额消费记录与类型金额分布。只能访问历史大额消费。",
    parameters: { type: "object", properties: {}, additionalProperties: false },
  },
};

async function readLargeExpenses(userId: string, year: number | null) {
  const expenses = await prisma.financeLargeExpense.findMany({
    where: { userId, ...(year == null ? {} : { occurredOn: { gte: new Date(Date.UTC(year, 0, 1)), lt: new Date(Date.UTC(year + 1, 0, 1)) } }) },
    orderBy: [{ occurredOn: "desc" }, { createdAt: "desc" }],
    select: { title: true, amountMinor: true, occurredOn: true, type: true },
  });
  const totalMinor = expenses.reduce((sum, item) => sum + item.amountMinor, 0);
  const byType = Object.entries(labels).map(([type, label]) => {
    const matching = expenses.filter((item) => item.type === type);
    const amountMinor = matching.reduce((sum, item) => sum + item.amountMinor, 0);
    return { label, count: matching.length, amountMinor, sharePercent: totalMinor ? Number((amountMinor / totalMinor * 100).toFixed(1)) : 0 };
  }).filter((item) => item.count);
  return JSON.stringify({ scope: year == null ? "全部年份" : `${year}年`, count: expenses.length, totalMinor, byType,
    expenses: expenses.map((item) => ({ title: item.title, type: labels[item.type], amountMinor: item.amountMinor, date: item.occurredOn.toISOString().slice(0, 10) })) });
}

type ToolCall = { id: string; type: "function"; function: { name: string; arguments: string } };
type AgentMessage = { role: "system" | "user" | "assistant" | "tool"; content: string | null; reasoning_content?: string; tool_calls?: ToolCall[]; tool_call_id?: string };

export async function askFinanceExpenseAgent(
  userId: string,
  year: number | null,
  history: ExpenseChatMessage[],
  onDelta?: (text: string) => void,
  mode: ExpenseChatMode = "initial",
): Promise<ExpenseAgentReply> {
  const settings = await getLlmSettings(userId);
  if (!settings) throw new Error("请先在左下角设置中配置 DeepSeek 模型。");
  const initial = mode === "initial";
  const messages: AgentMessage[] = [
    { role: "system", content: initial ? buildFinanceExpenseSystemPrompt(year) : buildFinanceExpenseFollowupSystemPrompt() },
    ...history.map((item) => ({ role: item.role, content: item.content })),
  ];
  const toolSteps: string[] = [];
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 90_000);
  try {
    for (let step = 0; step < (initial ? 4 : 1); step++) {
      const effort = initial && step === 0 ? "none" : settings.reasoningEffort;
      const stream = Boolean(onDelta) && (!initial || step > 0);
      const response = await fetch(`${settings.baseUrl}/chat/completions`, {
        method: "POST", signal: controller.signal,
        headers: { Authorization: `Bearer ${settings.apiKey}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          model: settings.model,
          messages,
          ...(effort === "auto" ? {} : { reasoning_effort: effort }),
          max_tokens: 1800,
          ...(initial ? { tools: [tool], tool_choice: step === 0 ? "required" : "auto" } : {}),
          stream,
        }),
      });
      if (!response.ok) {
        const data = await response.json().catch(() => ({})) as { error?: { message?: string } };
        throw new Error(`模型请求失败（HTTP ${response.status}）：${data.error?.message ?? "请稍后重试。"}`);
      }
      let reply: { content?: string | null; reasoning_content?: string | null; tool_calls?: ToolCall[] } | undefined;
      if (stream && onDelta) {
        if (!response.body) throw new Error("模型没有返回流式内容。");
        const reader = response.body.getReader();
        const decoder = new TextDecoder();
        const calls: ToolCall[] = [];
        let content = "";
        let reasoning = "";
        let buffer = "";
        const consume = (line: string) => {
          if (!line.startsWith("data: ") || line === "data: [DONE]") return;
          const chunk = JSON.parse(line.slice(6)) as { choices?: Array<{ delta?: { content?: string; reasoning_content?: string; tool_calls?: Array<{ index: number; id?: string; type?: "function"; function?: { name?: string; arguments?: string } }> } }> };
          const delta = chunk.choices?.[0]?.delta;
          if (delta?.content) { content += delta.content; onDelta(delta.content); }
          if (delta?.reasoning_content) reasoning += delta.reasoning_content;
          for (const call of delta?.tool_calls ?? []) {
            const current = calls[call.index] ?? { id: "", type: "function" as const, function: { name: "", arguments: "" } };
            current.id += call.id ?? "";
            current.function.name += call.function?.name ?? "";
            current.function.arguments += call.function?.arguments ?? "";
            calls[call.index] = current;
          }
        };
        while (true) {
          const { done, value } = await reader.read();
          if (done) break;
          buffer += decoder.decode(value, { stream: true });
          const lines = buffer.split(/\r?\n/);
          buffer = lines.pop() ?? "";
          for (const line of lines) consume(line);
        }
        buffer += decoder.decode();
        if (buffer) consume(buffer);
        reply = { content, reasoning_content: reasoning, tool_calls: calls.length ? calls : undefined };
      } else {
        const data = await response.json() as { choices?: Array<{ message?: typeof reply }> };
        reply = data.choices?.[0]?.message;
      }
      if (!reply) throw new Error("模型没有返回可用内容。");
      if (!reply.tool_calls?.length) {
        if (initial && !toolSteps.length) throw new Error("模型未读取消费数据，请检查模型是否支持工具调用。");
        if (!reply.content?.trim()) throw new Error("模型没有返回可用内容。");
        return { content: reply.content.trim(), model: settings.model, toolSteps };
      }
      if (!initial) throw new Error("后续对话不允许重新读取消费数据。");
      messages.push({ role: "assistant", content: reply.content ?? null, reasoning_content: reply.reasoning_content ?? "", tool_calls: reply.tool_calls });
      for (const call of reply.tool_calls) {
        if (call.function.name !== "read_large_expenses") throw new Error("模型请求了未授权工具。");
        toolSteps.push("读取历史大额消费");
        messages.push({ role: "tool", tool_call_id: call.id, content: await readLargeExpenses(userId, year) });
      }
    }
    throw new Error("分析步骤过多，请缩小问题范围后重试。");
  } finally {
    clearTimeout(timeout);
  }
}
