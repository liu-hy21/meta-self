import { z } from "zod";

const optionalText = (max: number) => z.string().trim().max(max).nullish().transform((value) => value || null);
export const giftInput = z.object({
  recipient: z.enum(["ELDERS", "PARTNER"]),
  name: z.string().trim().min(1).max(120),
  occasion: optionalText(80),
  note: optionalText(2000),
}).strict();
export const giftFields = { id: true, recipient: true, name: true, occasion: true, note: true, createdAt: true } as const;
