import { randomUUID } from "node:crypto";
import { open, readFile } from "node:fs/promises";
import { Readable } from "node:stream";
import { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";
import {
  isLiveVideo, liveStillKind, liveVideoSizeLimit, photoFile, photoKind, photoSizeLimit,
  readLivePhotoFiles, removeRelationPhotoFiles, writeRelationPhotoFiles,
  type LivePhotoUpload, type LiveStillKind,
} from "@/lib/relation/photo-storage";

const personFields = { id: true, name: true } as const;
const photoFields = { id: true, caption: true, createdAt: true, person: { select: personFields } } as const;
const photoWithFile = { ...photoFields, storedName: true } as const;
type PhotoSummary = Prisma.RelationPhotoGetPayload<{ select: typeof photoFields }> & { livePhoto?: LiveStillKind };

async function describePhoto({ storedName, ...photo }: Prisma.RelationPhotoGetPayload<{ select: typeof photoWithFile }>): Promise<PhotoSummary> {
  const { pair } = await readLivePhotoFiles(storedName);
  return pair ? { ...photo, livePhoto: pair.kind } : photo;
}

export async function listRecentRelationPhotos(userId: string) {
  const [people, photos] = await Promise.all([
    prisma.relationPerson.findMany({ where: { userId }, select: personFields, orderBy: [{ name: "asc" }, { id: "asc" }] }),
    prisma.relationPhoto.findMany({
      where: { person: { userId } },
      select: photoWithFile,
      orderBy: [{ createdAt: "desc" }, { id: "desc" }],
      take: 20,
    }),
  ]);
  return { people, photos: await Promise.all(photos.map(describePhoto)) };
}

export async function listRelationPersonPhotos(userId: string, personId: string) {
  const photos = await prisma.relationPhoto.findMany({
    where: { personId, person: { userId } },
    orderBy: [{ createdAt: "desc" }, { id: "desc" }],
    select: photoWithFile,
  });
  return Promise.all(photos.map(describePhoto));
}

export async function findOwnedRelationPhoto(userId: string, id: string) {
  return prisma.relationPhoto.findFirst({ where: { id, person: { userId } } });
}

export async function relationPhotoBytes(storedName: string, mime: string) {
  const bytes = await readFile(photoFile(storedName)).catch(() => null);
  if (!bytes) return null;
  return new Response(new Uint8Array(bytes), {
    headers: { "Content-Type": mime, "X-Content-Type-Options": "nosniff" },
  });
}

export async function relationLivePhotoBytes(storedName: string, resource: "live-still" | "live-video") {
  const { pair } = await readLivePhotoFiles(storedName);
  if (!pair) return null;
  const still = resource === "live-still";
  const mime = still ? (pair.kind === "heic" ? "image/heic" : "image/jpeg") : "video/quicktime";
  const handle = await open(still ? pair.still : pair.video, "r").catch(() => null);
  if (!handle) return null;
  try {
    const { size } = await handle.stat();
    return new Response(Readable.toWeb(handle.createReadStream()) as ReadableStream, {
      headers: { "Content-Type": mime, "Content-Length": String(size), "X-Content-Type-Options": "nosniff" },
    });
  } catch (error) {
    await handle.close();
    throw error;
  }
}

type LivePhotoFields = { still: FormDataEntryValue | null; video: FormDataEntryValue | null };

type PhotoWriteResult =
  | { ok: true; photo: PhotoSummary }
  | { ok: false; error: "PERSON_NOT_FOUND" | "INVALID_FILE" | "INVALID_KIND" | "INVALID_LIVE_PHOTO" | "OPERATION_CONFLICT" };

function isPhotoFile(field: FormDataEntryValue | null, sizeLimit: number): field is File {
  return field instanceof File && field.size > 0 && field.size <= sizeLimit;
}

async function fileMatches(filename: string, expected: Buffer) {
  const existing = await readFile(filename).catch(() => null);
  return existing?.equals(expected) === true;
}

export async function saveRelationPhoto(
  userId: string, personId: string, file: FormDataEntryValue | null, captionField: FormDataEntryValue | null,
  clientOperationId?: string, liveFields?: LivePhotoFields,
): Promise<PhotoWriteResult> {
  if (!await prisma.relationPerson.findFirst({ where: { id: personId, userId }, select: { id: true } })) {
    return { ok: false, error: "PERSON_NOT_FOUND" };
  }
  if (!isPhotoFile(file, photoSizeLimit)) {
    return { ok: false, error: "INVALID_FILE" };
  }
  const bytes = Buffer.from(await file.arrayBuffer());
  const kind = photoKind(bytes);
  if (!kind) return { ok: false, error: "INVALID_KIND" };
  const caption = typeof captionField === "string" ? captionField.trim().slice(0, 160) : "";

  let livePhoto: LivePhotoUpload | undefined;
  if (liveFields) {
    const { still, video } = liveFields;
    if (kind.mime !== "image/jpeg" || !isPhotoFile(still, photoSizeLimit) || !isPhotoFile(video, liveVideoSizeLimit)) {
      return { ok: false, error: "INVALID_LIVE_PHOTO" };
    }
    const [stillBytes, videoBytes] = await Promise.all([still.arrayBuffer(), video.arrayBuffer()]);
    const stillBuffer = Buffer.from(stillBytes);
    const videoBuffer = Buffer.from(videoBytes);
    const stillKind = liveStillKind(stillBuffer);
    if (!stillKind || !isLiveVideo(videoBuffer)) return { ok: false, error: "INVALID_LIVE_PHOTO" };
    livePhoto = { kind: stillKind, still: stillBuffer, video: videoBuffer };
  }

  const where = clientOperationId ? { personId_clientOperationId: { personId, clientOperationId } } : undefined;
  async function resolveReplay(): Promise<PhotoWriteResult | null> {
    if (!where) return null;
    const existing = await prisma.relationPhoto.findUnique({ where, select: photoWithFile });
    if (!existing) return null;
    const { storedName, ...photo } = existing;
    const conflict = { ok: false, error: "OPERATION_CONFLICT" } as const;
    if (photo.caption !== caption || !await fileMatches(photoFile(storedName), bytes)) return conflict;
    const { exists, pair } = await readLivePhotoFiles(storedName);
    if (!livePhoto) return exists ? conflict : { ok: true, photo };
    if (pair?.kind !== livePhoto.kind || !await fileMatches(pair.still, livePhoto.still) ||
        !await fileMatches(pair.video, livePhoto.video)) return conflict;
    return { ok: true, photo: { ...photo, livePhoto: pair.kind } };
  }

  const replay = await resolveReplay();
  if (replay) return replay;
  const storedName = `${randomUUID()}.${kind.ext}`;
  await writeRelationPhotoFiles(storedName, bytes, livePhoto);
  try {
    const photo = await prisma.relationPhoto.create({
      data: { personId, storedName, mime: kind.mime, caption, clientOperationId },
      select: photoFields,
    });
    return { ok: true, photo: livePhoto ? { ...photo, livePhoto: livePhoto.kind } : photo };
  } catch (error) {
    await removeRelationPhotoFiles(storedName);
    if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002") {
      const winner = await resolveReplay();
      if (winner) return winner;
    }
    throw error;
  }
}
