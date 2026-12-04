import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { libraryVideoResponse, updateLibraryVideo } from "@/lib/library-video-store";
import { webRoute } from "@/lib/web-route";

export const dynamic = "force-dynamic";

type Context = { params: Promise<{ id: string }> };

export const POST = webRoute(async (userId, request: Request, context: Context) => {
  const { id } = await context.params;
  const form = await request.formData();
  const title = String(form.get("title") ?? "");
  const category = String(form.get("category") ?? "");
  const page = Math.max(1, Number.parseInt(String(form.get("page") ?? "1"), 10) || 1);

  const result = await updateLibraryVideo(userId, id, title, category);
  if (result.status === "invalid") return Response.json({ error: "标题和分类不能为空。" }, { status: 400 });
  if (result.status === "missing") return new Response("找不到", { status: 404 });

  revalidatePath("/library/video");
  redirect(`/library/video?id=${id}&page=${page}`);
});

export const GET = webRoute(async (userId, request: Request, context: Context) => {
  const { id } = await context.params;
  return await libraryVideoResponse(userId, id, request.headers.get("Range"))
    ?? new Response("找不到", { status: 404 });
});
