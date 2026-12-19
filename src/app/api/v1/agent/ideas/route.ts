import { createHash, timingSafeEqual } from "node:crypto";
import { readFile } from "node:fs/promises";
import { z } from "zod";
import { prisma } from "@/lib/db";

export const runtime = "nodejs";

const credential = z.object({
  userId: z.string().min(1),
  digest: z.string().regex(/^[a-f0-9]{64}$/),
});

function json(body: unknown, status = 200) {
  return Response.json(body, { status, headers: { "Cache-Control": "private, no-store" } });
}

// Dedicated, revocable read access. Never accept a user ID from the client.
export async function GET(request: Request) {
  const token = request.headers.get("authorization")?.match(/^Bearer (ideas_[a-f0-9]{64})$/)?.[1];
  if (!token) return json({ error: "Unauthorized" }, 401);
  const key = await readFile("storage/ideas-reader.json", "utf8")
    .then(raw => credential.parse(JSON.parse(raw))).catch(() => null);
  if (!key || !timingSafeEqual(createHash("sha256").update(token).digest(), Buffer.from(key.digest, "hex"))) {
    return json({ error: "Unauthorized" }, 401);
  }

  const params = new URL(request.url).searchParams;
  const query = params.get("query")?.trim() ?? "";
  const limit = Number(params.get("limit") ?? "3");
  if (query.length > 100 || !Number.isInteger(limit) || limit < 1 || limit > 5) {
    return json({ error: "Invalid query or limit" }, 400);
  }
  const items = await prisma.ideaAsset.findMany({
    where: { userId: key.userId, ...(query ? { text: { contains: query } } : {}) },
    select: { text: true, createdAt: true },
    orderBy: [{ createdAt: "desc" }, { id: "desc" }],
    take: limit,
  });
  return json({ items });
}
