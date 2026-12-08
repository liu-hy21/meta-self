import Charts
import MetaSelfCore
import SwiftUI

struct LedgerPeriodPicker: View {
    @Binding var date: Date
    let annual: Bool
    let years: [Int]

    var body: some View {
        HStack {
            step(-1, title: annual ? "上一年" : "上个月", symbol: "chevron.left")
            Spacer(minLength: 6)
            Menu {
                Picker("年份", selection: Binding(
                    get: { LedgerDates.calendar.component(.year, from: date) },
                    set: { select(year: $0, month: LedgerDates.calendar.component(.month, from: date)) }
                )) {
                    ForEach(Array(Set(years + [LedgerDates.calendar.component(.year, from: date)] )).sorted(by: >), id: \.self) {
                        Text("\($0) 年").tag($0)
                    }
                }
                if !annual {
                    Picker("月份", selection: Binding(
                        get: { LedgerDates.calendar.component(.month, from: date) },
                        set: { select(year: LedgerDates.calendar.component(.year, from: date), month: $0) }
                    )) {
                        ForEach(1...12, id: \.self) { Text("\($0) 月").tag($0) }
                    }
                }
            } label: {
                Text(LedgerDates.label(date, annual: annual))
                    .font(.headline)
                    .frame(minHeight: 44)
            }
            .accessibilityLabel(annual ? "选择统计年份" : "选择月份")
            .accessibilityValue(LedgerDates.label(date, annual: annual))
            Spacer(minLength: 6)
            step(1, title: annual ? "下一年" : "下个月", symbol: "chevron.right")
        }
        .foregroundStyle(LedgerStyle.ink)
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .tactileRecessed(radius: 22)
    }

