import { mkdir, open, readdir, rm, unlink, writeFile } from "node:fs/promises";
import path from "node:path";

export const photoDirectory = path.join(process.cwd(), "storage", "relation-photos");
export const photoSizeLimit = 20 * 1024 * 1024;
export const liveVideoSizeLimit = 40 * 1024 * 1024;
export type LiveStillKind = "jpeg" | "heic";
export type LivePhotoUpload = { kind: LiveStillKind; still: Buffer; video: Buffer };

const heicBrands = new Set(["heic", "heix", "hevc", "hevx", "heim", "heis", "hevm", "hevs"]);
const quickTimeBrands = new Set(["qt  "]);
const videoName = "video.mov";

function hasFileTypeBrand(bytes: Buffer, brands: ReadonlySet<string>) {
  if (bytes.length < 16 || bytes.toString("latin1", 4, 8) !== "ftyp") return false;
  const boxLength = bytes.readUInt32BE(0);
  if (boxLength < 16 || boxLength > bytes.length || boxLength % 4 !== 0) return false;
  if (brands.has(bytes.toString("latin1", 8, 12))) return true;
  for (let offset = 16; offset < boxLength; offset += 4) {
    if (brands.has(bytes.toString("latin1", offset, offset + 4))) return true;
  }
  return false;
}

export function photoKind(bytes: Buffer) {
  if (bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))) return { ext: "png", mime: "image/png" };
  if (bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255) return { ext: "jpg", mime: "image/jpeg" };
  if (["GIF87a", "GIF89a"].includes(bytes.toString("ascii", 0, 6))) return { ext: "gif", mime: "image/gif" };
  if (bytes.toString("ascii", 0, 4) === "RIFF" && bytes.toString("ascii", 8, 12) === "WEBP") return { ext: "webp", mime: "image/webp" };
  return null;
}

export function liveStillKind(bytes: Buffer): LiveStillKind | null {
  if (photoKind(bytes)?.mime === "image/jpeg") return "jpeg";
  return hasFileTypeBrand(bytes, heicBrands) ? "heic" : null;
}

export function isLiveVideo(bytes: Buffer) {
  return hasFileTypeBrand(bytes, quickTimeBrands);
}

export function photoFile(name: string) {
  if (!/^[a-f0-9-]+\.(jpg|png|gif|webp)$/.test(name)) throw new Error("无效照片路径");
  return path.join(photoDirectory, name);
}

function livePhotoDirectory(posterPath: string) {
  return posterPath + ".live";
}

function stillName(kind: LiveStillKind) {
  return kind === "jpeg" ? "still.jpg" : "still.heic";
}

export async function readLivePhotoFiles(name: string) {
  const directory = livePhotoDirectory(photoFile(name));
  const entries = await readdir(directory, { withFileTypes: true }).catch(() => null);
  if (!entries) return { exists: false, pair: null };
  const files = new Set(entries.filter((entry) => entry.isFile()).map((entry) => entry.name));
  const kind: LiveStillKind | null = files.has(stillName("heic")) ? "heic" : files.has(stillName("jpeg")) ? "jpeg" : null;
  const pair = kind && files.has(videoName) ? {
    kind, still: path.join(directory, stillName(kind)), video: path.join(directory, videoName),
  } : null;
  return { exists: true, pair };
}

export async function writeRelationPhotoFiles(name: string, poster: Buffer, livePhoto?: LivePhotoUpload) {
  const posterPath = photoFile(name);
  const liveDirectory = livePhotoDirectory(posterPath);
  await mkdir(photoDirectory, { recursive: true });
  const handle = await open(posterPath, "wx");
  let createdLiveDirectory = false;
  try {
    try {
      await handle.writeFile(poster);
    } finally {
      await handle.close();
    }
    if (livePhoto) {
      await mkdir(liveDirectory, { mode: 0o700 });
      createdLiveDirectory = true;
      await writeFile(path.join(liveDirectory, stillName(livePhoto.kind)), livePhoto.still, { flag: "wx", mode: 0o600 });
      await writeFile(path.join(liveDirectory, videoName), livePhoto.video, { flag: "wx", mode: 0o600 });
    }
  } catch (error) {
    await unlink(posterPath).catch(() => undefined);
    if (createdLiveDirectory) await rm(liveDirectory, { recursive: true, force: true }).catch(() => undefined);
    throw error;
  }
}

export async function removeRelationPhotoFiles(name: string) {
  const posterPath = photoFile(name);
  await Promise.allSettled([unlink(posterPath), rm(livePhotoDirectory(posterPath), { recursive: true, force: true })]);
}
