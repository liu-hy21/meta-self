import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";
import { parseDocumentToMarkdown } from "@/lib/work-asset-parser";
import { saveWorkAssetMarkdown, workAssetPath } from "@/lib/work-asset-store";

export const POST = apiRoute(
  async (request: Request, context: { params: Promise<{ id: string }> }) => {
    const user = await requireMobileUser(request);
    const { id } = await context.params;
    const row = await prisma.workAsset.findFirst({
      where: { id, userId: user.id },
      select: { id: true, originalName: true, storedName: true, sizeBytes: true, sha256: true, createdAt: true },
    });
    const sourceFile = row ? workAssetPath(row.storedName) : null;
    if (!row || !sourceFile) {
      throw new ApiError("NOT_FOUND");
    }

    const { markdown, parserEngine } = await parseDocumentToMarkdown(sourceFile, row.originalName);
    const meta = await saveWorkAssetMarkdown(row.storedName, markdown, parserEngine);

    return {
      asset: {
        id: row.id,
        originalName: row.originalName,
        sizeBytes: row.sizeBytes,
        sha256: row.sha256,
        createdAt: row.createdAt,
        parsedAt: meta.parsedAt,
        parserEngine: meta.parserEngine,
      },
      markdown,
      parsedAt: meta.parsedAt,
      parserEngine: meta.parserEngine,
    };
  },
);
