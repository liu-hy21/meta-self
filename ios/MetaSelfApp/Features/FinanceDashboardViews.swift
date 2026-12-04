import Charts
import MetaSelfCore
import SwiftUI

enum FinancePalette {
    // Surfaces and controls share the app palette; chart colors describe financial data.
    static let background = MetaSelfStyle.background
    static let surface = MetaSelfStyle.surface
    static let ink = MetaSelfStyle.ink
    static let secondary = MetaSelfStyle.secondary
    static let accent = MetaSelfStyle.accent
    static let hero = MetaSelfStyle.surface
    static let positive = MetaSelfStyle.adaptive(0x4D735E, 0xA9CCB1)
    static let negative = MetaSelfStyle.adaptive(0xA45E42, 0xE6B19B)
    static let line = MetaSelfStyle.border

    static func layer(_ key: String) -> Color {
        switch key {
        case "satellite": MetaSelfStyle.adaptive(0xA36E53, 0xC99880)
        case "tech": MetaSelfStyle.adaptive(0x8C7956, 0xBCA780)
        case "hedge": MetaSelfStyle.adaptive(0xC2A570, 0xD9C18F)
        case "broad": MetaSelfStyle.adaptive(0x687E79, 0x9CB5AF)
        default: MetaSelfStyle.adaptive(0xA5AD96, 0xC3CCB1)
        }
    }
}

struct FinancePanel<Content: View>: View {
    let title: String?
    @ViewBuilder let content: () -> Content
    @ScaledMetric(relativeTo: .headline) private var headingSize = 16

    init(_ title: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title { Text(title).font(.system(size: headingSize, weight: .semibold)).accessibilityAddTraits(.isHeader) }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .foregroundStyle(FinancePalette.ink)
        .background(FinancePalette.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(FinancePalette.line, lineWidth: 0.75) }
        .compositingGroup()
        .shadow(color: .black.opacity(0.025), radius: 12, y: 4)
    }
}

extension View {
    func financeSurface() -> some View {
        self.listSectionSpacing(24)
            .environment(\.defaultMinListRowHeight, 52)
            .scrollContentBackground(.hidden)
            .background(FinancePalette.background)
            .toolbarBackground(FinancePalette.background, for: .navigationBar)
            .tint(FinancePalette.accent)
    }

    func financeRowSurface() -> some View { listRowBackground(FinancePalette.surface) }
}

struct FinanceNavigationRow: View {
    let title: String
    let symbol: String
    @ScaledMetric(relativeTo: .title3) private var iconSize = 20
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: iconSize)).foregroundStyle(FinancePalette.accent)
                .frame(width: iconSize + 8).accessibilityHidden(true)
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(FinancePalette.ink)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(FinancePalette.secondary).accessibilityHidden(true)
        }
        .padding(.vertical, 12).frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

struct FinanceTrend: View {
    enum Range: String, CaseIterable, Identifiable {
        case month = "30天", quarter = "90天", year = "1年", all = "全部"
        var id: Self { self }
        var days: Int? {
            switch self { case .month: 30; case .quarter: 90; case .year: 365; case .all: nil }
        }
    }
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let workspace: FinanceWorkspace
    let visible: Bool
    let canEdit: Bool
    let edit: () -> Void
    @State private var range = Range.all
    @State private var selected: String?

    private var points: [FinanceSnapshot] {
        guard let days = range.days, let latest = workspace.snapshots.last.flatMap({ financeDate($0.day) }) else { return workspace.snapshots }
        let cutoff = latest.addingTimeInterval(-86_400 * Double(days))
        return workspace.snapshots.filter { financeDate($0.day).map { $0 >= cutoff } ?? false }
    }

    private var chartBounds: ClosedRange<Double> {
        let values = points.map { Double($0.totalCnyMinor) / 100 }
        let low = values.min() ?? 0, high = values.max() ?? 1
        let padding = max((high - low) * 0.2, max(abs(high) * 0.001, 1))
        return (low - padding)...(high + padding)
    }

