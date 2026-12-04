import { Prisma } from "@prisma/client";
import { randomUUID } from "node:crypto";
import { createReadStream } from "node:fs";
import { mkdir, readFile, stat, unlink, writeFile } from "node:fs/promises";
import path from "node:path";
import { Readable } from "node:stream";
import { prisma } from "@/lib/db";
import {
  workCredentialDir, workCredentialExt, workCredentialFile, workCredentialLimit, workCredentialMime,
} from "@/lib/work-credential";

export const workProfileFields = {
  companyName: true, department: true, role: true, joinedOn: true,
  proficient: true, learning: true, retired: true, studyHistory: true,
} as const;

const logFields = { id: true, writtenOn: true, occasion: true, outcome: true, nextChange: true } as const;
const credentialFields = { id: true, name: true, originalName: true, mime: true, sizeBytes: true, createdAt: true } as const;
type WorkProfileInput = Partial<Record<keyof typeof workProfileFields, string | null>>;
type WorkLogInput = { occasion: string | null; outcome: string | null; nextChange: string | null };

export async function readWorkWorkspace(userId: string) {
  const [profile, logs, credentials] = await Promise.all([
    prisma.workProfile.findUnique({ where: { userId }, select: workProfileFields }),
    prisma.workInfoLog.findMany({
      where: { userId }, orderBy: [{ writtenOn: "desc" }, { createdAt: "desc" }, { id: "desc" }],
      select: logFields,
    }),
    prisma.workCredential.findMany({
      where: { userId }, orderBy: [{ createdAt: "desc" }, { id: "desc" }], select: credentialFields,
    }),
  ]);
  return { profile, logs, credentials };
}

export function saveWorkProfile(userId: string, data: WorkProfileInput) {
  return prisma.workProfile.upsert({
    where: { userId }, create: { userId, ...data }, update: data, select: workProfileFields,
  });
}

export function appendWorkLog(userId: string, data: WorkLogInput) {
  return prisma.workInfoLog.create({ data: { userId, ...data }, select: logFields });
}

export async function saveWorkCredential(
  userId: string, name: string | null, file: FormDataEntryValue | null, photoId?: string,
) {
  if (!name || !(file instanceof File) || file.size === 0) return { error: "required" } as const;
  if (file.size > workCredentialLimit()) return { error: "size" } as const;
  const ext = workCredentialExt(file);
  if (!ext) return { error: "type" } as const;
  const mime = workCredentialMime(ext);
  if (photoId && !mime.startsWith("image/")) return { error: "type" } as const;

  const nameParts = Array.from(file.name);
  const originalName = nameParts.length <= 191 ? file.name : `${nameParts.slice(0, 190 - ext.length).join("")}.${ext}`;
  const title = name.slice(0, 120);
  const bytes = Buffer.from(await file.arrayBuffer());
  const metadata = { name: title, originalName, mime, sizeBytes: bytes.length };
  if (photoId) {
    const previous = await matchCredentialPhoto(photoId, userId, metadata, bytes);
    if (previous) return previous;
  }
  const storedName = `${randomUUID()}.${ext}`;
  const dir = workCredentialDir();
  const filename = path.join(dir, storedName);
  await mkdir(dir, { recursive: true, mode: 0o700 });
  try {
    await writeFile(filename, bytes, { flag: "wx", mode: 0o600, flush: true });
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code !== "EEXIST") await unlink(filename).catch(() => undefined);
    throw error;
  }
  try {
    const credential = await prisma.workCredential.create({
      select: credentialFields,
      data: { id: photoId, userId, storedName, ...metadata },
    });
    return { credential };
  } catch (error) {
    await unlink(filename).catch(() => undefined);
    if (photoId && error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002") {
      return await matchCredentialPhoto(photoId, userId, metadata, bytes) ?? { error: "conflict" } as const;
    }
    throw error;
  }
}

async function matchCredentialPhoto(
  id: string,
  userId: string,
  metadata: { name: string; originalName: string; mime: string; sizeBytes: number },
  bytes: Buffer,
) {
  const row = await prisma.workCredential.findUnique({
    where: { id },
    select: { ...credentialFields, userId: true, storedName: true },
  });
  if (!row) return null;
  const { userId: owner, storedName, ...credential } = row;
  if (owner !== userId || credential.name !== metadata.name || credential.originalName !== metadata.originalName ||
      credential.mime !== metadata.mime || credential.sizeBytes !== metadata.sizeBytes) {
    return { error: "conflict" } as const;
  }
  const filename = workCredentialFile(storedName);
  const original = filename ? await readFile(filename).catch(() => null) : null;
  return original?.equals(bytes) ? { credential } : { error: "conflict" } as const;
}

export async function workCredentialResponse(userId: string, id: string) {
  const row = await prisma.workCredential.findFirst({ where: { id, userId } });
  const filename = row ? workCredentialFile(row.storedName) : null;
  if (!row || !filename) return null;
  const file = await stat(filename).catch(() => null);
  if (!file?.isFile()) return null;
  const encoded = encodeURIComponent(row.originalName).replace(/'/g, "%27");
  return new Response(Readable.toWeb(createReadStream(filename)) as ReadableStream, {
    headers: {
      "Content-Type": row.mime,
      "Content-Length": String(file.size),
      "Content-Disposition": `attachment; filename*=UTF-8''${encoded}`,
      "X-Content-Type-Options": "nosniff",
    },
  });
}
