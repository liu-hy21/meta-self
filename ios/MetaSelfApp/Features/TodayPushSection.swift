import MetaSelfCore
import SwiftUI

// MARK: - Today Sub-Tabs (Traditional Algorithm vs ChatGPT Dots)

enum TodayEngineTab: String, CaseIterable, Hashable, Identifiable {
    case algorithm
    case dots

    var id: String { rawValue }

    var title: String {
        switch self {
        case .algorithm: "今日推荐"
        case .dots: "Dots 洞察"
        }
    }

    var symbol: String {
        switch self {
        case .algorithm: "slider.horizontal.3"
        case .dots: "sparkles"
        }
    }

    var dotColor: Color {
        switch self {
        case .algorithm: MetaSelfStyle.amber
        case .dots: MetaSelfStyle.violet
        }
    }
}

// MARK: - Deterministic Traditional Recommendation Engine (Zero AI)

enum TodayAlgorithmDestination {
    case chores
    case chongqingEvents
    case shoppingList
    case dailyLogSheet
    case finance
}

struct TodayAlgorithmItem: Identifiable {
    let id: String
    let title: String
    let body: String
    let badge: String?
    let targetCard: PrivacyCard
    let symbol: String
    let destination: TodayAlgorithmDestination
    let dismissible: Bool
}

enum TodayAlgorithmEngine {
    static let monthlyMcpRuleID = "rule-monthly-mcp-expense"
    static let dailyLogRuleID = "rule-work-daily-log"
    static let choresRuleID = "rule-likely-chore"
    static let shoppingRuleID = "rule-shopping-list"
    static let eventsRuleID = "rule-chongqing-events-15d"

    static func evaluate(
        now: Date = Date(),
        calendar: Calendar = .current,
        chores: FamilyChoreWorkspace?,
        events: [CityEvent],
        familyWorld: FamilyWorld?,
        hasTodayDailyLog: Bool,
        dismissedToday: Set<String>,
        isCardVisible: (PrivacyCard) -> Bool
    ) -> [TodayAlgorithmItem] {
        var items: [TodayAlgorithmItem] = []

        // 1. 每月 1 日提醒用 MCP 提交消费清单
        if isCardVisible(.finance),
           !dismissedToday.contains(monthlyMcpRuleID),
           calendar.component(.day, from: now) == 1 {
            items.append(TodayAlgorithmItem(
                id: monthlyMcpRuleID,
                title: "提交上月消费清单",
                body: "今天是每月 1 日，请通过 MCP 提交消费清单并同步账本",
                badge: "每月 1 日",
                targetCard: .finance,
                symbol: "doc.badge.arrow.up",
                destination: .finance,
                dismissible: true
            ))
        }

        // 2. 日报未填写入口（填写后自动消失）
        if isCardVisible(.work),
           !hasTodayDailyLog {
            items.append(TodayAlgorithmItem(
                id: dailyLogRuleID,
                title: "今日日报未填写",
                body: "点击直接记录今日工作内容，保存后此入口自动消失",
                badge: "待填写",
                targetCard: .work,
                symbol: "square.and.pencil",
                destination: .dailyLogSheet,
                dismissible: false
            ))
        }

        // 3. 非常有可能需要去完成的家务
        if isCardVisible(.chores),
           !dismissedToday.contains(choresRuleID),
           let choreItem = pickLikelyChore(workspace: chores, now: now, calendar: calendar) {
            items.append(choreItem)
        }

        // 4. 补货清单提醒
        if isCardVisible(.kitchen),
           !dismissedToday.contains(shoppingRuleID),
           let shoppingItem = pickShoppingReminder(world: familyWorld) {
            items.append(shoppingItem)
        }

        // 5. 近 15 天可能去参加的重庆活动
        if isCardVisible(.places),
           !dismissedToday.contains(eventsRuleID),
           let eventItem = pickUpcomingChongqingEvent(events: events, now: now, calendar: calendar) {
            items.append(eventItem)
        }

        return items
    }

