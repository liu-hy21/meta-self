import Link from "next/link";

export type FinanceAnalysisView = "signals" | "ai";

const views: { key: FinanceAnalysisView; number: string; label: string }[] = [
  { key: "signals", number: "01", label: "市场信号分析" },
  { key: "ai", number: "02", label: "AI 分析" },
];

export function FinanceAnalysisTabs({ current }: { current: FinanceAnalysisView }) {
  return (
    <nav
      aria-label="财商数据分析分区"
      className="flex gap-2 overflow-x-auto border-b-2 border-[var(--ink)]/15 pb-1"
    >
      {views.map((view) => {
        const active = current === view.key;
        return (
          <Link
            key={view.key}
            href={`/finance/analysis?view=${view.key}`}
            aria-current={active ? "page" : undefined}
            className="section-button section-tab shrink-0"
          >
            {view.label}
          </Link>
        );
      })}
    </nav>
  );
}
