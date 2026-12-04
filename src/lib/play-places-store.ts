import type { Prisma } from "@prisma/client";
import { prisma } from "@/lib/db";

export const playEntryFields = {
  id: true,
  kind: true,
  origin: true,
  destination: true,
  flightNo: true,
  cabin: true,
  departTime: true,
  arriveTime: true,
  terminal: true,
  fareCents: true,
  taxCents: true,
  totalCents: true,
  baggage: true,
  remark: true,
  hotelName: true,
  checkIn: true,
  checkOut: true,
  nights: true,
  paidCents: true,
  includes: true,
  happenedOn: true,
  timeLabel: true,
  body: true,
} as const;

function calendarDay(date: Date | null) {
  return date?.toISOString().slice(0, 10) ?? null;
}

export function playEntryView(entry: Prisma.TripEntryGetPayload<{ select: typeof playEntryFields }>) {
  return {
    ...entry,
    happenedOn: calendarDay(entry.happenedOn),
    checkIn: calendarDay(entry.checkIn),
    checkOut: calendarDay(entry.checkOut),
  };
}

function optionalNumber(formData: FormData, key: string) {
  const raw = String(formData.get(key) ?? "").trim();
  if (!raw) return null;
  const value = Number(raw);
  return Number.isFinite(value) ? value : null;
}

function optionalText(formData: FormData, key: string) {
  return String(formData.get(key) ?? "").trim() || null;
}

function optionalCents(formData: FormData, key: string) {
  const value = optionalNumber(formData, key);
  if (value == null) return null;
  return Math.round(value * 100);
}

function optionalDate(formData: FormData, key: string) {
  const raw = optionalText(formData, key);
  if (!raw) return null;
  const date = new Date(`${raw}T00:00:00.000Z`);
  return Number.isNaN(date.getTime()) ? null : date;
}

export async function addPlayDistrict(userId: string, formData: FormData) {
  const district = optionalText(formData, "district");
  const project = optionalText(formData, "project");
  if (!district || !project) return;
  return prisma.playDistrict.create({ data: { userId, district, project }, select: { id: true, district: true, project: true } });
}

function sortAt(date: string, time: string | null) {
  const clock = time && /^\d{2}:\d{2}$/.test(time) ? time : "12:00";
  const value = new Date(`${date}T${clock}:00+08:00`);
  return Number.isNaN(value.getTime()) ? new Date() : value;
}

export async function addPlayTrip(userId: string, formData: FormData) {
  const title = optionalText(formData, "title");
  if (!title) return;
  return prisma.trip.create({
    data: {
      userId,
      title,
      traveler: optionalText(formData, "traveler"),
      note: optionalText(formData, "note"),
    },
  });
}

export async function addPlayTripEntry(userId: string, tripId: string, formData: FormData) {
  const kind = optionalText(formData, "kind");
  if (!kind) return;
  const trip = await prisma.trip.findFirst({ where: { id: tripId, userId } });
  if (!trip) return null;

  if (kind === "flight") {
    const day = optionalText(formData, "date");
    const origin = optionalText(formData, "origin");
    const destination = optionalText(formData, "destination");
    if (!day || !origin || !destination) return;
    return prisma.tripEntry.create({
      select: playEntryFields,
      data: {
        tripId,
        kind,
        sortAt: sortAt(day, optionalText(formData, "departTime")),
        happenedOn: optionalDate(formData, "date"),
        origin,
        destination,
        flightNo: optionalText(formData, "flightNo"),
        cabin: optionalText(formData, "cabin"),
        departTime: optionalText(formData, "departTime"),
        arriveTime: optionalText(formData, "arriveTime"),
        terminal: optionalText(formData, "terminal"),
        fareCents: optionalCents(formData, "fareYuan"),
        taxCents: optionalCents(formData, "taxYuan"),
        totalCents: optionalCents(formData, "totalYuan"),
        baggage: optionalText(formData, "baggage"),
        remark: optionalText(formData, "remark"),
      },
    });
  } else if (kind === "hotel") {
    const hotelName = optionalText(formData, "hotelName");
    const checkIn = optionalDate(formData, "checkIn");
    if (!hotelName || !checkIn) return;
    const checkOut = optionalDate(formData, "checkOut");
    const nightsRaw = optionalNumber(formData, "nights");
    return prisma.tripEntry.create({
      select: playEntryFields,
      data: {
        tripId,
        kind,
        sortAt: checkIn,
        hotelName,
        checkIn,
        checkOut,
        nights: nightsRaw == null ? null : Math.round(nightsRaw),
        paidCents: optionalCents(formData, "paidYuan"),
        includes: optionalText(formData, "includes"),
      },
    });
  } else if (kind === "event") {
    const day = optionalText(formData, "date");
    const body = optionalText(formData, "body");
    if (!day || !body) return;
    return prisma.tripEntry.create({
      select: playEntryFields,
      data: {
        tripId,
        kind,
        sortAt: sortAt(day, null),
        happenedOn: optionalDate(formData, "date"),
        body,
      },
    });
  }
}
