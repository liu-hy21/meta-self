import assert from "node:assert/strict";
import { normalizeShoppingName, parseIngredients } from "./family-lazy";

assert.equal(normalizeShoppingName("  玉米油　 "), "玉米油");
assert.equal(normalizeShoppingName("ＡＢＣ  牛奶"), "abc 牛奶");
assert.deepEqual(parseIngredients("娃娃菜 0.5个/次\n葱、蒜、姜\n玉米油、生抽"), [
  { name: "娃娃菜", amount: "0.5个/次" },
  { name: "葱", amount: "" }, { name: "蒜", amount: "" }, { name: "姜", amount: "" },
  { name: "玉米油", amount: "" }, { name: "生抽", amount: "" },
]);
assert.deepEqual(parseIngredients("\n"), []);
assert.deepEqual(parseIngredients("牛肉片 25元/次\n牛肉片 25元/次"), [{ name: "牛肉片", amount: "25元/次" }]);
console.log("family-lazy: normalization and ingredient parsing passed");
