import { requireMobileUser } from "@/lib/api-v1/auth";
import { playQuoteInput } from "@/lib/api-v1/play-quotes";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

const fields = { id: true, category: true, text: true, author: true, createdAt: true } as const;

export const GET = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  return prisma.playQuote.findMany({
    where: { userId: id },
    orderBy: [{ createdAt: "desc" }, { id: "desc" }],
    select: fields,
  });
});

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const parsed = playQuoteInput.safeParse(await readJson(request));
  if (!parsed.success) throw new ApiError("INVALID_REQUEST");
  return prisma.playQuote.create({ data: { userId: id, ...parsed.data }, select: fields });
});
