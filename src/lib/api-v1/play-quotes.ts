import { z } from "zod";

export const playQuoteInput = z.object({
  category: z.enum(["WANG_CHUAN", "OTHER"]),
  text: z.string().trim().min(1).max(2_000),
  author: z.string().trim().max(120).nullish(),
}).strict().transform(({ category, text, author }) => ({
  category,
  text,
  author: category === "OTHER" ? author || null : null,
}));
