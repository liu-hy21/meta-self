import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { libraryVideoResponse, updateLibraryVideo } from "@/lib/library-video-store";

type Context = { params: Promise<{ id: string }> };
const editInput = z.object({ title: z.string().max(256), category: z.string().max(12) });

export const GET = apiRoute(async (request, { params }: Context) => {
  const { id: userId } = await requireMobileUser(request);
  const { id } = await params;
  if (id.length > 191) throw new ApiError("INVALID_REQUEST");
  const response = await libraryVideoResponse(userId, id, request.headers.get("Range"));
  if (!response) throw new ApiError("NOT_FOUND");
  return response;
});

export const PATCH = apiRoute(async (request, { params }: Context) => {
  const { id: userId } = await requireMobileUser(request);
  const { id } = await params;
  const input = editInput.safeParse(await readJson(request));
  if (id.length > 191 || !input.success) throw new ApiError("INVALID_REQUEST");
  const result = await updateLibraryVideo(userId, id, input.data.title, input.data.category);
  if (result.status === "invalid") throw new ApiError("INVALID_REQUEST");
  if (result.status === "missing") throw new ApiError("NOT_FOUND");
  return result.video;
});
