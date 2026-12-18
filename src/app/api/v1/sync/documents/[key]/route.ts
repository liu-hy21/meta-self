import { Prisma } from "@prisma/client";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

export const runtime = "nodejs";

const ALLOWED_KEYS = new Set([
  "home_twin",
  "showcase",
  "wardrobe_studio",
  "wardrobe_saved_outfits",
  "today_choices",
  "app_preferences",
  "music_index",
]);

type Context = { params: Promise<{ key: string }> };

export const GET = apiRoute(async (request: Request, { params }: Context) => {
  const user = await requireMobileUser(request);
  const { key } = await params;
  if (!ALLOWED_KEYS.has(key)) throw new ApiError("INVALID_REQUEST");

  if (key === "home_twin") {
    const row = await prisma.homeTwinDocument.findUnique({ where: { userId: user.id } });
    return { key, exists: Boolean(row), payload: row?.payload ?? null, updatedAt: row?.updatedAt.toISOString() ?? null };
  }
  if (key === "showcase") {
    const row = await prisma.showcaseDocument.findUnique({ where: { userId: user.id } });
    return { key, exists: Boolean(row), payload: row?.payload ?? null, updatedAt: row?.updatedAt.toISOString() ?? null };
  }

  const row = await prisma.userJsonDocument.findUnique({
    where: { userId_docKey: { userId: user.id, docKey: key } },
  });
  return { key, exists: Boolean(row), payload: row?.payload ?? null, updatedAt: row?.updatedAt.toISOString() ?? null };
});

export const PUT = apiRoute(async (request: Request, { params }: Context) => {
  const user = await requireMobileUser(request);
  const { key } = await params;
  if (!ALLOWED_KEYS.has(key)) throw new ApiError("INVALID_REQUEST");

  const body = await readJson(request);
  if (!body || typeof body !== "object" || !("payload" in body)) throw new ApiError("INVALID_REQUEST");
  const payload = (body as { payload: unknown }).payload;
  if (payload === undefined || payload === null) throw new ApiError("INVALID_REQUEST");

  const jsonPayload = payload as Prisma.InputJsonValue;

  if (key === "home_twin") {
    const row = await prisma.homeTwinDocument.upsert({
      where: { userId: user.id },
      create: { userId: user.id, payload: jsonPayload },
      update: { payload: jsonPayload },
    });
    return { key, updatedAt: row.updatedAt.toISOString() };
  }
  if (key === "showcase") {
    const row = await prisma.showcaseDocument.upsert({
      where: { userId: user.id },
      create: { userId: user.id, payload: jsonPayload },
      update: { payload: jsonPayload },
    });
    return { key, updatedAt: row.updatedAt.toISOString() };
  }

  const row = await prisma.userJsonDocument.upsert({
    where: { userId_docKey: { userId: user.id, docKey: key } },
    create: { userId: user.id, docKey: key, payload: jsonPayload },
    update: { payload: jsonPayload },
  });
  return { key, updatedAt: row.updatedAt.toISOString() };
});
