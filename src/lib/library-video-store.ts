import { randomUUID } from "node:crypto";
import { createReadStream, createWriteStream } from "node:fs";
import { mkdir, stat, unlink } from "node:fs/promises";
import { Readable, Transform } from "node:stream";
import { pipeline } from "node:stream/promises";
import type { ReadableStream as NodeReadableStream } from "node:stream/web";

import { prisma } from "@/lib/db";
import {
  LIBRARY_VIDEO_CATEGORIES, isLibraryVideoCategory, libraryVideoCategory,
  libraryVideoDir, libraryVideoFile, libraryVideoLimit, libraryVideoMime, libraryVideoTitle,
} from "@/lib/library-video";

const videoPageSize = 10;
const videoFields = { id: true, title: true, category: true, mime: true, sizeBytes: true, createdAt: true } as const;
type VideoMetadata = { id: string; title: string; category: string; mime: string; sizeBytes: number; createdAt: Date };

function videoSummary(video: VideoMetadata) {
  return { ...video, title: libraryVideoTitle(video.title), category: libraryVideoCategory(video.title, video.category) };
}

export async function listLibraryVideos(userId: string, requestedPage: number, id?: string) {
  const videos = (await prisma.libraryVideo.findMany({
    where: { userId },
    orderBy: [{ createdAt: "desc" }, { id: "desc" }],
    select: videoFields,
  })).map(videoSummary).sort((left, right) =>
    LIBRARY_VIDEO_CATEGORIES.indexOf(left.category) - LIBRARY_VIDEO_CATEGORIES.indexOf(right.category));
  const total = videos.length;
  const totalPages = Math.max(1, Math.ceil(total / videoPageSize));
  const page = Math.min(Math.max(1, requestedPage), totalPages);
  const items = videos.slice((page - 1) * videoPageSize, page * videoPageSize);
  const selected = (id && videos.find((video) => video.id === id)) || items[0] || null;
  return { videos: items, selected, page, totalPages, total };
}

export async function getLibraryVideo(userId: string, id: string) {
  const video = await prisma.libraryVideo.findFirst({ where: { id, userId }, select: videoFields });
  return video ? videoSummary(video) : null;
}

export class VideoUploadError extends Error {
  constructor(readonly code: "file" | "size" | "type" | "category") {
    super(code);
  }
}

export async function createLibraryVideo(userId: string, input: {
  filename: string; title: string; category: string; body: ReadableStream<Uint8Array> | null; size?: number;
}) {
  if (!input.body || input.size === 0) throw new VideoUploadError("file");
  if (input.size !== undefined && input.size > libraryVideoLimit()) throw new VideoUploadError("size");
  const kind = libraryVideoMime(input.filename);
  if (!kind) throw new VideoUploadError("type");
  if (!isLibraryVideoCategory(input.category)) throw new VideoUploadError("category");

  const filename = input.filename.split(/[\\/]/).at(-1) ?? "";
  const title = (input.title.trim() || filename.replace(/\.[^.]+$/, "")).slice(0, 80);
  const storedName = `${randomUUID()}.${kind.ext}`;
  const fullPath = libraryVideoFile(storedName)!;
  let sizeBytes = 0;
  const limiter = new Transform({
    transform(chunk: Buffer, _encoding, callback) {
      sizeBytes += chunk.length;
      if (sizeBytes > libraryVideoLimit()) callback(new VideoUploadError("size"));
      else callback(null, chunk);
    },
  });
  await mkdir(libraryVideoDir(), { recursive: true });
  // "wx" keeps a failed open from overwriting an existing video.
  const output = createWriteStream(fullPath, { flags: "wx" });
  let opened = false;
  output.once("open", () => { opened = true; });
  try {
    await pipeline(Readable.fromWeb(input.body as NodeReadableStream<Uint8Array>), limiter, output);
    if (!sizeBytes) throw new VideoUploadError("file");
    const created = await prisma.libraryVideo.create({
      data: { userId, title, category: input.category, storedName, mime: kind.mime, sizeBytes },
      select: videoFields,
    });
    return videoSummary(created);
  } catch (error) {
    if (opened) await unlink(fullPath).catch(() => undefined);
    throw error;
  }
}

export async function updateLibraryVideo(userId: string, id: string, title: string, category: string) {
  const trimmedTitle = title.trim().slice(0, 80);
  if (!trimmedTitle || !isLibraryVideoCategory(category)) return { status: "invalid" as const };

  return prisma.$transaction(async (tx) => {
    const updated = await tx.libraryVideo.updateMany({ where: { id, userId }, data: { title: trimmedTitle, category } });
    if (!updated.count) return { status: "missing" as const };
    const video = await tx.libraryVideo.findUniqueOrThrow({ where: { id }, select: videoFields });
    return { status: "updated" as const, video: videoSummary(video) };
  });
}

function parseVideoRange(range: string, total: number) {
  const match = /^bytes=(\d*)-(\d*)$/.exec(range);
  if (!match || (!match[1] && !match[2]) || total === 0) return null;

  if (!match[1]) {
    const suffix = Number(match[2]);
    return Number.isSafeInteger(suffix) && suffix > 0
      ? { start: Math.max(0, total - suffix), end: total - 1 }
      : null;
  }
  const start = Number(match[1]);
  const end = match[2] ? Number(match[2]) : total - 1;
  if (!Number.isSafeInteger(start) || !Number.isSafeInteger(end) || start >= total || start > end) return null;
  return { start, end: Math.min(end, total - 1) };
}

export async function libraryVideoResponse(userId: string, id: string, range: string | null) {
  const video = await prisma.libraryVideo.findFirst({ where: { id, userId }, select: { storedName: true, mime: true } });
  const file = video && libraryVideoFile(video.storedName);
  if (!video || !file) return null;
  const info = await stat(file).catch(() => null);
  if (!info?.isFile()) return null;

  const total = info.size;
  const headers = {
    "Content-Type": video.mime,
    "Accept-Ranges": "bytes",
    "X-Content-Type-Options": "nosniff",
  };
  if (!range) {
    return new Response(Readable.toWeb(createReadStream(file)) as ReadableStream, {
      headers: { ...headers, "Content-Length": String(total) },
    });
  }

  const bounds = parseVideoRange(range, total);
  if (!bounds) return new Response(null, { status: 416, headers: { ...headers, "Content-Range": `bytes */${total}` } });
  const { start, end } = bounds;
  return new Response(Readable.toWeb(createReadStream(file, bounds)) as ReadableStream, {
    status: 206,
    headers: { ...headers, "Content-Length": String(end - start + 1), "Content-Range": `bytes ${start}-${end}/${total}` },
  });
}
