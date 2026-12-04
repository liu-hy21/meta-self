import { webRoute } from "@/lib/web-route";
import { financeExpenseChatResponse } from "@/lib/finance-expense-stream";

export const POST = webRoute((userId, request: Request) =>
  financeExpenseChatResponse(userId, request, () => Response.json({ error: "对话内容无效。" }, { status: 400 })),
);
