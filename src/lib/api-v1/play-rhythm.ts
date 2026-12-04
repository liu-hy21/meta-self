import { parsePlayRhythmEntryDraft } from "@/lib/play-rhythm";
import { writePlayRhythm } from "@/lib/play-rhythm-store";
import { readPlayForm, rhythmInput } from "./play-input";
import { ApiError } from "./response";

export async function saveMobilePlayRhythm(userId: string, request: Request, id?: string) {
  const draft = parsePlayRhythmEntryDraft(await readPlayForm(request, rhythmInput));
  if (!draft.ok) throw new ApiError("INVALID_REQUEST");
  const entry = await writePlayRhythm(userId, draft.data, id);
  if (!entry) throw new ApiError("NOT_FOUND");
  return entry;
}