    private static func pickLikelyChore(
        workspace: FamilyChoreWorkspace?,
        now: Date,
        calendar: Calendar
    ) -> TodayAlgorithmItem? {
        guard let workspace, !workspace.items.isEmpty else { return nil }
        let weekday = calendar.component(.weekday, from: now) // 1 = Sun, 7 = Sat
        let dayOfMonth = calendar.component(.day, from: now)
        let daysLeftInWeek = max(0, min(7, calendar.dateComponents([.day], from: now, to: workspace.weekEndsAt).day ?? 0))

        // Primary: uncompleted WEEKLY chores ranked by overdue duration + end-of-week urgency
        let weeklyPending = workspace.items.filter { $0.cadence == .weekly && !$0.completedThisWeek }
        if !weeklyPending.isEmpty {
            let weekendBoost: Int = switch weekday {
            case 1, 7: 10
            case 6: 6
            case 5: 3
            default: 0
            }

            let ranked = weeklyPending.sorted { lhs, rhs in
                choreUrgencyScore(lhs, now: now, calendar: calendar, boost: weekendBoost)
                    > choreUrgencyScore(rhs, now: now, calendar: calendar, boost: weekendBoost)
            }
            guard let top = ranked.first else { return nil }
            let summary = firstLine(of: top.text)
            let othersCount = weeklyPending.count - 1

            var details: [String] = []
            if let lastDone = top.completedAt {
                let days = max(1, calendar.dateComponents([.day], from: lastDone, to: now).day ?? 1)
                details.append("距上次 \(days) 天")
            } else {
                details.append("本周尚未勾选")
            }
            if daysLeftInWeek <= 2 {
                details.append("本周仅剩 \(max(1, daysLeftInWeek)) 天")
            }
            if othersCount > 0 {
                details.append("另有 \(othersCount) 项本周待办")
            }

            return TodayAlgorithmItem(
                id: choresRuleID,
                title: summary,
                body: details.joined(separator: " · "),
                badge: "高概率家务",
                targetCard: .chores,
                symbol: "checklist",
                destination: .chores,
                dismissible: true
            )
        }

        // Secondary: when weekly chores are clear, surface overdue MONTHLY chore near month start/end
        if dayOfMonth <= 5 || dayOfMonth >= 25 {
            let monthlyCandidates = workspace.items.filter { chore in
                guard chore.cadence == .monthly else { return false }
                guard let lastDone = chore.completedAt else { return true }
                let days = calendar.dateComponents([.day], from: lastDone, to: now).day ?? 0
                return days >= 25
            }.sorted { lhs, rhs in
                (lhs.completedAt ?? .distantPast) < (rhs.completedAt ?? .distantPast)
            }

            if let top = monthlyCandidates.first {
                let summary = firstLine(of: top.text)
                let others = monthlyCandidates.count - 1
                let detail = others > 0 ? "每月例行 · 另有 \(others) 项本月待安排" : "每月例行 · 建议近期安排"
                return TodayAlgorithmItem(
                    id: choresRuleID,
                    title: summary,
                    body: detail,
                    badge: "月度家务",
                    targetCard: .chores,
                    symbol: "checklist",
                    destination: .chores,
                    dismissible: true
                )
            }
        }

        return nil
    }

    private static func choreUrgencyScore(_ chore: FamilyChore, now: Date, calendar: Calendar, boost: Int) -> Int {
        let overdue: Int
        if let lastDone = chore.completedAt {
            let days = max(0, calendar.dateComponents([.day], from: lastDone, to: now).day ?? 0)
            overdue = min(18, days)
        } else {
            overdue = 20
        }
        return overdue + boost
    }

    private static func pickShoppingReminder(world: FamilyWorld?) -> TodayAlgorithmItem? {
        guard let world else { return nil }
        let pending = world.shopping.filter { $0.completedAt == nil }
        guard !pending.isEmpty else { return nil }

        let preview = pending.prefix(3).map(\.name).joined(separator: "、")
        let body = pending.count > 3 ? "\(preview) 等 \(pending.count) 项待购买" : preview

        return TodayAlgorithmItem(
            id: shoppingRuleID,
            title: "补货清单 · 待买 \(pending.count) 项",
            body: body,
            badge: "补货",
            targetCard: .kitchen,
            symbol: "cart",
            destination: .shoppingList,
            dismissible: true
        )
    }

    private static func pickUpcomingChongqingEvent(
        events: [CityEvent],
        now: Date,
        calendar: Calendar
    ) -> TodayAlgorithmItem? {
        let horizon = now.addingTimeInterval(15 * 24 * 3600)
        let candidates = events.filter { event in
            !event.isEnded && event.status != "cancelled" && event.startTime <= horizon
        }
        guard !candidates.isEmpty else { return nil }

        let coreDistricts: Set<String> = ["渝中区", "江北区", "南岸区", "渝北区"]

        func score(_ event: CityEvent) -> Int {
            var s = 0
            if event.isFavorite { s += 100 }
            let hoursAway = event.startTime.timeIntervalSince(now) / 3600
            if hoursAway <= 48 { s += 28 }
            else if hoursAway <= 7 * 24 { s += 16 }
            else { s += 6 }

            let wd = calendar.component(.weekday, from: event.startTime)
            let hr = calendar.component(.hour, from: event.startTime)
            if wd == 1 || wd == 7 || (wd == 6 && hr >= 18) { s += 22 }

            if event.priceType == "free" {
                s += 12
            } else if let minPrice = event.priceMin, minPrice <= 100 {
                s += 8
            }

            if coreDistricts.contains(event.district) { s += 6 }
            return s
        }

        let ranked = candidates.sorted { lhs, rhs in
            let lScore = score(lhs)
            let rScore = score(rhs)
            if lScore != rScore { return lScore > rScore }
            return lhs.startTime < rhs.startTime
        }
        guard let top = ranked.first else { return nil }

        let dateText = formatShortDate(top.startTime, calendar: calendar)
        var parts = [dateText, top.district, top.formattedPrice]
        if candidates.count > 1 {
            parts.append("近15天共 \(candidates.count) 场")
        }

        return TodayAlgorithmItem(
            id: eventsRuleID,
            title: top.title,
            body: parts.joined(separator: " · "),
            badge: top.isFavorite ? "已收藏活动" : "近15天活动",
            targetCard: .places,
            symbol: "calendar",
            destination: .chongqingEvents,
            dismissible: true
        )
    }

