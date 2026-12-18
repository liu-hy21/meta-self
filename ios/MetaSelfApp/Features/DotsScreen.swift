import MetaSelfCore
import SwiftUI

enum DotControlRoute: Identifiable, Hashable {
    case overview
    case customize
    case activity
    case approvals
    case memory
    case skills
    case rules

    var id: Self { self }
}

// MARK: - Main Persistent Dots Thread Screen (1:1 ChatGPT Dots iOS Style)

@MainActor
struct DotsScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.colorScheme) private var colorScheme
    let scope: String

    @State private var draft = ""
    @State private var visibleLimit = 20
    @State private var activeSheet: DotControlRoute?
    @State private var showingSkillPicker = false
    @FocusState private var composerFocused: Bool

    private var store: DotsStore { DotsStore.shared(for: scope) }
    private var profile: DotProfile { store.workspace.profile }
    private var accent: Color { DotAppearanceCatalog.accent(for: profile.color) }

    private var chatBlue: Color { Color(red: 0.0, green: 0.59, blue: 1.0) }
    private var canvasBg: Color { colorScheme == .dark ? .black : .white }
    private var assistantBubbleBg: Color {
        colorScheme == .dark ? Color(red: 0.15, green: 0.15, blue: 0.16) : Color(red: 0.95, green: 0.95, blue: 0.955)
    }

    private var visiblePulses: [TodayPulseCard] {
        store.workspace.pulses.filter { pulse in
            let target = pulse.targetCard.flatMap(PrivacyCard.init(rawValue:)) ?? .work
            return session.isCardVisible(target)
        }
    }

    private var allMessages: [DotMessage] { store.workspace.messages }
    private var hiddenMessageCount: Int { max(0, allMessages.count - visibleLimit) }
    private var displayedMessages: [DotMessage] { Array(allMessages.suffix(visibleLimit)) }

    private var lastUserMessageId: String? {
        store.workspace.messages.last(where: { $0.role == "user" && $0.kind == "chat" })?.id
    }

    private var hasReplyAfterLastUser: Bool {
        guard let lastUserIdx = store.workspace.messages.lastIndex(where: { $0.role == "user" && $0.kind == "chat" }) else {
            return false
        }
        return lastUserIdx < store.workspace.messages.count - 1
    }

    var body: some View {
        ZStack(alignment: .top) {
            canvasBg.ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            Color.clear.frame(height: 86)

                            if !store.pendingApprovals.isEmpty {
                                pendingApprovalBanner
                                    .padding(.bottom, 4)
                            }

                            if let errorMessage = store.lastError, !errorMessage.isEmpty {
                                errorBanner(errorMessage)
                                    .padding(.bottom, 4)
                            }

                            if store.workspace.messages.isEmpty && visiblePulses.isEmpty {
                                emptyHero
                                    .padding(.top, 44)
                            } else {
                                ForEach(visiblePulses) { pulse in
                                    pulseCard(pulse)
                                }
                                if hiddenMessageCount > 0 {
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                            visibleLimit += 20
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "chevron.up")
                                                .font(.caption2.weight(.semibold))
                                            Text("展开更早的 \(hiddenMessageCount) 条")
                                                .font(.caption.weight(.medium))
                                        }
                                        .foregroundStyle(Color(UIColor.secondaryLabel))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(assistantBubbleBg, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.vertical, 4)
                                }
                                ForEach(Array(displayedMessages.enumerated()), id: \.element.id) { idx, msg in
                                    let prev = idx > 0 ? displayedMessages[idx - 1] : nil
                                    if shouldShowTimestamp(prev: prev, current: msg) {
                                        Text(formatTimestamp(msg.createdAt))
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(Color(UIColor.secondaryLabel))
                                            .padding(.vertical, 6)
                                    }
                                    messageRow(msg)
                                        .id(msg.id)
                                        .transition(
                                            .asymmetric(
                                                insertion: .move(edge: .bottom)
                                                    .combined(with: .scale(scale: 0.88, anchor: msg.role == "user" ? .bottomTrailing : .bottomLeading))
                                                    .combined(with: .opacity),
                                                removal: .opacity
                                            )
                                        )
                                }
                                if store.isSending {
                                    DotTypingBubble(bubbleBg: assistantBubbleBg)
                                        .id("dot-working")
                                        .transition(.scale(scale: 0.85, anchor: .bottomLeading).combined(with: .opacity))
                                }
                            }
                            Color.clear.frame(height: 16).id("dot-bottom")
                        }
                        .padding(.horizontal, 16)
                        .animation(.spring(response: 0.36, dampingFraction: 0.80), value: store.workspace.messages.count)
                        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: store.isSending)
                    }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .refreshable {
                        await store.sync(session: session)
                    }
                    .onChange(of: store.workspace.messages.count) { _, _ in
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) {
                            proxy.scrollTo("dot-bottom", anchor: .bottom)
                        }
                    }
                    .onChange(of: store.isSending) { _, sending in
                        if sending {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.84)) {
                                proxy.scrollTo("dot-bottom", anchor: .bottom)
                            }
                        }
                    }
                    .onAppear {
                        proxy.scrollTo("dot-bottom", anchor: .bottom)
                    }
                }

                floatingComposerBar
            }

            // Floating frosted progressive-blur header (iOS 26 iMessage / ChatGPT Dots style)
            floatingTopHeader
        }
        .foregroundStyle(MetaSelfStyle.ink)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await store.sync(session: session)
        }
        .sheet(item: $activeSheet) { route in
            DotControlSheet(store: store, initialRoute: route) { skill in
                activeSheet = nil
                Task { await store.runSkill(skill, session: session) }
            }
        }
        .sheet(isPresented: $showingSkillPicker) {
            NavigationStack {
                List {
                    ForEach(store.workspace.skills.filter(\.enabled)) { skill in
                        Button {
                            showingSkillPicker = false
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            Task { await store.runSkill(skill, session: session) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "bolt.fill")
                                    .foregroundStyle(chatBlue)
                                Text(skill.name)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(MetaSelfStyle.ink)
                                Spacer()
                                Image(systemName: "play.fill")
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                        .metaselfRowSurface()
                    }
                }
                .metaselfSurface()
                .navigationTitle("技能")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { showingSkillPicker = false }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("管理") {
                            showingSkillPicker = false
                            activeSheet = .skills
                        }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    // MARK: - Floating Centered Header

    private var floatingTopHeader: some View {
        ZStack(alignment: .top) {
            // Soft progressive fade behind avatar
            LinearGradient(
                colors: [
                    canvasBg.opacity(0.92),
                    canvasBg.opacity(0.68),
                    canvasBg.opacity(0.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 108)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                activeSheet = .overview
            } label: {
                VStack(spacing: -10) {
                    DotAvatarView(profile: profile, size: 54, showStatus: true, animateIdle: true)
                        .zIndex(1)
                    Text(profile.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(
                            Capsule()
                                .stroke(colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.08), lineWidth: 0.6)
                        )
                        .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.08), radius: 8, y: 3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
            .accessibilityIdentifier("dot-header-profile")
        }
        .frame(maxWidth: .infinity)
    }

    private func shouldShowTimestamp(prev: DotMessage?, current: DotMessage) -> Bool {
        guard let prev else { return true }
        return current.createdAt.timeIntervalSince(prev.createdAt) >= 15 * 60
    }

    private func formatTimestamp(_ date: Date) -> String {
        let cal = Calendar.current
        let tf = DateFormatter()
        tf.dateFormat = "HH:mm"
        if cal.isDateInToday(date) { return "今天 \(tf.string(from: date))" }
        if cal.isDateInYesterday(date) { return "昨天 \(tf.string(from: date))" }
        let df = DateFormatter()
        df.dateFormat = "M月d日 HH:mm"
        return df.string(from: date)
    }

    private var pendingApprovalBanner: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            activeSheet = .approvals
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(MetaSelfStyle.hardwareRed)
                    .frame(width: 8, height: 8)
                Text("\(store.pendingApprovals.count) 项待批准")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                Spacer()
                TactileChevronBadge()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.rowRadius, ambientGlow: MetaSelfStyle.hardwareRed, isElevated: false)
        }
        .buttonStyle(.plain)
    }

    private func errorBanner(_ message: String) -> some View {
        let isAuthError = message.contains("登录") || message.contains("401") || message.contains("失效")
        return HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(MetaSelfStyle.hardwareRed)
            Text(message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MetaSelfStyle.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if isAuthError {
                Button("重新登录") {
                    store.lastError = nil
                    Task { await session.signOut() }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(chatBlue, in: Capsule())
                .buttonStyle(.plain)
            }
            Button {
                store.lastError = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.rowRadius, ambientGlow: MetaSelfStyle.hardwareRed, isElevated: false)
    }

    // MARK: - Empty Hero

    private var emptyHero: some View {
        VStack(spacing: 22) {
            let skills = Array(store.workspace.skills.filter(\.enabled).prefix(4))
            if !skills.isEmpty {
                VStack(spacing: 10) {
                    ForEach(skills) { skill in
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            Task { await store.runSkill(skill, session: session) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "bolt.fill")
                                    .font(.subheadline)
                                    .foregroundStyle(chatBlue)
                                Text(skill.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.ink)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.muted)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .background(assistantBubbleBg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Stream Cards (iMessage / ChatGPT Dots Bubbles)

    @ViewBuilder
    private func messageRow(_ msg: DotMessage) -> some View {
        if msg.kind == "approval", let approval = store.approval(for: msg.approvalId) {
            inlineApprovalCard(approval, targetCard: msg.targetCard)
        } else if msg.kind == "activity" {
            HStack(spacing: 8) {
                Image(systemName: msg.content.contains("失败") ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(msg.content.contains("失败") ? MetaSelfStyle.hardwareRed : chatBlue)
                Text(msg.content)
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.ink)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(assistantBubbleBg, in: Capsule())
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if msg.role == "user" {
            VStack(alignment: .trailing, spacing: 3) {
                HStack {
                    Spacer(minLength: 56)
                    Text(msg.content)
                        .font(.system(size: 17))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(chatBlue, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
                }
                if msg.id == lastUserMessageId {
                    let receipt: String = {
                        if hasReplyAfterLastUser || (store.isSending && msg.pendingSync != true) { return "已读" }
                        if store.isSending { return "已送达" }
                        return msg.pendingSync == true ? "已送达" : "已读"
                    }()
                    Text(receipt)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color(UIColor.secondaryLabel))
                        .padding(.trailing, 4)
                }
            }
        } else {
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    if !msg.toolSteps.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(Array(Set(msg.toolSteps)).sorted(), id: \.self) { step in
                                    Text(step)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(chatBlue)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(chatBlue.opacity(0.12), in: Capsule())
                                }
                            }
                        }
                    }
                    DotMarkdownView(markdown: msg.content)
                        .fixedSize(horizontal: false, vertical: true)
                    if let raw = msg.targetCard, let card = PrivacyCard(rawValue: raw), session.isCardVisible(card) {
                        NavigationLink {
                            card.destinationView(scope: scope)
                                .toolbar(.visible, for: .navigationBar)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: card.symbol).font(.caption)
                                Text(card.title).font(.caption.weight(.semibold))
                                Image(systemName: "chevron.right").font(.caption2)
                            }
                            .foregroundStyle(chatBlue)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(chatBlue.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(assistantBubbleBg, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                Spacer(minLength: 48)
            }
        }
    }

    private func inlineApprovalCard(_ approval: DotApproval, targetCard: String?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(approvalStatusColor(approval.status))
                    .frame(width: 8, height: 8)
                Text(approval.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                Spacer()
                if approval.status != "pending" {
                    Text(approvalStatusLabel(approval.status))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(approvalStatusColor(approval.status))
                }
            }
            if !approval.summary.isEmpty {
                Text(approval.summary)
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }
            if approval.status == "pending" {
                HStack(spacing: 10) {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        Task { await store.decideApproval(approval, decision: "approve", session: session) }
                    } label: {
                        Text("批准")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(chatBlue, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        Task { await store.decideApproval(approval, decision: "reject", session: session) }
                    } label: {
                        Text("拒绝")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .background(colorScheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(0.06), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(15)
        .background(assistantBubbleBg, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.trailing, 32)
    }

    private func pulseCard(_ pulse: TodayPulseCard) -> some View {
        let target = pulse.targetCard.flatMap(PrivacyCard.init(rawValue:)) ?? .work
        return HStack(spacing: 12) {
            NavigationLink {
                target.destinationView(scope: scope)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                Text(pulse.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 4) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    store.feedbackPulse(pulse, status: "useful", session: session)
                } label: {
                    Image(systemName: "hand.thumbsup")
                        .font(.caption)
                        .foregroundStyle(chatBlue)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    store.feedbackPulse(pulse, status: "dismissed", session: session)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(assistantBubbleBg, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.trailing, 32)
    }

    // MARK: - Floating Glass Pill Composer

    private var floatingComposerBar: some View {
        let hasText = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let canSend = hasText && !store.isSending
        return HStack(alignment: .bottom, spacing: 8) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showingSkillPicker = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("运行技能")

            TextField("给 \(profile.name) 发消息", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .font(.system(size: 17))
                .tint(chatBlue)
                .focused($composerFocused)
                .padding(.vertical, 6)

            if hasText {
                Button {
                    let text = draft
                    draft = ""
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    Task { await store.sendMessage(text, session: session) }
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(chatBlue, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
                .accessibilityLabel("发送")
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.10), lineWidth: 0.7)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.06), radius: 10, y: 3)
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .animation(.spring(response: 0.25, dampingFraction: 0.78), value: hasText)
    }
}

private struct DotTypingBubble: View {
    let bubbleBg: Color
    private let emojis = ["💬", "🤖", "✨"]
    @State private var emojiIndex = 0
    @State private var phase = 0

    var body: some View {
        HStack {
            HStack(spacing: 10) {
                Text(emojis[emojiIndex])
                    .font(.system(size: 17))
                    .id(emojiIndex)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))

                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { idx in
                        Circle()
                            .fill(Color(UIColor.tertiaryLabel))
                            .frame(width: 7.5, height: 7.5)
                            .scaleEffect(phase == idx ? 1.25 : 0.85)
                            .opacity(phase == idx ? 1.0 : 0.45)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(bubbleBg, in: Capsule())
            Spacer()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(320))
                withAnimation(.easeInOut(duration: 0.26)) {
                    phase = (phase + 1) % 3
                }
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.8))
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    emojiIndex = (emojiIndex + 1) % emojis.count
                }
            }
        }
    }
}

private func approvalStatusColor(_ status: String) -> Color {
    switch status {
    case "pending": MetaSelfStyle.hardwareRed
    case "executed", "approved": MetaSelfStyle.mint
    case "failed": MetaSelfStyle.amber
    default: MetaSelfStyle.secondary
    }
}

private func approvalStatusLabel(_ status: String) -> String {
    switch status {
    case "pending": "待审批"
    case "approved": "已批准"
    case "executed": "已执行"
    case "rejected": "已拒绝"
    case "failed": "失败"
    default: status
    }
}

// MARK: - Dot Control Panel (6 Pillars Matching ChatGPT Dots)

@MainActor
private struct DotControlSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: DotsStore
    let initialRoute: DotControlRoute
    let onRunSkill: (DotSkill) -> Void

    @State private var path: [DotControlRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            overviewView
                .navigationDestination(for: DotControlRoute.self) { route in
                    switch route {
                    case .overview: overviewView
                    case .customize: DotCustomizeView(store: store)
                    case .activity: DotActivityListView(store: store)
                    case .approvals: DotApprovalsListView(store: store)
                    case .memory: DotMemoryListView(store: store)
                    case .skills: DotSkillsListView(store: store, onRunSkill: onRunSkill)
                    case .rules: DotRulesView(store: store)
                    }
                }
        }
        .onAppear {
            if initialRoute != .overview && path.isEmpty {
                path = [initialRoute]
            }
        }
    }

    private var overviewView: some View {
        let profile = store.workspace.profile
        return List {
            Section {
                VStack(spacing: 10) {
                    DotAvatarView(profile: profile, size: 78, showStatus: true)
                    Text(profile.name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(MetaSelfStyle.ink)
                    Text(profile.handle)
                        .font(.subheadline.monospaced())
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .listRowBackground(Color.clear)

            Section {
                controlRow(.customize, title: "形象定制", symbol: "paintbrush", tint: DotAppearanceCatalog.color(for: profile.color))
                controlRow(.activity, title: "动态", symbol: "clock.arrow.circlepath", tint: MetaSelfStyle.info, count: store.workspace.activities.count)
                controlRow(.approvals, title: "审批", symbol: "checkmark.shield", tint: MetaSelfStyle.hardwareRed, badge: store.pendingApprovals.count)
                controlRow(.memory, title: "记忆", symbol: "brain", tint: MetaSelfStyle.violet, count: store.workspace.memories.filter { !$0.archived }.count)
                controlRow(.skills, title: "技能", symbol: "bolt.fill", tint: MetaSelfStyle.amber, count: store.workspace.skills.count)
                controlRow(.rules, title: "指令与边界", symbol: "slider.horizontal.3", tint: MetaSelfStyle.mint)
            }
        }
        .metaselfSurface()
        .navigationTitle(profile.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("完成") { dismiss() }
            }
        }
    }

    private func controlRow(_ route: DotControlRoute, title: String, symbol: String, tint: Color, count: Int? = nil, badge: Int = 0) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(tint)
                    .frame(width: 24)
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.ink)
                Spacer()
                if badge > 0 {
                    Text("\(badge)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(MetaSelfStyle.hardwareRed, in: Capsule())
                } else if let count, count > 0 {
                    Text("\(count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
            }
        }
        .metaselfRowSurface()
    }
}

// MARK: - 1. Customize Avatar & Identity

@MainActor
private struct DotCustomizeView: View {
    @Environment(AppSession.self) private var session
    let store: DotsStore
    @State private var name = ""

    private var profile: DotProfile { store.workspace.profile }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    DotAvatarView(profile: profile, size: 112)
                    Text(profile.handle)
                        .font(.subheadline.monospaced())
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            .listRowBackground(Color.clear)

            Section("名称") {
                TextField("Dot", text: $name)
                    .onChange(of: name) { _, next in
                        let trimmed = next.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty, trimmed != profile.name else { return }
                        store.updateProfile({ $0.name = String(trimmed.prefix(40)) }, session: session)
                    }
            }
            .metaselfRowSurface()

            Section("外形") {
                chipRow(DotAppearanceCatalog.shapes.map { ($0.id, $0.label) }, selected: profile.shape) { id in
                    store.updateProfile({ $0.shape = id }, session: session)
                }
            }
            .metaselfRowSurface()

            Section("配色") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(DotAppearanceCatalog.colors, id: \.id) { item in
                            let selected = profile.color == item.id
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                store.updateProfile({ $0.color = item.id }, session: session)
                            } label: {
                                Circle()
                                    .fill(item.color)
                                    .frame(width: 34, height: 34)
                                    .overlay(
                                        Circle()
                                            .stroke(selected ? MetaSelfStyle.ink : MetaSelfStyle.border, lineWidth: selected ? 2.5 : 0.8)
                                            .padding(selected ? -3 : 0)
                                    )
                            }
                            .buttonStyle(.borderless)
                            .padding(.vertical, 6)
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }
            .metaselfRowSurface()

            Section("眼神") {
                chipRow(DotAppearanceCatalog.eyes.map { ($0.id, $0.label) }, selected: profile.eyes) { id in
                    store.updateProfile({ $0.eyes = id }, session: session)
                }
            }
            .metaselfRowSurface()

            Section("配饰") {
                chipRow(DotAppearanceCatalog.accessories.map { ($0.id, $0.label) }, selected: profile.accessory) { id in
                    store.updateProfile({ $0.accessory = id }, session: session)
                }
            }
            .metaselfRowSurface()
        }
        .metaselfSurface()
        .navigationTitle("形象定制")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { name = profile.name }
    }

    private func chipRow(_ options: [(String, String)], selected: String, onSelect: @escaping (String) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options, id: \.0) { id, label in
                    let isSelected = id == selected
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onSelect(id)
                    } label: {
                        Text(label)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSelected ? MetaSelfStyle.onAccent : MetaSelfStyle.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(isSelected ? MetaSelfStyle.accent : MetaSelfStyle.surfaceRecessed, in: Capsule())
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

// MARK: - 2. Activity Timeline

@MainActor
private struct DotActivityListView: View {
    let store: DotsStore

    var body: some View {
        List {
            if store.workspace.activities.isEmpty {
                ContentUnavailableView("暂无动态", systemImage: "clock.arrow.circlepath")
                    .listRowBackground(Color.clear)
            } else {
                ForEach(store.workspace.activities) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(item.status == "failed" ? MetaSelfStyle.hardwareRed : (item.status == "running" ? MetaSelfStyle.amber : MetaSelfStyle.mint))
                                .frame(width: 8, height: 8)
                            Text(item.title)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.ink)
                            Spacer()
                            Text(item.startedAt, style: .relative)
                                .font(.caption2)
                                .foregroundStyle(MetaSelfStyle.muted)
                        }
                        if !item.summary.isEmpty {
                            Text(item.summary)
                                .font(.subheadline)
                                .foregroundStyle(MetaSelfStyle.secondary)
                                .lineLimit(3)
                        }
                    }
                    .padding(.vertical, 4)
                    .metaselfRowSurface()
                }
            }
        }
        .metaselfSurface()
        .navigationTitle("动态")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 3. Approvals Queue

@MainActor
private struct DotApprovalsListView: View {
    @Environment(AppSession.self) private var session
    let store: DotsStore

    var body: some View {
        List {
            if store.workspace.approvals.isEmpty {
                ContentUnavailableView("暂无审批", systemImage: "checkmark.shield")
                    .listRowBackground(Color.clear)
            } else {
                ForEach(store.workspace.approvals) { item in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(item.title)
                                .font(.body.weight(.semibold))
                            Spacer()
                            Text(approvalStatusLabel(item.status))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(approvalStatusColor(item.status))
                        }
                        if !item.summary.isEmpty {
                            Text(item.summary)
                                .font(.subheadline)
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                        if item.status == "pending" {
                            HStack(spacing: 10) {
                                Button("批准") {
                                    Task { await store.decideApproval(item, decision: "approve", session: session) }
                                }
                                .buttonStyle(.borderedProminent)
                                Button("拒绝", role: .destructive) {
                                    Task { await store.decideApproval(item, decision: "reject", session: session) }
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    .metaselfRowSurface()
                }
            }
        }
        .metaselfSurface()
        .navigationTitle("审批")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 4. Memory Notes

@MainActor
private struct DotMemoryListView: View {
    @Environment(AppSession.self) private var session
    let store: DotsStore
    @State private var showArchived = false
    @State private var showAdd = false
    @State private var newContent = ""
    @State private var newCategory = "preference"

    private var items: [DotMemory] {
        store.workspace.memories.filter { $0.archived == showArchived }
    }

    var body: some View {
        List {
            if items.isEmpty {
                ContentUnavailableView(showArchived ? "暂无归档" : "暂无记忆", systemImage: "brain")
                    .listRowBackground(Color.clear)
            } else {
                ForEach(items) { mem in
                    HStack(alignment: .top, spacing: 10) {
                        if mem.pinned {
                            Image(systemName: "pin.fill")
                                .font(.caption)
                                .foregroundStyle(MetaSelfStyle.amber)
                                .padding(.top, 4)
                        }
                        Text(mem.content)
                            .font(.body)
                            .foregroundStyle(MetaSelfStyle.ink)
                    }
                    .padding(.vertical, 4)
                    .swipeActions(edge: .trailing) {
                        Button(mem.archived ? "恢复" : "归档") {
                            store.updateMemory(mem, archived: !mem.archived, session: session)
                        }
                        .tint(MetaSelfStyle.secondary)
                    }
                    .swipeActions(edge: .leading) {
                        Button(mem.pinned ? "取消置顶" : "置顶") {
                            store.updateMemory(mem, pinned: !mem.pinned, session: session)
                        }
                        .tint(MetaSelfStyle.amber)
                    }
                    .metaselfRowSurface()
                }
            }
        }
        .metaselfSurface()
        .navigationTitle("记忆")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(showArchived ? "有效" : "归档") { showArchived.toggle() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    Picker("类型", selection: $newCategory) {
                        Text("偏好").tag("preference")
                        Text("进行中").tag("ongoing")
                        Text("事实").tag("fact")
                    }
                    TextField("输入需要记住的内容", text: $newContent, axis: .vertical)
                        .lineLimit(3...8)
                }
                .metaselfSurface()
                .navigationTitle("新增记忆")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") {
                            store.addMemory(content: newContent, category: newCategory, session: session)
                            newContent = ""
                            showAdd = false
                        }
                        .disabled(newContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }
}

// MARK: - 5. Reusable Skills

@MainActor
private struct DotSkillsListView: View {
    @Environment(AppSession.self) private var session
    let store: DotsStore
    let onRunSkill: (DotSkill) -> Void

    @State private var showAdd = false
    @State private var newName = ""
    @State private var newPrompt = ""
    @State private var newSchedule = "manual"

    var body: some View {
        let scheduler = DotQuoteNotificationScheduler.shared
        List {
            Section("名言闪念 · iOS 通知") {
                Toggle("不定时推送名言", isOn: Binding(
                    get: { scheduler.isEnabled },
                    set: { on in
                        Task { await scheduler.setEnabled(on, scope: store.scope, session: session) }
                    }
                ))
                if scheduler.isEnabled {
                    Stepper("每天 \(scheduler.dailyCount) 条", value: Binding(
                        get: { scheduler.dailyCount },
                        set: { count in
                            Task { await scheduler.setDailyCount(count, scope: store.scope, session: session) }
                        }
                    ), in: 1...2)
                }
                Button("5 秒后试推一条") {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    Task { await scheduler.sendTestQuoteNow(scope: store.scope, session: session) }
                }
                .foregroundStyle(MetaSelfStyle.accent)
                if let msg = scheduler.statusMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
            }
            .metaselfRowSurface()

            Section("技能列表") {
            ForEach(store.workspace.skills) { skill in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(skill.name)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                        Text(scheduleLabel(skill.schedule))
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    Spacer()
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onRunSkill(skill)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.onAccent)
                            .frame(width: 30, height: 30)
                            .background(MetaSelfStyle.accent, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!skill.enabled)

                    Toggle("", isOn: Binding(
                        get: { skill.enabled },
                        set: { store.toggleSkill(skill, enabled: $0, session: session) }
                    ))
                    .labelsHidden()
                }
                .padding(.vertical, 4)
                .metaselfRowSurface()
            }
            }
        }
        .metaselfSurface()
        .navigationTitle("技能")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            DotQuoteNotificationScheduler.shared.loadPreferences(scope: store.scope)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    TextField("技能名称", text: $newName)
                    Picker("周期", selection: $newSchedule) {
                        Text("手动").tag("manual")
                        Text("每日").tag("daily")
                        Text("每周").tag("weekly")
                        Text("每月").tag("monthly")
                    }
                    TextField("执行步骤与要求", text: $newPrompt, axis: .vertical)
                        .lineLimit(4...10)
                }
                .metaselfSurface()
                .navigationTitle("新增技能")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") {
                            store.addSkill(name: newName, prompt: newPrompt, schedule: newSchedule, session: session)
                            newName = ""
                            newPrompt = ""
                            showAdd = false
                        }
                        .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || newPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }

    private func scheduleLabel(_ s: String) -> String {
        switch s {
        case "daily": "每日"
        case "weekly": "每周"
        case "monthly": "每月"
        default: "手动"
        }
    }
}

// MARK: - 6. Instructions & Rules

@MainActor
private struct DotRulesView: View {
    @Environment(AppSession.self) private var session
    let store: DotsStore
    @State private var instructions = ""

    private var profile: DotProfile { store.workspace.profile }
    private let domains: [(String, String)] = [
        ("family", "家庭"),
        ("play", "玩转"),
        ("personal", "个人"),
        ("finance", "财商"),
        ("work", "工作"),
    ]

    var body: some View {
        Form {
            Section("自定义指令") {
                TextField("定义沟通风格与偏好...", text: $instructions, axis: .vertical)
                    .lineLimit(3...8)
                    .onChange(of: instructions) { _, next in
                        guard next != profile.instructions else { return }
                        store.updateProfile({ $0.instructions = next }, session: session)
                    }
            }
            .metaselfRowSurface()

            Section("写入审批策略") {
                Picker("策略", selection: Binding(
                    get: { profile.writePolicy },
                    set: { policy in store.updateProfile({ $0.writePolicy = policy }, session: session) }
                )) {
                    Text("每次写入需审批").tag("ask_every_write")
                    Text("仅高风险需审批").tag("high_risk_only")
                }
                .pickerStyle(.segmented)
            }
            .metaselfRowSurface()

            Section("免打扰") {
                Toggle("开启", isOn: Binding(
                    get: { profile.quietHours.enabled },
                    set: { on in store.updateProfile({ $0.quietHours.enabled = on }, session: session) }
                ))
                if profile.quietHours.enabled {
                    Stepper("开始：\(profile.quietHours.startHour):00", value: Binding(
                        get: { profile.quietHours.startHour },
                        set: { h in store.updateProfile({ $0.quietHours.startHour = h }, session: session) }
                    ), in: 0...23)
                    Stepper("结束：\(profile.quietHours.endHour):00", value: Binding(
                        get: { profile.quietHours.endHour },
                        set: { h in store.updateProfile({ $0.quietHours.endHour = h }, session: session) }
                    ), in: 0...23)
                }
            }
            .metaselfRowSurface()

            Section("模块权限") {
                ForEach(domains, id: \.0) { id, title in
                    Toggle(title, isOn: Binding(
                        get: { profile.allowedDomains.contains(id) },
                        set: { allowed in
                            store.updateProfile({ p in
                                if allowed {
                                    if !p.allowedDomains.contains(id) { p.allowedDomains.append(id) }
                                } else {
                                    p.allowedDomains.removeAll { $0 == id }
                                }
                            }, session: session)
                        }
                    ))
                }
            }
            .metaselfRowSurface()
        }
        .metaselfSurface()
        .navigationTitle("指令与边界")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { instructions = profile.instructions }
    }
}
