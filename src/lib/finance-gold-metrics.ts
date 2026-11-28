export type FinanceGoldMetric = {
  label: string;
  value: number;
  approximate?: boolean;
};

export const financeGoldMetrics: FinanceGoldMetric[] = [
  { label: "2026 年本轮高点", value: 1198.5, approximate: true },
  { label: "2011 年历史高点", value: 396, approximate: true },
  { label: "2011 高点后的阶段大底（2015 年）", value: 211 },
  { label: "2018—2021 年最低点", value: 260.5 },
];

export const financeGoldAverage2018To2021 = 336.4;
