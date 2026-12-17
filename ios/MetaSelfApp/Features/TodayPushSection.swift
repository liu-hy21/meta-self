import MetaSelfCore
import SwiftUI

// MARK: - Unified Push Item (Engine 1: Non-Linear MCP Pulse + Engine 2: Deterministic Local Rules)

private struct TodayPushCardItem: Identifiable {
    enum Source {
        case agentPulse(TodayPulseCard)
        case localRule(id: String)
    }

    let id: String
    let title: String
    let body: String
    let targetCard: PrivacyCard
    let isAgentPulse: Bool
    let source: Source
}

@MainActor
struct TodayPushSection: View {
    @Environment(AppSession.self) private var session
    let scope: String

    @State private var remotePulses: [TodayPulseCard] = []
    @State private var upcomingEvents: [CityEvent] = []
    @State private var dismissedToday: Set<String> = TodayPushSection.loadDismissedToday()

    private static var todayKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    private static var dismissedStorageKey: String {
        "metaself.today.dismissed.\(todayKey)"
    }

    private static func loadDismissedToday() -> Set<String> {
        let arr = UserDefaults.standard.stringArray(forKey: dismissedStorageKey) ?? []
        return Set(arr)
    }

    private func dismissLocally(_ id: String) {
        dismissedToday.insert(id)
        UserDefaults.standard.set(Array(dismissedToday), forKey: Self.dismissedStorageKey)
    }

    /// Strict Attention Budget: at most 3 cards surfaced on Today screen.
    private var visiblePushCards: [TodayPushCardItem] {
        var result: [TodayPushCardItem] = []

        // 1. Non-linear AI Agent Pulses (Highest priority)
        for pulse in remotePulses where !dismissedToday.contains(pulse.id) {
            let target = pulse.targetCard.flatMap(PrivacyCard.init(rawValue:)) ?? .work
            guard session.isCardVisible(target) else { continue }
            result.append(TodayPushCardItem(
                id: pulse.id,
                title: pulse.title,
                body: pulse.body,
                targetCard: target,
                isAgentPulse: true,
                source: .agentPulse(pulse)
            ))
        }

        // 2. Deterministic Local Rules (Zero AI, 100% offline-instant)
        let now = Date()
        let cal = Calendar.current
        let weekday = cal.component(.weekday, from: now) // 1 = Sun, 7 = Sat
        let hour = cal.component(.hour, from: now)
        let isWorkday = (2...6).contains(weekday)
        let isWeekendWindow = weekday == 5 || weekday == 6 || weekday == 7 || weekday == 1

        // Rule A: Workday evening daily log missing
        if session.isCardVisible(.work),
           isWorkday,
           hour >= 17,
           !dismissedToday.contains("rule-work-daily-log"),
           WorkDailyLogStore.shared(for: scope).todayLog() == nil {
            result.append(TodayPushCardItem(
                id: "rule-work-daily-log",
                title: "今日日报",
                body: "尚未记录今日工作内容",
                targetCard: .work,
                isAgentPulse: false,
                source: .localRule(id: "rule-work-daily-log")
            ))
        }

        // Rule B: Favorited event starting within 48h or Thu–Sun upcoming Chongqing events
        if session.isCardVisible(.places),
           !dismissedToday.contains("rule-city-events") {
            let in48h = now.addingTimeInterval(48 * 3600)
            let active = upcomingEvents.filter { !$0.isEnded }
            if let favSoon = active.first(where: { $0.isFavorite && $0.startTime <= in48h }) {
                result.append(TodayPushCardItem(
                    id: "rule-city-events",
                    title: favSoon.title,
                    body: "\(favSoon.district) · \(favSoon.venue)",
                    targetCard: .places,
                    isAgentPulse: false,
                    source: .localRule(id: "rule-city-events")
                ))
            } else if isWeekendWindow, let nextEvent = active.first {
                result.append(TodayPushCardItem(
                    id: "rule-city-events",
                    title: nextEvent.title,
                    body: "\(nextEvent.district) · \(nextEvent.formattedPrice)",
                    targetCard: .places,
                    isAgentPulse: false,
                    source: .localRule(id: "rule-city-events")
                ))
            }
        }

        // Rule C: Showcase 85/15 ratio warning OR weekend experience inspiration
        if session.isCardVisible(.workflow),
           !dismissedToday.contains("rule-showcase") {
            let showcase = ShowcaseStore.shared(for: scope)
            if !showcase.isRatioHealthy {
                result.append(TodayPushCardItem(
                    id: "rule-showcase",
                    title: "展示面配比提醒",
                    body: "出镜占比 \(showcase.portraitRatioPercent)%，建议补发空镜",
                    targetCard: .workflow,
                    isAgentPulse: false,
                    source: .localRule(id: "rule-showcase")
                ))
            } else if (weekday == 7 || weekday == 1),
                      let nextExp = showcase.workspace.experiences.first(where: { !$0.isCompleted }) {
                result.append(TodayPushCardItem(
                    id: "rule-showcase",
                    title: nextExp.title,
                    body: "\(nextExp.category.title) · \(nextExp.location)",
                    targetCard: .workflow,
                    isAgentPulse: false,
                    source: .localRule(id: "rule-showcase")
                ))
            }
        }

        return Array(result.prefix(3))
    }

    var body: some View {
        let cards = visiblePushCards
        Group {
            if !cards.isEmpty {
                VStack(spacing: 10) {
                    ForEach(cards) { item in
                        pushCard(item)
                    }
                }
                .padding(.horizontal, HomeStyle.gutter)
            }
        }
        .task(id: session.dataRevision) {
            await loadSources()
        }
    }

    private func pushCard(_ item: TodayPushCardItem) -> some View {
        HStack(spacing: 12) {
            NavigationLink {
                item.targetCard.destinationView(scope: scope)
            } label: {
                HStack(spacing: 12) {
                    HomeGlowIcon(
                        symbol: item.isAgentPulse ? "sparkles" : item.targetCard.symbol,
                        tint: item.targetCard.accentColor,
                        size: 18
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .lineLimit(1)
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
            .buttonStyle(.plain)

            if item.isAgentPulse {
                HStack(spacing: 4) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        dismissLocally(item.id)
                        Task { await sendPulseFeedback(id: item.id, status: "useful") }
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
                        dismissLocally(item.id)
                        Task { await sendPulseFeedback(id: item.id, status: "dismissed") }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("忽略")
                }
            } else {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    dismissLocally(item.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("今日忽略")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .tactileSurface(
            MetaSelfStyle.surface,
            radius: HomeStyle.rowRadius,
            ambientGlow: item.isAgentPulse ? MetaSelfStyle.violet : nil
        )
        .accessibilityIdentifier("today-push-\(item.id)")
    }

    private func loadSources() async {
        async let pulsesTask: [TodayPulseCard] = (try? await session.authorized { api, token in
            try await api.todayPulses(accessToken: token)
        }) ?? []
        async let eventsTask: [CityEvent] = (try? await session.authorized { api, token in
            try await api.playEvents(accessToken: token)
        }) ?? []
        let (pulses, events) = await (pulsesTask, eventsTask)
        remotePulses = pulses
        upcomingEvents = events
    }

    private func sendPulseFeedback(id: String, status: String) async {
        remotePulses.removeAll { $0.id == id }
        _ = try? await session.authorized { api, token in
            try await api.sendTodayPulseFeedback(id: id, status: status, accessToken: token)
        }
    }
}
