import CryptoKit
import MetaSelfCore
import SwiftUI
import UserNotifications

struct InboxItem: Codable, Identifiable {
    enum Kind: String, Codable {
        case quote, idea, speaking, dot
        var title: String {
            switch self {
            case .speaking: "口语待办"
            case .quote: "名言"
            case .idea: "想法资产"
            case .dot: "Dot"
            }
        }
        var symbol: String {
            switch self {
            case .speaking: "text.bubble"
            case .quote: "quote.opening"
            case .idea: "lightbulb"
            case .dot: "sparkles"
            }
        }
    }

    let id: String
    let sourceID: String
    let kind: Kind
    let text: String
    let attribution: String?
    let idea: IdeaAsset?
    let isPrivate: Bool
    let scheduledAt: Date
}

final class InboxNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = InboxNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        if userInfo["openDots"] as? Bool == true {
            await MainActor.run {
                NotificationCenter.default.post(name: .metaselfOpenDotsTab, object: nil)
            }
            return
        }
        let id = response.notification.request.identifier
        guard let scope = userInfo["inboxScope"] as? String else { return }
        await InboxScheduler.shared.open(id: id, scope: scope)
    }
}

@MainActor @Observable
final class InboxScheduler {
    static let shared = InboxScheduler()
    private static let prefix = "metaself.inbox."
    private static let legacyPrefix = "metaself.dot.quote."

    struct Route: Equatable {
        let id: String
        let scope: String
    }

    private(set) var items: [InboxItem] = []
    private(set) var isEnabled = false
    private(set) var route: Route?
    private(set) var status: String?
    private var loadedScope: String?
    @ObservationIgnored private var work: Task<Void, Never>?

    private func scopeID(_ scope: String) -> String {
        SHA256.hash(data: Data(scope.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    private func enabledKey(_ scope: String) -> String { "metaself.dots.quotePush.enabled.v1.\(scopeID(scope))" }
    private func storageKey(_ scope: String) -> String { "metaself.inbox.entries.v1.\(scopeID(scope))" }

    func load(scope: String) {
        isEnabled = UserDefaults.standard.bool(forKey: enabledKey(scope))
        guard loadedScope != scope else { return }
        loadedScope = scope
        items = UserDefaults.standard.data(forKey: storageKey(scope))
            .flatMap { try? JSONDecoder().decode([InboxItem].self, from: $0) } ?? []
        status = nil
    }

    func open(id: String, scope: String) {
        route = Route(id: id, scope: scope)
    }

    func takeRoute(scope: String, presentationMode: Bool) -> InboxItem? {
        guard let route, route.scope == scopeID(scope) else { return nil }
        load(scope: scope)
        self.route = nil
        return items.first { $0.id == route.id && (!presentationMode || !$0.isPrivate) }
    }

    func cancelNotifications(scope: String) async {
        let center = UNUserNotificationCenter.current()
        let prefix = Self.prefix + scopeID(scope) + "."
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter {
            $0.hasPrefix(prefix) || $0.hasPrefix(Self.legacyPrefix)
        })
        let delivered = await center.deliveredNotifications()
        center.removeDeliveredNotifications(withIdentifiers: delivered.map(\.request.identifier).filter {
            $0.hasPrefix(prefix) || $0.hasPrefix(Self.legacyPrefix)
        })
    }

    func setEnabled(_ enabled: Bool, scope: String, session: AppSession) async {
        if enabled {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            guard granted else {
                status = "请在 iOS 设置中允许 MetaSelf 发送通知。"
                return
            }
        }
        UserDefaults.standard.set(enabled, forKey: enabledKey(scope))
        load(scope: scope)
        await refresh(scope: scope, session: session)
    }

    func refresh(scope: String, session: AppSession) async {
        let previous = work
        let task = Task {
            await previous?.value
            guard session.active?.scope == scope else { return }
            await reconcile(scope: scope, session: session)
        }
        work = task
        await task.value
    }

    private func save(scope: String) {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: storageKey(scope))
        }
    }

