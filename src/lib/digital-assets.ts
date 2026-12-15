import { createHash, randomUUID } from "node:crypto";
import { createReadStream, createWriteStream } from "node:fs";
import { mkdir, open, readdir, readFile, rename, rm, stat, writeFile } from "node:fs/promises";
import path from "node:path";
import { Readable } from "node:stream";
import { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";

export const digitalAssetSizeLimit = 500 * 1024 * 1024; // 500 MB
export const digitalAssetChunkLimit = 24 * 1024 * 1024; // 24 MB per chunk (well below Cloudflare's 100 MB cap)

const storageDir = path.join(process.cwd(), "storage", "digital-assets");
const chunksRoot = path.join(storageDir, ".chunks");

const assetSelect = {
  id: true,
  originalName: true,
  sizeBytes: true,
  sha256: true,
  createdAt: true,
} as const;

export type DigitalAssetSummary = Prisma.DigitalAssetGetPayload<{ select: typeof assetSelect }>;

interface ChunkUploadMeta {
  uploadId: string;
  userId: string;
  operationId: string;
  originalName: string;
  totalBytes: number;
  sha256: string;
  createdAt: string;
}

export function sanitizeDigitalAssetName(raw: string): string | null {
  const trimmed = raw.trim().replace(/[\u0000-\u001f/\\:]/g, "_");
  if (!trimmed || trimmed === "." || trimmed === ".." || Buffer.byteLength(trimmed, "utf8") > 190) {
    return null;
  }
  return trimmed;
}

function storedFilePath(storedName: string): string {
  return path.join(storageDir, path.basename(storedName));
}

function uploadSessionDir(uploadId: string): string {
  const safe = uploadId.replace(/[^a-zA-Z0-9-]/g, "");
  return path.join(chunksRoot, safe);
}

export async function listDigitalAssets(userId: string): Promise<DigitalAssetSummary[]> {
  return prisma.digitalAsset.findMany({
    where: { userId },
    select: assetSelect,
    orderBy: [{ createdAt: "desc" }, { id: "desc" }],
  });
}

export async function saveDigitalAssetDirect(
  userId: string,
  operationId: string,
  originalName: string,
  bytes: Buffer,
): Promise<{ ok: true; asset: DigitalAssetSummary } | { ok: false; error: "INVALID" | "CONFLICT" }> {
  const safeName = sanitizeDigitalAssetName(originalName);
  if (!safeName || bytes.length === 0 || bytes.length > digitalAssetSizeLimit) {
    return { ok: false, error: "INVALID" };
  }
  const sha256 = createHash("sha256").update(bytes).digest("hex");

  const existing = await prisma.digitalAsset.findUnique({
    where: { userId_operationId: { userId, operationId } },
    select: assetSelect,
  });
  if (existing) {
    if (existing.sha256 === sha256 && existing.sizeBytes === bytes.length) {
      return { ok: true, asset: existing };
    }
    return { ok: false, error: "CONFLICT" };
  }

  await mkdir(storageDir, { recursive: true, mode: 0o700 });
  const storedName = `${randomUUID()}.bin`;
  const target = storedFilePath(storedName);
  await writeFile(target, bytes, { mode: 0o600 });

  try {
    const asset = await prisma.digitalAsset.create({
      data: {
        userId,
        operationId,
        originalName: safeName,
        storedName,
        sizeBytes: bytes.length,
        sha256,
      },
      select: assetSelect,
    });
    return { ok: true, asset };
  } catch (error) {
    await rm(target, { force: true }).catch(() => {});
    if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002") {
      const winner = await prisma.digitalAsset.findUnique({
        where: { userId_operationId: { userId, operationId } },
        select: assetSelect,
      });
      if (winner && winner.sha256 === sha256) return { ok: true, asset: winner };
      return { ok: false, error: "CONFLICT" };
    }
    throw error;
  }
}

export async function initDigitalAssetUpload(
  userId: string,
  operationId: string,
  originalName: string,
  totalBytes: number,
  sha256: string,
): Promise<
  | { ok: true; existing: DigitalAssetSummary; uploadId?: undefined }
  | { ok: true; uploadId: string; existing?: undefined }
  | { ok: false; error: "INVALID" | "CONFLICT" }
> {
  const safeName = sanitizeDigitalAssetName(originalName);
  const normalizedSha = sha256.trim().toLowerCase();
  if (
    !safeName ||
    !Number.isSafeInteger(totalBytes) ||
    totalBytes <= 0 ||
    totalBytes > digitalAssetSizeLimit ||
    !/^[0-9a-f]{64}$/.test(normalizedSha)
  ) {
    return { ok: false, error: "INVALID" };
  }

  const existing = await prisma.digitalAsset.findUnique({
    where: { userId_operationId: { userId, operationId } },
    select: assetSelect,
  });
  if (existing) {
    if (existing.sha256 === normalizedSha && existing.sizeBytes === totalBytes) {
      return { ok: true, existing };
    }
    return { ok: false, error: "CONFLICT" };
  }

  const uploadId = randomUUID();
  const dir = uploadSessionDir(uploadId);
  await mkdir(dir, { recursive: true, mode: 0o700 });
  const meta: ChunkUploadMeta = {
    uploadId,
    userId,
    operationId,
    originalName: safeName,
    totalBytes,
    sha256: normalizedSha,
    createdAt: new Date().toISOString(),
  };
  await writeFile(path.join(dir, "meta.json"), JSON.stringify(meta), { mode: 0o600 });
  return { ok: true, uploadId };
}

