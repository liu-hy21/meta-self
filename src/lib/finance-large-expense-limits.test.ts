import assert from "node:assert/strict";

import { financeLargeExpenseCategoryStatus } from "./finance-large-expense-limits";

assert.equal(financeLargeExpenseCategoryStatus("TRAVEL", 3_000_000), "normal");
assert.equal(financeLargeExpenseCategoryStatus("TRAVEL", 3_000_001), "over");
assert.equal(financeLargeExpenseCategoryStatus("ITEM", 1_000_001), "over");
assert.equal(financeLargeExpenseCategoryStatus("MEDICAL", 99_999_999), null);

console.log("finance large expense limit test passed");
