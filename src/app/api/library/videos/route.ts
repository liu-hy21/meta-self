import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { createLibraryVideo, VideoUploadError } from "@/lib/library-video-store";
import { webRoute } from "@/lib/web-route";

export const dynamic = "force-dynamic";

export const POST = webRoute(async (userId, request: Request) => {
  const form = await request.formData();
  const file = form.get("file");
  if (!(file instanceof File)) redirect("/library/video?error=file");
  const title = String(form.get("title") ?? "");
  const category = String(form.get("category") ?? "");
  try {
    const video = await createLibraryVideo(userId, { filename: file.name, title, category, body: file.stream(), size: file.size });
    revalidatePath("/library/video");
    redirect(`/library/video?id=${video.id}`);
  } catch (error) {
    if (error instanceof VideoUploadError) redirect(`/library/video?error=${error.code}`);
    throw error;
  }
});
