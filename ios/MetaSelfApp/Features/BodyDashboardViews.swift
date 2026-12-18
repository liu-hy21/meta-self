import Charts
import MetaSelfCore
import SwiftUI

struct BodyDashboardCard<Content: View>: View {
    var title: String? = nil
    var symbol: String? = nil
    var accent: Color = MetaSelfStyle.mint
    var trailingBadge: String? = nil
    var showGlow: Bool = false
    var isElevated: Bool = false
    var showDotGrid: Bool = false
    @ViewBuilder let content: () -> Content
    @ScaledMetric(relativeTo: .headline) private var headingSize = 16

    var body: some View {
        TactileCard(
            radius: 18,
            padding: 24,
            spacing: 12,
            ambientGlow: showGlow ? accent : nil,
            glowRadius: 135,
            isElevated: false,
            showDotGrid: showDotGrid
        ) {
            if let title {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.system(size: headingSize, weight: .semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    if let trailingBadge {
                        Text(trailingBadge)
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
            }
            content()
        }
    }
}

struct BodyMetricValue: View {
    @ScaledMetric(relativeTo: .largeTitle) private var prominentSize: CGFloat = 40
    let value: Double?
    var unit = ""
    var prominent = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                amount.fixedSize()
                if value != nil && !unit.isEmpty {
                    Text(unit).font(.subheadline).foregroundStyle(MetaSelfStyle.secondary).fixedSize()
                }
            }
            Text(bodyMetricText(value, unit: unit.isEmpty ? "" : " " + unit))
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bodyMetricText(value, unit: unit.isEmpty ? "" : " " + unit))
    }

    private var amount: some View {
        Text(bodyMetricText(value))
            .font(prominent
                  ? .system(size: prominentSize, weight: .semibold, design: .rounded)
                  : .system(.title2, design: .rounded).weight(.semibold))
            .monospacedDigit()
    }
}

struct BodyOverviewMetricsCard<Records: View>: View {
    let snapshot: BodyWorkspaceSnapshot
    let onAddMeasurement: () -> Void
    @ViewBuilder let records: () -> Records

    var body: some View {
        let measures = snapshot.measures
        let weights = measures.compactMap { item in
            item.weightKg.map { BodyChartSample(day: item.logDate, value: $0) }
        }
        let latestWeight = weights.first
        let weightDelta: String? = {
            guard let latestWeight, weights.count > 1 else { return nil }
            let change = ((latestWeight.value - weights[1].value) * 10).rounded() / 10
            return (change > 0 ? "+" : "") + bodyMetricText(change, unit: " kg")
        }()
        let bmi: Double? = latestWeight.flatMap { w in
            snapshot.identity?.heightCm.flatMap { h in
                h > 0 ? ((w.value / pow(h / 100, 2)) * 10).rounded() / 10 : nil
            }
        }
        let latestFat = measures.first { $0.bodyFatPct != nil }
        let latestChest = measures.first { $0.chestCm != nil }
        let latestWaist = measures.first { $0.waistCm != nil }
        let latestThigh = measures.first { $0.thighCm != nil }
        let latestDay = measures.first?.logDate

        VStack(spacing: 24) {
            BodyDashboardCard(title: "身体指标", accent: MetaSelfStyle.mint, trailingBadge: latestDay, showGlow: true) {
                VStack(spacing: 12) {
                    metricRow(
                        "体重",
                        value: bodyMetricText(latestWeight?.value, unit: " kg"),
                        detail: weightDelta,
                        detailTint: weightDelta?.hasPrefix("-") == true ? MetaSelfStyle.mint : MetaSelfStyle.secondary
                    )
                    TactileDashedDivider()
                    metricRow(
                        "BMI",
                        value: bodyMetricText(bmi),
                        detail: bmiTag(bmi),
                        detailTint: MetaSelfStyle.info
                    )
                    TactileDashedDivider()
                    metricRow(
                        "体脂率",
                        value: bodyMetricText(latestFat?.bodyFatPct, unit: " %"),
                        detail: nil
                    )
                    TactileDashedDivider()
                    metricRow(
                        "胸围",
                        value: bodyMetricText(latestChest?.chestCm, unit: " cm"),
                        detail: nil
                    )
                    TactileDashedDivider()
                    metricRow(
                        "腰围",
                        value: bodyMetricText(latestWaist?.waistCm, unit: " cm"),
                        detail: nil
                    )
                    TactileDashedDivider()
                    metricRow(
                        "腿围",
                        value: bodyMetricText(latestThigh?.thighCm, unit: " cm"),
                        detail: nil
                    )
                }

                TactileDashedDivider()

                VStack(spacing: 0) {
                    Button(action: onAddMeasurement) {
                        bodyActionLabel("记一条身体测量", symbol: "plus.circle", tint: MetaSelfStyle.mint)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())

                    TactileDashedDivider()

                    NavigationLink {
                        records()
                    } label: {
                        bodyActionLabel("全部测量记录", symbol: "ruler", trailing: "chevron.right", tint: MetaSelfStyle.info)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                }
            }

            if weights.count > 1 {
                BodyDashboardCard(title: "体重趋势", accent: MetaSelfStyle.mint, trailingBadge: "近 \(min(weights.count, 20)) 次") {
                    BodyHistoryChart(samples: Array(weights.prefix(20).reversed()), kind: .weight)
                }
            }
        }
    }

    private func metricRow(_ label: String, value: String, detail: String?, detailTint: Color = MetaSelfStyle.secondary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(MetaSelfStyle.secondary)
            Spacer(minLength: 8)
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(detailTint)
            }
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(value == "—" ? MetaSelfStyle.secondary : MetaSelfStyle.ink)
        }
        .padding(.vertical, 2)
    }

    private func bmiTag(_ value: Double?) -> String? {
        guard let value else { return nil }
        if value < 18.5 { return "偏瘦" }
        if value < 24 { return "正常" }
        if value < 28 { return "超重" }
        return "肥胖"
    }
}

