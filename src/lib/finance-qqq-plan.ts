export type QqqPlanRow = {
  drawdown: number;
  triggerPrice: number;
  probability: number;
  allocation: number;
  shares: number;
  amount: number;
  averageCost: number;
  loss: number;
};

export type QqqPlanInput = {
  highPriceUsd: number;
  firstDrawdownPct: number;
  fifthDrawdownPct: number;
  cashUsd: number;
};

export function formatQqqDecimal(value: number): string {
  return value.toFixed(2);
}

export function qqqDrawdownLevels(first: number, fifth: number): number[] {
  if (!Number.isFinite(first) || !Number.isFinite(fifth) || first <= 0 || fifth >= 100 || first >= fifth) {
    throw new Error("第一档回撤须大于 0%，第五档须小于 100%，且第五档必须高于第一档。");
  }
  const firstRemaining = 1 - first / 100;
  const fifthRemaining = 1 - fifth / 100;
  const firstLogDistance = Math.log(firstRemaining);
  const fifthLogDistance = Math.log(fifthRemaining);
  return Array.from({ length: 5 }, (_, i) => {
    if (i === 0) return first;
    if (i === 4) return fifth;
    const logRemaining = firstLogDistance + (fifthLogDistance - firstLogDistance) * i / 4;
    return (1 - Math.exp(logRemaining)) * 100;
  });
}

/** Prices and cash use the caller's currency; drawdowns are percentages, not fractions. */
export function calculateQqqPlan(high: number, drawdowns: number[], cash: number, currency = "美元"): QqqPlanRow[] {
  if (!Number.isFinite(high) || high < 0.01 || high > 1_000_000_000 || !Number.isFinite(cash) || cash < 0.01 || cash > 1_000_000_000) {
    throw new Error(`高点价格和总投入现金须在 0.01 至 1,000,000,000 ${currency}之间。`);
  }
  if (drawdowns.length !== 5 || drawdowns.some((d, i) => !Number.isFinite(d) || d <= 0 || d >= 100 || (i > 0 && d <= drawdowns[i - 1]))) {
    throw new Error("五档回撤须大于 0%、小于 100%，并依次递增。");
  }
  if (high * (1 - drawdowns[4] / 100) < 0.005) {
    throw new Error("第五档触发价格过低，无法按美分显示，请调整输入。");
  }
  const shape = [0.7, 1.4, 0.95, 0.75, 0.6];
  const logDistances = drawdowns.map((d) => -Math.log1p(-d / 100));
  const firstLogDistance = logDistances[0];
  const lastLogDistance = logDistances[4];
  const depths = logDistances.map((distance) => (distance - firstLogDistance) / (lastLogDistance - firstLogDistance));
  const probabilities = depths.map((depth) => Math.pow(0.1, depth));
  const weights = depths.map((depth, i) => shape[i] * (0.5 + 0.5 * probabilities[i]) * (1 + 0.3 * depth));
  const sum = weights.reduce((a, b) => a + b, 0);
  let invested = 0;
  let shares = 0;
  return drawdowns.map((drawdown, i) => {
    const allocation = weights[i] / sum;
    const triggerPrice = high * (1 - drawdown / 100);
    const amount = cash * allocation;
    const bought = amount / triggerPrice;
    invested += amount;
    shares += bought;
    const averageCost = invested / shares;
    return { drawdown, triggerPrice, probability: probabilities[i], allocation, shares: bought, amount, averageCost, loss: Math.max(0, 1 - triggerPrice / averageCost) };
  });
}
