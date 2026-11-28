import path from "node:path";

export const photoDirectory = path.join(process.cwd(), "storage", "relation-photos");
export const photoSizeLimit = 20 * 1024 * 1024;

export function photoKind(bytes: Buffer) {
  if (bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))) return { ext: "png", mime: "image/png" };
  if (bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255) return { ext: "jpg", mime: "image/jpeg" };
  if (["GIF87a", "GIF89a"].includes(bytes.toString("ascii", 0, 6))) return { ext: "gif", mime: "image/gif" };
  if (bytes.toString("ascii", 0, 4) === "RIFF" && bytes.toString("ascii", 8, 12) === "WEBP") return { ext: "webp", mime: "image/webp" };
  return null;
}

export function photoFile(name: string) {
  if (!/^[a-f0-9-]+\.(jpg|png|gif|webp)$/.test(name)) throw new Error("无效照片路径");
  return path.join(photoDirectory, name);
}
