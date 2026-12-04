import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { recordMobileWeight } from "@/lib/body-measure-store";
import { calendarDateInTimezone } from "@/lib/dates";
import { z } from "zod";

const recordInput = z.object({
  clientOperationId: z.uuid(),
  weightKg: z.number().finite().positive(),
  recordedAt: z.iso.datetime(),
});

export const POST = apiRoute(async (request) => {
  const user = await requireMobileUser(request);
  const input = recordInput.safeParse(await readJson(request));
  if (!input.success) throw new ApiError("INVALID_REQUEST");
  const { recordedAt, weightKg, clientOperationId } = input.data;
  const logDate = calendarDateInTimezone(new Date(recordedAt), user.timezone);
  const record = await recordMobileWeight(user.id, logDate, weightKg, clientOperationId);
  if (!record) throw new ApiError("OPERATION_CONFLICT");
  return record;
});
