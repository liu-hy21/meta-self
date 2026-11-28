import assert from "node:assert/strict";
import { resolveUiSection } from "./ui-section";

for (const route of ["/library/family", "/library/family/kitchen", "/library/family/chores", "/library/family/support"]) assert.equal(resolveUiSection(route), "family");
for (const route of ["/finance/profile", "/finance/analysis", "/play", "/library/video", "/english/travel"]) assert.equal(resolveUiSection(route), "play");
for (const route of ["/body/profile", "/mind/log", "/work/profile", "/relation/analysis/person/ai", "/relation/persona/person"]) assert.equal(resolveUiSection(route), "personal");
for (const route of ["/", "/library/chat", "/library/article/topic", "/library/draw/tool", "/library/corp", "/playground", "/library/family-other"]) assert.equal(resolveUiSection(route), null);
console.log("section route ownership passed");