    var body: some View {
        let last = points.last
        let focus = points.first(where: { $0.day == selected })
        VStack(alignment: .leading, spacing: 20) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(focus == nil ? "总资产 · 人民币" : "资产快照 · 人民币")
                        .font(.subheadline).foregroundStyle(FinancePalette.secondary)
                    Spacer()
                    editButton
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text(focus == nil ? "总资产 · 人民币" : "资产快照 · 人民币").font(.subheadline)
                    editButton
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                FinanceMaskedValue(amount: money(focus?.totalCnyMinor ?? workspace.metrics.totalCnyMinor, visible: true), visible: visible)
                    .font(.largeTitle.weight(.medium))
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("finance-total")
                    .accessibilityLabel(visible ? (focus == nil ? "总资产 " : "资产快照 ") + money(focus?.totalCnyMinor ?? workspace.metrics.totalCnyMinor, visible: true) : "资产金额已隐藏")
                if let first = points.first, let last, points.count > 1 {
                    let change = last.totalCnyMinor - first.totalCnyMinor
                    let rate = first.totalCnyMinor > 0 ? Double(change) / Double(first.totalCnyMinor) : 0
                    FinanceMaskedValue(amount: "区间变化  " + money(change, visible: true) + "  ·  " + pct(rate), visible: visible, hiddenText: "区间变化  ••••")
                        .font(.subheadline).foregroundStyle(FinancePalette.accent)
                        .monospacedDigit()
                }
            }
            HStack(spacing: 4) {
                ForEach(Range.allCases) { item in
                    Button { range = item; selected = nil } label: {
                        Text(item.rawValue).font(.subheadline.weight(range == item ? .semibold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(range == item ? FinancePalette.accent : FinancePalette.secondary)
                            .background(range == item ? MetaSelfStyle.highlight : .clear, in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("资产趋势 " + item.rawValue)
                    .accessibilityAddTraits(range == item ? .isSelected : [])
                }
            }
            .padding(4)
            .background(MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 14))
            if points.isEmpty {
                Text("更新资产后可查看趋势").font(.subheadline).foregroundStyle(FinancePalette.secondary)
                    .frame(maxWidth: .infinity, minHeight: 144)
            } else if visible {
                Chart {
                    ForEach(points) { item in
                        AreaMark(x: .value("日期", item.day), yStart: .value("基线", chartBounds.lowerBound), yEnd: .value("人民币元", Double(item.totalCnyMinor) / 100))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(LinearGradient(colors: [FinancePalette.accent.opacity(0.16), FinancePalette.accent.opacity(0.01)], startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("日期", item.day), y: .value("人民币元", Double(item.totalCnyMinor) / 100))
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .foregroundStyle(FinancePalette.accent)
                        if points.count == 1 || item.day == selected {
                            PointMark(x: .value("日期", item.day), y: .value("人民币元", Double(item.totalCnyMinor) / 100))
                                .foregroundStyle(FinancePalette.ink)
                        }
                    }
                }
                .chartYScale(domain: chartBounds)
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 2)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3])).foregroundStyle(FinancePalette.line)
                        AxisValueLabel {
                            if let amount = value.as(Double.self) {
                                Text(amount.formatted(.number.locale(Locale(identifier: "zh_CN")).notation(.compactName).precision(.fractionLength(1))))
                                    .font(.caption2).foregroundStyle(FinancePalette.secondary)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) { value in
                        AxisValueLabel {
                            if let day = value.as(String.self) { Text(String(day.suffix(5))).foregroundStyle(FinancePalette.secondary) }
                        }
                    }
                }
                .chartXSelection(value: $selected)
                .frame(height: 144)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .accessibilityLabel("资产趋势")
            } else { FinancePrivacyPlaceholder().frame(height: 144) }
            if let last {
                Menu {
                    Picker("查看快照", selection: $selected) {
                        Text("最新快照").tag(String?.none)
                        ForEach(points, id: \.day) { Text($0.day).tag(Optional($0.day)) }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text("查看快照")
                        Spacer()
                        Text(focus?.day ?? last.day).monospacedDigit()
                        Image(systemName: "chevron.down").font(.caption2).accessibilityHidden(true)
                    }
                    .font(.footnote).foregroundStyle(FinancePalette.secondary).frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .disabled(!visible).accessibilityHidden(!visible)
            }
            Rectangle().fill(FinancePalette.line).frame(height: 0.75)
            let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
            layout {
                FinanceHeroMetric(title: focus == nil ? "流动现金" : "当前流动现金", value: money(workspace.metrics.liquidCashCnyMinor, visible: true), visible: visible)
                FinanceHeroMetric(title: focus == nil ? "可配置现金" : "当前可配置现金", value: money(workspace.metrics.configurableCashCnyMinor, visible: true), visible: visible)
            }
        }
        .padding(24)
        .foregroundStyle(FinancePalette.ink)
        .background(FinancePalette.hero, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(FinancePalette.line, lineWidth: 0.75) }
    }

    private var editButton: some View {
        Button(action: edit) {
            Label("更新资产", systemImage: "square.and.pencil")
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(MetaSelfStyle.selection, in: Capsule())
        }
        .buttonStyle(.plain).foregroundStyle(FinancePalette.ink)
        .disabled(!canEdit).opacity(canEdit ? 1 : 0.5)
    }
}

