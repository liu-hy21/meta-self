import { readFile, unlink } from "node:fs/promises";
import { prisma } from "@/lib/db";
import { getAppUser } from "@/lib/user";
import { photoFile } from "@/lib/relation/photo-storage";

export const runtime = "nodejs";
type Context = { params: Promise<{ id: string }> };
async function findPhoto(ctx: Context) {
  const user = await getAppUser();
  const { id } = await ctx.params;
  return prisma.relationPhoto.findFirst({ where: { id, person: { userId: user.id } } });
}
export async function GET(_request: Request, ctx: Context) {
  const photo = await findPhoto(ctx);
  if (!photo) return new Response("找不到照片", { status: 404 });
  const bytes = await readFile(photoFile(photo.storedName)).catch(() => null);
  if (!bytes) return new Response("照片文件不存在", { status: 404 });
  return new Response(new Uint8Array(bytes), { headers: { "Content-Type": photo.mime, "Cache-Control": "private, max-age=3600", "X-Content-Type-Options": "nosniff" } });
}
export async function DELETE(_request: Request, ctx: Context) {
  const photo = await findPhoto(ctx);
  if (!photo) return Response.json({ error: "找不到照片" }, { status: 404 });
  await prisma.relationPhoto.delete({ where: { id: photo.id } });
  await unlink(photoFile(photo.storedName)).catch(() => undefined);
  return Response.json({ ok: true });
}