struct BodyReadingCards: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let snapshot: BodyWorkspaceSnapshot

    var body: some View {
        let weight = snapshot.measures.lazy.compactMap(\.weightKg).first
        let bmi = weight.flatMap { value in
            snapshot.identity?.heightCm.flatMap { height in
                height > 0 ? ((value / pow(height / 100, 2)) * 10).rounded() / 10 : nil
            }
        }
        let fat = snapshot.measures.first { $0.bodyFatPct != nil }
        HomeAdaptiveColumns(spacing: 12) {
            reading("BMI", value: bmi, detail: bmiLabel(bmi), accent: MetaSelfStyle.info)
        } trailing: {
            reading("体脂率", value: fat?.bodyFatPct, unit: "%", detail: fat?.logDate ?? "暂无体脂记录", accent: MetaSelfStyle.amber)
        }
    }

    private func reading(_ title: String, value: Double?, unit: String = "", detail: String, accent: Color) -> some View {
        BodyDashboardCard(accent: accent) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(accent)
                        .frame(width: 6, height: 6)
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .accessibilityAddTraits(.isHeader)
                }
                BodyMetricValue(value: value, unit: unit)
                Text(detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(MetaSelfStyle.secondary)
            }
            .frame(minHeight: dynamicTypeSize >= .xxxLarge ? nil : 84, alignment: .topLeading)
        }
    }

    private func bmiLabel(_ value: Double?) -> String {
        guard let value else { return "需填写身高和体重" }
        if value < 18.5 { return "偏瘦 < 18.5" }
        if value < 24 { return "正常 18.5–24" }
        if value < 28 { return "超重 24–28" }
        return "肥胖 ≥ 28"
    }
}

struct BodyChartSample {
    let day: String
    let value: Double
}

struct BodyHistoryChart: View {
    enum Kind {
        case weight, sleep

        var title: String {
            switch self {
            case .weight: "体重趋势"
            case .sleep: "睡眠时长趋势"
            }
        }

        var unit: String { self == .weight ? "kg" : "h" }
    }

    let samples: [BodyChartSample]
    let kind: Kind

