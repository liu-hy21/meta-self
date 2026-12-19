import { createHash, timingSafeEqual } from "node:crypto";
import { readFile } from "node:fs/promises";

export const runtime = "nodejs";

type Context = { params: Promise<{ action: string }> };
const headers = { "Cache-Control": "private, no-store", "Content-Type": "application/octet-stream" };
const empty = (status: number) => new Response(null, { status, headers });

async function relay(request: Request, { params }: Context) {
  const { action } = await params;
  const read = action === "quota" && request.method === "GET";
  if (!read && !(action === "usage" && request.method === "POST")) return empty(405);
  const token = request.headers.get("authorization")?.match(/^Bearer ([a-f0-9]{64})$/)?.[1];
  if (!token) return empty(401);
  const digest = await readFile(read ? "storage/quota-watch-read.sha256" : "storage/quota-watch-upload.sha256", "utf8")
    .then(v => v.trim()).catch(() => "");
  if (!/^[a-f0-9]{64}$/.test(digest) ||
      !timingSafeEqual(createHash("sha256").update(token).digest(), Buffer.from(digest, "hex"))) return empty(401);

  try {
    const size = Number(request.headers.get("content-length"));
    if (!read && (!Number.isInteger(size) || size < 28 || size > 4096)) return empty(413);
    const body = read ? undefined : new Uint8Array(await request.arrayBuffer());
    if (body && body.length !== size) return empty(400);
    const url = read ? "http://192.168.1.192:8791/v1/quota" : "http://192.168.1.192:8791/v1/usage";
    const result = await fetch(url, {
      method: request.method, body, cache: "no-store", redirect: "error", signal: AbortSignal.timeout(5000),
    });
    if (!read || !result.ok) return empty(result.status);
    return new Response(await result.arrayBuffer(), { headers });
  } catch {
    return empty(502);
  }
}

export { relay as GET, relay as POST };