export async function writeDigitalAssetChunk(
  userId: string,
  uploadId: string,
  chunkIndex: number,
  bytes: Buffer,
): Promise<{ ok: true } | { ok: false; error: "NOT_FOUND" | "INVALID" }> {
  if (!Number.isSafeInteger(chunkIndex) || chunkIndex < 0 || chunkIndex > 1000 || bytes.length === 0 || bytes.length > digitalAssetChunkLimit) {
    return { ok: false, error: "INVALID" };
  }
  const dir = uploadSessionDir(uploadId);
  const metaRaw = await readFile(path.join(dir, "meta.json"), "utf8").catch(() => null);
  if (!metaRaw) return { ok: false, error: "NOT_FOUND" };
  const meta = JSON.parse(metaRaw) as ChunkUploadMeta;
  if (meta.userId !== userId) return { ok: false, error: "NOT_FOUND" };

  const chunkName = `chunk-${String(chunkIndex).padStart(6, "0")}.part`;
  await writeFile(path.join(dir, chunkName), bytes, { mode: 0o600 });
  return { ok: true };
}

export async function completeDigitalAssetUpload(
  userId: string,
  uploadId: string,
): Promise<{ ok: true; asset: DigitalAssetSummary } | { ok: false; error: "NOT_FOUND" | "INVALID" | "CONFLICT" }> {
  const dir = uploadSessionDir(uploadId);
  const metaRaw = await readFile(path.join(dir, "meta.json"), "utf8").catch(() => null);
  if (!metaRaw) return { ok: false, error: "NOT_FOUND" };
  const meta = JSON.parse(metaRaw) as ChunkUploadMeta;
  if (meta.userId !== userId) return { ok: false, error: "NOT_FOUND" };

  const entries = (await readdir(dir)).filter((f) => f.startsWith("chunk-") && f.endsWith(".part")).sort();
  if (entries.length === 0) return { ok: false, error: "INVALID" };

  await mkdir(storageDir, { recursive: true, mode: 0o700 });
  const storedName = `${randomUUID()}.bin`;
  const tempAssembled = path.join(dir, "assembled.bin");
  const finalTarget = storedFilePath(storedName);

  const hash = createHash("sha256");
  let writtenBytes = 0;

  try {
    const out = createWriteStream(tempAssembled, { mode: 0o600 });
    for (const entry of entries) {
      const chunkPath = path.join(dir, entry);
      await new Promise<void>((resolve, reject) => {
        const rs = createReadStream(chunkPath);
        rs.on("data", (buf: Buffer | string) => {
          const b = Buffer.isBuffer(buf) ? buf : Buffer.from(buf);
          hash.update(b);
          writtenBytes += b.length;
        });
        rs.on("error", reject);
        rs.on("end", resolve);
        rs.pipe(out, { end: false });
      });
    }
    await new Promise<void>((resolve, reject) => {
      out.end(() => resolve());
      out.on("error", reject);
    });

    const actualSha = hash.digest("hex");
    if (writtenBytes !== meta.totalBytes || actualSha !== meta.sha256) {
      await rm(dir, { recursive: true, force: true }).catch(() => {});
      return { ok: false, error: "INVALID" };
    }

    await rename(tempAssembled, finalTarget);
    await rm(dir, { recursive: true, force: true }).catch(() => {});

    const asset = await prisma.digitalAsset.create({
      data: {
        userId,
        operationId: meta.operationId,
        originalName: meta.originalName,
        storedName,
        sizeBytes: writtenBytes,
        sha256: actualSha,
      },
      select: assetSelect,
    });
    return { ok: true, asset };
  } catch (error) {
    await rm(finalTarget, { force: true }).catch(() => {});
    await rm(dir, { recursive: true, force: true }).catch(() => {});
    if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002") {
      const winner = await prisma.digitalAsset.findUnique({
        where: { userId_operationId: { userId, operationId: meta.operationId } },
        select: assetSelect,
      });
      if (winner && winner.sha256 === meta.sha256) return { ok: true, asset: winner };
      return { ok: false, error: "CONFLICT" };
    }
    throw error;
  }
}

export async function streamDigitalAssetFile(userId: string, id: string): Promise<Response | null> {
  const asset = await prisma.digitalAsset.findFirst({ where: { id, userId } });
  if (!asset) return null;
  const filePath = storedFilePath(asset.storedName);
  const info = await stat(filePath).catch(() => null);
  if (!info) return null;

  const handle = await open(filePath, "r").catch(() => null);
  if (!handle) return null;
  try {
    const encodedName = encodeURIComponent(asset.originalName);
    return new Response(Readable.toWeb(handle.createReadStream()) as ReadableStream, {
      headers: {
        "Content-Type": "application/octet-stream",
        "Content-Length": String(info.size),
        "Content-Disposition": `attachment; filename*=UTF-8''${encodedName}`,
        "X-Content-Type-Options": "nosniff",
      },
    });
  } catch (error) {
    await handle.close();
    throw error;
  }
}

export async function deleteDigitalAsset(userId: string, id: string): Promise<boolean> {
  const asset = await prisma.digitalAsset.findFirst({ where: { id, userId } });
  if (!asset) return false;
  await prisma.digitalAsset.delete({ where: { id: asset.id } });
  await rm(storedFilePath(asset.storedName), { force: true }).catch(() => {});
  return true;
}
