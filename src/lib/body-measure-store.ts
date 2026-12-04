import { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";

const fields = {
  id: true, logDate: true, createdAt: true, weightKg: true, bodyFatPct: true,
  chestCm: true, waistCm: true, thighCm: true,
} as const;

export type BodyMeasureSummary = Prisma.BodyMeasureLogGetPayload<{ select: typeof fields }>;

type MeasureValues = Pick<Prisma.BodyMeasureLogUncheckedCreateInput, "weightKg" | "bodyFatPct" | "chestCm" | "waistCm" | "thighCm">;

export async function listRecentBodyMeasures(userId: string, all = false) {
  return prisma.bodyMeasureLog.findMany({
    where: { userId },
    orderBy: [{ logDate: "desc" }, { createdAt: "desc" }, { id: "desc" }],
    select: fields,
    take: all ? undefined : 30,
  });
}

export async function createBodyMeasure(userId: string, logDate: Date, input: MeasureValues, clientOperationId?: string) {
  return prisma.bodyMeasureLog.create({
    data: { userId, logDate, ...input, clientOperationId },
    select: fields,
  });
}

export async function recordMobileWeight(userId: string, logDate: Date, weightKg: number, clientOperationId: string) {
  try {
    return await createBodyMeasure(userId, logDate, { weightKg }, clientOperationId);
  } catch (error) {
    if (!(error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002")) throw error;
    const existing = await prisma.bodyMeasureLog.findUnique({
      where: { userId_clientOperationId: { userId, clientOperationId } },
      select: fields,
    });
    if (!existing) throw error;
    return existing.weightKg === weightKg && existing.logDate.getTime() === logDate.getTime() ? existing : null;
  }
}
