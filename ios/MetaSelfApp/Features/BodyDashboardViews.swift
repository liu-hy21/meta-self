import Charts
import MetaSelfCore
import SwiftUI

struct BodyDashboardCard<Content: View>: View {
    var title: String? = nil
    var symbol: String? = nil
    var accent: Color = MetaSelfStyle.mint
    var trailingBadge: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title, let symbol {
                HStack(spacing: 10) {
                    Image(systemName: symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 34, height: 34)
                        .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(accent.opacity(0.28), lineWidth: 0.7)
                        }
                        .accessibilityHidden(true)

                    Text(title)
                        .font(.headline)
                        .foregroundStyle(MetaSelfStyle.ink)
                        .accessibilityAddTraits(.isHeader)

                    Spacer(minLength: 6)

                    if let trailingBadge {
                        Text(trailingBadge)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(accent.opacity(0.12), in: Capsule())
                    }
                }
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(HomeStyle.inset + 2)
        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.canvasRadius, ambientGlow: accent)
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

struct BodyWeightOverview<Records: View>: View {
    let measures: [BodyMeasurement]
    @ViewBuilder let records: () -> Records

    var body: some View {
        let weights = measures.compactMap { item in
            item.weightKg.map { BodyChartSample(day: item.logDate, value: $0) }
        }
        let latest = weights.first

        BodyDashboardCard(title: "体重", symbol: "scalemass", accent: MetaSelfStyle.mint, trailingBadge: latest?.day) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    BodyMetricValue(value: latest?.value, unit: "kg", prominent: true)
                    if let latest, weights.count > 1 {
                        let change = ((latest.value - weights[1].value) * 10).rounded() / 10
                        let deltaTint = change == 0 ? MetaSelfStyle.secondary : (change < 0 ? MetaSelfStyle.mint : MetaSelfStyle.amber)
                        Text("较前次 " + (change > 0 ? "+" : "") + bodyMetricText(change, unit: " kg"))
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(deltaTint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(deltaTint.opacity(0.12), in: Capsule())
                    }
                }
                if latest == nil {
                    Text("暂无体重记录").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                }
            }
            if weights.count > 1 {
                BodyHistoryChart(samples: Array(weights.prefix(20).reversed()), kind: .weight)
            }
            NavigationLink {
                records()
            } label: {
                bodyActionLabel("身体记录", symbol: "square.and.pencil", trailing: "chevron.right")
            }
            .buttonStyle(.plain)
        }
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
        let layout = dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            reading("BMI", value: bmi, detail: bmiLabel(bmi), accent: MetaSelfStyle.info)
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
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(accent.opacity(0.10), in: Capsule())
            }
            .frame(minHeight: dynamicTypeSize >= .xxxLarge ? nil : 92, alignment: .topLeading)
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
                Divider()
                row(item)
            }
            if records.count > 2 {
                NavigationLink {
                    List(records) { item in row(item).metaselfRowSurface() }
                        .metaselfSurface()
                        .navigationTitle(title)
                        .navigationBarTitleDisplayMode(.inline)
                } label: {
                    bodyActionLabel("全部" + title, symbol: "list.bullet", trailing: "chevron.right")
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct BodySubSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let tint: Color
    let radius: CGFloat

    func body(content: Content) -> some View {
        if colorScheme == .dark {
            content.tactileRecessed(radius: radius)
        } else {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            content
                .background(
                    ZStack {
                        Color.white
                        tint.opacity(0.055)
                    }
                    .clipShape(shape)
                )
                .overlay {
                    shape.strokeBorder(tint.opacity(0.16), lineWidth: 0.9)
                }
        }
    }
}

extension View {
    func bodySubSurface(tint: Color = MetaSelfStyle.mint, radius: CGFloat = 13) -> some View {
        modifier(BodySubSurfaceModifier(tint: tint, radius: radius))
    }
}

private struct BodyActionLabelView: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let symbol: String
    let trailing: String?
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(colorScheme == .dark ? MetaSelfStyle.accent : tint)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(colorScheme == .dark ? MetaSelfStyle.accent : MetaSelfStyle.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let trailing {
                Image(systemName: trailing)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(colorScheme == .dark ? MetaSelfStyle.accent : tint.opacity(0.8))
                    .accessibilityHidden(true)
            }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .bodySubSurface(tint: tint, radius: 13)
        .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

func bodyActionLabel(_ title: String, symbol: String, trailing: String? = nil, tint: Color = MetaSelfStyle.mint) -> some View {
    BodyActionLabelView(title: title, symbol: symbol, trailing: trailing, tint: tint)
}

func bodyMetricText(_ value: Double?, unit: String = "") -> String {
    value.map { $0.formatted(.number.precision(.fractionLength(0...1))) + unit } ?? "—"
}
