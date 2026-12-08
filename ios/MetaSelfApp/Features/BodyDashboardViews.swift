import Charts
import MetaSelfCore
import SwiftUI

struct BodyDashboardCard<Content: View>: View {
    var title: String? = nil
    var symbol: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let title, let symbol {
                Label {
                    Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                } icon: {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(MetaSelfStyle.accent)
                        .frame(width: 36, height: 36)
                        .background(MetaSelfStyle.selection, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)
                }
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(MetaSelfStyle.border, lineWidth: 0.5)
                .allowsHitTesting(false)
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

struct BodyWeightOverview<Records: View>: View {
    let measures: [BodyMeasurement]
    @ViewBuilder let records: () -> Records

    var body: some View {
        let weights = measures.compactMap { item in
            item.weightKg.map { BodyChartSample(day: item.logDate, value: $0) }
        }
        let latest = weights.first

        BodyDashboardCard(title: "体重", symbol: "scalemass") {
            VStack(alignment: .leading, spacing: 6) {
                BodyMetricValue(value: latest?.value, unit: "kg", prominent: true)
                if let latest {
                    Text(latest.day).font(.footnote).monospacedDigit()
                        .foregroundStyle(MetaSelfStyle.secondary)
                    if weights.count > 1 {
                        let change = ((latest.value - weights[1].value) * 10).rounded() / 10
                        Text("较前次 " + (change > 0 ? "+" : "") + bodyMetricText(change, unit: " kg"))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(MetaSelfStyle.accent)
                    }
                } else {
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
            reading("BMI", value: bmi, detail: bmiLabel(bmi))
            reading("体脂率", value: fat?.bodyFatPct, unit: "%", detail: fat?.logDate ?? "暂无体脂记录")
        }
    }

    private func reading(_ title: String, value: Double?, unit: String = "", detail: String) -> some View {
        BodyDashboardCard {
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
                BodyMetricValue(value: value, unit: unit)
                Text(detail).font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
            }
            .frame(minHeight: dynamicTypeSize >= .xxxLarge ? nil : 88, alignment: .topLeading)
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

func bodyActionLabel(_ title: String, symbol: String, trailing: String? = nil) -> some View {
    HStack(spacing: 10) {
        Image(systemName: symbol).accessibilityHidden(true)
        Text(title).fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
        if let trailing {
            Image(systemName: trailing).font(.caption.weight(.semibold)).accessibilityHidden(true)
        }
    }
    .font(.subheadline.weight(.semibold))
    .foregroundStyle(MetaSelfStyle.accent)
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .frame(minHeight: 44)
    .background(MetaSelfStyle.selection, in: RoundedRectangle(cornerRadius: 13))
    .contentShape(RoundedRectangle(cornerRadius: 13))
}

func bodyMetricText(_ value: Double?, unit: String = "") -> String {
    value.map { $0.formatted(.number.precision(.fractionLength(0...1))) + unit } ?? "—"
}
