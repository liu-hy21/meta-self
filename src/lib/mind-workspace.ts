import { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";

const profileFields = {
  emotionWords: true, emotionLevel: true, psycheNote: true, stressNote: true, updatedAt: true,
} as const;
const logFields = { id: true, writtenOn: true, emotion: true, psyche: true } as const;
const pageSize = 30;

type MindProfileUpdate = Partial<Pick<Prisma.MindProfileUncheckedCreateInput,
  "emotionWords" | "emotionLevel" | "psycheNote" | "stressNote">>;

export async function readMindWorkspace(userId: string, page: number) {
  const [profile, logs] = await Promise.all([
    prisma.mindProfile.findUnique({ where: { userId }, select: profileFields }),
    prisma.mindInfoLog.findMany({
      where: { userId }, orderBy: [{ writtenOn: "desc" }, { id: "desc" }],
      skip: (page - 1) * pageSize, take: pageSize + 1, select: logFields,
    }),
  ]);
  return { profile, logs: logs.slice(0, pageSize), page, hasMore: logs.length > pageSize };
}

export function saveMindProfile(userId: string, update: MindProfileUpdate) {
  return prisma.mindProfile.upsert({
    where: { userId }, create: { userId, ...update }, update, select: profileFields,
  });
}

export function addMindLog(userId: string, emotion: string | null, psyche: string | null) {
  return prisma.mindInfoLog.create({ data: { userId, emotion, psyche }, select: logFields });
}
