import assert from "node:assert/strict";
import { stages } from "../../ios/MetaSelfCore/Sources/MetaSelfCore/Resources/PlayGuide.json";

import { isPlayRhythmCategory, parsePlayRhythmEntryDraft, parsePlayRhythmRedirectPath, parsePlayTab, PLAY_RHYTHM_CATEGORIES } from "./play-rhythm";

assert.deepEqual(
  PLAY_RHYTHM_CATEGORIES.map((item) => item.label),
  ["如何发朋友圈", "如何做个人形象", "如何聊天", "如何判断人", "如何推进", "如何谈的长久"],
);

assert.equal(stages.length, 7);
assert.ok(stages.every((stage) => stage.actions.length === 3 && (stage.link === null || isPlayRhythmCategory(stage.link))));

for (const item of PLAY_RHYTHM_CATEGORIES) {
  assert.equal(isPlayRhythmCategory(item.key), true);
}

for (const value of ["", "unknown", "如何聊天"]) {
  assert.equal(isPlayRhythmCategory(value), false);
}

assert.equal(parsePlayTab(undefined), "approach");
assert.equal(parsePlayTab("places"), "places");
assert.equal(parsePlayTab("rhythm"), "rhythm");
assert.equal(parsePlayTab("other"), "approach");
assert.equal(parsePlayTab("approach"), "approach");
assert.equal(
  parsePlayRhythmRedirectPath({ category: "chat", adding: true, error: "required" }),
  "/play?tab=rhythm&rhythmCategory=chat&rhythmAdd=chat&rhythmError=required",
);
assert.equal(
  parsePlayRhythmRedirectPath({ category: "chat", editingId: "entry-1", error: "required" }),
  "/play?tab=rhythm&rhythmCategory=chat&rhythmEdit=entry-1&rhythmError=required",
);

const validForm = new FormData();
validForm.set("category", "chat");
validForm.set("title", "先听后说");
validForm.set("content", "先理解对方，再回应重点。");
assert.deepEqual(parsePlayRhythmEntryDraft(validForm), {
  ok: true,
  data: { category: "chat", title: "先听后说", content: "先理解对方，再回应重点。" },
});

const invalidForm = new FormData();
invalidForm.set("category", "unknown");
invalidForm.set("title", "");
invalidForm.set("content", "");
assert.deepEqual(parsePlayRhythmEntryDraft(invalidForm), { ok: false, error: "category" });

console.log("play rhythm categories passed");
