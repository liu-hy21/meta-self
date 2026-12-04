import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { articleTopicLabel } from "@/lib/library-article";
import { addLibraryArticle, readLibraryArticles } from "@/lib/library-article-store";

type Context = { params: Promise<{ topic: string }> };

export const GET = apiRoute(async (request, { params }: Context) => {
  const { id } = await requireMobileUser(request);
  const { topic } = await params;
  if (!articleTopicLabel(topic)) throw new ApiError("NOT_FOUND");
  return readLibraryArticles(id, topic);
});

export const POST = apiRoute(async (request, { params }: Context) => {
  const { id } = await requireMobileUser(request);
  const { topic } = await params;
  if (!articleTopicLabel(topic)) throw new ApiError("NOT_FOUND");
  const input = z.object({ body: z.string() }).safeParse(await readJson(request));
  if (!input.success) throw new ApiError("INVALID_REQUEST");
  const entry = await addLibraryArticle(id, topic, input.data.body);
  if (!entry) throw new ApiError("INVALID_REQUEST");
  return entry;
});