    private func step(_ delta: Int, title: String, symbol: String) -> some View {
        Button { date = LedgerDates.shift(date, delta, annual: annual) } label: {
            Image(systemName: symbol).font(.subheadline.weight(.semibold)).frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func select(year: Int, month: Int) {
        if let next = LedgerDates.calendar.date(from: DateComponents(year: year, month: month, day: 1)) { date = next }
    }
}

private extension FinanceLedger {
    var selectableYears: [Int] {
        let now = LedgerDates.calendar.component(.year, from: .now)
        return Array((now - 8)...(now + 1)) + entries.compactMap { Int($0.day.prefix(4)) }
    }
}

struct LedgerBills: View {
    let ledger: FinanceLedger
    let visible: Bool
    let edit: (LedgerEntry) -> Void
    @State private var month = LedgerDates.monthStart(.now)
    @State private var specificDay: Date?
    @State private var category: LedgerCategory?
    @State private var kind: LedgerKind?
    @State private var sortByAmount = false
    @State private var search = ""

    private var rows: [LedgerEntry] {
        let prefix = specificDay.map(LedgerDates.day) ?? LedgerDates.prefix(month)
        let needle = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = ledger.recentFirst.filter {
            $0.day.hasPrefix(prefix) && (kind == nil || $0.type == kind) &&
            (category == nil || $0.category == category) &&
            (needle.isEmpty || $0.remark.localizedStandardContains(needle))
        }
        return sortByAmount ? matched.sorted { $0.amountMinor > $1.amountMinor } : matched
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Text("账单明细").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                LedgerPeriodPicker(date: $month, annual: false, years: ledger.selectableYears)
                    .onChange(of: month) { _, _ in specificDay = nil }
                filters
                if rows.isEmpty {
                    LedgerCard { Text("暂无符合条件的账单").foregroundStyle(LedgerStyle.secondary) }
                } else if sortByAmount {
                    LedgerCard {
                        ForEach(rows) { entry in LedgerRow(entry: entry, visible: visible, showsDate: true) { edit(entry) } }
                    }
                } else {
                    let groups = Dictionary(grouping: rows, by: \.day)
                    ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                        let entries = groups[day] ?? []
                        LedgerCard {
                            LabeledContent(day, value: "支出 " + ledgerMoney(entries.reduce(0) { $0 + $1.expenseMinor }, visible: visible))
                                .font(.subheadline.weight(.semibold))
                            ForEach(entries) { entry in LedgerRow(entry: entry, visible: visible) { edit(entry) } }
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 22)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var filters: some View {
        LedgerCard {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(LedgerStyle.secondary)
                    .accessibilityHidden(true)
                TextField("搜索备注", text: $search)
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("ledger-bill-search")
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 42)
            .tactileRecessed(radius: 12)
            TactileDashedDivider()
            HStack {
                Menu {
                    Picker("分类", selection: $category) {
                        Text("全部分类").tag(LedgerCategory?.none)
                        ForEach(LedgerCategory.allCases) { Text($0.title).tag(Optional($0)) }
                    }
                    Picker("交易类型", selection: $kind) {
                        Text("全部交易").tag(LedgerKind?.none)
                        ForEach(LedgerKind.allCases) { Text($0.title).tag(Optional($0)) }
                    }
                } label: {
                    Label(filterLabel, systemImage: "line.3.horizontal.decrease").frame(minHeight: 44)
                }
                Spacer()
                Menu {
                    Button("按日期") { sortByAmount = false }
                    Button("按金额从高到低") { sortByAmount = true }
                    Button("整月") { specificDay = nil }
                    Button("指定日期") { specificDay = month }
                } label: {
                    Label(sortByAmount ? "按金额" : "按日期", systemImage: "arrow.up.arrow.down")
                        .frame(minHeight: 44)
                }
            }
            .font(.subheadline)
            if let day = specificDay {
                DatePicker("指定日期", selection: Binding(get: { day }, set: { specificDay = $0 }), displayedComponents: .date)
                    .environment(\.calendar, LedgerDates.calendar)
                    .environment(\.timeZone, LedgerDates.calendar.timeZone)
            }
        }
    }

    private var filterLabel: String {
        [category?.title, kind?.title].compactMap { $0 }.joined(separator: " · ").nilIfEmpty ?? "筛选"
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

struct LedgerAnalytics: View {
    let ledger: FinanceLedger
    let visible: Bool
    let edit: (LedgerEntry) -> Void
    @State private var annual = false
    @State private var date = LedgerDates.monthStart(.now)
    @State private var drilledCategory: LedgerCategory?

    private var currentPrefix: String { LedgerDates.prefix(date, annual: annual) }
    private var total: LedgerTotals { ledger.totals(for: currentPrefix) }
    private var previous: LedgerTotals {
        ledger.totals(for: LedgerDates.prefix(LedgerDates.shift(date, -1, annual: annual), annual: annual))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("消费统计").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                TactileSlidingTabs(
                    options: [false, true],
                    selection: annual,
                    title: { $0 ? "年度统计" : "月度统计" },
                    dotColor: { $0 ? MetaSelfStyle.violet : MetaSelfStyle.dataPink },
                    containerIdentifier: "ledger-period",
                    compact: true
                ) { annual = $0 }
                LedgerPeriodPicker(date: $date, annual: annual, years: ledger.selectableYears)
                LedgerCard(dark: true, accent: MetaSelfStyle.dataPink) {
                    LedgerMetric(title: annual ? "全年累计支出" : "本月累计支出", value: amount(total.expenses), large: true)
                    TactileDashedDivider()
                    LabeledContent("收入", value: amount(total.income)).monospacedDigit()
                    LabeledContent("已转入储蓄", value: amount(total.saved)).monospacedDigit()
                    if visible {
                        Text(comparison)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(total.expenses > previous.expenses ? MetaSelfStyle.hardwareRed : MetaSelfStyle.mint)
                    }
                }
                // Hardware LED 5x7 dot-matrix readout capsules (cherry-picked from Img 6)
                HStack(spacing: 12) {
                    FinanceDotMatrixReadout(
                        label: annual ? "月均支出" : "日均支出",
                        value: ledAverageSpend,
                        tint: MetaSelfStyle.dataPink
                    )
                    FinanceDotMatrixReadout(
                        label: "储蓄率",
                        value: ledSavingsRate,
                        tint: MetaSelfStyle.mint
                    )
                }
                LedgerCard(accent: LedgerStyle.spending) {
                    Text("消费分类").font(.headline)
                    if visible { categoryChart }
                    VStack(spacing: 0) {
                        ForEach(Array(categoryRanking.enumerated()), id: \.element.id) { index, category in
                            if index > 0 { TactileDashedDivider() }
                            categoryRow(category, rank: index + 1)
                        }
                    }
                }
                LedgerCard {
                    Text(annual ? "每月消费趋势" : "每日消费趋势").font(.headline)
                    if visible { trendChart } else { hiddenChart }
                }
                LedgerCard {
                    Text("收入、支出与储蓄").font(.headline)
                    if visible { comparisonChart } else { hiddenChart }
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 22)
        }
        .navigationDestination(item: $drilledCategory) { category in
            let rows = ledger.recentFirst.filter { $0.day.hasPrefix(currentPrefix) && $0.category == category }
            List {
                if rows.isEmpty { Text("这段时间暂无该类消费").foregroundStyle(.secondary) }
                ForEach(rows) { entry in LedgerRow(entry: entry, visible: visible, showsDate: true) { edit(entry) } }
            }
            .financeSurface()
            .navigationTitle(category.title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var categoryRanking: [LedgerCategory] {
        LedgerCategory.allCases.sorted { (total.categories[$0] ?? 0) > (total.categories[$1] ?? 0) }
    }

    private var ledAverageSpend: String {
        guard visible else { return "••••" }
        let divisor = Double(annual ? 12 : (LedgerDates.calendar.range(of: .day, in: .month, for: date)?.count ?? 30))
        let avgYuan = (Double(total.expenses) / 100.0) / max(1, divisor)
        if avgYuan >= 1000 {
            return String(format: "¥%.1fK", avgYuan / 1000.0)
        }
        return String(format: "¥%.0f", avgYuan)
    }

    private var ledSavingsRate: String {
        guard visible else { return "••••" }
        guard total.income > 0 else { return "0%" }
        let rate = Int((Double(total.saved) / Double(total.income) * 100).rounded())
        return "\(rate)%"
    }

    private func categoryRow(_ category: LedgerCategory, rank: Int) -> some View {
        let rankColor: Color = switch rank {
        case 1: MetaSelfStyle.hardwareRed
        case 2: MetaSelfStyle.violet
        case 3: MetaSelfStyle.mint
        default: MetaSelfStyle.muted
        }
        let minor = total.categories[category, default: 0]
        let ratio = total.expenses > 0 ? Double(minor) / Double(total.expenses) : 0
        return Button { drilledCategory = category } label: {
            HStack(spacing: 10) {
                Text("\(rank)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(rankColor)
                    .frame(width: 16, alignment: .leading)
                VStack(alignment: .leading, spacing: 5) {
                    Text(category.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(LedgerStyle.ink)
                    if visible && total.expenses > 0 {
                        TactileProgressTrack(fraction: ratio, tint: rank <= 3 ? rankColor : LedgerStyle.spending, height: 4)
                            .frame(width: 72)
                    }
                }
                Spacer(minLength: 4)
                HStack(spacing: 6) {
                    Text(amount(minor))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LedgerStyle.ink)
                        .monospacedDigit()
                    if total.expenses > 0 && visible {
                        Text(ledgerPercent(ratio))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(LedgerStyle.secondary)
                    }
                    TactileChevronBadge()
                }
            }
            .padding(.vertical, 8)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("ledger-drill-" + category.rawValue)
    }

    private var categoryChart: some View {
        Chart(categoryRanking) { category in
            BarMark(x: .value("净支出", yuan(total.categories[category, default: 0])), y: .value("分类", category.title))
                .foregroundStyle(LedgerStyle.spending)
                .accessibilityLabel(category.title)
                .accessibilityValue(amount(total.categories[category, default: 0]))
        }
        .chartYScale(domain: categoryRanking.map(\.title))
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { tap in
                        guard let area = proxy.plotFrame else { return }
                        let frame = geometry[area]
                        guard frame.contains(tap.location),
                              let title: String = proxy.value(atY: tap.location.y - frame.minY) else { return }
                        drilledCategory = LedgerCategory.allCases.first { $0.title == title }
                    })
            }
        }
        .frame(height: 172)
    }

    private var trendChart: some View {
        let values = Dictionary(grouping: ledger.entries.filter { $0.day.hasPrefix(currentPrefix) },
                                by: { annual ? String($0.day.prefix(7)) : $0.day })
        let count = annual ? 12 : LedgerDates.calendar.range(of: .day, in: .month, for: date)?.count ?? 31
        return Chart(1...count, id: \.self) { index in
            let key = currentPrefix + String(format: "-%02d", index)
            let sum = values[key, default: []].reduce(0) { $0 + $1.expenseMinor }
            LineMark(x: .value(annual ? "月" : "日", index), y: .value("支出", yuan(sum)))
                .foregroundStyle(LedgerStyle.spending)
        }
        .chartXAxis {
            AxisMarks(values: annual ? [1, 3, 6, 9, 12] : [1, 7, 14, 21, count]) {
                AxisGridLine()
                AxisValueLabel()
            }
        }
        .frame(height: 160)
    }

    private var comparisonChart: some View {
        let pairs = [("收入", total.income), ("支出", total.expenses), ("储蓄", total.saved)]
        return Chart(pairs, id: \.0) { pair in
            BarMark(x: .value("类型", pair.0), y: .value("金额", yuan(pair.1)))
                .foregroundStyle(pair.0 == "支出" ? LedgerStyle.spending : LedgerStyle.savings)
        }
        .frame(height: 160)
    }

    private var hiddenChart: some View { Text("金额已隐藏").font(.subheadline).foregroundStyle(LedgerStyle.secondary) }

    private var comparison: String {
        let baseline = annual ? "去年" : "上月"
        let difference = total.expenses - previous.expenses
        if difference == 0 { return "与\(baseline)支出持平" }
        return "比\(baseline)" + (difference > 0 ? "多支出 " : "少支出 ") + amount(abs(difference))
    }

    private func amount(_ minor: Int) -> String { ledgerMoney(minor, visible: visible) }
    private func yuan(_ minor: Int) -> Double { Double(minor) / 100 }
}

struct LedgerSavingsTrend: View {
    let ledger: FinanceLedger
    let visible: Bool

    var body: some View {
        LedgerCard {
            Text("累计储蓄增长").font(.headline)
            if visible {
                let ending = LedgerDates.monthStart(.now)
                let months = (0..<12).reversed().map { LedgerDates.shift(ending, -$0, annual: false) }
                let transfers = ledger.entries.filter { $0.type == .transfer }
                Chart(months, id: \.self) { month in
                    let until = LedgerDates.prefix(month)
                    let minor = transfers.reduce(ledger.opening.savingsMinor) { $0 + (String($1.day.prefix(7)) <= until ? $1.amountMinor : 0) }
                    LineMark(x: .value("月份", month, unit: .month), y: .value("累计储蓄", Double(minor) / 100))
                        .foregroundStyle(LedgerStyle.savings)
                        .accessibilityValue(ledgerMoney(minor, visible: true))
                }
                .frame(height: 165)
            } else {
                Text("金额已隐藏").font(.subheadline).foregroundStyle(LedgerStyle.secondary)
            }
        }
    }
}
