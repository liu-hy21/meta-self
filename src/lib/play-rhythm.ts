export const PLAY_RHYTHM_CATEGORIES = [
  { key: "moments", label: "如何发朋友圈" },
  { key: "image", label: "如何做个人形象" },
  { key: "chat", label: "如何聊天" },
  { key: "judge", label: "如何判断人" },
  { key: "advance", label: "如何推进" },
  { key: "longterm", label: "如何谈的长久" },
] as const;

export type PlayRhythmCategory = (typeof PLAY_RHYTHM_CATEGORIES)[number]["key"];
export type PlayTab = "approach" | "places" | "rhythm";

export type PlayRhythmEntryDraft = {
  category: PlayRhythmCategory;
  title: string;
  content: string;
};

export type PlayRhythmEntryDraftResult =
  | { ok: true; data: PlayRhythmEntryDraft }
  | { ok: false; error: "category" | "title" | "content" };

const categoryKeys = new Set<string>(PLAY_RHYTHM_CATEGORIES.map((item) => item.key));

export function isPlayRhythmCategory(value: string): value is PlayRhythmCategory {
  return categoryKeys.has(value);
}

export function parsePlayTab(value: string | undefined): PlayTab {
  return value === "rhythm" || value === "places" ? value : "approach";
}

export function parsePlayRhythmRedirectPath({
  category,
  adding,
  editingId,
  error,
}: {
  category?: string;
  adding?: boolean;
  editingId?: string;
  error?: string;
}) {
  const query = new URLSearchParams({ tab: "rhythm" });
  const normalizedCategory = category?.trim();
  if (normalizedCategory && isPlayRhythmCategory(normalizedCategory)) query.set("rhythmCategory", normalizedCategory);
  if (editingId) query.set("rhythmEdit", editingId);
  else if (adding && normalizedCategory && isPlayRhythmCategory(normalizedCategory)) query.set("rhythmAdd", normalizedCategory);
  if (error) query.set("rhythmError", error);
  return `/play?${query.toString()}`;
}

export function parsePlayRhythmEntryDraft(formData: FormData): PlayRhythmEntryDraftResult {
  const category = String(formData.get("category") ?? "").trim();
  const title = String(formData.get("title") ?? "").trim();
  const content = String(formData.get("content") ?? "").trim();

  if (!isPlayRhythmCategory(category)) return { ok: false, error: "category" };
  if (!title || title.length > 160) return { ok: false, error: "title" };
  if (!content) return { ok: false, error: "content" };

  return { ok: true, data: { category, title, content } };
}

export function playRhythmCategoryLabel(category: PlayRhythmCategory) {
  return PLAY_RHYTHM_CATEGORIES.find((item) => item.key === category)?.label ?? category;
}
