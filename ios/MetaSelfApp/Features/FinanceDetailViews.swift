import MetaSelfCore
import SwiftUI

struct FinanceOverseasAccounts {
    let hongKongCard: FinanceHolding?
    let schwabHoldings: [FinanceHolding]

    init(holdings: [FinanceHolding]) {
        let overseas = holdings.filter { $0.region == "overseas" }
        hongKongCard = overseas.first { $0.account == "HK_CARD" }
        schwabHoldings = overseas.filter { $0.schwabGroup && $0.account != "HK_CARD" }
    }

    var hongKongCnyMinor: Int { hongKongCard?.cnyMinor ?? 0 }
    var schwabCnyMinor: Int { schwabHoldings.reduce(0) { $0 + $1.cnyMinor } }
    var schwabUsdMinor: Int { schwabHoldings.reduce(0) { $0 + $1.amountMinor } }
    var totalCnyMinor: Int { hongKongCnyMinor + schwabCnyMinor }

    var hongKongShare: Double? {
        guard hongKongCnyMinor >= 0, schwabCnyMinor >= 0, totalCnyMinor > 0 else { return nil }
        return Double(hongKongCnyMinor) / Double(totalCnyMinor)
    }
}

struct FinanceOverseasDetail: View {
    let accounts: FinanceOverseasAccounts
    let portfolioTotal: Int
    let visible: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let bankColor = MetaSelfStyle.amber
    private let brokerageColor = MetaSelfStyle.info

    var body: some View {
        FinanceDetailPage(title: "海外资产") {
            overview
            hongKongPanel
            FinanceDetailCard(elevated: true, accent: brokerageColor) {
                FinanceDetailHeading(
                    title: "SCHWAB", symbol: "building.columns", accent: brokerageColor,
                    metadata: accountShare(accounts.hongKongShare.map { 1 - $0 }),
                    identifier: "finance-overseas-schwab"
                )
                FinanceDetailAmount(minor: accounts.schwabUsdMinor, currency: "USD", visible: visible)
                    .font(.title2.weight(.bold))
                if visible {
                    Text("折合 " + money(accounts.schwabCnyMinor, visible: true))
                        .font(.subheadline)
                        .foregroundStyle(FinancePalette.secondary)
                        .monospacedDigit()
                }
            } rows: {
                FinanceDetailHoldings(holdings: accounts.schwabHoldings, portfolioTotal: portfolioTotal,
                                      total: accounts.schwabUsdMinor, shareLabel: "SCHWAB", accent: brokerageColor, visible: visible)
            }
        }
    }

    private var overview: some View {
        TactileCard(radius: 18, padding: 18, spacing: 12, ambientGlow: brokerageColor) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
            layout {
                Text("海外合计")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FinancePalette.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                FinanceDetailAmount(minor: accounts.totalCnyMinor, visible: visible)
                    .font(.headline.weight(.semibold))
            }
            if visible, let hkShare = accounts.hongKongShare {
                FinanceSpectrumBar(
                    segments: [
                        .init(id: "hk", weight: hkShare, color: bankColor),
                        .init(id: "schwab", weight: max(0, 1 - hkShare), color: brokerageColor)
                    ],
                    height: 8
                )
            } else {
                Capsule().fill(FinancePalette.line).frame(height: 8).accessibilityHidden(true)
            }
        }
    }

    private var hongKongPanel: some View {
        FinancePanel(ambientGlow: bankColor) {
            if let card = accounts.hongKongCard {
                NavigationLink {
                    FinanceHoldingDetail(holding: card, portfolioTotal: portfolioTotal, visible: visible)
                } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        FinanceDetailHeading(title: "港卡", symbol: "creditcard", accent: bankColor,
                                             metadata: accountShare(accounts.hongKongShare), disclosure: true)
                        FinanceDetailAmount(minor: card.amountMinor, currency: card.currency, visible: visible)
                            .font(.title2.weight(.bold))
                        if visible {
                            Text("折合 " + money(card.cnyMinor, visible: true))
                                .font(.subheadline)
                                .foregroundStyle(FinancePalette.secondary)
                                .monospacedDigit()
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(MetaSelfHomePressStyle())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("finance-holding-HK_CARD")
            } else {
                FinanceDetailHeading(title: "港卡", symbol: "creditcard", accent: bankColor)
                Text("暂无港卡余额").foregroundStyle(FinancePalette.secondary)
            }
        }
    }

    private func accountShare(_ share: Double?) -> String? {
        guard visible, let share else { return nil }
        return "占海外 " + detailPercent(share)
    }
}

struct FinanceDomesticDetail: View {
    let holdings: [FinanceHolding]
    let total: Int
    let portfolioTotal: Int
    let visible: Bool

