import { randomUUID } from "node:crypto";
import { mkdir, unlink, writeFile } from "node:fs/promises";
import { prisma } from "@/lib/db";
import { getAppUser } from "@/lib/user";
import { photoDirectory, photoFile, photoKind, photoSizeLimit } from "@/lib/relation/photo-storage";

export const runtime = "nodejs";

export async function POST(request: Request, { params }: { params: Promise<{ personId: string }> }) {
  const user = await getAppUser();
  const { personId } = await params;
  if (!await prisma.relationPerson.findFirst({ where: { id: personId, userId: user.id } })) return Response.json({ error: "找不到这个人物" }, { status: 404 });
  const form = await request.formData();
  const file = form.get("file");
  if (!(file instanceof File) || !file.size || file.size > photoSizeLimit) return Response.json({ error: "请选择不超过 20MB 的照片" }, { status: 400 });
  const bytes = Buffer.from(await file.arrayBuffer());
  const kind = photoKind(bytes);
  if (!kind) return Response.json({ error: "支持 JPG、PNG、WebP、GIF 照片" }, { status: 400 });
  const storedName = `${randomUUID()}.${kind.ext}`;
  await mkdir(photoDirectory, { recursive: true });
  await writeFile(photoFile(storedName), bytes);
  try {
    const photo = await prisma.relationPhoto.create({ data: { personId, storedName, mime: kind.mime, caption: String(form.get("caption") ?? "").trim().slice(0, 160) } });
    return Response.json({ photo: { id: photo.id, caption: photo.caption } }, { status: 201 });
  } catch (error) {
    await unlink(photoFile(storedName)).catch(() => undefined);
    console.error("Photo save failed", error);
    return Response.json({ error: "照片保存失败，请重试" }, { status: 500 });
  }
}
