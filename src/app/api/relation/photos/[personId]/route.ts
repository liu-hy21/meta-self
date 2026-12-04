import { saveRelationPhoto } from "@/lib/relation/photo-service";
import { webRoute } from "@/lib/web-route";

export const runtime = "nodejs";

export const POST = webRoute(async (userId, request: Request, { params }: { params: Promise<{ personId: string }> }) => {
  const { personId } = await params;
  try {
    const form = await request.formData();
    const result = await saveRelationPhoto(userId, personId, form.get("file"), form.get("caption"));
    if (result.ok) {
      const { id, caption } = result.photo;
      return Response.json({ photo: { id, caption } }, { status: 201 });
    }
    if (result.error === "PERSON_NOT_FOUND") return Response.json({ error: "找不到这个人物" }, { status: 404 });
    if (result.error === "INVALID_KIND") return Response.json({ error: "支持 JPG、PNG、WebP、GIF 照片" }, { status: 400 });
    return Response.json({ error: "请选择不超过 20MB 的照片" }, { status: 400 });
  } catch (error) {
    console.error("Photo save failed", error);
    return Response.json({ error: "照片保存失败，请重试" }, { status: 500 });
  }
});