    var body: some View {
        FinanceDetailPage(title: "国内资产") {
            FinanceDetailCard(elevated: true, accent: MetaSelfStyle.mint) {
                FinanceDetailHeading(
                    title: "国内持仓", symbol: "square.stack.3d.up", accent: MetaSelfStyle.mint,
                    identifier: "finance-detail-domestic"
                )
                FinanceDetailAmount(minor: total, visible: visible)
                    .font(.title2.weight(.bold))
            } rows: {
                FinanceDetailHoldings(holdings: holdings, portfolioTotal: portfolioTotal, total: total,
                                      shareLabel: "国内资产", accent: MetaSelfStyle.mint, visible: visible)
            }
        }
    }
}

struct FinanceAllocationReview: View {
    let metrics: FinanceMetrics
    let visible: Bool

    var body: some View {
        let rulesByLayer = Dictionary(grouping: metrics.rules, by: layerKey)
        let layerKeys = Set(metrics.slices.map(\.key))
        let remainingRules = metrics.rules.filter { !layerKeys.contains(layerKey($0)) }
        FinanceDetailPage(title: "配置检查") {
            basisCard
            ForEach(metrics.slices) { layer in
                layerCard(layer, rules: rulesByLayer[layer.key, default: []])
            }
            if !remainingRules.isEmpty {
                FinanceDetailCard(elevated: false, accent: MetaSelfStyle.info) {
                    FinanceDetailHeading(title: "其他限额", symbol: "list.bullet", accent: MetaSelfStyle.info)
                } rows: {
                    ruleRows(remainingRules, layer: nil)
                }
            }
        }
    }

    private var basisCard: some View {
        FinanceDetailCard(elevated: true, accent: MetaSelfStyle.info) {
            FinanceDetailHeading(title: "策略资金", symbol: "list.bullet.clipboard", accent: MetaSelfStyle.info,
                                 identifier: "finance-detail-basis")
            FinanceDetailAmount(minor: metrics.strategyBaseCnyMinor, visible: visible)
                .font(.title2.weight(.bold))
            Text("总资产减去住房公积金和现金下限，最低为 0。各项限额按此计算。")
                .font(.subheadline)
                .foregroundStyle(FinancePalette.secondary)
        } rows: {
            FinanceDetailRow(title: "现金下限", value: money(metrics.cashFloorCnyMinor, visible: visible),
                             valueLabel: visible ? nil : "金额已隐藏")
            if visible, metrics.cashFloorStatus == "below" {
                TactileDashedDivider()
                FinanceDetailRow(title: "现金缺口", value: money(metrics.cashShortfallCnyMinor, visible: true),
                                 alert: true)
            }
        }
    }

    private func layerCard(_ layer: FinanceLayer, rules: [FinanceRule]) -> some View {
        let status = visible ? metrics.layerStatus[layer.key] : nil
        let warning = status == "over" || status == "below"
        let accent = FinancePalette.layer(layer.key)
        return FinanceDetailCard(elevated: false, accent: accent) {
            FinanceDetailHeading(title: layer.label, symbol: "chart.pie", accent: accent,
                                 metadata: status.flatMap { warning ? financeLayerStatus($0) : nil },
                                 warning: warning)
            FinanceDetailAmount(minor: layer.cnyMinor, visible: visible)
                .font(.title2.weight(.bold))
        } rows: {
            ruleRows(rules, layer: layer.key)
        }
    }

    private func ruleRows(_ rules: [FinanceRule], layer: String?) -> some View {
        ForEach(rules) { rule in
            let isLayerLimit = rule.key == layer
            let current = rule.ratioPct.map { detailPercent($0 / 100) } ?? "—"
            let limit = detailPercent(rule.limitPct / 100)
            let over = visible && rule.status == "over"
            FinanceDetailRow(
                title: isLayerLimit ? "全层限额" : rule.label,
                value: visible ? current : "••••",
                supporting: "上限 " + limit,
                valueLabel: visible ? "当前占比 " + current + (over ? "，超限" : "") : "当前占比已隐藏",
                note: !isLayerLimit && visible ? money(rule.currentCnyMinor, visible: true) : nil,
                alert: over
            )
            if rule.id != rules.last?.id { TactileDashedDivider() }
        }
    }

    private func layerKey(_ rule: FinanceRule) -> String {
        if let key = rule.layerKey { return key }
        switch rule.key {
        case "consumer-defense", "gold": return "hedge"
        case "voo", "qqq": return "broad"
        default: return rule.key
        }
    }
}

private struct FinanceDetailPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(spacing: 24, content: content)
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.vertical, 16)
        }
        .scrollIndicators(.hidden)
        .background(FinancePalette.background)
        .foregroundStyle(FinancePalette.ink)
        .tint(FinancePalette.accent)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(FinancePalette.background, for: .navigationBar)
    }
}

