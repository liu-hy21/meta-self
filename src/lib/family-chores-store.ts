import type { ChoreCadence, ChoreLog } from "@prisma/client";
import { isWeeklyChoreDone } from "@/lib/chores";
import { startOfWeekMondayInTimezone } from "@/lib/dates";
import { prisma } from "@/lib/db";

type ChoreInput = { cadence: ChoreCadence; text: string };

export function listChores(userId: string, all = false) {
  return prisma.choreLog.findMany({
    where: { userId },
    orderBy: [{ doneOn: "desc" }, { createdAt: "desc" }, { id: "desc" }],
    take: all ? undefined : 80,
  });
}

export function choreView(chore: ChoreLog, now: Date = new Date()) {
  const { id, text, cadence, doneOn, completedAt } = chore;
  return {
    id, text, cadence, doneOn, completedAt,
    completedThisWeek: cadence === "WEEKLY" && isWeeklyChoreDone(completedAt, now),
  };
}

export async function readChoreWorkspace(userId: string) {
  const rows = await listChores(userId, true);
  const now = new Date();
  const weekStart = startOfWeekMondayInTimezone(now);
  const weekEndsAt = new Date(weekStart.getTime() + 7 * 24 * 60 * 60 * 1_000);
  return { items: rows.map((row) => choreView(row, now)), weekEndsAt };
}

export function addChore(userId: string, data: ChoreInput) {
  return prisma.choreLog.create({ data: { userId, ...data } });
}

export async function editChore(userId: string, id: string, data: ChoreInput) {
  const { count } = await prisma.choreLog.updateMany({ where: { id, userId }, data });
  return count ? prisma.choreLog.findFirst({ where: { id, userId } }) : null;
}

/** The web toggles the current state. Mobile requests an explicit state so network retries are safe. */
export function updateWeeklyCompletion(userId: string, id: string, completed?: boolean) {
  return prisma.$transaction(async (tx) => {
    await tx.$queryRaw`SELECT id FROM ChoreLog WHERE id = ${id} AND userId = ${userId} FOR UPDATE`;
    const record = await tx.choreLog.findFirst({ where: { id, userId, cadence: "WEEKLY" } });
    if (!record) return null;
    const now = new Date();
    const current = isWeeklyChoreDone(record.completedAt, now);
    const desired = completed ?? !current;
    if (desired === current) return choreView(record, now);
    const updated = await tx.choreLog.update({
      where: { id },
      data: { completedAt: desired ? now : null },
    });
    return choreView(updated, now);
  });
}
