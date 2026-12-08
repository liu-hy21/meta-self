import assert from "node:assert/strict";
import { test } from "node:test";
import { playQuoteInput } from "./play-quotes";

test("personal quotes store trimmed text without an author", () => {
  assert.deepEqual(playQuoteInput.parse({ category: "OWN", text: "  自己的总结  " }), {
    category: "OWN", text: "自己的总结", author: null,
  });
  assert.deepEqual(playQuoteInput.parse({ category: "OWN", text: "总结", author: "署名" }), {
    category: "OWN", text: "总结", author: null,
  });
  assert.equal(playQuoteInput.safeParse({ category: "OWN", text: " \n " }).success, false);
});

test("personal summaries store a valid calendar day only", () => {
  assert.equal(playQuoteInput.parse({ category: "OWN", text: "总结", summaryDay: "2024-02-29" }).summaryDay, "2024-02-29");
  assert.equal(playQuoteInput.safeParse({ category: "OWN", text: "总结", summaryDay: "2025-02-29" }).success, false);
  assert.equal(playQuoteInput.safeParse({ category: "OTHER", text: "引用", summaryDay: "2026-12-05" }).success, false);
});

test("judgments use their own category without an attribution or a summary date", () => {
  assert.deepEqual(playQuoteInput.parse({ category: "JUDGMENT", text: "  保留自己的判断  ", author: "忽略" }), {
    category: "JUDGMENT", text: "保留自己的判断", author: null,
  });
  assert.equal(playQuoteInput.safeParse({ category: "JUDGMENT", text: "判断", summaryDay: "2026-12-06" }).success, false);
});
