import { requireMobileUser } from "@/lib/api-v1/auth";
import { readIdeaImage, saveIdea } from "@/lib/api-v1/idea-assets";
import { apiRoute } from "@/lib/api-v1/response";

export const runtime = "nodejs";
type Context = { params: Promise<{ id: string }> };

export const PUT = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  return saveIdea(user.id, (await params).id, request);
});

export const GET = apiRoute(async (request, { params }: Context) => {
  const user = await requireMobileUser(request);
  return readIdeaImage(user.id, (await params).id);
});