    private func reconcile(scope: String, session: AppSession) async {
        load(scope: scope)
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let settings = await center.notificationSettings()
        let now = Date()
        let authorized = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
        let presentationMode = session.isPresentationMode
        if presentationMode {
            center.removeDeliveredNotifications(withIdentifiers: items.filter(\.isPrivate).map(\.id))
        }
        let pendingIDs = Set(pending.map(\.identifier))
        let calendar = Calendar.current
        let quiet = DotsStore.shared(for: scope).workspace.profile.quietHours
        let hours = (9...21).filter { hour in
            guard quiet.enabled else { return true }
            if quiet.startHour <= quiet.endHour { return hour < quiet.startHour || hour >= quiet.endHour }
            return hour >= quiet.endHour && hour < quiet.startHour
        }

        let materials = presentationMode || !isEnabled ? nil : try? await session.authorized {
            try await $0.speakingMaterials(accessToken: $1)
        }
        guard session.active?.scope == scope, presentationMode == session.isPresentationMode else { return }
        let tasks = SpeakingLevel.due(materials ?? [])
        items.removeAll { item in
            if item.kind == .speaking && !tasks.contains(where: { $0.id == item.sourceID }) { return true }
            return item.scheduledAt > now &&
                (!isEnabled || !authorized || !pendingIDs.contains(item.id) ||
                 !hours.contains(calendar.component(.hour, from: item.scheduledAt)) ||
                 (presentationMode && item.isPrivate))
        }
        let retained = Set(items.map(\.id))
        let obsolete = pending.map(\.identifier).filter {
            $0.hasPrefix(Self.legacyPrefix) || ($0.hasPrefix(Self.prefix) && !retained.contains($0))
        }
        center.removePendingNotificationRequests(withIdentifiers: obsolete)
        save(scope: scope)
        status = isEnabled && !authorized ? "请在 iOS 设置中允许 MetaSelf 发送通知。" : nil
        guard isEnabled, authorized, !hours.isEmpty else { return }

        let slots = (0..<7).compactMap { offset -> Date? in
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)),
                  !items.contains(where: { calendar.isDate($0.scheduledAt, inSameDayAs: day) }) else { return nil }
            return hours.compactMap {
                calendar.date(bySettingHour: $0, minute: Int.random(in: 5...54), second: 0, of: day)
            }.filter { $0 > now }.randomElement()
        }
        guard !slots.isEmpty else { return }

        let quotes = (try? await session.authorized { api, token in
            try await api.playQuotes(accessToken: token)
        }) ?? []
        var ideas: [IdeaAsset] = []
        if !presentationMode {
            ideas = (try? await session.authorized { api, token in
                if session.isNetworkAvailable,
                   let merged = try? await api.ideaAssets(accessToken: token, refresh: true) { return merged }
                return try await api.ideaAssets(accessToken: token)
            }) ?? []
        }

        for date in slots {
            guard session.active?.scope == scope, presentationMode == session.isPresentationMode,
                  UserDefaults.standard.bool(forKey: enabledKey(scope)) else { return }
            var reminder: InboxItem?
            if !presentationMode, let level = tasks.first(where: { task in
                !items.contains { $0.kind == .speaking && $0.sourceID == task.id && abs($0.scheduledAt.timeIntervalSince(date)) < 7 * 86400 }
            }), !items.contains(where: { $0.kind == .speaking && abs($0.scheduledAt.timeIntervalSince(date)) < 2 * 86400 }) {
                reminder = InboxItem(id: Self.prefix + scopeID(scope) + "." + UUID().uuidString,
                    sourceID: level.id, kind: .speaking, text: level.prompt, attribution: level.title,
                    idea: nil, isPrivate: true, scheduledAt: date)
            }
            guard date > Date(), let item = reminder ?? pick(quotes: quotes, ideas: ideas, date: date,
                                                  scope: scope, presentationMode: presentationMode) else { continue }
            let content = UNMutableNotificationContent()
            content.title = item.kind.title
            content.subtitle = item.attribution ?? ""
            let line = normalized(item.text)
            content.body = line.count > 140 ? String(line.prefix(139)) + "…" : line
            content.sound = .default
            content.userInfo = ["inboxScope": scopeID(scope)]
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            do {
                try await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
                guard session.active?.scope == scope else {
                    center.removePendingNotificationRequests(withIdentifiers: [item.id])
                    return
                }
                items.append(item)
                save(scope: scope)
            } catch {
                status = "暂时无法安排通知，稍后会重试。"
                return
            }
        }
        if !items.contains(where: { $0.scheduledAt > now }) {
            status = "暂时没有可接收的新内容。"
        }
    }

    private func pick(quotes: [PlayQuote], ideas: [IdeaAsset], date: Date,
                      scope: String, presentationMode: Bool) -> InboxItem? {
        let cutoff = date.addingTimeInterval(-7 * 86_400)
        let recent = items.filter { $0.scheduledAt > cutoff }
        let recentText = Set(recent.map { normalized($0.text) })
        let recentIdeas = Set(recent.filter { $0.kind == .idea }.map(\.sourceID))
        let recentQuotes = Set(recent.filter { $0.kind == .quote }.map(\.sourceID))
        let id = Self.prefix + scopeID(scope) + "." + UUID().uuidString
        var history: [String: DotQuotePushRecord] = [:]
        for item in items where item.kind == .quote {
            let old = history[item.sourceID]
            history[item.sourceID] = DotQuotePushRecord(
                lastPushedAt: max(old?.lastPushedAt ?? .distantPast, item.scheduledAt),
                pushCount: (old?.pushCount ?? 0) + 1
            )
        }
        let idea = ideas.filter {
            let text = normalized($0.text)
            return !text.isEmpty && !recentText.contains(text) && !recentIdeas.contains($0.id)
        }.randomElement().map {
            InboxItem(id: id, sourceID: $0.id, kind: .idea, text: $0.text, attribution: nil,
                      idea: $0, isPrivate: true, scheduledAt: date)
        }
        let lastKind = items.filter { $0.scheduledAt < date }.max { $0.scheduledAt < $1.scheduledAt }?.kind
        if lastKind == .quote, let idea { return idea }
        let eligibleQuotes = quotes.filter { !recentText.contains(normalized($0.text)) }
        guard let quote = DotQuoteRecommender.recommend(
            from: eligibleQuotes, targetHour: Calendar.current.component(.hour, from: date),
            history: history, excludingIDs: recentQuotes, isPresentationMode: presentationMode, now: date
        ) else { return idea }
        return InboxItem(id: id, sourceID: quote.id, kind: .quote, text: quote.text,
                         attribution: DotQuoteRecommender.notificationSubtitle(for: quote), idea: nil,
                         isPrivate: quote.category == .own || quote.category == .judgment, scheduledAt: date)
    }

    private func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    #if TODAY_CHECKS && targetEnvironment(simulator)
    func seedSimulatorInbox(scope: String, idea: IdeaAsset, quote: PlayQuote) {
        load(scope: scope)
        let day = Date().addingTimeInterval(-86_400)
        let first = pick(quotes: [quote], ideas: [idea], date: day, scope: scope, presentationMode: false)
        precondition(first?.kind == .quote)
        items = [first].compactMap { $0 }
        let second = pick(quotes: [quote], ideas: [idea], date: day.addingTimeInterval(60),
                          scope: scope, presentationMode: false)
        precondition(second?.kind == .idea)
        if let second { items.append(second) }
        precondition(pick(quotes: [quote], ideas: [idea], date: day.addingTimeInterval(120),
                          scope: scope, presentationMode: false) == nil)
        save(scope: scope)
    }
    #endif
}

