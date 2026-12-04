import { z } from "zod";
import { ApiError } from "@/lib/api-v1/response";

const fields = z.object({
  name: z.string().trim().min(1).max(120),
  valueFen: z.number().int().min(0).max(9_999_999_999_999),
}).strict();

export const householdAssetInput = fields.transform(({ name, valueFen }) => ({ name, valueFen: BigInt(valueFen) }));
export const householdAssetPatch = fields.partial().refine((value) => Object.keys(value).length > 0)
  .transform(({ name, valueFen }) => ({
    ...(name === undefined ? {} : { name }),
    ...(valueFen === undefined ? {} : { valueFen: BigInt(valueFen) }),
  }));

export const householdAssetFields = { id: true, name: true, valueFen: true } as const;

export function householdAssetView(row: { id: string; name: string; valueFen: bigint }) {
  return { id: row.id, name: row.name, valueFen: Number(row.valueFen) };
}

export function parseHouseholdAsset<T>(schema: z.ZodType<T>, input: unknown): T {
  const result = schema.safeParse(input);
  if (!result.success) throw new ApiError("INVALID_REQUEST");
  return result.data;
}
