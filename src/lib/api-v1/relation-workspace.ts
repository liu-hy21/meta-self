import { z } from "zod";
import { ApiError, readJson } from "./response";
import { prisma } from "@/lib/db";

export const relationKinds = ["FRIEND", "ROMANCE", "FAMILY", "OTHER"] as const;
export const nameField = z.string().trim().min(1).max(191);
export const notesField = z.string().trim().max(12000);
export const idField = z.string().min(1).max(191);

export async function relationInput<T>(request: Request, schema: z.ZodType<T>): Promise<T> {
  const decoded = schema.safeParse(await readJson(request));
  if (!decoded.success) throw new ApiError("INVALID_REQUEST");
  return decoded.data;
}

export async function ownedRelationPerson(userId: string, personId: string) {
  if (!idField.safeParse(personId).success) throw new ApiError("INVALID_REQUEST");
  const person = await prisma.relationPerson.findFirst({ where: { id: personId, userId }, select: { id: true } });
  if (!person) throw new ApiError("NOT_FOUND");
  return person;
}

export const relationProfileInput = z.object({
  name: nameField,
  birthDate: z.iso.date().nullable(),
  zodiac: z.string().trim().max(191).nullable(),
  mbti: z.string().trim().max(191).nullable(),
  heightCm: z.number().finite().positive().nullable(),
  weightKg: z.number().finite().positive().nullable(),
  hometown: notesField.nullable(),
  familySituation: notesField.nullable(),
  undergraduate: notesField.nullable(),
  graduate: notesField.nullable(),
  major: notesField.nullable(),
  company: notesField.nullable(),
  jobTitle: notesField.nullable(),
  phone: z.string().trim().max(191).nullable().optional(),
  douyin: z.string().trim().max(191).nullable().optional(),
  xiaohongshu: z.string().trim().max(191).nullable().optional(),
  weibo: z.string().trim().max(191).nullable().optional(),
  note: notesField.nullable().optional(),
  kinds: z.array(z.enum(relationKinds)).min(1).max(4).optional(),
});
