import SwiftUI

struct PlayHubScreen: View {
    @Environment(AppSession.self) private var session

    private var visibleTiles: [PrivacyCard] {
        let candidates: [PrivacyCard] = [.workflow, .english, .places, .quotes, .wardrobe]
        return candidates.filter { session.isCardVisible($0) }
    }

    var body: some View {
        let tiles = visibleTiles
        let pairCount = tiles.count / 2

        return MetaSelfHomeCanvas(title: "玩转") {
            if session.isCardVisible(.finance) {
                HomePortalLink(title: "财商", hint: "资产、买入计划、大额消费") {
                    FinanceScreen()
                } label: {
                    HomeHeroCard(
                        title: "财商",
                        symbol: "chart.xyaxis.line",
                        accent: MetaSelfStyle.dataPink,
                        height: HomeStyle.featureHeight
                    ) {
                        FinanceHeroHairlineMotif()
                    }
                }
            }

            ForEach(0..<pairCount, id: \.self) { row in
                HomeAdaptiveColumns {
                    tileEntry(tiles[row * 2], asRow: false)
                } trailing: {
                    tileEntry(tiles[row * 2 + 1], asRow: false)
                }
            }

            if tiles.count.isMultiple(of: 2) == false, let last = tiles.last {
                tileEntry(last, asRow: true)
            }
        }
    }

    @ViewBuilder
    private func tileEntry(_ card: PrivacyCard, asRow: Bool) -> some View {
        switch card {
        case .workflow:
            HomePortalLink(title: "全流程", hint: "AI 展示面、线下、线上聊天") {
                PlayWorkflowScreen()
            } label: {
                if asRow {
                    HomeModuleBar(title: "全流程", symbol: "point.topleft.down.to.point.bottomright.curvepath", accent: MetaSelfStyle.info)
                } else {
                    HomeModuleCard(title: "全流程", symbol: "point.topleft.down.to.point.bottomright.curvepath", accent: MetaSelfStyle.info, height: HomeStyle.tileHeight)
                }
            }
        case .english:
            HomePortalLink(title: "英语", hint: "旅行场景口语") {
                EnglishTravelScreen()
            } label: {
                if asRow {
                    HomeModuleBar(title: "英语", symbol: "bubble.left.and.bubble.right", accent: MetaSelfStyle.violet)
                } else {
                    HomeModuleCard(title: "英语", symbol: "bubble.left.and.bubble.right", accent: MetaSelfStyle.violet, height: HomeStyle.tileHeight)
                }
            }
        case .places:
            HomePortalLink(title: "好吃加好玩", hint: "收藏店铺和好玩的地方") {
                PlaySavedPlacesScreen()
            } label: {
                if asRow {
                    HomeModuleBar(title: "好吃加好玩", symbol: "mappin.and.ellipse", accent: MetaSelfStyle.amber)
                } else {
                    HomeModuleCard(title: "好吃加好玩", symbol: "mappin.and.ellipse", accent: MetaSelfStyle.amber, height: HomeStyle.tileHeight)
                }
            }
        case .quotes:
            HomePortalLink(title: "名言", hint: "浏览名言和自己的总结") {
                PlayQuotesScreen()
            } label: {
                if asRow {
                    HomeModuleBar(title: "名言", symbol: "quote.opening", accent: MetaSelfStyle.mint)
                } else {
                    HomeModuleCard(title: "名言", symbol: "quote.opening", accent: MetaSelfStyle.mint, height: HomeStyle.tileHeight)
                }
            }
        case .wardrobe:
            HomePortalLink(title: "衣橱", hint: "查看衣物与四季搭配") {
                WardrobeScreen()
            } label: {
                let accent = MetaSelfStyle.adaptive(0x8B6B59, 0xCAAA94)
                if asRow {
                    HomeModuleBar(title: "衣橱", symbol: "hanger", accent: accent)
                } else {
                    HomeModuleCard(title: "衣橱", symbol: "hanger", accent: accent, height: HomeStyle.tileHeight)
                }
            }
        default:
            EmptyView()
        }
    }
}

/// LED pixel-grid oscilloscope motif inspired by the TactileGlass analytics chart.
private struct FinanceHeroHairlineMotif: View {
    @Environment(\.colorScheme) private var colorScheme

    private let series: [Double] = [
        0.38, 0.36, 0.56, 0.42, 0.16, 0.22, 0.34, 0.88, 0.62, 0.70, 0.48, 0.64, 0.54, 0.76, 0.58
    ]

    var body: some View {
        Canvas { context, size in
            let cols = 28
            let rows = 14
            let chartWidth = min(size.width * 0.58, 210)
            let chartHeight = min(size.height * 0.66, 98)
            let originX = size.width - chartWidth - 16
            let originY = size.height - chartHeight - 16

            let cellW = chartWidth / CGFloat(cols)
            let cellH = chartHeight / CGFloat(rows)
            let inset: CGFloat = 0.8
            let accent = MetaSelfStyle.dataPink

            // Sample series into discrete LED rows
            var rowForCol: [Int] = []
            rowForCol.reserveCapacity(cols)
            for c in 0..<cols {
                let t = Double(c) / Double(cols - 1) * Double(series.count - 1)
                let i0 = Int(floor(t))
                let i1 = min(series.count - 1, i0 + 1)
                let frac = t - Double(i0)
                let val = series[i0] * (1 - frac) + series[i1] * frac
                let r = Int(round((1.0 - val) * Double(rows - 2)))
                rowForCol.append(min(rows - 1, max(0, r)))
            }

            // Soft under-glow curtain
            for c in 0..<cols {
                let peak = rowForCol[c]
                for r in (peak + 1)..<rows {
                    let depth = Double(r - peak) / Double(max(1, rows - peak))
                    let alpha = max(0, (1.0 - depth) * (colorScheme == .dark ? 0.24 : 0.15))
                    let rect = CGRect(
                        x: originX + CGFloat(c) * cellW + inset,
                        y: originY + CGFloat(r) * cellH + inset,
                        width: max(1.5, cellW - inset * 2),
                        height: max(1.5, cellH - inset * 2)
                    )
                    context.fill(Path(rect), with: .color(accent.opacity(alpha)))
                }
            }

            // Stepped connected pixel trace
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
                    x: originX + CGFloat(c) * cellW - cellW * 0.35,
                    y: originY + CGFloat(r) * cellH - cellH * 0.35,
                    width: cellW * 1.7,
                    height: cellH * 1.7
                )
                context.fill(Path(halo), with: .color(accent.opacity(colorScheme == .dark ? 0.30 : 0.16)))

                let pixel = CGRect(
                    x: originX + CGFloat(c) * cellW + inset * 0.6,
                    y: originY + CGFloat(r) * cellH + inset * 0.6,
                    width: max(2, cellW - inset * 1.2),
                    height: max(2, cellH - inset * 1.2)
                )
                context.fill(Path(pixel), with: .color(accent.opacity(colorScheme == .dark ? 0.92 : 0.85)))
                let hot = pixel.insetBy(dx: pixel.width * 0.24, dy: pixel.height * 0.24)
                context.fill(Path(hot), with: .color(Color.white.opacity(colorScheme == .dark ? 0.60 : 0.30)))
            }
        }
    }
}
