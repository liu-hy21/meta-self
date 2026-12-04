"use server";

import { revalidatePath } from "next/cache";
import { writePlayRhythm } from "@/lib/play-rhythm-store";
import { getAppUserId } from "@/lib/user";
import { parsePlayRhythmEntryDraft } from "@/lib/play-rhythm";

export async function savePlayRhythmEntry(formData: FormData): Promise<{ ok: boolean; error?: string }> {
  const userId = await getAppUserId();
  const draft = parsePlayRhythmEntryDraft(formData);
  if (!draft.ok) {
    const messages = { category: "请选择有效板块", title: "请填写标题，最多160字", content: "请填写正文" };
    return { ok: false, error: messages[draft.error] };
  }
  if (Buffer.byteLength(draft.data.content, "utf8") > 60000) return { ok: false, error: "正文过长，请拆成多条保存" };
  const id = String(formData.get("id") ?? "").trim();
  try {
    if (!await writePlayRhythm(userId, draft.data, id)) {
      return { ok: false, error: "这条内容已不存在，请刷新页面后重试" };
    }
  } catch {
    return { ok: false, error: "保存失败，内容已保留，请重试" };
  }
  revalidatePath("/play");
  return { ok: true };
}