private struct FinanceHeroMetric: View {
    let title: String
    let value: String
    let visible: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption).foregroundStyle(FinancePalette.secondary)
            FinanceMaskedValue(amount: value, visible: visible).font(.subheadline.weight(.medium)).monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct FinanceMaskedValue: View {
    let amount: String
    let visible: Bool
    var hiddenText = "••••"
    var body: some View {
        Text(amount).hidden()
            .overlay(alignment: .topLeading) { Text(visible ? amount : hiddenText) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(visible ? amount : "金额已隐藏")
    }
}

struct FinanceAllocation: View {
    let workspace: FinanceWorkspace
    let visible: Bool
    @State private var ideal = false
    @State private var selected: String?

    private struct Item: Identifiable {
        var id: String { key }
        let key: String
        let label: String
        let amount: Double
        let detail: String?
    }

    private var items: [Item] {
        if ideal {
            return workspace.ideal.map { Item(key: $0.key, label: $0.label, amount: $0.targetPct, detail: $0.detail) }
        }
        return workspace.metrics.slices.map { Item(key: $0.key, label: $0.label, amount: Double($0.cnyMinor), detail: nil) }
    }

    var body: some View {
        let items = items
        let total = items.reduce(0.0) { $0 + $1.amount }
        FinancePanel("资产结构") {
            Picker("资产结构", selection: $ideal) {
                Text("当前").tag(false)
                Text("理想").tag(true)
            }.pickerStyle(.segmented).onChange(of: ideal) { selected = nil }
            if total > 0 && (visible || ideal) {
                allocationChart(items)
            } else if !visible && !ideal && total > 0 { FinancePrivacyPlaceholder().frame(height: 200) }
            ForEach(items) { item in
                allocationRow(item, total: total)
                if item.key != items.last?.key { Divider().overlay(FinancePalette.line) }
            }
            if !ideal {
                Divider()
                allocationMetrics
            }
        }
    }

    private func allocationChart(_ items: [Item]) -> some View {
        Chart(items) { item in
            if item.amount > 0 {
                SectorMark(angle: .value("占比", item.amount), innerRadius: .ratio(0.78), angularInset: 2)
                    .cornerRadius(3)
                    .foregroundStyle(FinancePalette.layer(item.key))
                    .opacity(selected == nil || selected == item.key ? 1 : 0.3)
            }
        }
        .frame(height: 176)
        .chartBackground { _ in
            VStack(spacing: 4) {
                Text(ideal ? "理想配比" : "资产配比").font(.subheadline.weight(.semibold))
                Text("人民币口径").font(.caption).foregroundStyle(FinancePalette.secondary)
            }.accessibilityHidden(true)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(ideal ? "理想资产结构占比" : "当前资产结构占比")
        .padding(.vertical, 12)
    }

    private func allocationRow(_ item: Item, total: Double) -> some View {
        let fraction = total > 0 ? item.amount / total : 0
        let percent = (visible || ideal) ? fraction.formatted(.percent.precision(.fractionLength(1))) : "••••"
        return Button { selected = selected == item.key ? nil : item.key } label: {
            HStack(alignment: .top, spacing: 12) {
                Circle().fill(FinancePalette.layer(item.key)).frame(width: 7, height: 7).padding(.top, 6).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.label).font(.subheadline.weight(.medium))
                    if let detail = item.detail { Text(detail).font(.caption).foregroundStyle(FinancePalette.secondary) }
                    if !ideal { Text(money(Int(item.amount), visible: visible)).font(.caption).foregroundStyle(FinancePalette.secondary).monospacedDigit() }
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 6) {
                    Text(percent).font(.subheadline.weight(.semibold)).monospacedDigit()
                    if !ideal, visible, let status = workspace.metrics.layerStatus[item.key] {
                        Text(financeLayerStatus(status)).font(.caption)
                            .foregroundStyle(status == "ok" ? FinancePalette.secondary : FinancePalette.negative)
                    }
                }
            }
            .padding(.vertical, 8).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityAddTraits(selected == item.key ? .isSelected : [])
    }

    private var allocationMetrics: some View {
        DisclosureGroup("资产结构指标") {
            VStack(spacing: 12) {
                LabeledContent("策略资金", value: money(workspace.metrics.strategyBaseCnyMinor, visible: visible))
                LabeledContent("现金下限", value: money(workspace.metrics.cashFloorCnyMinor, visible: visible))
                if visible && workspace.metrics.cashFloorStatus == "below" {
                    LabeledContent("现金缺口", value: money(workspace.metrics.cashShortfallCnyMinor, visible: visible))
                }
                ForEach(workspace.metrics.rules) { rule in
                    let limit = (rule.limitPct / 100).formatted(.percent)
                    let ratio = rule.ratioPct.map { ($0 / 100).formatted(.percent.precision(.fractionLength(1))) }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(rule.label).fontWeight(.medium)
                        Text("上限 " + limit + " · 当前 " + (visible ? ratio ?? "—" : "••••"))
                        LabeledContent(visible ? financeLayerStatus(rule.status) : "当前金额", value: money(rule.currentCnyMinor, visible: visible))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }.font(.footnote).padding(.top, 12)
        }.font(.subheadline).padding(.top, 4)
    }
}

private enum FinanceRegion: String, CaseIterable, Identifiable {
    case overseas, domestic

    var id: Self { self }

    var title: String {
        switch self {
        case .overseas: "海外资产"
        case .domestic: "国内资产"
        }
    }

    var color: Color {
        switch self {
        case .overseas: FinancePalette.accent
        case .domestic: MetaSelfStyle.adaptive(0x5F8480, 0x97BDB7)
        }
    }
}

struct FinanceRegionalAssets: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let workspace: FinanceWorkspace
    let visible: Bool

    var body: some View {
        let holdingsByRegion = Dictionary(grouping: workspace.holdings, by: \.region)
        let totals = holdingsByRegion.mapValues { $0.reduce(0) { $0 + $1.cnyMinor } }
        let overseas = totals[FinanceRegion.overseas.rawValue, default: 0]
        let domestic = totals[FinanceRegion.domestic.rawValue, default: 0]
        let combined = Double(overseas) + Double(domestic)
        let canCompare = overseas >= 0 && domestic >= 0 && combined > 0
        let layout = dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))

        FinancePanel("资产地区分布") {
            Text("折合人民币")
                .font(.footnote)
                .foregroundStyle(FinancePalette.secondary)
            if visible && canCompare {
                shareBar(overseasShare: Double(overseas) / combined)
            } else if !visible {
                Capsule()
                    .fill(FinancePalette.line)
                    .frame(height: 14)
                    .accessibilityLabel("地区占比已隐藏")
            } else {
                Text("暂无可比较的地区占比")
                    .font(.footnote)
                    .foregroundStyle(FinancePalette.secondary)
            }
            layout {
                ForEach(FinanceRegion.allCases) { region in
                    let amount = totals[region.rawValue, default: 0]
                    let share = canCompare ? Double(amount) / combined : nil
                    NavigationLink {
                        FinanceRegionDetail(
                            region: region,
                            holdings: holdingsByRegion[region.rawValue, default: []],
                            total: amount,
                            schwabTotalUsdMinor: workspace.schwabTotalUsdMinor,
                            portfolioTotal: workspace.metrics.totalCnyMinor,
                            visible: visible
                        )
                    } label: {
                        regionTile(region, amount: amount, share: share)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("finance-region-" + region.rawValue)
                }
            }
        }
    }

    private func shareBar(overseasShare: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(FinanceRegion.domestic.color)
                Rectangle().fill(FinanceRegion.overseas.color)
                    .frame(width: proxy.size.width * CGFloat(overseasShare))
            }
            .clipShape(Capsule())
        }
        .frame(height: 14)
        .accessibilityHidden(true) // The two tiles provide the percentages as text.
    }

    private func regionTile(_ region: FinanceRegion, amount: Int, share: Double?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(region.color).frame(width: 7, height: 7).accessibilityHidden(true)
                Text(region.title)
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(FinancePalette.secondary)
                    .accessibilityHidden(true)
            }
            Text(visible ? summaryAmount(amount) : "••••")
                .font(.headline)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(visible ? money(amount, visible: true) : "金额已隐藏")
            if visible, let share {
                Text(share.formatted(.percent.precision(.fractionLength(0...1))))
                    .font(.footnote.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(FinancePalette.secondary)
            } else if !visible {
                Text("占比已隐藏").font(.footnote).foregroundStyle(FinancePalette.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(FinancePalette.background, in: RoundedRectangle(cornerRadius: 12))
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private func summaryAmount(_ minor: Int) -> String {
        let yuan = Double(minor) / 100
        if abs(yuan) < 10_000 {
            return yuan.formatted(.currency(code: "CNY").precision(.fractionLength(0...2)))
        }
        return "¥" + (yuan / 10_000).formatted(.number.precision(.fractionLength(0...1))) + "万"
    }
}

private struct FinanceRegionDetail: View {
    let region: FinanceRegion
    let holdings: [FinanceHolding]
    let total: Int
    let schwabTotalUsdMinor: Int
    let portfolioTotal: Int
    let visible: Bool

    var body: some View {
        let other = holdings.filter { $0.subgroup == nil }
        let groups = Dictionary(grouping: holdings.filter { $0.subgroup != nil }, by: { $0.subgroup ?? "" })

        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("人民币合计").font(.footnote).foregroundStyle(FinancePalette.secondary)
                    Text(money(total, visible: visible))
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .accessibilityLabel(visible ? money(total, visible: true) : "金额已隐藏")
                }
                .padding(.vertical, 6)
            }.financeRowSurface()
            if holdings.isEmpty {
                Text("暂无持仓").foregroundStyle(FinancePalette.secondary)
                    .financeRowSurface()
            }
            if !other.isEmpty {
                Section("持仓明细") {
                    ForEach(other) { holding in holdingLink(holding) }
                }.financeRowSurface()
            }
            ForEach(groups.keys.sorted(), id: \.self) { group in
                Section(group) {
                    ForEach(groups[group, default: []]) { holding in holdingLink(holding) }
                }.financeRowSurface()
            }
            if holdings.contains(where: \.schwabGroup) {
                Section {
                    LabeledContent("SCHWAB 合计", value: money(schwabTotalUsdMinor, currency: "USD", visible: visible))
                        .monospacedDigit()
                }.financeRowSurface()
            }
        }
        .financeSurface()
        .navigationTitle(region.title)
    }

    private func holdingLink(_ item: FinanceHolding) -> some View {
        NavigationLink {
            FinanceHoldingDetail(holding: item, portfolioTotal: portfolioTotal, visible: visible)
        } label: {
            LabeledContent(item.label, value: money(item.cnyMinor, visible: visible))
                .monospacedDigit()
        }
        .accessibilityIdentifier("finance-holding-" + item.account)
    }
}

