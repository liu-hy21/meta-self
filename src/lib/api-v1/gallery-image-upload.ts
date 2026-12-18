import { createHash } from "node:crypto";
import { z } from "zod";
import { ApiError } from "@/lib/api-v1/response";
import { photoKind } from "@/lib/relation/photo-storage";

const imageLimit = 4 * 1024 * 1024;
const bodyLimit = imageLimit + 32 * 1024;
export const galleryImageId = z.uuid().transform((value) => value.toLowerCase());

export async function readGalleryImageUpload(request: Request) {
  const form = await readGalleryUploadForm(request);
  return { form, ...await readGalleryImage(form) };
}

export async function readGalleryUploadForm(request: Request) {
  const type = request.headers.get("Content-Type");
  const length = Number(request.headers.get("Content-Length"));
  if (!type?.toLowerCase().startsWith("multipart/form-data;") ||
      !request.body || !Number.isSafeInteger(length) || length < 0 || length > bodyLimit) {
    throw new ApiError("INVALID_REQUEST");
  }
  let size = 0;
  const stream = request.body.pipeThrough(new TransformStream<Uint8Array, Uint8Array>({
    transform(chunk, controller) {
      size += chunk.byteLength;
      if (size > bodyLimit) controller.error(new ApiError("INVALID_REQUEST"));
      else controller.enqueue(chunk);
    },
  }));
  const form = await new Response(stream, { headers: { "Content-Type": type } }).formData().catch(() => null);
  if (!form) throw new ApiError("INVALID_REQUEST");
  return form;
}

export function readGalleryCreatedAt(form: FormData) {
  const createdAt = z.iso.datetime().safeParse(form.get("createdAt"));
  if (!createdAt.success) throw new ApiError("INVALID_REQUEST");
  return new Date(createdAt.data);
}

export async function readGalleryImage(form: FormData) {
  const createdAt = readGalleryCreatedAt(form);
  const images = form.getAll("image");
  const file = images[0];
  if (images.length !== 1 || !(file instanceof File) ||
      file.size === 0 || file.size > imageLimit) throw new ApiError("INVALID_REQUEST");
  const image = Buffer.from(await file.arrayBuffer());
  const kind = photoKind(image);
  if (kind?.mime !== "image/png" && kind?.mime !== "image/jpeg") throw new ApiError("INVALID_PHOTO");
  const sha256 = createHash("sha256").update(image).digest("hex");
  return { image, mime: kind.mime, sizeBytes: image.length, sha256, createdAt };
}