struct InboxScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.colorScheme) private var colorScheme
    @State private var showAppearance = false
    let scope: String
    private let scheduler = InboxScheduler.shared

    var body: some View {
        let store = DotsStore.shared(for: scope)
        VStack(spacing: 12) {
            DotProfileHeader(profile: store.workspace.profile) { showAppearance = true }
                .frame(maxWidth: .infinity)
            SpeakingTodo()
            TimelineView(.everyMinute) { context in
                let visible = scheduler.items.filter {
                    $0.scheduledAt <= context.date && (!session.isPresentationMode || !$0.isPrivate)
                }.sorted { $0.scheduledAt > $1.scheduledAt }
                let weather = store.workspace.weekendWeather
                if visible.isEmpty && weather == nil {
                    ScrollView {
                        Text("暂无收到的内容")
                            .font(.headline)
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .frame(maxWidth: .infinity, minHeight: 280)
                    }
                    .scrollBounceBehavior(.always)
                    .refreshable {
                        await store.sync(session: session)
                        await scheduler.refresh(scope: scope, session: session)
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if let weather {
                                InboxWeatherCard(forecast: weather)
                            }
                            ForEach(visible) { item in
                                NavigationLink {
                                    InboxDetail(item: item)
                                } label: {
                                    InboxCard(item: item, preview: true)
                                }
                                .buttonStyle(MetaSelfHomePressStyle())
                            }
                        }
                        .padding(.horizontal, HomeStyle.gutter)
                        .padding(.vertical, 8)
                    }
                    .scrollBounceBehavior(.always)
                    .refreshable {
                        await store.sync(session: session)
                        await scheduler.refresh(scope: scope, session: session)
                    }
                }
            }
        }
        .background((colorScheme == .dark ? Color.black : Color.white).ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showAppearance) {
            NavigationStack {
                DotCustomizeView(store: store, showsReceivingSettings: true)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { showAppearance = false }
                        }
                    }
            }
        }
        .onAppear {
            scheduler.load(scope: scope)
            Task { await store.sync(session: session) }
        }
        .task {
            await store.sync(session: session)
        }
    }
}

