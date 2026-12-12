import { Prisma } from "@prisma/client";
import { createHash, randomUUID } from "node:crypto";
import { createReadStream, createWriteStream } from "node:fs";
import { mkdir, readFile, stat, unlink, writeFile } from "node:fs/promises";
import path from "node:path";
import { Readable, Transform } from "node:stream";
import { pipeline } from "node:stream/promises";
import type { ReadableStream as NodeReadableStream } from "node:stream/web";
import { ApiError } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

const maxBytes = 150 * 1024 * 1024;
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const fields = { id: true, originalName: true, sizeBytes: true, sha256: true, createdAt: true } as const;

export interface WorkAssetMarkdownMeta {
  parsedAt: string;
  parserEngine: string;
  sizeBytes: number;
}

export function workAssetPath(storedName: string) {
  if (!storedName.endsWith(".bin") || !uuid.test(storedName.slice(0, -4))) return null;
  return path.join(process.env.WORK_ASSET_DIR ?? path.join(process.cwd(), "storage", "work-assets"), storedName);
}

export function workAssetMarkdownPath(storedName: string) {
  const bin = workAssetPath(storedName);
  return bin ? bin.replace(/\.bin$/, ".md") : null;
}

function workAssetMarkdownMetaPath(storedName: string) {
  const md = workAssetMarkdownPath(storedName);
  return md ? `${md}.meta.json` : null;
}

export async function readWorkAssetMarkdownMeta(storedName: string): Promise<WorkAssetMarkdownMeta | null> {
  const metaPath = workAssetMarkdownMetaPath(storedName);
  if (!metaPath) return null;
  try {
    const raw = await readFile(metaPath, "utf8");
    const parsed = JSON.parse(raw) as WorkAssetMarkdownMeta;
    if (typeof parsed.parsedAt === "string" && typeof parsed.parserEngine === "string") {
      return parsed;
    }
    return null;
  } catch {
    return null;
  }
}

export async function readWorkAssetMarkdown(storedName: string): Promise<string | null> {
  const mdPath = workAssetMarkdownPath(storedName);
  if (!mdPath) return null;
  return readFile(mdPath, "utf8").catch(() => null);
}

export async function saveWorkAssetMarkdown(
  storedName: string,
  markdown: string,
  parserEngine: string,
): Promise<WorkAssetMarkdownMeta> {
  const mdPath = workAssetMarkdownPath(storedName);
  const metaPath = workAssetMarkdownMetaPath(storedName);
  if (!mdPath || !metaPath) throw new ApiError("INVALID_WORK_ASSET");
  await mkdir(path.dirname(mdPath), { recursive: true, mode: 0o700 });
  const bytes = Buffer.from(markdown, "utf8");
  const meta: WorkAssetMarkdownMeta = {
    parsedAt: new Date().toISOString(),
    parserEngine,
    sizeBytes: bytes.byteLength,
  };
  await writeFile(mdPath, bytes, { mode: 0o600 });
  await writeFile(metaPath, JSON.stringify(meta), { mode: 0o600 });
  return meta;
}

export async function listWorkAssets(userId: string) {
  const rows = await prisma.workAsset.findMany({
    where: { userId },
    orderBy: [{ createdAt: "desc" }, { id: "desc" }],
    select: { ...fields, storedName: true },
  });
  return Promise.all(
    rows.map(async ({ storedName, ...rest }) => {
      const ext = path.extname(rest.originalName).replace(/^\./, "").toLowerCase();
      if (ext === "md" || ext === "markdown" || ext === "mdx") {
        return {
          ...rest,
          parsedAt: rest.createdAt.toISOString(),
          parserEngine: "native-markdown",
        };
      }
      const meta = await readWorkAssetMarkdownMeta(storedName);
      return {
        ...rest,
        parsedAt: meta?.parsedAt ?? null,
        parserEngine: meta?.parserEngine ?? null,
      };
    }),
  );
}

