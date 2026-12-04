import { z } from "zod";
import { requireMobileUser } from "@/lib/api-v1/auth";
import { ApiError, apiRoute, readJson } from "@/lib/api-v1/response";
import { addMindLog } from "@/lib/mind-workspace";

const note = z.string().trim().refine((value) => Buffer.byteLength(value, "utf8") <= 60_000).optional();
const draft = z.object({ emotion: note, psyche: note });

export const POST = apiRoute(async (request) => {
  const { id } = await requireMobileUser(request);
  const input = draft.safeParse(await readJson(request));
  if (!input.success || (!input.data.emotion && !input.data.psyche)) throw new ApiError("INVALID_REQUEST");
  return addMindLog(id, input.data.emotion || null, input.data.psyche || null);
});
