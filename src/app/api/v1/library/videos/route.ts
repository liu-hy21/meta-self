import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute } from "@/lib/api-v1/response";
import { createLibraryVideo, listLibraryVideos, VideoUploadError } from "@/lib/library-video-store";

export const GET = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  const query = new URL(request.url).searchParams;
  const page = query.get("page") ?? "1";
  const id = query.get("id") ?? undefined;
  const number = Number(page);
  if (!/^\d+$/.test(page) || !Number.isSafeInteger(number) || number < 1 || (id && id.length > 191)) {
    throw new ApiError("INVALID_REQUEST");
  }
  return listLibraryVideos(userId, number, id);
});

function readMetadata(header: string | null) {
  try {
    return decodeURIComponent(header ?? "");
  } catch {
    throw new ApiError("INVALID_REQUEST");
  }
}

export const POST = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  const filename = readMetadata(request.headers.get("X-MetaSelf-Video-Name"));
  const title = readMetadata(request.headers.get("X-MetaSelf-Video-Title"));
  const category = readMetadata(request.headers.get("X-MetaSelf-Video-Category"));
  const length = request.headers.get("Content-Length");
  const size = length === null ? undefined : Number(length);
  if (filename.length > 255 || title.length > 256 || (size !== undefined && (!Number.isSafeInteger(size) || size < 0))) {
    throw new ApiError("INVALID_REQUEST");
  }
  try {
    const video = await createLibraryVideo(userId, { filename, title, category, body: request.body, size });
    return video;
  } catch (error) {
    if (error instanceof VideoUploadError) throw new ApiError("INVALID_REQUEST");
    throw error;
  }
});
