"use client";

import { financeCard, financeCardPadding, financeInsetCard, financeModuleTitle } from "@/components/finance/finance-ui-tokens";
import { FinanceGoldPlan } from "@/components/finance/finance-gold-plan";
import { FinanceQqqPlan } from "@/components/finance/finance-qqq-plan";
import type { GoldPlanInput } from "@/lib/finance-gold-plan";
import type { QqqPlanInput } from "@/lib/finance-qqq-plan";
import { financeGoldAverage2018To2021, financeGoldMetrics } from "@/lib/finance-gold-metrics";

export function FinanceAssetMetricsDashboard({ qqqPlan, goldPlan }: { qqqPlan: QqqPlanInput | null; goldPlan: GoldPlanInput | null }) {
  return (
    <section className={financeCard} aria-labelledby="finance-metrics-title">
      <div className={financeCardPadding}>
        <h2 id="finance-metrics-title" className={financeModuleTitle}>指标</h2>
        <section className="mt-6 space-y-3" aria-labelledby="finance-gold-metrics-title">
          <div className="flex items-baseline justify-between gap-3">
            <h3 id="finance-gold-metrics-title" className={financeModuleTitle}>黄金</h3>
            <span className="text-sm text-[var(--muted)]">元/克</span>
          </div>
          <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-5">
            {financeGoldMetrics.map((metric) => (
              <div key={metric.label} className={financeInsetCard}>
                <p className="text-sm text-[var(--muted)]">{metric.label}</p>
                <p className="mt-2 text-lg font-semibold tabular-nums text-[var(--ink)]">
                  {Math.round(metric.value)}
                </p>
              </div>
            ))}
            <div className={financeInsetCard}>
              <p className="text-sm text-[var(--muted)]">2018—2021 年平均价格</p>
              <p className="mt-2 text-lg font-semibold tabular-nums text-[var(--ink)]">{Math.round(financeGoldAverage2018To2021)}</p>
            </div>
          </div>
        </section>
        <FinanceQqqPlan initialPlan={qqqPlan} />
        <FinanceGoldPlan initialPlan={goldPlan} />
      </div>
    </section>
  );
}