struct InboxDetail: View {
    let item: InboxItem

    var body: some View {
        ScrollView {
            if item.kind == .speaking {
                NavigationLink("补充口语素材") {
                    SpeakingMaterialsView(initial: SpeakingLevel.all.first { $0.id == item.sourceID })
                }.padding()
            }
            InboxCard(item: item, preview: false)
                .padding(HomeStyle.gutter)
        }
        .metaselfSurface()
        .navigationTitle(item.kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

private struct InboxWeatherCard: View {
    let forecast: DotWeekendWeather

    private func shortDate(_ date: String) -> String {
        let parts = date.split(separator: "-")
        guard parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]) else { return date }
        return "\(m)/\(d)"
    }

    private func symbol(for day: DotWeekendDayWeather) -> String {
        switch day.skyGroup {
        case "sunny": "sun.max.fill"
        case "thunder": "cloud.bolt.rain.fill"
        case "snow": "cloud.snow.fill"
        case "fog": "cloud.fog.fill"
        case "rain":
            day.precipSumMm >= 5 ? "cloud.heavyrain.fill" : (day.weatherCode >= 51 && day.weatherCode <= 55 ? "cloud.drizzle.fill" : "cloud.rain.fill")
        default:
            day.weatherCode == 2 ? "cloud.sun.fill" : "cloud.fill"
        }
    }

    private func tint(for day: DotWeekendDayWeather) -> Color {
        switch day.skyGroup {
        case "sunny": MetaSelfStyle.amber
        case "rain", "thunder": MetaSelfStyle.info
        case "snow": MetaSelfStyle.mint
        default: MetaSelfStyle.secondary
        }
    }

    private var summaryTip: String {
        let sat = forecast.saturday
        let sun = forecast.sunday
        if sat.willRain && sun.willRain { return "两天都可能下雨，出门带伞" }
        if sat.willRain && !sun.willRain { return "周六带伞，周日适合出门" }
        if !sat.willRain && sun.willRain { return "周六适合出门，周日带伞" }
        if sat.skyGroup == "sunny" && sun.skyGroup == "sunny" { return "两天大太阳，适合户外" }
        return "周末基本无雨，放心外出"
    }

    var body: some View {
        let glow: Color = (forecast.saturday.willRain || forecast.sunday.willRain) ? MetaSelfStyle.info : MetaSelfStyle.amber
        TactileCard(radius: HomeStyle.canvasRadius, padding: 20, spacing: 14, ambientGlow: glow) {
            // Header
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("本周末天气")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                Text("\(forecast.city) · \(shortDate(forecast.saturday.date))–\(shortDate(forecast.sunday.date))")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(MetaSelfStyle.secondary)
                Spacer(minLength: 4)
                Image(systemName: "location.fill")
                    .font(.caption2)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .accessibilityHidden(true)
            }

            // Two equal-width columns (Saturday | Sunday) with subtle center hairline
            HStack(spacing: 16) {
                dayColumn(forecast.saturday)
                Rectangle()
                    .fill(MetaSelfStyle.border)
                    .frame(width: 0.75)
                    .padding(.vertical, 4)
                dayColumn(forecast.sunday)
            }

            TactileDashedDivider()

            // Crisp single-line advice footer
            HStack(spacing: 8) {
                Image(systemName: (forecast.saturday.willRain || forecast.sunday.willRain) ? "umbrella.fill" : "sun.min.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(glow)
                    .accessibilityHidden(true)
                Text(summaryTip)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.secondary)
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func dayColumn(_ day: DotWeekendDayWeather) -> some View {
        let iconTint = tint(for: day)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: symbol(for: day))
                    .font(.system(size: 28, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(iconTint)
                    .frame(width: 34, height: 34)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(day.weekdayLabel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                    Text(day.condition)
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .lineLimit(1)
                }
            }

            Text("\(day.tempMin)–\(day.tempMax)°")
                .font(.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(MetaSelfStyle.ink)

            HStack(spacing: 4) {
                Image(systemName: day.willRain ? "drop.fill" : "drop")
                    .font(.caption2.weight(.semibold))
                Text("\(day.precipProbMax)%")
                    .font(.caption.weight(.semibold).monospacedDigit())
                if let window = day.rainWindow, day.willRain {
                    Text("· \(window)")
                        .font(.caption2.monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(day.willRain ? MetaSelfStyle.info : MetaSelfStyle.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                (day.willRain ? MetaSelfStyle.info : MetaSelfStyle.secondary).opacity(day.willRain ? 0.12 : 0.08),
                in: Capsule()
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct InboxCard: View {
    @Environment(AppSession.self) private var session
    @State private var image: CGImage?
    let item: InboxItem
    let preview: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.text)
                .font(.body)
                .lineLimit(preview ? 5 : nil)
                .foregroundStyle(MetaSelfStyle.ink)
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: preview ? 180 : nil)
            }
            Label(item.attribution.map { "\(item.kind.title) · \($0)" } ?? item.kind.title, systemImage: item.kind.symbol)
                .font(.footnote)
                .foregroundStyle(MetaSelfStyle.secondary)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(MetaSelfStyle.surface, in: HomeStyle.card)
        .overlay { HomeStyle.card.strokeBorder(MetaSelfStyle.border).allowsHitTesting(false) }
        .contentShape(HomeStyle.card)
        .task(id: session.isNetworkAvailable) {
            guard image == nil, let idea = item.idea, idea.hasImage,
                  let file = try? await session.authorized({ api, token in
                      try await api.ideaImageFile(idea, accessToken: token)
                  }) else { return }
            image = await PhotoSource.file(file).thumbnail(maxPixels: preview ? 700 : 1600)
        }
    }
}