    private var scale: ClosedRange<Double> {
        let values = samples.map(\.value)
        let upper = values.max() ?? 1
        guard kind == .weight else { return 0...max(upper * 1.1, 10) }
        let lower = values.min() ?? 0
        let padding = max(0.5, (upper - lower) * 0.2)
        return (lower - padding)...(upper + padding)
    }

    var body: some View {
        let bounds = scale
        Chart(Array(samples.enumerated()), id: \.offset) { index, sample in
            if kind == .weight {
                AreaMark(x: .value("记录", Double(index)), yStart: .value("基线", bounds.lowerBound),
                         yEnd: .value(kind.unit, sample.value))
                    .foregroundStyle(LinearGradient(colors: [MetaSelfStyle.accent.opacity(0.18), .clear],
                                                    startPoint: .top, endPoint: .bottom))
                    .accessibilityHidden(true)
                LineMark(x: .value("记录", Double(index)), y: .value(kind.unit, sample.value))
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(MetaSelfStyle.accent)
                    .accessibilityLabel(sample.day)
                    .accessibilityValue(bodyMetricText(sample.value, unit: " kg"))
            } else {
                BarMark(x: .value("记录", Double(index)), y: .value(kind.unit, sample.value), width: .fixed(12))
                    .cornerRadius(4)
                    .foregroundStyle(index == samples.count - 1 ? MetaSelfStyle.accent : MetaSelfStyle.accent.opacity(0.48))
                    .accessibilityLabel(sample.day)
                    .accessibilityValue(bodyMetricText(sample.value, unit: " 小时"))
            }
        }
        .chartXScale(domain: -0.5...max(0.5, Double(samples.count) - 0.5))
        .chartYScale(domain: bounds)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 4]))
                    .foregroundStyle(MetaSelfStyle.border)
                AxisValueLabel().foregroundStyle(MetaSelfStyle.secondary)
            }
        }
        .chartXAxis {
            AxisMarks(values: samples.count > 1 ? [0, Double(samples.count - 1)] : [0]) { value in
                AxisValueLabel {
                    if let position = value.as(Double.self), let index = Int(exactly: position), samples.indices.contains(index) {
                        Text(String(samples[index].day.suffix(5)))
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
            }
        }
        .frame(height: 120)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(kind.title)
    }
}

/// Keep the latest entries readable in the dashboard and the full history in a lazy list.
struct BodyRecentRecords<Item: Identifiable, Row: View>: View {
    let records: [Item]
    let title: String
    let emptyMessage: String
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        if records.isEmpty {
            Text(emptyMessage).font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
        } else {
            ForEach(records.prefix(2)) { item in
                TactileDashedDivider()
                row(item)
            }
            if records.count > 2 {
                TactileDashedDivider()
                NavigationLink {
                    ScrollView {
                        TactileCard(padding: 20, spacing: 12) {
                            ForEach(Array(records.enumerated()), id: \.element.id) { index, item in
                                if index > 0 { TactileDashedDivider() }
                                row(item)
                            }
                        }
                        .padding(.horizontal, HomeStyle.gutter)
                        .padding(.top, 10)
                        .padding(.bottom, 36)
                    }
                    .scrollIndicators(.hidden)
                    .metaselfSurface()
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "list.bullet")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .accessibilityHidden(true)
                        Text("全部" + title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                        Spacer(minLength: 0)
                        TactileChevronBadge()
                    }
                    .frame(minHeight: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MetaSelfHomePressStyle())
            }
        }
    }
}

private struct BodyActionLabelView: View {
    let title: String
    let symbol: String
    let trailing: String?
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            HomeGlowIcon(symbol: symbol, tint: tint, size: 18)
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MetaSelfStyle.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            TactileChevronBadge()
        }
        .padding(.vertical, 10)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

func bodyActionLabel(_ title: String, symbol: String, trailing: String? = nil, tint: Color = MetaSelfStyle.mint) -> some View {
    BodyActionLabelView(title: title, symbol: symbol, trailing: trailing, tint: tint)
}

func bodyMetricText(_ value: Double?, unit: String = "") -> String {
    value.map { $0.formatted(.number.precision(.fractionLength(0...1))) + unit } ?? "—"
}
