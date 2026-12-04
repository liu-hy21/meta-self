import { Prisma } from "@prisma/client";
import { createHash, randomUUID } from "node:crypto";
import { createReadStream } from "node:fs";
import { mkdir, stat, unlink, writeFile } from "node:fs/promises";
import path from "node:path";
import { Readable } from "node:stream";
import { ApiError } from "@/lib/api-v1/response";
import { bodyExamImageExt, bodyExamImageLimit, bodyExamImageMaxFiles, bodyExamImageMime } from "@/lib/body-exam-image";
import { prisma } from "@/lib/db";

export const reimbursementKinds = ["INVOICE", "MEDICAL_RECORD", "EXPENSE_LIST"] as const;
export const reimbursementByteLimit = 75 * 1024 * 1024;
type Material = (typeof reimbursementKinds)[number];
type Upload = { kind: Material; file: File };
const directory = () => path.join(process.cwd(), "storage", "body-reimbursements");
const fields = {
  id: true, day: true, createdAt: true,
  images: {
    orderBy: { position: "asc" },
    select: { id: true, kind: true, mime: true, sizeBytes: true, sha256: true },
  },
} satisfies Prisma.BodyReimbursementSelect;
type Record = Prisma.BodyReimbursementGetPayload<{ select: typeof fields }>;

function view(row: Record) {
  return { ...row, day: row.day.toISOString().slice(0, 10) };
}

export async function readReimbursements(userId: string) {
  const rows = await prisma.bodyReimbursement.findMany({
    where: { userId }, select: fields,
    orderBy: [{ day: "desc" }, { createdAt: "desc" }, { id: "desc" }],
  });
  return rows.map(view);
}

export async function addReimbursement(userId: string, id: string, day: string, uploads: Upload[]) {
  if (!uploads.length || uploads.length > bodyExamImageMaxFiles() ||
      uploads.reduce((size, { file }) => size + file.size, 0) > reimbursementByteLimit) {
    throw new ApiError("INVALID_REQUEST");
  }
  const prepared = [];
  for (const [position, { kind, file }] of uploads.entries()) {
    const ext = bodyExamImageExt(file);
    if (!ext || !file.size || file.size > bodyExamImageLimit()) throw new ApiError("INVALID_REQUEST");
    const bytes = Buffer.from(await file.arrayBuffer());
    prepared.push({
      bytes, kind, position, id: `${id}-${position}`, mime: bodyExamImageMime(ext),
      sizeBytes: bytes.length, sha256: createHash("sha256").update(bytes).digest("hex"),
      storedName: `${randomUUID()}.${ext}`,
    });
  }
  const fingerprint = createHash("sha256").update(JSON.stringify([
    day, prepared.map(({ kind, mime, sha256 }) => [kind, mime, sha256]),
  ])).digest("hex");

  async function matchingRecord() {
    const row = await prisma.bodyReimbursement.findUnique({
      where: { id }, select: { ...fields, userId: true, fingerprint: true },
    });
    if (!row) return null;
    const { userId: owner, fingerprint: previous, ...record } = row;
    if (owner !== userId || previous !== fingerprint) throw new ApiError("OPERATION_CONFLICT");
    return view(record);
  }

  const existing = await matchingRecord();
  if (existing) return existing;
  const folder = directory();
  await mkdir(folder, { recursive: true, mode: 0o700 });
  const written: string[] = [];
  try {
    for (const { bytes, storedName } of prepared) {
      const target = path.join(folder, storedName);
      try {
        await writeFile(target, bytes, { flag: "wx", mode: 0o600, flush: true });
      } catch (error) {
        if ((error as NodeJS.ErrnoException).code !== "EEXIST") await unlink(target).catch(() => undefined);
        throw error;
      }
      written.push(target);
    }
    const row = await prisma.bodyReimbursement.create({
      data: {
        id, userId, day: new Date(day + "T00:00:00Z"), fingerprint,
        images: { create: prepared.map(({ bytes: _bytes, ...image }) => image) },
      },
      select: fields,
    });
    return view(row);
  } catch (error) {
    await Promise.allSettled(written.map((file) => unlink(file)));
    if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002") {
      const saved = await matchingRecord();
      if (saved) return saved;
    }
    throw error;
  }
}

export async function reimbursementImage(userId: string, id: string) {
  const row = await prisma.bodyReimbursementImage.findFirst({ where: { id, reimbursement: { userId } } });
  if (!row || !/^[0-9a-f-]{36}\.[a-z]+$/.test(row.storedName)) return null;
  const filename = path.join(directory(), row.storedName);
  const file = await stat(filename).catch(() => null);
  if (!file?.isFile() || file.size !== row.sizeBytes) return null;
  return new Response(Readable.toWeb(createReadStream(filename)) as ReadableStream, {
    headers: { "Content-Type": row.mime, "Content-Length": String(file.size), "X-Content-Type-Options": "nosniff" },
  });
}
