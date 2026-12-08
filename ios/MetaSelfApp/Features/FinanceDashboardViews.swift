import Charts
import MetaSelfCore
import SwiftUI
import UIKit

enum FinancePalette {
    static let background = MetaSelfStyle.background
    static let surface = MetaSelfStyle.surface
    static let ink = MetaSelfStyle.ink
    static let secondary = MetaSelfStyle.secondary
    static let accent = MetaSelfStyle.dataPink
    static let hero = MetaSelfStyle.featuredSurface
    static let positive = MetaSelfStyle.mint
    static let negative = MetaSelfStyle.hardwareRed
    static let line = MetaSelfStyle.border

    static func layer(_ key: String) -> Color {
        switch key {
        case "satellite": MetaSelfStyle.hardwareRed
        case "tech": MetaSelfStyle.dataPink
        case "hedge": MetaSelfStyle.amber
        case "broad": MetaSelfStyle.info
        case "cash": MetaSelfStyle.mint
        default: MetaSelfStyle.violet
        }
    }
}

enum FinanceGraphite {
    static let ink = MetaSelfStyle.ink
    static let secondary = MetaSelfStyle.secondary
    static let warning = MetaSelfStyle.hardwareRed
    static let surface = MetaSelfStyle.featuredSurface
    static let edge = MetaSelfStyle.border

    static func layer(_ key: String) -> Color {
        FinancePalette.layer(key)
    }
}

// MARK: - Cherry-Picked TactileGlass Finance Visuals (Pixel Chart, Dot-Matrix Readout, Halftone Fill, Spectrum Bar)

/// Luminous halftone / LED dot texture for focal KPI cards (cherry-picked from TactileGlass Analytics).
struct FinanceHalftoneFill: View {
    @Environment(\.colorScheme) private var colorScheme
    var accent: Color = MetaSelfStyle.dataPink
    var secondaryAccent: Color = MetaSelfStyle.violet
    var spacing: CGFloat = 7

