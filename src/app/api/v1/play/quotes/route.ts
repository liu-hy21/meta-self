import { requireMobileUser } from "@/lib/api-v1/auth";
import { playQuoteFields, playQuoteInput } from "@/lib/api-v1/play-quotes";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

const judgmentHeader = "X-MetaSelf-Quote-Judgment";
const ownProfile = 'application/json; profile="urn:metaself:play-quotes:v2"';

const listQuotes = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  // Older apps cannot decode the list if it contains an unfamiliar category.
  const includesOwn = request.headers.get("accept") === ownProfile;
  const includesJudgment = request.headers.get(judgmentHeader) === "1";
  const hiddenCategories = [
    ...includesOwn ? [] : ["OWN" as const],
    ...includesJudgment ? [] : ["JUDGMENT" as const],
  ];
  return prisma.playQuote.findMany({
    where: { userId: id, category: { notIn: hiddenCategories } },
    orderBy: [{ createdAt: "desc" }, { id: "desc" }],
    select: playQuoteFields,
  });
});

export async function GET(request: Request) {
  const response = await listQuotes(request);
  if (response.ok) {
    response.headers.set("X-MetaSelf-Quote-Summary-Day", "1");
    response.headers.set(judgmentHeader, "1");
    response.headers.set("X-MetaSelf-Quote-Editing", "1");
  }
  return response;
}

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const parsed = playQuoteInput.safeParse(await readJson(request));
  if (!parsed.success) throw new ApiError("INVALID_REQUEST");
  return prisma.playQuote.create({ data: { userId: id, ...parsed.data }, select: playQuoteFields });
});