    private static func firstLine(of text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? trimmed
        return first.isEmpty ? "待完成家务" : first
    }

    private static func formatShortDate(_ date: Date, calendar: Calendar) -> String {
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let wd = calendar.component(.weekday, from: date)
        let weekLabel = ["", "周日", "周一", "周二", "周三", "周四", "周五", "周六"][max(0, min(7, wd))]
        return "\(month)月\(day)日 \(weekLabel)"
    }
}

// MARK: - Shared Daily Dismiss Storage

enum TodayDismissStore {
    private static var todayKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    private static var storageKey: String {
        "metaself.today.dismissed.\(todayKey)"
    }

    static func load() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: storageKey) ?? [])
    }

    static func save(_ set: Set<String>) {
        UserDefaults.standard.set(Array(set), forKey: storageKey)
    }
}

// MARK: - Engine 1 View: Traditional Deterministic Recommendations

@MainActor
struct TodayAlgorithmSection: View {
    @Environment(AppSession.self) private var session
    let scope: String
    let refreshToken: Int

    @State private var choresWorkspace: FamilyChoreWorkspace?
    @State private var familyWorld: FamilyWorld?
    @State private var upcomingEvents: [CityEvent] = []
    @State private var dismissedToday: Set<String> = TodayDismissStore.load()
    @State private var showingDailyLogSheet = false

    private var dailyLogStore: WorkDailyLogStore {
        WorkDailyLogStore.shared(for: scope)
    }

    private var items: [TodayAlgorithmItem] {
        TodayAlgorithmEngine.evaluate(
            chores: choresWorkspace,
            events: upcomingEvents,
            familyWorld: familyWorld,
            hasTodayDailyLog: dailyLogStore.todayLog() != nil,
            dismissedToday: dismissedToday,
            isCardVisible: { session.isCardVisible($0) }
        )
    }

    private struct LoadKey: Equatable {
        let dataRevision: Int
        let refreshToken: Int
    }

