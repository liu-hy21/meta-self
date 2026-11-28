import assert from "node:assert/strict";
import { calculateGoldPlan, formatGoldDecimal, goldDrawdownLevels } from "./finance-gold-plan";

const near = (actual: number, expected: number, tolerance = 1e-9) =>
  assert.ok(Math.abs(actual - expected) < tolerance, `${actual} != ${expected}`);

const drawdowns = goldDrawdownLevels(10, 50);
const rows = calculateGoldPlan(800, drawdowns, 100_000);

assert.equal(formatGoldDecimal(drawdowns[1]), "22.30");
near(drawdowns[0], 10);
near(drawdowns[4], 50);
near(drawdowns[1], 22.2993980767, 1e-9);
near(rows[0].probability, 1);
near(rows[4].probability, 0.1);
near(rows.reduce((sum, row) => sum + row.amount, 0), 100_000, 1e-6);
assert.ok(rows[1].allocation > rows[0].allocation);
assert.ok(rows[1].allocation > rows[2].allocation);
assert.ok(rows.every((row) => row.triggerPrice > 0 && row.averageCost > 0));