    var body: some View {
        Canvas { context, size in
            guard spacing > 0, size.width > 0, size.height > 0 else { return }
            let cols = Int(ceil(size.width / spacing))
            let rows = Int(ceil(size.height / spacing))

            for row in 0...rows {
                for col in 0...cols {
                    let x = CGFloat(col) * spacing + spacing * 0.5
                    let y = CGFloat(row) * spacing + spacing * 0.5
                    let nx = x / size.width
                    let ny = y / size.height

                    let d1 = hypot(nx - 0.78, ny - 0.42)
                    let d2 = hypot(nx - 0.22, ny - 0.22)
                    let intensity = max(0.14, min(1.0, (1.0 - d1 * 1.15) * 0.8 + (1.0 - d2 * 1.45) * 0.42))
                    let radius = (spacing * 0.34) * intensity
                    let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)

                    let color: Color = nx > 0.58
                        ? Color.white.opacity((colorScheme == .dark ? 0.34 : 0.22) * intensity)
                        : (ny < 0.5 ? accent : secondaryAccent).opacity((colorScheme == .dark ? 0.48 : 0.20) * intensity)
                    context.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }
        .background {
            LinearGradient(
                colors: [
                    accent.opacity(colorScheme == .dark ? 0.22 : 0.11),
                    secondaryAccent.opacity(colorScheme == .dark ? 0.16 : 0.07),
                    MetaSelfStyle.surfaceRecessed
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .allowsHitTesting(false)
    }
}

/// Zero-dependency 5×7 LED / Hardware dot-matrix text renderer (cherry-picked from TactileGlass Analytics & Hardware).
struct FinanceDotMatrixText: View {
    let text: String
    var dotSize: CGFloat = 2.2
    var spacing: CGFloat = 1.2
    var activeColor: Color = MetaSelfStyle.dotMatrixOn
    var glow: Bool = true

    private var glyphs: [[UInt8]] {
        text.uppercased().map { Self.glyph(for: $0) }
    }

    private var pitch: CGFloat { dotSize + spacing }

    private var totalWidth: CGFloat {
        guard !glyphs.isEmpty else { return 0 }
        return CGFloat(glyphs.count) * 5 * pitch + CGFloat(max(0, glyphs.count - 1)) * pitch
    }

    var body: some View {
        Canvas { context, _ in
            let step = pitch
            let advance = 6 * step
            for (idx, rows) in glyphs.enumerated() {
                let ox = CGFloat(idx) * advance
                for r in 0..<7 {
                    let bits = rows[r]
                    for c in 0..<5 where (bits & (1 << (4 - c))) != 0 {
                        let rect = CGRect(x: ox + CGFloat(c) * step, y: CGFloat(r) * step, width: dotSize, height: dotSize)
                        context.fill(Path(ellipseIn: rect), with: .color(activeColor))
                    }
                }
            }
        }
        .frame(width: totalWidth, height: 7 * pitch)
        .shadow(color: glow ? activeColor.opacity(0.45) : .clear, radius: glow ? 4 : 0)
        .accessibilityHidden(true)
    }

    private static func glyph(for c: Character) -> [UInt8] {
        table[c] ?? [0, 0, 0, 0, 0, 0, 0]
    }

    private static let table: [Character: [UInt8]] = [
        "0": [0x0E, 0x11, 0x13, 0x15, 0x19, 0x11, 0x0E],
        "1": [0x04, 0x0C, 0x04, 0x04, 0x04, 0x04, 0x0E],
        "2": [0x0E, 0x11, 0x01, 0x06, 0x08, 0x10, 0x1F],
        "3": [0x0E, 0x11, 0x01, 0x06, 0x01, 0x11, 0x0E],
        "4": [0x02, 0x06, 0x0A, 0x12, 0x1F, 0x02, 0x02],
        "5": [0x1F, 0x10, 0x1E, 0x01, 0x01, 0x11, 0x0E],
        "6": [0x06, 0x08, 0x10, 0x1E, 0x11, 0x11, 0x0E],
        "7": [0x1F, 0x01, 0x02, 0x04, 0x08, 0x08, 0x08],
        "8": [0x0E, 0x11, 0x11, 0x0E, 0x11, 0x11, 0x0E],
        "9": [0x0E, 0x11, 0x11, 0x0F, 0x01, 0x02, 0x0C],
        "K": [0x11, 0x12, 0x14, 0x18, 0x14, 0x12, 0x11],
        "M": [0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11],
        "W": [0x11, 0x11, 0x11, 0x15, 0x15, 0x1B, 0x11],
        "¥": [0x11, 0x0A, 0x04, 0x1F, 0x04, 0x1F, 0x04],
        "$": [0x04, 0x0F, 0x14, 0x0E, 0x05, 0x1E, 0x04],
        ".": [0x00, 0x00, 0x00, 0x00, 0x00, 0x0C, 0x0C],
        "-": [0x00, 0x00, 0x00, 0x1F, 0x00, 0x00, 0x00],
        "+": [0x00, 0x04, 0x04, 0x1F, 0x04, 0x04, 0x00],
        "%": [0x19, 0x19, 0x02, 0x04, 0x08, 0x13, 0x13],
        "•": [0x00, 0x00, 0x0E, 0x0E, 0x0E, 0x00, 0x00],
        " ": [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]
    ]
}

/// Recessed LED dot-matrix readout capsule (cherry-picked from Img 6).
struct FinanceDotMatrixReadout: View {
    let label: String
    let value: String
    var tint: Color = MetaSelfStyle.dotMatrixOn

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(FinancePalette.secondary)

            ZStack(alignment: .leading) {
                HomeDotGridBackdrop(spacing: 4, dotSize: 1.3, color: MetaSelfStyle.dotMatrixOff)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                FinanceDotMatrixText(text: value, dotSize: 2.1, spacing: 1.2, activeColor: tint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
            }
            .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
            .tactileRecessed(radius: 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

/// Multi-segment spaced capsule bar (cherry-picked from Nutraai Feed & Chat).
struct FinanceSpectrumBar: View {
    struct Segment: Identifiable {
        let id: String
        let weight: Double
        let color: Color
    }

    let segments: [Segment]
    var height: CGFloat = 10

    var body: some View {
        let valid = segments.filter { $0.weight > 0 }
        let total = max(0.0001, valid.reduce(0) { $0 + $1.weight })
        GeometryReader { geo in
            let gap: CGFloat = 3
            let usable = max(1, geo.size.width - CGFloat(max(0, valid.count - 1)) * gap)
            HStack(spacing: gap) {
                ForEach(valid) { seg in
                    Capsule()
                        .fill(seg.color)
                        .frame(width: max(6, usable * CGFloat(seg.weight / total)))
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Interactive LED pixel-grid oscilloscope trend chart (cherry-picked from TactileGlass Analytics Img 5).
private struct FinancePixelTrendChart: View {
    @Environment(\.colorScheme) private var colorScheme
    let points: [FinanceSnapshot]
    @Binding var selected: String?
    var accent: Color = MetaSelfStyle.dataPink

    private var values: [Double] { points.map { Double($0.totalCnyMinor) / 100 } }

    var body: some View {
        let minVal = values.min() ?? 0
        let maxVal = values.max() ?? 1
        let selectedIndex = points.firstIndex { $0.day == selected }

        VStack(spacing: 6) {
            HStack {
                Text(compactYuan(maxVal))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(FinancePalette.secondary)
                Spacer()
                if let selectedIndex {
                    Text(String(points[selectedIndex].day.suffix(5)))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(accent)
                }
            }

            GeometryReader { geo in
                let cols = max(24, min(46, Int(geo.size.width / 7.5)))
                let rows = 18

                Canvas { context, size in
                    guard values.count >= 2 else { return }
                    let cellW = size.width / CGFloat(cols)
                    let cellH = size.height / CGFloat(rows)
                    let inset: CGFloat = 0.85

                    // Subtle hardware matrix cells
                    let gridColor = colorScheme == .dark
                        ? Color.white.opacity(0.05)
                        : Color.black.opacity(0.045)
                    for r in 0..<rows {
                        for c in 0..<cols {
                            let rect = CGRect(
                                x: CGFloat(c) * cellW + inset,
                                y: CGFloat(r) * cellH + inset,
                                width: max(1, cellW - inset * 2),
                                height: max(1, cellH - inset * 2)
                            )
                            context.fill(Path(rect), with: .color(gridColor))
                        }
                    }

                    let span = max(0.0001, maxVal - minVal)
                    var rowForCol: [Int] = []
                    rowForCol.reserveCapacity(cols)
                    for c in 0..<cols {
                        let t = Double(c) / Double(cols - 1) * Double(values.count - 1)
                        let i0 = Int(floor(t))
                        let i1 = min(values.count - 1, i0 + 1)
                        let frac = t - Double(i0)
                        let interpolated = values[i0] * (1 - frac) + values[i1] * frac
                        let norm = (interpolated - minVal) / span
                        let r = Int(round((1.0 - norm) * Double(rows - 2)))
                        rowForCol.append(min(rows - 1, max(0, r)))
                    }

                    // Luminous vertical curtain under the pixel trace
                    for c in 0..<cols {
                        let peak = rowForCol[c]
                        for r in (peak + 1)..<rows {
                            let depth = Double(r - peak) / Double(max(1, rows - peak))
                            let alpha = max(0, (1.0 - depth) * (colorScheme == .dark ? 0.25 : 0.16))
                            let rect = CGRect(
                                x: CGFloat(c) * cellW + inset,
                                y: CGFloat(r) * cellH + inset,
                                width: max(1, cellW - inset * 2),
                                height: max(1, cellH - inset * 2)
                            )
                            context.fill(Path(rect), with: .color(accent.opacity(alpha)))
                        }
                    }

                    // Connected stepped pixel trace
                    var trace: [(Int, Int)] = []
                    for c in 0..<cols {
                        let r = rowForCol[c]
                        trace.append((c, r))
                        if c > 0 {
                            let prev = rowForCol[c - 1]
                            if abs(r - prev) > 1 {
                                let dir = r > prev ? 1 : -1
                                var cur = prev + dir
                                while cur != r {
                                    trace.append((c, cur))
                                    cur += dir
                                }
                            }
                        }
                    }

                    for (c, r) in trace {
                        let halo = CGRect(
                            x: CGFloat(c) * cellW - cellW * 0.38,
                            y: CGFloat(r) * cellH - cellH * 0.38,
                            width: cellW * 1.76,
                            height: cellH * 1.76
                        )
                        context.fill(Path(halo), with: .color(accent.opacity(colorScheme == .dark ? 0.30 : 0.18)))

                        let core = CGRect(
                            x: CGFloat(c) * cellW + inset * 0.55,
                            y: CGFloat(r) * cellH + inset * 0.55,
                            width: max(1.6, cellW - inset * 1.1),
                            height: max(1.6, cellH - inset * 1.1)
                        )
                        context.fill(Path(core), with: .color(accent.opacity(colorScheme == .dark ? 0.96 : 0.90)))
                        let hot = core.insetBy(dx: core.width * 0.22, dy: core.height * 0.22)
                        context.fill(Path(hot), with: .color(Color.white.opacity(colorScheme == .dark ? 0.65 : 0.32)))
                    }

                    // Interactive vertical scrub crosshair
                    if let selectedIndex {
                        let ratio = CGFloat(selectedIndex) / CGFloat(max(1, points.count - 1))
                        let x = ratio * size.width
                        var line = Path()
                        line.move(to: CGPoint(x: x, y: 0))
                        line.addLine(to: CGPoint(x: x, y: size.height))
                        context.stroke(
                            line,
                            with: .color(MetaSelfStyle.ink.opacity(0.45)),
                            style: StrokeStyle(lineWidth: 1, dash: [3, 3])
                        )
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { location in
                    let ratio = min(1, max(0, location.x / max(1, geo.size.width)))
                    let idx = Int(round(ratio * CGFloat(points.count - 1)))
                    if points.indices.contains(idx) {
                        selected = points[idx].day
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 14)
                        .onChanged { gesture in
                            guard abs(gesture.translation.width) > abs(gesture.translation.height) else { return }
                            let ratio = min(1, max(0, gesture.location.x / max(1, geo.size.width)))
                            let idx = Int(round(ratio * CGFloat(points.count - 1)))
                            if points.indices.contains(idx), selected != points[idx].day {
                                selected = points[idx].day
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                        }
                )
            }
            .frame(height: 152)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack {
                if let firstDay = points.first?.day {
                    Text(String(firstDay.suffix(5)))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(FinancePalette.secondary)
                }
                Spacer()
                Text(compactYuan(minVal))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(FinancePalette.secondary)
                Spacer()
                if let lastDay = points.last?.day {
                    Text(String(lastDay.suffix(5)))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(FinancePalette.secondary)
                }
            }
        }
        .accessibilityLabel("资产趋势")
    }

    private func compactYuan(_ amount: Double) -> String {
        if abs(amount) >= 10_000 {
            return "¥" + (amount / 10_000).formatted(.number.precision(.fractionLength(0...1))) + "万"
        }
        return "¥" + amount.formatted(.number.precision(.fractionLength(0...0)))
    }
}

// MARK: - Unified Finance Panel & Navigation Primitives

struct FinancePanel<Content: View>: View {
    let title: String?
    var ambientGlow: Color? = nil
    var showDotGrid: Bool = false
    @ViewBuilder let content: () -> Content
    @ScaledMetric(relativeTo: .headline) private var headingSize = 16

    init(
        _ title: String? = nil,
        ambientGlow: Color? = nil,
        showDotGrid: Bool = false,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.ambientGlow = ambientGlow
        self.showDotGrid = showDotGrid
        self.content = content
    }

    var body: some View {
        TactileCard(
            radius: 18,
            padding: 24,
            spacing: 12,
            ambientGlow: ambientGlow,
            glowRadius: 135,
            isElevated: false,
            showDotGrid: showDotGrid
        ) {
            if let title {
                Text(title)
                    .font(.system(size: headingSize, weight: .semibold))
                    .foregroundStyle(FinancePalette.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            content()
        }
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
    var tint: Color = FinancePalette.accent

    var body: some View {
        HStack(spacing: 12) {
            HomeGlowIcon(symbol: symbol, tint: tint, size: 18)
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(FinancePalette.ink)
            Spacer(minLength: 8)
            TactileChevronBadge()
        }
        .padding(.vertical, 10)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

// MARK: - Finance Trend Hero Card (Pixel Oscilloscope + Hardware Segmented Track + Halftone KPI)

struct FinanceTrend: View {
    enum Range: String, CaseIterable, Identifiable {
        case month = "30天", quarter = "90天", year = "1年", all = "全部"
        var id: Self { self }
        var days: Int? {
            switch self { case .month: 30; case .quarter: 90; case .year: 365; case .all: nil }
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Namespace private var rangeNamespace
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

    var body: some View {
        let last = points.last
        let focus = points.first(where: { $0.day == selected })
        TactileCard(
            radius: 22,
            padding: 24,
            spacing: 18,
            ambientGlow: MetaSelfStyle.dataPink,
            glowRadius: 170,
            isElevated: true,
            showDotGrid: true
        ) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    HStack(spacing: 8) {
                        HomeGlowIcon(symbol: "chart.xyaxis.line", tint: MetaSelfStyle.dataPink, size: 17)
                        Text(focus == nil ? "总资产 · 人民币" : "资产快照 · 人民币")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(FinancePalette.secondary)
                    }
                    Spacer()
                    editButton
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text(focus == nil ? "总资产 · 人民币" : "资产快照 · 人民币")
                        .font(.subheadline)
                        .foregroundStyle(FinancePalette.secondary)
                    editButton
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                FinanceMaskedValue(amount: money(focus?.totalCnyMinor ?? workspace.metrics.totalCnyMinor, visible: true), visible: visible)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.76)
                    .lineLimit(1)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("finance-total")
                    .accessibilityLabel(visible ? (focus == nil ? "总资产 " : "资产快照 ") + money(focus?.totalCnyMinor ?? workspace.metrics.totalCnyMinor, visible: true) : "资产金额已隐藏")

                if let first = points.first, let last, points.count > 1 {
                    let change = last.totalCnyMinor - first.totalCnyMinor
                    let rate = first.totalCnyMinor > 0 ? Double(change) / Double(first.totalCnyMinor) : 0
                    let sign = change >= 0 ? "+" : ""
                    let deltaColor = change >= 0 ? FinancePalette.positive : FinancePalette.negative
                    FinanceMaskedValue(
                        amount: "区间变化  \(sign)\(money(change, visible: true))  ·  \(sign)\(pct(rate))",
                        visible: visible,
                        hiddenText: "区间变化  ••••"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(visible ? deltaColor : FinancePalette.secondary)
                    .monospacedDigit()
                }
            }

            // Unified recessed hardware time-range sliding tabs
            TactileSlidingTabs(
                options: Range.allCases,
                selection: range,
                title: { $0.rawValue },
                dotColor: { _ in MetaSelfStyle.dataPink },
                accessibilityLabel: { "资产趋势 " + $0.rawValue },
                compact: true
            ) { item in
                range = item
                selected = nil
            }

            if points.isEmpty {
                Text("更新资产后可查看趋势")
                    .font(.subheadline)
                    .foregroundStyle(FinancePalette.secondary)
                    .frame(maxWidth: .infinity, minHeight: 152)
            } else if visible {
                if points.count == 1 {
                    TactileCard(radius: 14, padding: 14, spacing: 6, ambientGlow: MetaSelfStyle.dataPink) {
                        Text("单期快照 · \(points[0].day)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(FinancePalette.secondary)
                        Text(money(points[0].totalCnyMinor, visible: true))
                            .font(.headline.monospacedDigit())
                    }
                    .frame(minHeight: 96)
                } else {
                    FinancePixelTrendChart(points: points, selected: $selected, accent: MetaSelfStyle.dataPink)
                }
            } else {
                FinancePrivacyPlaceholder().frame(height: 152)
            }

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
                    .font(.footnote)
                    .foregroundStyle(FinancePalette.secondary)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 40)
                    .tactileRecessed(radius: 12)
                }
                .disabled(!visible)
                .accessibilityHidden(!visible)
            }

            TactileDashedDivider()

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            layout {
                FinanceHeroMetric(
                    title: focus == nil ? "流动现金" : "当前流动现金",
                    value: money(workspace.metrics.liquidCashCnyMinor, visible: true),
                    visible: visible,
                    dotColor: MetaSelfStyle.mint,
                    useHalftone: true
                )
                FinanceHeroMetric(
                    title: focus == nil ? "可配置现金" : "当前可配置现金",
                    value: money(workspace.metrics.configurableCashCnyMinor, visible: true),
                    visible: visible,
                    dotColor: MetaSelfStyle.info,
                    useHalftone: false
                )
            }
        }
    }

    private var editButton: some View {
        Button(action: edit) {
            Label("更新资产", systemImage: "square.and.pencil")
                .font(.caption.weight(.semibold))
                .foregroundStyle(FinancePalette.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 38)
                .tactileSurface(MetaSelfStyle.surfaceElevated, radius: 19, isElevated: true)
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .disabled(!canEdit)
        .opacity(canEdit ? 1 : 0.45)
    }
}

private struct FinanceHeroMetric: View {
    let title: String
    let value: String
    let visible: Bool
    var dotColor: Color = MetaSelfStyle.mint
    var useHalftone: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 5, height: 5)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(FinancePalette.secondary)
            }
            FinanceMaskedValue(amount: value, visible: visible)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FinancePalette.ink)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background {
            if useHalftone {
                FinanceHalftoneFill(accent: dotColor, secondaryAccent: MetaSelfStyle.info)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .tactileRecessed(radius: 14)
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

// MARK: - Finance Allocation (OLED Glass Ring + Spectrum Bar + Dashed Legend)

struct FinanceAllocation: View {
    let workspace: FinanceWorkspace
    let visible: Bool
    @State private var ideal = false
    @State private var selected: String?
    @ScaledMetric(relativeTo: .headline) private var headingSize = 16
    @ScaledMetric(relativeTo: .subheadline) private var percentageWidth = 46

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
        let sum = items.reduce(0.0) { $0 + $1.amount }
        let total = sum > 0 && items.allSatisfy { $0.amount >= 0 } ? sum : nil
        let showValues = visible || ideal
        let focus = items.first { $0.id == selected }

        TactileCard(
            radius: 22,
            padding: 24,
            spacing: 14,
            ambientGlow: focus.map { FinancePalette.layer($0.key) } ?? MetaSelfStyle.info,
            glowRadius: 155,
            isElevated: true,
            showDotGrid: true
        ) {
            HStack(spacing: 8) {
                HomeGlowIcon(symbol: "chart.pie.fill", tint: MetaSelfStyle.info, size: 17)
                Text("资产结构")
                    .font(.system(size: headingSize, weight: .semibold))
                    .foregroundStyle(FinancePalette.ink)
                    .accessibilityAddTraits(.isHeader)
            }

            TactileSlidingTabs(
                options: [false, true],
                selection: ideal,
                title: { $0 ? "理想" : "当前" },
                dotColor: { $0 ? MetaSelfStyle.violet : MetaSelfStyle.info },
                containerIdentifier: "finance-allocation-mode",
                compact: true
            ) { next in
                ideal = next
                selected = nil
            }

            if showValues, total != nil {
                FinanceSpectrumBar(
                    segments: items.map { .init(id: $0.id, weight: $0.amount, color: FinancePalette.layer($0.key)) },
                    height: 7
                )
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    ring(items, total: total, showValues: showValues, focus: focus)
                        .frame(width: 120, height: 120)
                    legend(items, total: total, showValues: showValues)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(maxWidth: .infinity)
                }
                VStack(spacing: 12) {
                    ring(items, total: total, showValues: showValues, focus: focus)
                        .frame(width: 156, height: 156)
                    legend(items, total: total, showValues: showValues)
                }
            }

            if ideal, let detail = focus?.detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(FinancePalette.secondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .tactileRecessed(radius: 12)
            } else if !ideal {
                TactileDashedDivider()
                reviewLink
            }
        }
    }

    private func ring(_ items: [Item], total: Double?, showValues: Bool, focus: Item?) -> some View {
        ZStack {
            if showValues, let total, let center = focus ?? items.max(by: { $0.amount < $1.amount }) {
                Chart(items) { item in
                    if item.amount > 0 {
                        SectorMark(angle: .value("占比", item.amount), innerRadius: .ratio(0.74), angularInset: 2)
                            .cornerRadius(3)
                            .foregroundStyle(FinancePalette.layer(item.key))
                            .opacity(focus == nil || focus?.id == item.id ? 1 : 0.30)
                    }
                }
                VStack(spacing: 3) {
                    Text(share(center, total: total))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(FinancePalette.ink)
                    Text(center.label)
                        .font(.caption)
                        .foregroundStyle(FinancePalette.secondary)
                }
                .lineLimit(1)
                .padding(.horizontal, 16)
                .minimumScaleFactor(0.72)
            } else {
                Circle().inset(by: 8).strokeBorder(MetaSelfStyle.border, lineWidth: 10)
                VStack(spacing: 5) {
                    Image(systemName: showValues ? "chart.pie" : "eye.slash")
                        .font(.headline)
                    Text(showValues ? "暂无占比" : "金额已隐藏")
                        .font(.caption)
                }
                .foregroundStyle(FinancePalette.secondary)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHidden(true)
    }

    private func legend(_ items: [Item], total: Double?, showValues: Bool) -> some View {
        VStack(spacing: 2) {
            ForEach(items) { item in
                let active = selected == item.id
                let percent = showValues ? share(item, total: total) : "••••"
                let dotColor = FinancePalette.layer(item.key)
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                        selected = active ? nil : item.id
                    }
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 8, height: 8)
                            .shadow(color: active ? dotColor.opacity(0.8) : .clear, radius: 4)
                            .accessibilityHidden(true)
                        Text(item.label)
                            .font(.subheadline.weight(active ? .semibold : .medium))
                            .foregroundStyle(FinancePalette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Text(percent)
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(showValues ? (active ? dotColor : FinancePalette.ink) : FinancePalette.secondary)
                            .fixedSize(horizontal: true, vertical: false)
                            .frame(minWidth: percentageWidth, alignment: .trailing)
                    }
                    .padding(.horizontal, 8)
                    .frame(minHeight: 44)
                    .background(
                        active ? dotColor.opacity(0.14) : .clear,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.label)
                .accessibilityValue(showValues ? percent : "占比已隐藏")
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier("finance-allocation-" + item.key)
            }
        }
    }

    private var reviewLink: some View {
        let statuses = workspace.metrics.layerStatus.values
        let issues = visible ? statuses.count { $0 == "over" || $0 == "below" } : 0
        let status = if !visible || statuses.isEmpty { "查看明细" }
        else if issues == 0 { "各层正常" }
        else { "\(issues) 层需留意" }
        return NavigationLink {
            FinanceAllocationReview(metrics: workspace.metrics, visible: visible)
        } label: {
            HStack(spacing: 10) {
                HomeGlowIcon(symbol: "list.bullet.clipboard", tint: issues > 0 ? MetaSelfStyle.hardwareRed : MetaSelfStyle.mint, size: 16)
                Text("配置检查")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FinancePalette.ink)
                Spacer(minLength: 2)
                Text(status)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(issues > 0 ? MetaSelfStyle.hardwareRed : FinancePalette.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .tactileRecessed(radius: 9)
                TactileChevronBadge()
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finance-allocation-review")
    }

    private func share(_ item: Item, total: Double?) -> String {
        guard let total else { return "—" }
        return (item.amount / total).formatted(.percent.precision(.fractionLength(0...1)))
    }
}

// MARK: - Regional Assets (Multi-Segment Spectrum Bar + Recessed Hardware Tiles)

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
        case .overseas: MetaSelfStyle.info
        case .domestic: MetaSelfStyle.violet
        }
    }
}

struct FinanceRegionalAssets: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let workspace: FinanceWorkspace
    let visible: Bool

    var body: some View {
        let overseasAccounts = FinanceOverseasAccounts(holdings: workspace.holdings)
        let domesticHoldings = workspace.holdings.filter { $0.region == FinanceRegion.domestic.rawValue }
        let overseas = overseasAccounts.totalCnyMinor
        let domestic = domesticHoldings.reduce(0) { $0 + $1.cnyMinor }
        let combined = Double(overseas) + Double(domestic)
        let canCompare = overseas >= 0 && domestic >= 0 && combined > 0
        let layout = dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))

        FinancePanel("资产地区分布", ambientGlow: MetaSelfStyle.info) {
            Text("折合人民币")
                .font(.footnote)
                .foregroundStyle(FinancePalette.secondary)
            if visible && canCompare {
                FinanceSpectrumBar(
                    segments: [
                        .init(id: "overseas", weight: Double(overseas), color: FinanceRegion.overseas.color),
                        .init(id: "domestic", weight: Double(domestic), color: FinanceRegion.domestic.color)
                    ],
                    height: 11
                )
            } else if !visible {
                Capsule()
                    .fill(FinancePalette.line)
                    .frame(height: 11)
                    .accessibilityLabel("地区占比已隐藏")
            } else {
                Text("暂无可比较的地区占比")
                    .font(.footnote)
                    .foregroundStyle(FinancePalette.secondary)
            }
            layout {
                ForEach(FinanceRegion.allCases) { region in
                    let amount = region == .overseas ? overseas : domestic
                    let share = canCompare ? Double(amount) / combined : nil
                    NavigationLink {
                        switch region {
                        case .overseas:
                            FinanceOverseasDetail(accounts: overseasAccounts, portfolioTotal: workspace.metrics.totalCnyMinor, visible: visible)
                        case .domestic:
                            FinanceDomesticDetail(holdings: domesticHoldings, total: domestic,
                                                  portfolioTotal: workspace.metrics.totalCnyMinor, visible: visible)
                        }
                    } label: {
                        regionTile(region, amount: amount, share: share)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .accessibilityIdentifier("finance-region-" + region.rawValue)
                }
            }
        }
    }

    private func regionTile(_ region: FinanceRegion, amount: Int, share: Double?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(region.color).frame(width: 7, height: 7).accessibilityHidden(true)
                Text(region.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FinancePalette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                TactileChevronBadge()
            }
            Text(visible ? summaryAmount(amount) : "••••")
                .font(.headline.weight(.semibold))
                .foregroundStyle(FinancePalette.ink)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(visible ? money(amount, visible: true) : "金额已隐藏")
            if visible, let share {
                Text(share.formatted(.percent.precision(.fractionLength(0...1))))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(region.color)
            } else if !visible {
                Text("占比已隐藏").font(.footnote).foregroundStyle(FinancePalette.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .tactileRecessed(radius: 15)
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

struct FinanceHoldingDetail: View {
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
        .navigationBarTitleDisplayMode(.inline)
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
        .tactileRecessed(radius: 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("图表已隐藏，显示金额后可查看")
    }
}
