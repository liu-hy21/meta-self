import { z } from "zod";
import { prisma } from "@/lib/db";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { nameField, notesField, relationInput } from "@/lib/api-v1/relation-workspace";

const select = { id: true, person: true, happened: true, feeling: true, writtenOn: true } as const;

export const GET = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  return prisma.relationInfoLog.findMany({ where: { userId }, orderBy: [{ writtenOn: "desc" }, { id: "desc" }], take: 100, select });
});

export const POST = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  const input = await relationInput(request, z.object({
    person: nameField.optional(), happened: notesField.optional(), feeling: z.number().int().min(1).max(5).optional(),
  }));
  if (!input.person && !input.happened && input.feeling == null) throw new ApiError("INVALID_REQUEST");
  return prisma.relationInfoLog.create({ data: { userId, ...input }, select });
});
