import { requireMobileUser } from "@/lib/api-v1/auth";
import { playQuoteFields, playQuoteInput } from "@/lib/api-v1/play-quotes";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

export const PATCH = apiRoute(async (request, { params }: { params: Promise<{ id: string }> }) => {
  const { id: userId } = await requireMobileUser(request);
  const { id } = await params;
  const parsed = playQuoteInput.safeParse(await readJson(request));
  if (!parsed.success) throw new ApiError("INVALID_REQUEST");
  const { category, ...data } = parsed.data;
  const where = { id, userId, category };
  return prisma.$transaction(async (tx) => {
    if ((await tx.playQuote.updateMany({ where, data })).count === 0) throw new ApiError("NOT_FOUND");
    const quote = await tx.playQuote.findFirst({ where, select: playQuoteFields });
    if (!quote) throw new ApiError("NOT_FOUND");
    return quote;
  });
});
