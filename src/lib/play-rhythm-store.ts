import { prisma } from "@/lib/db";
import type { PlayRhythmEntryDraft } from "@/lib/play-rhythm";

const fields = { id: true, category: true, title: true, content: true } as const;

export function readPlayRhythm(userId: string) {
  return prisma.playRhythmEntry.findMany({
    where: { userId },
    orderBy: [{ createdAt: "asc" }, { id: "asc" }],
    select: fields,
  });
}

export async function writePlayRhythm(userId: string, draft: PlayRhythmEntryDraft, id?: string) {
  if (!id) return prisma.playRhythmEntry.create({ data: { userId, ...draft }, select: fields });

  const updated = await prisma.playRhythmEntry.updateMany({
    where: { id, userId, category: draft.category },
    data: { title: draft.title, content: draft.content },
  });
  if (updated.count) return { id, ...draft };
  return null;
}
