import { z } from "zod";
import { prisma } from "@/lib/db";
import { ensureBcPerson, getRelationPerson, listRelationPeople } from "@/lib/relation/people";
import { localOwnerEmail } from "@/lib/local-owner";
import { apiRoute } from "@/lib/api-v1/response";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { relationInput, nameField, relationKinds } from "@/lib/api-v1/relation-workspace";

const createInput = z.object({ name: nameField, kinds: z.array(z.enum(relationKinds)).min(1).max(4) });

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  if (user.email.toLowerCase() === localOwnerEmail) await ensureBcPerson(user.id);
  return (await listRelationPeople(user.id)).map(({ id, name, kinds, archive, latestInteraction }) => ({
    id, name, kinds, archive: archive ? { available: archive.available, analysisStatus: archive.analysisStatus } : null,
    latestInteraction,
  }));
});

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const { name, kinds } = await relationInput(request, createInput);
  const person = await prisma.relationPerson.create({
    data: { userId: user.id, name, kinds: { create: Array.from(new Set(kinds), (kind) => ({ kind })) } },
  });
  return getRelationPerson(user.id, person.id);
});
