import { Prisma } from "@prisma/client";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";

export const runtime = "nodejs";

function todayDateKeyCN(): string {
  const now = new Date();
  const cn = new Date(now.getTime() + 8 * 3600 * 1000);
  return cn.toISOString().slice(0, 10);
}

export const GET = apiRoute(async () => {
  const user = await prisma.user.findFirst({ select: { id: true } });
  if (!user) {
    return {
      weatherLow: null,
      weatherHigh: null,
      weatherRain: false,
      outfitConfirmed: false,
      dailyLogDone: false,
      choresDone: 0,
      choresTotal: 0,
      shoppingCount: 0,
      eventsCount: 0,
      updatedAt: new Date().toISOString(),
    };
  }

  const now = new Date();
  const in7d = new Date(now.getTime() + 7 * 24 * 3600 * 1000);
  const todayKey = todayDateKeyCN();

  const [todayLog, weeklyChores, shoppingCount, eventsCount, clientDoc] = await Promise.all([
    prisma.workDailyLog.findFirst({ where: { userId: user.id, dateKey: todayKey }, select: { id: true } }),
    prisma.choreLog.findMany({
      where: { userId: user.id, cadence: "WEEKLY" },
      select: { completedAt: true },
    }).catch(() => []),
    prisma.familyShoppingItem.count({ where: { userId: user.id, completedAt: null } }).catch(() => 0),
    prisma.cityEvent.count({
      where: {
        userId: user.id,
        status: { not: "cancelled" },
        startTime: { gte: now, lte: in7d },
      },
    }).catch(() => 0),
    prisma.userJsonDocument.findUnique({
      where: { userId_docKey: { userId: user.id, docKey: "widget_client_state" } },
    }).catch(() => null),
  ]);

  // Weekly chores completed within last 7 days
  const weekAgo = new Date(now.getTime() - 7 * 24 * 3600 * 1000);
  const choresTotal = weeklyChores.length;
  const choresDone = weeklyChores.filter((c) => c.completedAt && c.completedAt >= weekAgo).length;

  const client = (clientDoc?.payload && typeof clientDoc.payload === "object"
    ? clientDoc.payload
    : {}) as Record<string, unknown>;

  return {
    weatherLow: typeof client.weatherLow === "number" ? client.weatherLow : null,
    weatherHigh: typeof client.weatherHigh === "number" ? client.weatherHigh : null,
    weatherRain: Boolean(client.weatherRain),
    outfitConfirmed: Boolean(client.outfitConfirmed) && client.outfitDay === todayKey,
    dailyLogDone: Boolean(todayLog),
    choresDone,
    choresTotal,
    shoppingCount,
    eventsCount,
    updatedAt: now.toISOString(),
  };
});

export const PUT = apiRoute(async (request: Request) => {
  const user = await requireMobileUser(request);
  const body = await readJson(request);
  if (!body || typeof body !== "object") throw new ApiError("INVALID_REQUEST");
  const payload = body as Record<string, unknown>;
  const clean = {
    weatherLow: typeof payload.weatherLow === "number" ? Math.round(payload.weatherLow) : null,
    weatherHigh: typeof payload.weatherHigh === "number" ? Math.round(payload.weatherHigh) : null,
    weatherRain: Boolean(payload.weatherRain),
    outfitConfirmed: Boolean(payload.outfitConfirmed),
    outfitDay: typeof payload.outfitDay === "string" ? payload.outfitDay.slice(0, 10) : todayDateKeyCN(),
  };
  await prisma.userJsonDocument.upsert({
    where: { userId_docKey: { userId: user.id, docKey: "widget_client_state" } },
    create: { userId: user.id, docKey: "widget_client_state", payload: clean as unknown as Prisma.InputJsonValue },
    update: { payload: clean as unknown as Prisma.InputJsonValue },
  });
  return { ok: true };
});
