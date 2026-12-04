import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { buildContextMarkdown } from "@/lib/board/export-markdown";

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const filename = `metaself-context-${new Date().toISOString().slice(0, 10)}.md`;
  return new Response(await buildContextMarkdown(id), {
    headers: {
      "Content-Type": "text/markdown; charset=utf-8",
      "Content-Disposition": `attachment; filename="${filename}"`,
    },
  });
});
