import MetaSelfCore
import SwiftUI

private enum EventsSubTab: String, CaseIterable, Identifiable {
    case discover
    case favorites

    var id: String { rawValue }
    var title: String {
        switch self {
        case .discover: "活动"
        case .favorites: "感兴趣"
        }
    }
}

@MainActor
struct PlayEventsView: View {
    @Environment(AppSession.self) private var session
    @State private var subTab: EventsSubTab = .discover
    @State private var events: [CityEvent] = []
    @State private var loaded = false
    @State private var error: String?

    let refreshRevision: Int

    private var activeEvents: [CityEvent] {
        let now = Date()
        let cutoff = now.addingTimeInterval(30 * 24 * 60 * 60)
        return events
            .filter { !$0.isEnded && $0.startTime <= cutoff }
            .sorted { $0.startTime < $1.startTime }
    }

    private var favoriteEvents: [CityEvent] {
        activeEvents.filter(\.isFavorite)
    }

    private var groupedDiscoverEvents: [(dayKey: String, title: String, items: [CityEvent])] {
        var order: [String] = []
        var map: [String: (String, [CityEvent])] = [:]
        for event in activeEvents {
            let key = Self.dayKey(for: event.startTime)
            if map[key] == nil {
                order.append(key)
                map[key] = (Self.dayHeader(for: event.startTime), [])
            }
            map[key]?.1.append(event)
        }
        return order.compactMap { key in
            guard let entry = map[key] else { return nil }
            return (key, entry.0, entry.1)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TactileSlidingTabs(
                options: EventsSubTab.allCases,
                selection: subTab,
                title: \.title,
                dotColor: { $0 == .discover ? MetaSelfStyle.coral : MetaSelfStyle.amber },
                identifier: { "play-events-subtab-\($0.rawValue)" },
                compact: true
            ) { subTab = $0 }

            if let error {
                TactileStatusBanner(
                    errorText: error,
                    canRetry: true,
                    onRetry: { Task { await load(refresh: true) } }
                )
            }

            if !loaded && error == nil {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else if subTab == .discover {
                discoverList
            } else {
                favoritesList
            }
        }
        .task(id: "\(session.dataRevision)-\(refreshRevision)") {
            await load(refresh: refreshRevision > 0)
        }
    }

    // MARK: - Lists

    @ViewBuilder
    private var discoverList: some View {
        if groupedDiscoverEvents.isEmpty {
            ContentUnavailableView("暂无活动", systemImage: "calendar")
                .frame(maxWidth: .infinity, minHeight: 180)
        } else {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(groupedDiscoverEvents, id: \.dayKey) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(group.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .padding(.leading, 4)

                        VStack(spacing: 8) {
                            ForEach(group.items) { event in
                                eventRow(event)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var favoritesList: some View {
        if favoriteEvents.isEmpty {
            ContentUnavailableView("暂无感兴趣活动", systemImage: "bookmark")
                .frame(maxWidth: .infinity, minHeight: 180)
        } else {
            LazyVStack(spacing: 8) {
                ForEach(favoriteEvents) { event in
                    eventRow(event, showDate: true)
                }
            }
        }
    }

    private func eventRow(_ event: CityEvent, showDate: Bool = false) -> some View {
        HStack(spacing: 12) {
            NavigationLink {
                CityEventDetailScreen(event: event) { nextState in
                    Task { await toggleFavorite(event: event, to: nextState) }
                }
            } label: {
                HStack(spacing: 12) {
                    eventThumbnail(event)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        Text("\(showDate ? Self.shortDateTime(event) : Self.timeRangeText(event)) · \(event.district)")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            Text(event.categoryEnum?.title ?? event.category)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(MetaSelfStyle.secondary)
                            Text("·")
                                .font(.caption2)
                                .foregroundStyle(MetaSelfStyle.muted)
                            Text(event.formattedPrice)
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundStyle(event.priceType == "free" ? MetaSelfStyle.mint : MetaSelfStyle.ink)
                            if event.status == "cancelled" {
                                Text("已取消")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.hardwareRed)
                            } else if event.status == "postponed" {
                                Text("已延期")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.amber)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                Task { await toggleFavorite(event: event, to: !event.isFavorite) }
            } label: {
                Image(systemName: event.isFavorite ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(event.isFavorite ? MetaSelfStyle.amber : MetaSelfStyle.secondary)
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(event.isFavorite ? "取消收藏" : "收藏活动")
            .accessibilityIdentifier("play-event-bookmark-\(event.id)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .tactileSurface(MetaSelfStyle.surface, radius: 16)
    }

    @ViewBuilder
    private func eventThumbnail(_ event: CityEvent) -> some View {
        let symbol = event.categoryEnum?.symbol ?? "calendar"
        if let raw = event.coverUrl, let url = URL(string: raw), !raw.isEmpty {
            AsyncImage(url: url) { phase in
                switch phase {
                case let .success(image):
                    image.resizable().scaledToFill()
                default:
                    placeholderThumb(symbol: symbol)
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            placeholderThumb(symbol: symbol)
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func placeholderThumb(symbol: String) -> some View {
        ZStack {
            MetaSelfStyle.surfaceRecessed
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(MetaSelfStyle.secondary)
        }
    }

    // MARK: - Data Loading & Favorite Mutation

    private func load(refresh: Bool) async {
        error = nil
        do {
            events = try await session.authorized { api, token in
                try await api.playEvents(accessToken: token, refresh: refresh)
            }
            loaded = true
        } catch {
            loaded = true
            if events.isEmpty {
                self.error = appErrorMessage(error)
            }
        }
    }

    private func toggleFavorite(event: CityEvent, to nextState: Bool) async {
        if let idx = events.firstIndex(where: { $0.id == event.id }) {
            events[idx].isFavorite = nextState
            events[idx].favoritedAt = nextState ? Date() : nil
        }
        do {
            try await session.authorized { api, token in
                try await api.setCityEventFavorite(id: event.id, isFavorite: nextState, accessToken: token)
            }
        } catch {
            if session.isNetworkAvailable, let idx = events.firstIndex(where: { $0.id == event.id }) {
                events[idx].isFavorite = !nextState
            }
        }
    }

    // MARK: - Date Formatting

    private static func dayKey(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    private static func dayHeader(for date: Date) -> String {
        let cal = Calendar.current
        let c = cal.dateComponents([.month, .day, .weekday], from: date)
        let weekdays = ["", "周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let wd = weekdays[min(max(c.weekday ?? 1, 1), 7)]
        return "\(c.month ?? 1)月\(c.day ?? 1)日 \(wd)"
    }

    private static func timeRangeText(_ event: CityEvent) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        let start = fmt.string(from: event.startTime)
        if let end = event.endTime, Calendar.current.isDate(event.startTime, inSameDayAs: end) {
            return "\(start)—\(fmt.string(from: end))"
        }
        return start
    }

    private static func shortDateTime(_ event: CityEvent) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: event.startTime)
        return "\(c.month ?? 1)月\(c.day ?? 1)日 \(timeRangeText(event))"
    }
}

// MARK: - Event Detail Screen

struct CityEventDetailScreen: View {
    let event: CityEvent
    let onToggleFavorite: (Bool) -> Void
    @State private var isFavorite: Bool

    init(event: CityEvent, onToggleFavorite: @escaping (Bool) -> Void) {
        self.event = event
        self.onToggleFavorite = onToggleFavorite
        _isFavorite = State(initialValue: event.isFavorite)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let raw = event.coverUrl, let url = URL(string: raw), !raw.isEmpty {
                    AsyncImage(url: url) { phase in
                        if case let .success(image) = phase {
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 210)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(event.categoryEnum?.title ?? event.category)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.coral)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(MetaSelfStyle.coral.opacity(0.14), in: Capsule())

                        if event.status == "cancelled" {
                            Text("已取消")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.hardwareRed)
                        } else if event.status == "postponed" {
                            Text("已延期")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.amber)
                        }
                    }

                    Text(event.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(MetaSelfStyle.ink)
                }

                TactileCard(padding: 16, spacing: 10) {
                    detailRow(symbol: "clock", text: fullTimeText)
                    Divider().overlay(MetaSelfStyle.border)
                    detailRow(
                        symbol: "mappin.and.ellipse",
                        text: "重庆市\(event.district) · \(event.venue)" + (event.address.map { "\n\($0)" } ?? "")
                    )
                    Divider().overlay(MetaSelfStyle.border)
                    detailRow(symbol: "yensign.circle", text: event.detailPriceText)
                }

                TactileCard(padding: 16, spacing: 8) {
                    Text(event.description)
                        .font(.body)
                        .foregroundStyle(MetaSelfStyle.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let source = event.sources.first {
                    HStack {
                        Text("信息来源：\(source.sourceName)")
                            .font(.footnote)
                            .foregroundStyle(MetaSelfStyle.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                }

                if let url = event.officialURL {
                    Link(destination: url) {
                        HStack {
                            Text("查看官方详情")
                                .font(.subheadline.weight(.semibold))
                            Image(systemName: "arrow.up.right")
                                .font(.footnote.weight(.semibold))
                        }
                        .foregroundStyle(MetaSelfStyle.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(MetaSelfStyle.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 12)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .metaselfSurface()
        .navigationTitle("活动")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    isFavorite.toggle()
                    onToggleFavorite(isFavorite)
                } label: {
                    Image(systemName: isFavorite ? "bookmark.fill" : "bookmark")
                        .foregroundStyle(isFavorite ? MetaSelfStyle.amber : MetaSelfStyle.ink)
                }
                .accessibilityLabel(isFavorite ? "取消收藏" : "收藏活动")
            }
        }
    }

    private func detailRow(symbol: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline)
                .foregroundStyle(MetaSelfStyle.secondary)
                .frame(width: 20)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(MetaSelfStyle.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var fullTimeText: String {
        let dateFmt = DateFormatter()
        dateFmt.dateFormat = "M月d日 HH:mm"
        let start = dateFmt.string(from: event.startTime)
        if let end = event.endTime {
            if Calendar.current.isDate(event.startTime, inSameDayAs: end) {
                let timeFmt = DateFormatter()
                timeFmt.dateFormat = "HH:mm"
                return "\(start)—\(timeFmt.string(from: end))"
            }
            return "\(start) — \(dateFmt.string(from: end))"
        }
        return start
    }
}
