import { z } from "zod";

const optionalText = (max: number) => z.string().trim().max(max).nullish().transform((value) => value || null);

const savedPlaceFields = {
  name: z.string().trim().min(1).max(120),
  location: optionalText(240),
  note: optionalText(2_000),
};

export const playRestaurantInput = z.object({ ...savedPlaceFields, dishes: optionalText(240) }).strict();
export const playOutingInput = z.object({
  ...savedPlaceFields,
  activity: optionalText(240),
  travelRange: z.enum(["NEARBY", "AWAY"]).optional(),
}).strict();

const placeSelect = {
  id: true, name: true, location: true, note: true, createdAt: true,
} as const;
export const playRestaurantFields = { ...placeSelect, dishes: true } as const;
export const playOutingFields = { ...placeSelect, activity: true, travelRange: true } as const;
