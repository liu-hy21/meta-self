import { z } from "zod";
import { ApiError, readJson } from "./response";

const text = z.string().trim().min(1).max(191);
const notes = z.string().refine((value) => Buffer.byteLength(value, "utf8") <= 60000);
const day = z.iso.date();
const clock = z.string().regex(/^(?:[01]\d|2[0-3]):[0-5]\d$/);
const amount = z.string().regex(/^\d{1,8}(?:\.\d{1,2})?$/)
  .refine((value) => Math.round(Number(value) * 100) <= 2_147_483_647);
export const tripInput = z.object({ title: text, traveler: text.optional(), note: notes.optional() });
export const districtInput = z.object({ district: text, project: text });
export const entryInput = z.discriminatedUnion("kind", [
  z.object({
    kind: z.literal("flight"), date: day, origin: text, destination: text,
    departTime: clock.optional(), arriveTime: clock.optional(),
    flightNo: text.optional(), cabin: text.optional(), terminal: text.optional(),
    fareYuan: amount.optional(), taxYuan: amount.optional(), totalYuan: amount.optional(),
    baggage: notes.optional(), remark: notes.optional(),
  }),
  z.object({
    kind: z.literal("hotel"), hotelName: text, checkIn: day, checkOut: day.optional(),
    nights: z.string().regex(/^\d{1,8}$/).optional(), paidYuan: amount.optional(), includes: text.optional(),
  }),
  z.object({ kind: z.literal("event"), date: day, body: notes.refine((value) => value.trim().length > 0) }),
]);
export const rhythmInput = z.object({ category: z.string(), title: z.string(), content: notes });

export async function readPlayForm(request: Request, schema: z.ZodType<Record<string, string | undefined>>) {
  const parsed = schema.safeParse(await readJson(request));
  if (!parsed.success) throw new ApiError("INVALID_REQUEST");

  const form = new FormData();
  for (const [key, value] of Object.entries(parsed.data)) {
    if (value !== undefined) form.set(key, value);
  }
  return form;
}
