import { askFinanceExpenseAgent, type ExpenseChatMessage, type ExpenseChatMode } from "@/lib/finance-expense-agent";

export async function financeExpenseChatResponse(userId: string, request: Request, invalid: () => Response) {
  let input: null | { year?: unknown; history?: unknown; mode?: unknown };
  try { input = await request.json(); } catch { return invalid(); }
  if (!input || typeof input !== "object") return invalid();
  const { year, history, mode } = input;
  if ((year !== null && (!Number.isInteger(year) || Number(year) < 1900 || Number(year) > 2200)) ||
    !["initial", "followup"].includes(mode as string) ||
    !Array.isArray(history) || !history.length || history.length > 16 || history.some((item: ExpenseChatMessage) =>
      !item || !["user", "assistant"].includes(item.role) || typeof item.content !== "string" || !item.content.trim() || item.content.length > 2000
    ) || history.at(-1)?.role !== "user") return invalid();

  const encoder = new TextEncoder();
  const stream = new ReadableStream<Uint8Array>({
    async start(controller) {
      const send = (event: object) => controller.enqueue(encoder.encode(`${JSON.stringify(event)}\n`));
      try {
        const reply = await askFinanceExpenseAgent(
          userId,
          year as number | null,
          history as ExpenseChatMessage[],
          (text) => send({ type: "delta", text }),
          mode as ExpenseChatMode,
        );
        send({ type: "done", toolSteps: reply.toolSteps });
      } catch (cause) {
        send({ type: "error", message: cause instanceof Error ? cause.message : "分析失败，请重试。" });
      } finally { controller.close(); }
    },
  });
  return new Response(stream, { headers: { "Content-Type": "application/x-ndjson; charset=utf-8" } });
}