export async function saveWorkAsset(userId: string, request: Request) {
  let originalName: string;
  try {
    originalName = decodeURIComponent(request.headers.get("x-work-asset-filename") ?? "").normalize("NFC");
  } catch {
    throw new ApiError("INVALID_WORK_ASSET");
  }
  const operationId = request.headers.get("x-work-asset-operation")?.toLowerCase();
  const declaredLength = request.headers.get("content-length");
  const expectedSize = declaredLength === null ? undefined : Number(declaredLength);
  if (!request.body || request.headers.get("content-type")?.toLowerCase() !== "application/octet-stream" ||
      !originalName || !originalName.trim() || originalName === "." || originalName === ".." ||
      [...originalName].length > 191 || Buffer.byteLength(originalName) > 255 ||
      /[\p{Cc}/\\:]/u.test(originalName) || !operationId || !uuid.test(operationId) ||
      (expectedSize !== undefined && (!Number.isSafeInteger(expectedSize) || expectedSize < 1 || expectedSize > maxBytes))) {
    throw new ApiError("INVALID_WORK_ASSET");
  }

  const storedName = `${randomUUID()}.bin`;
  const filename = workAssetPath(storedName)!;
  await mkdir(path.dirname(filename), { recursive: true, mode: 0o700 });

  const hash = createHash("sha256");
  let sizeBytes = 0;
  let ownsFile = false;
  const writer = createWriteStream(filename, { flags: "wx", mode: 0o600 });
  writer.once("open", () => { ownsFile = true; });
  const meter = new Transform({
    transform(chunk: Buffer, _encoding, done) {
      sizeBytes += chunk.byteLength;
      if (sizeBytes > maxBytes) return done(new ApiError("INVALID_WORK_ASSET"));
      hash.update(chunk);
      done(null, chunk);
    },
  });

  try {
    await pipeline(Readable.fromWeb(request.body as NodeReadableStream<Uint8Array>), meter, writer, { signal: request.signal });
    if (sizeBytes === 0 || (expectedSize !== undefined && sizeBytes !== expectedSize)) {
      throw new ApiError("INVALID_WORK_ASSET");
    }
    const sha256 = hash.digest("hex");
    try {
      return await prisma.workAsset.create({
        select: fields,
        data: { userId, operationId, originalName, storedName, sizeBytes, sha256 },
      });
    } catch (error) {
      if (!(error instanceof Prisma.PrismaClientKnownRequestError) || error.code !== "P2002") throw error;
      const existing = await prisma.workAsset.findUnique({
        where: { userId_operationId: { userId, operationId } },
        select: fields,
      });
      if (existing?.sha256 !== sha256 || existing.originalName !== originalName) {
        throw new ApiError("OPERATION_CONFLICT");
      }
      await unlink(filename).catch(() => undefined);
      return existing;
    }
  } catch (error) {
    if (ownsFile) await unlink(filename).catch(() => undefined);
    throw error;
  }
}

export async function workAssetResponse(userId: string, id: string) {
  const row = await prisma.workAsset.findFirst({
    where: { id, userId }, select: { storedName: true, originalName: true, sizeBytes: true },
  });
  const file = row ? workAssetPath(row.storedName) : null;
  if (!row || !file) return null;
  const metadata = await stat(file).catch(() => null);
  if (!metadata?.isFile() || metadata.size !== row.sizeBytes) return null;

  const encodedName = encodeURIComponent(row.originalName).replace(/'/g, "%27");
  return new Response(Readable.toWeb(createReadStream(file)) as ReadableStream, {
    headers: {
      "Content-Type": "application/octet-stream",
      "Content-Length": String(metadata.size),
      "Content-Disposition": `attachment; filename*=UTF-8''${encodedName}`,
      "X-Content-Type-Options": "nosniff",
      "Content-Security-Policy": "sandbox",
    },
  });
}
