import { requireMobileUser } from "@/lib/api-v1/auth";
import { playOutingFields, playOutingInput } from "@/lib/api-v1/play-restaurants";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

const listOutings = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  return prisma.playOuting.findMany({
    where: { userId },
    orderBy: [{ createdAt: "desc" }, { id: "desc" }],
    select: playOutingFields,
  });
});

export async function GET(request: Request) {
  const response = await listOutings(request);
  if (response.ok) response.headers.set("X-MetaSelf-Outing-Ranges", "1");
  return response;
}

export const POST = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  const parsed = playOutingInput.safeParse(await readJson(request));
  if (!parsed.success) throw new ApiError("INVALID_REQUEST");
  return prisma.playOuting.create({ data: { userId, ...parsed.data }, select: playOutingFields });
});
