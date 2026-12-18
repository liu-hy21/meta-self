import SwiftUI
import WidgetKit

// MARK: - Snapshot Model

struct TodayWidgetStatus: Codable, Equatable {
    var weatherLow: Int?
    var weatherHigh: Int?
    var weatherRain: Bool
    var outfitConfirmed: Bool
    var dailyLogDone: Bool
    var choresDone: Int
    var choresTotal: Int
    var shoppingCount: Int
    var eventsCount: Int

    static let placeholder = TodayWidgetStatus(
        weatherLow: 12,
        weatherHigh: 19,
        weatherRain: false,
        outfitConfirmed: true,
        dailyLogDone: false,
        choresDone: 4,
        choresTotal: 7,
        shoppingCount: 3,
        eventsCount: 2
    )
}

private struct WidgetAPIEnvelope: Decodable {
    let data: TodayWidgetStatus?
}

// MARK: - Timeline Provider

struct TodayStatusEntry: TimelineEntry {
    let date: Date
    let status: TodayWidgetStatus
}

struct TodayStatusProvider: TimelineProvider {
    private static let cacheKey = "metaself.widget.todayStatus.v1"
    private static let endpoint = URL(string: "https://metaself.bond/api/v1/widget/status")!

    func placeholder(in context: Context) -> TodayStatusEntry {
        TodayStatusEntry(date: Date(), status: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayStatusEntry) -> Void) {
        let cached = loadCached() ?? .placeholder
        completion(TodayStatusEntry(date: Date(), status: cached))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayStatusEntry>) -> Void) {
        Task {
            let status = await fetchLatest() ?? loadCached() ?? .placeholder
            let now = Date()
            let next = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
            completion(Timeline(entries: [TodayStatusEntry(date: now, status: status)], policy: .after(next)))
        }
    }

    private func loadCached() -> TodayWidgetStatus? {
        guard let data = UserDefaults.standard.data(forKey: Self.cacheKey) else { return nil }
        return try? JSONDecoder().decode(TodayWidgetStatus.self, from: data)
    }

    private func fetchLatest() async -> TodayWidgetStatus? {
        var req = URLRequest(url: Self.endpoint)
        req.timeoutInterval = 10
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let env = try? JSONDecoder().decode(WidgetAPIEnvelope.self, from: data),
              let status = env.data else {
            return nil
        }
        if let encoded = try? JSONEncoder().encode(status) {
            UserDefaults.standard.set(encoded, forKey: Self.cacheKey)
        }
        return status
    }
}

// MARK: - Plan A Medium Widget View (Top Weather + 2x2 Equal-Area Status Grid)

struct TodayStatusWidgetView: View {
    let entry: TodayStatusEntry
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var s: TodayWidgetStatus { entry.status }
    private var isGlassMode: Bool { renderingMode != .fullColor }

    private var canvasBg: Color {
        colorScheme == .dark ? Color.black : Color(red: 0.953, green: 0.953, blue: 0.961)
    }
    private var tileBg: Color {
        if isGlassMode {
            return Color.white.opacity(0.15)
        }
        return colorScheme == .dark ? Color(red: 0.086, green: 0.086, blue: 0.102) : Color.white
    }
    private var borderCol: Color {
        if isGlassMode {
            return Color.white.opacity(0.10)
        }
        return colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.06)
    }
    private var ink: Color {
        if isGlassMode { return .primary }
        return colorScheme == .dark ? Color.white.opacity(0.94) : Color(red: 0.067, green: 0.067, blue: 0.078)
    }
    private var secondary: Color {
        if isGlassMode { return .primary.opacity(0.68) }
        return colorScheme == .dark ? Color.white.opacity(0.55) : Color(red: 0.067, green: 0.067, blue: 0.078).opacity(0.54)
    }
    private var amber: Color {
        if isGlassMode { return .primary }
        return colorScheme == .dark ? Color(red: 0.96, green: 0.62, blue: 0.04) : Color(red: 0.85, green: 0.47, blue: 0.02)
    }
    private var mint: Color {
        if isGlassMode { return .primary }
        return colorScheme == .dark ? Color(red: 0.22, green: 0.74, blue: 0.97) : Color(red: 0.01, green: 0.52, blue: 0.78)
    }
    private var coral: Color {
        if isGlassMode { return .primary }
        return colorScheme == .dark ? Color(red: 0.98, green: 0.57, blue: 0.24) : Color(red: 0.92, green: 0.35, blue: 0.05)
    }
    private var info: Color {
        if isGlassMode { return .primary }
        return colorScheme == .dark ? Color(red: 0.38, green: 0.65, blue: 0.98) : Color(red: 0.23, green: 0.51, blue: 0.96)
    }

    var body: some View {
        VStack(spacing: 10) {
            // Top weather + outfit status bar
            HStack(spacing: 7) {
                Image(systemName: s.weatherRain ? "cloud.rain.fill" : "sun.max.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(s.weatherRain ? info : amber)

                if let low = s.weatherLow, let high = s.weatherHigh {
                    Text("\(low)–\(high)°")
                        .font(.headline.weight(.bold).monospacedDigit())
                        .foregroundStyle(ink)
                } else {
                    Text("--°")
                        .font(.headline.weight(.bold).monospacedDigit())
                        .foregroundStyle(secondary)
                }

                Spacer()

                HStack(spacing: 5) {
                    Circle()
                        .fill(s.outfitConfirmed ? mint : secondary.opacity(0.55))
                        .frame(width: 6, height: 6)
                    Text(s.outfitConfirmed ? "穿搭 已选" : "穿搭 待选")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(s.outfitConfirmed ? ink : secondary)
                }
            }
            .padding(.horizontal, 2)

            // 2x2 Equal-Area Status Grid
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    statusTile(
                        title: "日报",
                        value: s.dailyLogDone ? "已记" : "未记",
                        tint: s.dailyLogDone ? mint : amber
                    )
                    statusTile(
                        title: "家务",
                        value: "\(s.choresDone)/\(s.choresTotal)",
                        tint: s.choresTotal > 0 && s.choresDone >= s.choresTotal ? mint : ink
                    )
                }
                HStack(spacing: 8) {
                    statusTile(
                        title: "补货",
                        value: s.shoppingCount > 0 ? "\(s.shoppingCount) 项" : "已齐",
                        tint: s.shoppingCount > 0 ? coral : mint
                    )
                    statusTile(
                        title: "活动",
                        value: "\(s.eventsCount) 场",
                        tint: s.eventsCount > 0 ? info : secondary
                    )
                }
            }
        }
        .padding(18)
        .containerBackground(canvasBg, for: .widget)
    }

    private func statusTile(title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(secondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(tileBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(borderCol, lineWidth: 0.75)
        )
    }
}

// MARK: - Widget Definition

struct TodayStatusWidget: Widget {
    let kind: String = "MetaSelfTodayStatusWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TodayStatusProvider()) { entry in
            TodayStatusWidgetView(entry: entry)
        }
        .configurationDisplayName("今日状态")
        .description("天气、穿搭、日报、家务、补货与近期活动状态")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

@main
struct MetaSelfWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodayStatusWidget()
    }
}