private struct FinanceHoldingDetail: View {
    let holding: FinanceHolding
    let portfolioTotal: Int
    let visible: Bool

    var body: some View {
        List {
            Section("资产金额") {
                LabeledContent("人民币金额", value: money(holding.cnyMinor, visible: visible))
                if holding.currency != "CNY" {
                    LabeledContent("原币金额", value: money(holding.amountMinor, currency: holding.currency, visible: visible))
                    LabeledContent("折算汇率", value: holding.rateToCny.formatted(.number.precision(.fractionLength(0...4))))
                }
                if visible && portfolioTotal > 0 {
                    let share = Double(holding.cnyMinor) / Double(portfolioTotal)
                    LabeledContent("占总资产", value: share.formatted(.percent.precision(.fractionLength(1))))
                }
            }.financeRowSurface()
            if holding.quantityMinor != nil || holding.priceFetchedAt != nil || holding.allocationLabel != nil {
                Section("持仓信息") {
                    if let group = holding.allocationLabel { LabeledContent("资产分层", value: group) }
                    if let quantity = holding.quantityMinor {
                        let unit = holding.inputKind == "weight" ? " 克" : " 股"
                        LabeledContent("数量", value: visible ? decimalEntry(quantity) + unit : "••••")
                        let price = holding.priceMinor.map { money($0, currency: holding.currency, visible: visible) }
                        LabeledContent("行情价格", value: price ?? "等待价格")
                    }
                    if let date = holding.priceFetchedAt {
                        LabeledContent("行情日期", value: String(date.prefix(10)))
                    }
                }.financeRowSurface()
            }
        }
        .financeSurface()
        .navigationTitle(holding.label)
    }
}

struct FinancePrivacyPlaceholder: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "eye.slash").font(.title3).accessibilityHidden(true)
            Text("金额已隐藏").font(.subheadline)
        }
        .foregroundStyle(FinancePalette.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("图表已隐藏，显示金额后可查看")
    }
}
