import { buildContextMarkdown } from "@/lib/board/export-markdown";
import { webRoute } from "@/lib/web-route";

export const dynamic = "force-dynamic";

export const GET = webRoute(async (userId) => {
  const markdown = await buildContextMarkdown(userId);
  const filename = `metaself-context-${new Date().toISOString().slice(0, 10)}.md`;

  return new Response(markdown, {
    headers: {
      "Content-Type": "text/markdown; charset=utf-8",
      "Content-Disposition": `attachment; filename="${filename}"`,
    },
  });
});
