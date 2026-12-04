import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { createBodyMeasure } from "@/lib/body-measure-store";
import {
  loadBodyWorkspace, saveBodyDiet, saveBodyIdentity, saveBodySleep, saveBodyVisit,
} from "@/lib/body-workspace-store";
import { calendarDateInTimezone } from "@/lib/dates";

const text = (max: number) => z.string().trim().max(max).nullish().transform((value) => value || null);
const number = z.number().finite().nonnegative().nullish().transform((value) => value ?? null);
const clock = z.string().regex(/^(?:[01]\d|2[0-3]):[0-5]\d$/);
const change = z.discriminatedUnion("kind", [
  z.object({ kind: z.literal("identity"), heightCm: number, birthDate: z.iso.date().nullish(), gender: text(191), bloodType: text(191) }),
  z.object({ kind: z.literal("diet"), proteinFoods: text(10000), fatFoods: text(10000), carbFoods: text(10000), vitaminFoods: text(10000) }),
  z.object({ kind: z.literal("sleep"), sleepStart: clock, wakeTime: clock }),
  z.object({ kind: z.literal("medical"), hospital: text(191), department: text(191), note: text(10000) }),
  z.object({ kind: z.literal("measurement"), weightKg: number, bodyFatPct: number, chestCm: number, waistCm: number, thighCm: number }),
]);

export const GET = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  return loadBodyWorkspace(user.id, new URL(request.url).searchParams.get("offline") === "1");
});

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const input = change.safeParse(await readJson(request));
  if (!input.success) throw new ApiError("INVALID_REQUEST");
  const { data } = input;
  const today = calendarDateInTimezone(new Date(), user.timezone);
  switch (data.kind) {
    case "identity":
      await saveBodyIdentity(user.id, {
        heightCm: data.heightCm, birthDate: data.birthDate ? new Date(data.birthDate + "T00:00:00Z") : null,
        gender: data.gender, bloodType: data.bloodType,
      });
      break;
    case "diet": {
      const { proteinFoods, fatFoods, carbFoods, vitaminFoods } = data;
      await saveBodyDiet(user.id, { proteinFoods, fatFoods, carbFoods, vitaminFoods });
      break;
    }
    case "sleep":
      if (!await saveBodySleep(user.id, today, data.sleepStart, data.wakeTime)) throw new ApiError("INVALID_REQUEST");
      break;
    case "medical":
      if (!await saveBodyVisit(user.id, today, { hospital: data.hospital, department: data.department, note: data.note })) {
        throw new ApiError("INVALID_REQUEST");
      }
      break;
    case "measurement": {
      const { weightKg, bodyFatPct, chestCm, waistCm, thighCm } = data;
      if ([weightKg, bodyFatPct, chestCm, waistCm, thighCm].every((value) => value === null)) throw new ApiError("INVALID_REQUEST");
      await createBodyMeasure(user.id, today, { weightKg, bodyFatPct, chestCm, waistCm, thighCm });
      break;
    }
  }
  return { ok: true };
});