    var body: some View {
        let cards = items
        Group {
            if !cards.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("今日提醒")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .padding(.horizontal, 4)

                    ForEach(cards) { item in
                        algorithmCard(item)
                    }
                }
                .padding(.horizontal, HomeStyle.gutter)
            }
        }
        .sheet(isPresented: $showingDailyLogSheet) {
            WorkDailyLogFormSheet(store: dailyLogStore, existing: dailyLogStore.todayLog())
        }
        .onAppear {
            dismissedToday = TodayDismissStore.load()
            Task { await loadSources() }
        }
        .task(id: LoadKey(dataRevision: session.dataRevision, refreshToken: refreshToken)) {
            await loadSources()
        }
    }

    private func dismiss(_ id: String) {
        dismissedToday.insert(id)
        TodayDismissStore.save(dismissedToday)
    }

    @ViewBuilder
    private func algorithmCard(_ item: TodayAlgorithmItem) -> some View {
        HStack(spacing: 12) {
            if item.destination == .dailyLogSheet {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showingDailyLogSheet = true
                } label: {
                    cardContent(item)
                }
                .buttonStyle(.plain)
            } else {
                NavigationLink {
                    destinationView(for: item.destination)
                        .toolbar(.visible, for: .navigationBar)
                } label: {
                    cardContent(item)
                }
                .buttonStyle(.plain)
            }

            if item.dismissible {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    dismiss(item.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("今日忽略")
            } else {
                TactileChevronBadge()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .tactileSurface(
            MetaSelfStyle.surface,
            radius: HomeStyle.rowRadius
        )
        .accessibilityIdentifier("today-algo-\(item.id)")
    }

    private func cardContent(_ item: TodayAlgorithmItem) -> some View {
        HStack(spacing: 12) {
            HomeGlowIcon(
                symbol: item.symbol,
                tint: item.targetCard.accentColor,
                size: 18
            )
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .lineLimit(1)
                    if let badge = item.badge {
                        Text(badge)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(item.targetCard.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(item.targetCard.accentColor.opacity(0.13), in: Capsule())
                    }
                }
                Text(item.body)
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func destinationView(for destination: TodayAlgorithmDestination) -> some View {
        switch destination {
        case .chores:
            ChoresWorkspaceScreen()
        case .chongqingEvents:
            PlaySavedPlacesScreen(initialTopTab: .events)
        case .shoppingList:
            FamilyLazyScreen()
        case .dailyLogSheet:
            WorkWorkspaceScreen()
        case .finance:
            FinanceScreen()
        }
    }

    private func loadSources() async {
        async let choresTask: FamilyChoreWorkspace? = try? await session.authorized { api, token in
            try await api.familyChores(accessToken: token)
        }
        async let worldTask: FamilyWorld? = try? await session.authorized { api, token in
            try await api.familyWorld(accessToken: token)
        }
        async let eventsTask: [CityEvent] = (try? await session.authorized { api, token in
            try await api.playEvents(accessToken: token)
        }) ?? []

        let (chores, world, events) = await (choresTask, worldTask, eventsTask)
        choresWorkspace = chores
        familyWorld = world
        upcomingEvents = events
    }
}

// MARK: - Engine 2 View: ChatGPT Dots Proactive Pulses (MCP)

@MainActor
struct TodayDotsSection: View {
    @Environment(AppSession.self) private var session
    let scope: String
    let pulses: [TodayPulseCard]
    let loading: Bool
    let onRefresh: () -> Void
    let onFeedback: (String, String) -> Void

    private var visiblePulses: [TodayPulseCard] {
        let filtered = pulses.filter { pulse in
            let target = pulse.targetCard.flatMap(PrivacyCard.init(rawValue:)) ?? .work
            return session.isCardVisible(target)
        }
        return Array(filtered.prefix(3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if loading && visiblePulses.isEmpty {
                VStack(spacing: 12) {
                    ProgressView("正在同步 Dots 洞察")
                }
                .frame(maxWidth: .infinity, minHeight: 220)
            } else if visiblePulses.isEmpty {
                emptyState
            } else {
                HStack {
                    Text("来自后台常驻 Agent 的跨模块判断（最多 3 条）")
                        .font(.footnote)
                        .foregroundStyle(MetaSelfStyle.secondary)
                    Spacer()
                }
                .padding(.horizontal, 4)

                ForEach(visiblePulses) { pulse in
                    pulseCard(pulse)
                }
            }
        }
        .padding(.horizontal, HomeStyle.gutter)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            HomeGlowIcon(symbol: "sparkles", tint: MetaSelfStyle.violet, size: 22)
            Text("暂无需要打断你的 Dots 洞察")
                .font(.headline)
                .foregroundStyle(MetaSelfStyle.ink)
            Text("常驻 Agent 会在后台通过 MCP 静默关注跨模块变化；只有在出现足以改变今天决定的事时，才会推送到这里。")
                .font(.subheadline)
                .foregroundStyle(MetaSelfStyle.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onRefresh()
            } label: {
                Label("检查新洞察", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .padding(.horizontal, 18)
                    .frame(height: 40)
                    .tactileRecessed(radius: 14)
            }
            .buttonStyle(MetaSelfHomePressStyle())
            .padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.canvasRadius, ambientGlow: MetaSelfStyle.violet)
        .accessibilityIdentifier("today-dots-empty")
    }

    private func pulseCard(_ pulse: TodayPulseCard) -> some View {
        let target = pulse.targetCard.flatMap(PrivacyCard.init(rawValue:)) ?? .work
        return HStack(spacing: 12) {
            NavigationLink {
                target.destinationView(scope: scope)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                HStack(spacing: 12) {
                    HomeGlowIcon(
                        symbol: "sparkles",
                        tint: target.accentColor,
                        size: 18
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(pulse.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.ink)
                                .lineLimit(2)
                        }
                        Text(pulse.body)
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                        Text("关联 · \(target.title)")
                            .font(.caption2)
                            .foregroundStyle(MetaSelfStyle.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 4) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onFeedback(pulse.id, "useful")
                } label: {
                    Image(systemName: "hand.thumbsup")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.mint)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("标记有用")

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onFeedback(pulse.id, "dismissed")
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("忽略")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .tactileSurface(
            MetaSelfStyle.surface,
            radius: HomeStyle.rowRadius,
            ambientGlow: MetaSelfStyle.violet
        )
        .accessibilityIdentifier("today-dots-\(pulse.id)")
    }
}
