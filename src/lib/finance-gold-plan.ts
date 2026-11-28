import {
  calculateQqqPlan,
  formatQqqDecimal,
  qqqDrawdownLevels,
  type QqqPlanRow,
} from "./finance-qqq-plan";

export type GoldPlanRow = QqqPlanRow;

export type GoldPlanInput = {
  highPriceCny: number;
  firstDrawdownPct: number;
  fifthDrawdownPct: number;
  cashCny: number;
};

export const formatGoldDecimal = formatQqqDecimal;
export const goldDrawdownLevels = qqqDrawdownLevels;

export function calculateGoldPlan(high: number, drawdowns: number[], cash: number): GoldPlanRow[] {
  return calculateQqqPlan(high, drawdowns, cash, "元");
}
