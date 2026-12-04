import { randomUUID } from "node:crypto";
import { createReadStream } from "node:fs";
import { mkdir, stat, unlink, writeFile } from "node:fs/promises";
import { Readable } from "node:stream";
import type { Prisma } from "@prisma/client";

import {
  bodyExamImageDir, bodyExamImageExt, bodyExamImageFile, bodyExamImageLimit,
  bodyExamImageMaxFiles, bodyExamImageMime,
} from "@/lib/body-exam-image";
import { listRecentBodyMeasures } from "@/lib/body-measure-store";
import { prisma } from "@/lib/db";
import { sleepDurationHours } from "@/lib/sleep-log";

const identityFields = { heightCm: true, birthDate: true, gender: true, bloodType: true } as const;
const dietFields = { proteinFoods: true, fatFoods: true, carbFoods: true, vitaminFoods: true } as const;
const examFields = {
  id: true, logDate: true,
  images: {
    orderBy: [{ createdAt: "asc" }, { id: "asc" }],
    select: { id: true, originalName: true, mime: true, sizeBytes: true },
  },
} satisfies Prisma.BodyExamLogSelect;

type IdentityWrite = { heightCm: number | null; birthDate: Date | null; gender: string | null; bloodType: string | null };
type DietWrite = { proteinFoods: string | null; fatFoods: string | null; carbFoods: string | null; vitaminFoods: string | null };
type VisitWrite = { hospital: string | null; department: string | null; note: string | null };

const day = (date: Date) => date.toISOString().slice(0, 10);

export async function loadBodyWorkspace(userId: string, all = false) {
  const [identity, diet, measures, sleep, exams, medical] = await Promise.all([
    prisma.bodyProfile.findUnique({ where: { userId }, select: identityFields }),
    prisma.bodyDiet.findUnique({ where: { userId }, select: dietFields }),
    listRecentBodyMeasures(userId, all),
    prisma.sleepLog.findMany({
      where: { userId },
      orderBy: [{ logDate: "desc" }, { createdAt: "desc" }, { id: "desc" }],
      take: all ? undefined : 30,
      select: { id: true, logDate: true, occurredAt: true, sleepStart: true, wakeTime: true, durationHours: true },
    }),
    prisma.bodyExamLog.findMany({
      where: { userId }, orderBy: [{ logDate: "desc" }, { createdAt: "desc" }, { id: "desc" }], take: all ? undefined : 30, select: examFields,
    }),
    prisma.medicalVisitLog.findMany({
      where: { userId }, orderBy: [{ visitedOn: "desc" }, { createdAt: "desc" }, { id: "desc" }], take: all ? undefined : 30,
      select: { id: true, visitedOn: true, hospital: true, department: true, note: true },
    }),
  ]);
  return {
    identity: identity && { ...identity, birthDate: identity.birthDate ? day(identity.birthDate) : null },
    diet,
    measures: measures.map((item) => ({ ...item, logDate: day(item.logDate) })),
    sleep: sleep.map(({ occurredAt, ...item }) => ({ ...item, logDate: day(item.logDate ?? occurredAt) })),
    exams: exams.map(examView),
    medical: medical.map((item) => ({ ...item, visitedOn: day(item.visitedOn) })),
  };
}

function examView<T extends { logDate: Date }>(exam: T) {
  return { ...exam, logDate: day(exam.logDate) };
}

export async function saveBodyIdentity(userId: string, data: IdentityWrite) {
  await prisma.bodyProfile.upsert({ where: { userId }, create: { userId, ...data }, update: data });
}

export async function saveBodyDiet(userId: string, data: DietWrite) {
  await prisma.bodyDiet.upsert({ where: { userId }, create: { userId, ...data }, update: data });
}

export async function saveBodyVisit(userId: string, date: Date, data: VisitWrite) {
  if (!data.note && !data.hospital && !data.department) return false;
  await prisma.medicalVisitLog.create({ data: { userId, visitedOn: date, ...data } });
  return true;
}

export async function saveBodySleep(userId: string, date: Date, sleepStart: string, wakeTime: string) {
  const durationHours = sleepDurationHours(sleepStart, wakeTime);
  if (durationHours <= 0) return false;
  await prisma.sleepLog.create({
    data: { userId, logDate: date, sleepStart, wakeTime, occurredAt: new Date(), durationHours, note: null },
  });
  return true;
}

export async function saveBodyExamReport(userId: string, logDate: Date, files: File[]) {
  if (!files.length || files.length > bodyExamImageMaxFiles()) return null;
  const prepared = [];
  for (const file of files) {
    const ext = bodyExamImageExt(file);
    if (!ext || !file.size || file.size > bodyExamImageLimit()) return null;
    prepared.push({
      file, storedName: `${randomUUID()}.${ext}`, mime: bodyExamImageMime(ext),
      originalName: file.name.slice(0, 255), sizeBytes: file.size,
    });
  }

  await mkdir(bodyExamImageDir(), { recursive: true });
  const written: string[] = [];
  try {
    for (const item of prepared) {
      const filename = bodyExamImageFile(item.storedName)!;
      written.push(filename);
      await writeFile(filename, Buffer.from(await item.file.arrayBuffer()));
    }
    const record = await prisma.bodyExamLog.create({
      data: {
        userId,
        logDate,
        images: { create: prepared.map(({ storedName, mime, originalName, sizeBytes }) => ({
          storedName, mime, originalName, sizeBytes,
        })) },
      },
      select: examFields,
    });
    return examView(record);
  } catch (error) {
    await Promise.allSettled(written.map((filename) => unlink(filename)));
    throw error;
  }
}

export async function ownedBodyExamImage(userId: string, id: string) {
  const row = await prisma.bodyExamLogImage.findFirst({ where: { id, examLog: { userId } } });
  const filename = row && bodyExamImageFile(row.storedName);
  if (!row || !filename) return null;
  const info = await stat(filename).catch(() => null);
  if (!info?.isFile()) return null;
  const encoded = encodeURIComponent(row.originalName).replace(/'/g, "%27");
  return new Response(Readable.toWeb(createReadStream(filename)) as ReadableStream, {
    headers: {
      "Content-Type": row.mime,
      "Content-Length": String(info.size),
      "Content-Disposition": `inline; filename*=UTF-8''${encoded}`,
      "X-Content-Type-Options": "nosniff",
    },
  });
}