private struct FinanceDetailCard<Header: View, Rows: View>: View {
    let elevated: Bool
    let accent: Color
    @ViewBuilder let header: () -> Header
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        TactileCard(
            radius: 22,
            padding: 24,
            spacing: 14,
            ambientGlow: accent,
            glowRadius: 155,
            isElevated: elevated,
            showDotGrid: elevated
        ) {
            VStack(alignment: .leading, spacing: 10, content: header)
                .frame(maxWidth: .infinity, alignment: .leading)
            TactileDashedDivider()
            VStack(alignment: .leading, spacing: 0, content: rows)
        }
    }
}

private struct FinanceDetailHeading: View {
    let title: String
    let symbol: String
    let accent: Color
    var metadata: String? = nil
    var warning = false
    var disclosure = false
    var identifier: String? = nil
    @ScaledMetric(relativeTo: .headline) private var headingSize = 16

    var body: some View {
        HStack(spacing: 10) {
            HomeGlowIcon(symbol: symbol, tint: accent, size: 18)
            Text(title)
                .font(.system(size: headingSize, weight: .semibold))
                .foregroundStyle(FinancePalette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(identifier ?? "")
            Spacer(minLength: 4)
            if let metadata {
                Label {
                    Text(metadata)
                } icon: {
                    if warning { Image(systemName: "exclamationmark.circle").accessibilityHidden(true) }
                }
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(warning ? FinancePalette.negative : FinancePalette.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .tactileRecessed(radius: 9)
            }
            if disclosure {
                TactileChevronBadge()
            }
        }
    }
}

private struct FinanceDetailHoldings: View {
    let holdings: [FinanceHolding]
    let portfolioTotal: Int
    let total: Int
    let shareLabel: String
    let accent: Color
    let visible: Bool

    private var displayedHoldings: [FinanceHolding] {
        guard visible else { return holdings }
        return holdings
            .filter { $0.amountMinor != 0 || ($0.quantityMinor ?? 0) != 0 }
            .sorted {
                if $0.amountMinor == $1.amountMinor { return $0.account < $1.account }
                return $0.amountMinor > $1.amountMinor
            }
    }

    var body: some View {
        let holdings = displayedHoldings
        if holdings.isEmpty {
            Text("暂无持仓")
                .foregroundStyle(FinancePalette.secondary)
                .padding(.vertical, 16)
        }
        ForEach(holdings) { holding in
            holdingLink(holding)
            if holding.id != holdings.last?.id { TactileDashedDivider() }
        }
    }

    private func holdingLink(_ holding: FinanceHolding) -> some View {
        let unpriced = visible && holding.amountMinor == 0 && (holding.quantityMinor ?? 0) != 0
        let share = visible && !unpriced && holding.amountMinor >= 0 && total > 0
            ? Double(holding.amountMinor) / Double(total) : nil
        return NavigationLink {
            FinanceHoldingDetail(holding: holding, portfolioTotal: portfolioTotal, visible: visible)
        } label: {
            FinanceDetailRow(
                title: holding.label,
                value: unpriced ? "待估值" : money(holding.amountMinor, currency: holding.currency, visible: visible),
                supporting: share.map(detailPercent),
                valueLabel: visible ? nil : "金额已隐藏",
                supportingLabel: share.map { "占 " + shareLabel + " " + detailPercent($0) },
                progress: share,
                progressTint: accent,
                disclosure: true
            )
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finance-holding-" + holding.account)
    }
}

private struct FinanceDetailRow: View {
    let title: String
    let value: String
    var supporting: String? = nil
    var valueLabel: String? = nil
    var supportingLabel: String? = nil
    var note: String? = nil
    var progress: Double? = nil
    var progressTint: Color = MetaSelfStyle.info
    var alert = false
    var disclosure = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FinancePalette.ink)
                if let note {
                    Text(note)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(FinancePalette.secondary)
                }
                if let progress {
                    TactileProgressTrack(fraction: progress, tint: progressTint, height: 4)
                        .frame(width: 60)
                }
            }
            if !stacked { Spacer(minLength: 4) }
            VStack(alignment: stacked ? .leading : .trailing, spacing: 3) {
                HStack(spacing: 4) {
                    if alert {
                        Image(systemName: "exclamationmark.circle").accessibilityHidden(true)
                    }
                    Text(value).accessibilityLabel(valueLabel ?? value)
                }
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(alert ? FinancePalette.negative : FinancePalette.ink)
                if let supporting {
                    Text(supporting)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(FinancePalette.secondary)
                        .accessibilityLabel(supportingLabel ?? supporting)
                }
            }
            if disclosure {
                TactileChevronBadge()
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct FinanceDetailAmount: View {
    let minor: Int
    var currency = "CNY"
    let visible: Bool

    var body: some View {
        let text = money(minor, currency: currency, visible: visible)
        Text(text)
            .foregroundStyle(FinancePalette.ink)
            .monospacedDigit()
            .accessibilityLabel(visible ? text : "金额已隐藏")
    }
}

private func detailPercent(_ ratio: Double) -> String {
    ratio.formatted(.percent.precision(.fractionLength(0...1)))
}
