import { prisma } from "@/lib/db";
import { getRelationPerson } from "@/lib/relation/people";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ownedRelationPerson, relationInput, relationProfileInput } from "@/lib/api-v1/relation-workspace";

type Context = { params: Promise<{ personId: string }> };

export const GET = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  const { personId } = await params;
  const person = await getRelationPerson(user.id, personId);
  if (!person) throw new ApiError("NOT_FOUND");
  return person;
});

export const PUT = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  const { personId } = await params;
  await ownedRelationPerson(user.id, personId);
  const { birthDate, kinds, ...profile } = await relationInput(request, relationProfileInput);
  await prisma.relationPerson.update({
    where: { id: personId, userId: user.id },
    data: { ...profile, birthDate: birthDate ? new Date(birthDate + "T00:00:00Z") : null,
      ...(kinds ? { kinds: { deleteMany: {}, create: Array.from(new Set(kinds), (kind) => ({ kind })) } } : {}),
    },
  });
  return getRelationPerson(user.id, personId);
});
