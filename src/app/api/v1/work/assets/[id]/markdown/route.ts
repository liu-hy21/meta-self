import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";
import { readWorkAssetMarkdown, readWorkAssetMarkdownMeta } from "@/lib/work-asset-store";

export const GET = apiRoute(
  async (request: Request, context: { params: Promise<{ id: string }> }) => {
    const user = await requireMobileUser(request);
    const { id } = await context.params;
    const row = await prisma.workAsset.findFirst({
      where: { id, userId: user.id },
      select: { storedName: true, originalName: true },
    });
    if (!row) {
      throw new ApiError("NOT_FOUND");
    }
    const [markdown, meta] = await Promise.all([
      readWorkAssetMarkdown(row.storedName),
      readWorkAssetMarkdownMeta(row.storedName),
    ]);
    if (markdown === null || !meta) {
      throw new ApiError("NOT_FOUND");
    }
    return {
      markdown,
      parsedAt: meta.parsedAt,
      parserEngine: meta.parserEngine,
    };
  },
);
