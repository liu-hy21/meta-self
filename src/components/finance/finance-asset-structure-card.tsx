"use client";

import { useMemo, useState } from "react";
import Link from "next/link";

import { FinanceAssetAllocationPie } from "@/components/finance/finance-asset-allocation-pie";
import { financeModuleTitle } from "@/components/finance/finance-ui-tokens";
import { FINANCE_IDEAL_ASSET_STRUCTURE } from "@/lib/finance-asset-metrics";
import type { AssetAllocationKey, AssetAllocationSlice } from "@/lib/finance-holdings";

const actionClass = "inline-flex h-8 items-center border border-[var(--ink)]/20 px-2.5 text-xs text-[var(--ink)] transition-colors hover:border-[var(--ink)] hover:bg-[var(--gold)]";

export function FinanceAssetStructureCard({
  slices,
  sliceStates,
}: {
  slices: AssetAllocationSlice[];
  sliceStates: Partial<Record<AssetAllocationKey, "ok" | "below" | "over">>;
}) {
  const [showIdeal, setShowIdeal] = useState(false);
  const idealSlices = useMemo(
    () => FINANCE_IDEAL_ASSET_STRUCTURE.map((item) => {
      const source = slices.find((slice) => slice.key === item.key);
      return { key: item.key, label: item.label, cnyMinor: item.targetPct, color: source?.color ?? "#8b8174" };
    }),
    [slices],
  );

  return (
    <div className="p-6">
      <div className="mb-6 flex items-center justify-between gap-3">
        <h3 className={financeModuleTitle}>{showIdeal ? "常态资产结构" : "资产结构"}</h3>
        <div className="flex items-center gap-2">
          <button
            type="button"
            className={`${actionClass} ${showIdeal ? "border-[var(--ink)] bg-[var(--gold)]" : ""}`}
            aria-pressed={showIdeal}
            onClick={() => setShowIdeal((current) => !current)}
          >
            {showIdeal ? "当前资产结构" : "理想资产结构"}
          </button>
          <Link href="/finance/analysis?view=signals" className={actionClass}>
            数据分析
          </Link>
        </div>
      </div>
      {showIdeal ? (
        <>
          <FinanceAssetAllocationPie slices={idealSlices} valueMode="percentage" />
          <div className="mt-4 grid gap-3 border-t border-[var(--ink)]/[0.08] pt-4 text-sm text-[var(--muted)]">
            {FINANCE_IDEAL_ASSET_STRUCTURE.filter((item) => item.detail).map((item) => (
              <div key={item.key} className="flex items-center justify-between gap-3">
                <span className="text-[var(--ink)]">{item.label}</span>
                <span className="tabular-nums">{item.detail}</span>
              </div>
            ))}
          </div>
        </>
      ) : (
        <FinanceAssetAllocationPie slices={slices} sliceStates={sliceStates} showStatus />
      )}
    </div>
  );
}
