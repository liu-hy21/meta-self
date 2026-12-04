import { unlink } from "node:fs/promises";
import { prisma } from "@/lib/db";
import { findOwnedRelationPhoto, relationPhotoBytes } from "@/lib/relation/photo-service";
import { photoFile } from "@/lib/relation/photo-storage";
import { webRoute } from "@/lib/web-route";

export const runtime = "nodejs";
type Context = { params: Promise<{ id: string }> };

export const GET = webRoute(async (userId, _request: Request, { params }: Context) => {
  const photo = await findOwnedRelationPhoto(userId, (await params).id);
  if (!photo) return new Response("找不到照片", { status: 404 });
  return await relationPhotoBytes(photo.storedName, photo.mime) ?? new Response("照片文件不存在", { status: 404 });
});

export const DELETE = webRoute(async (userId, _request: Request, { params }: Context) => {
  const photo = await findOwnedRelationPhoto(userId, (await params).id);
  if (!photo) return Response.json({ error: "找不到照片" }, { status: 404 });
  await prisma.relationPhoto.delete({ where: { id: photo.id } });
  await unlink(photoFile(photo.storedName)).catch(() => undefined);
  return Response.json({ ok: true });
});
