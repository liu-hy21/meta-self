import assert from "node:assert/strict";
import { financeGoldMetrics, financeGoldAverage2018To2021 } from "./finance-gold-metrics";

assert.deepEqual(financeGoldMetrics.map((metric) => metric.value), [1198.5, 396, 211, 260.5]);
assert.equal(financeGoldAverage2018To2021, 336.4);
assert.equal(financeGoldMetrics.map((metric) => metric.value.toFixed(2)).join("|"), "1198.50|396.00|211.00|260.50");
