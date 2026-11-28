import { financeCardPadding, financeDarkCard } from "@/components/finance/finance-ui-tokens";

const salaryItems = [
  { label: "到手工资", amount: "200,000" },
  { label: "住房公积金", amount: "36,000" },
  { label: "到手医保", amount: "4,000" },
] as const;

export function FinanceSalaryCard() {
  return (
    <section
      className={`${financeDarkCard} ${financeCardPadding} flex flex-col`}
      aria-labelledby="finance-salary-title"
    >
      <div className="flex items-center justify-between gap-4 border-b border-[var(--panel)]/15 pb-5">
        <h2 id="finance-salary-title" className="text-base font-semibold text-[var(--panel)]">
          工资
        </h2>
      </div>

      <dl className="mt-6 grid gap-3 sm:grid-cols-3">
        {salaryItems.map((item) => (
          <div key={item.label} className="rounded-xl border border-[var(--panel)]/15 bg-[var(--panel)]/[0.06] p-4">
            <dt className="text-sm text-[var(--panel)]/60">{item.label}</dt>
            <dd className="mt-3 text-2xl font-semibold tabular-nums text-[var(--panel)]">
              {item.amount}
              <span className="ml-1 text-sm font-normal text-[var(--panel)]/60">元</span>
            </dd>
          </div>
        ))}
      </dl>

      <p className="mt-5 border-t border-[var(--panel)]/10 pt-4 text-xs leading-5 text-[var(--panel)]/55">
        统筹医保账户、社保暂不计入流动资金
      </p>
    </section>
  );
}
