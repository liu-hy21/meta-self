import { z } from "zod";

export const playQuoteFields = { id: true, category: true, text: true, author: true, createdAt: true, summaryDay: true } as const;

export const playQuoteInput = z.object({
  category: z.enum(["WANG_CHUAN", "OTHER", "OWN", "JUDGMENT"]),
  text: z.string().trim().min(1).max(50_000),
  author: z.string().trim().max(120).nullish(),
  summaryDay: z.iso.date().optional(),
}).strict().refine(({ category, summaryDay }) => category === "OWN" || summaryDay === undefined)
.transform(({ category, text, author, summaryDay }) => ({
  category,
  text,
  author: category === "OTHER" ? author || null : null,
  ...(summaryDay === undefined ? {} : { summaryDay }),
}));
