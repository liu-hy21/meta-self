import assert from "node:assert/strict";
import { calculateQqqPlan, formatQqqDecimal, qqqDrawdownLevels } from "./finance-qqq-plan";

const drawdowns = qqqDrawdownLevels(10, 50);
const rows = calculateQqqPlan(500, drawdowns, 100_000);
const near = (actual: number, expected: number, tolerance = 0.005) => assert.ok(Math.abs(actual - expected) < tolerance, `${actual} != ${expected}`);
near(drawdowns[0], 10, 1e-9);
near(drawdowns[1], 22.2993980767, 1e-9);
near(drawdowns[2], 32.9179606750, 1e-9);
near(drawdowns[3], 42.0853907356, 1e-9);
near(drawdowns[4], 50, 1e-9);
assert.equal(formatQqqDecimal(drawdowns[1]), "22.30");
assert.equal(formatQqqDecimal(500), "500.00");
const remainingPrices = drawdowns.map((drawdown) => 1 - drawdown / 100);
near(remainingPrices[1] / remainingPrices[0], remainingPrices[2] / remainingPrices[1], 1e-9);
near(remainingPrices[2] / remainingPrices[1], remainingPrices[3] / remainingPrices[2], 1e-9);
near(remainingPrices[3] / remainingPrices[2], remainingPrices[4] / remainingPrices[3], 1e-9);
near(qqqDrawdownLevels(10, 10.01)[1], 10.0025001042, 1e-9);
assert.throws(() => qqqDrawdownLevels(20, 20));
assert.throws(() => qqqDrawdownLevels(20, 10));
near(rows[1].amount, 32980.52);
near(rows[4].averageCost, 345.76021264, 1e-7);
near(rows[4].loss, 0.27695556, 1e-7);
near(rows.reduce((sum, row) => sum + row.amount, 0), 100_000);
near(rows[0].probability, 1);
near(rows[1].probability, Math.pow(0.1, 0.25), 1e-9);
near(rows[2].probability, Math.pow(0.1, 0.5), 1e-9);
near(rows[3].probability, Math.pow(0.1, 0.75), 1e-9);
near(rows[4].probability, 0.1);
for (const levels of [[0.01, 0.02, 0.03, 0.04, 99.99], [0.01, 99.96, 99.97, 99.98, 99.99], [10, 11, 12, 49, 50]]) {
  const result = calculateQqqPlan(500, levels, 0.01);
  assert.ok(result.every((row, i) => Number.isFinite(row.averageCost) && (i === 1 || row.allocation < result[1].allocation)));
}
assert.throws(() => calculateQqqPlan(500, [10, 20, 20, 40, 50], 100));
assert.throws(() => calculateQqqPlan(500, [10, 20, 30, 40, 100], 100));
assert.throws(() => calculateQqqPlan(0, [10, 20, 30, 40, 50], 100));
