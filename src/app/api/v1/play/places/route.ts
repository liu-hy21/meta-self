import { requireMobileUser } from "@/lib/api-v1/auth";
import { apiRoute } from "@/lib/api-v1/response";
import { prisma } from "@/lib/db";
import { playEntryFields, playEntryView } from "@/lib/play-places-store";

export const GET = apiRoute(async (request) => {
  const { id: userId } = await requireMobileUser(request);
  const [trips, districts] = await Promise.all([
    prisma.trip.findMany({
      where: { userId },
      orderBy: [{ createdAt: "desc" }, { id: "desc" }],
      select: {
        id: true,
        title: true,
        traveler: true,
        note: true,
        entries: {
          orderBy: [{ sortAt: "asc" }, { createdAt: "asc" }, { id: "asc" }],
          select: playEntryFields,
        },
      },
    }),
    prisma.playDistrict.findMany({
      where: { userId },
      orderBy: [{ createdAt: "desc" }, { id: "desc" }],
      select: { id: true, district: true, project: true },
    }),
  ]);

  return {
    trips: trips.map((trip) => ({
      ...trip,
      entries: trip.entries.map(playEntryView),
    })),
    districts,
  };
});
