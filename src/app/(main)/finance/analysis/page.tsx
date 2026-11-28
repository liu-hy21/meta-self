import Link from "next/link";

import { FinanceAnalysisTabs, type FinanceAnalysisView } from "@/components/finance/finance-analysis-tabs";
import { FinanceAnalysisView as FinanceAnalysisContent } from "@/components/finance/finance-analysis-view";
import { FinanceVisibilityProvider, FinanceVisibilityToggle } from "@/components/finance/finance-visibility";
import { pageWrap } from "@/components/ui/form-shell";

const validViews: FinanceAnalysisView[] = ["signals", "ai"];

export default async function FinanceAnalysisPage({
  searchParams,
}: {
  searchParams: Promise<{ view?: string }>;
}) {
  const { view: requestedView } = await searchParams;
  const view = validViews.includes(requestedView as FinanceAnalysisView) ? requestedView as FinanceAnalysisView : "signals";

  return (
    <div className={pageWrap}>
      <FinanceVisibilityProvider>
        <div className="space-y-6">
          <header className="flex flex-wrap items-start justify-between gap-4">
            <div>
              <h2 className="section-module-title">数据分析</h2>
            </div>
            <div className="flex items-center gap-2">
              <Link
                href="/finance/profile"
                className="section-button"
              >
                返回资产结构
              </Link>
              <FinanceVisibilityToggle className="border-[var(--ink)]/20 text-[var(--ink)] hover:bg-[var(--ink)]/[0.05]" />
            </div>
          </header>

          <FinanceAnalysisTabs current={view} />
          <FinanceAnalysisContent view={view} />
        </div>
      </FinanceVisibilityProvider>
    </div>
  );
}
