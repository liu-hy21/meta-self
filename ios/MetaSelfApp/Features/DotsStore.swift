import CryptoKit
import Foundation
import MetaSelfCore
import Observation
import UserNotifications

@MainActor
@Observable
final class DotsStore {
    private static var cache: [String: DotsStore] = [:]

    static func shared(for scope: String) -> DotsStore {
        if let existing = cache[scope] { return existing }
        let store = DotsStore(scope: scope)
        cache[scope] = store
        return store
    }

    let scope: String
    var workspace: DotWorkspace
    var isSyncing = false
    var isSending = false
    var lastError: String?

    private struct LocalEnvelope: Codable {
        var workspace: DotWorkspace
        var profileDirty: Bool
        var queuedMessages: [DotMessage]
        var dirtyMemories: [String]
        var dirtySkills: [String]
    }

    private var profileDirty = false
    private var profileRevision = 0
    private var profileSyncTask: Task<Void, Never>?
    private var queuedMessages: [DotMessage] = []
    private var dirtyMemories: Set<String> = []
    private var dirtySkills: Set<String> = []

    private let fileURL: URL

    private init(scope: String) {
        self.scope = scope
        let digest = SHA256.hash(data: Data(scope.utf8)).map { String(format: "%02x", $0) }.joined()
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("MetaSelfDots", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("\(digest).json")

        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? Self.decoder.decode(LocalEnvelope.self, from: data) {
            self.workspace = decoded.workspace
            self.profileDirty = decoded.profileDirty
            self.queuedMessages = decoded.queuedMessages
            self.dirtyMemories = Set(decoded.dirtyMemories)
            self.dirtySkills = Set(decoded.dirtySkills)
        } else {
            self.workspace = Self.defaultWorkspace()
            persist()
        }
    }

    private static var encoder: JSONEncoder {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        return enc
    }

    private static var decoder: JSONDecoder {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }

    private static func defaultWorkspace() -> DotWorkspace {
        let now = Date()
        let skills: [DotSkill] = [
            DotSkill(
                id: "builtin-weekly-chores",
                name: "本周家务与补货梳理",
                prompt: "查看我的家务列表和厨房补货清单，列出最需要优先处理的 3 项未完成家务和当前待补货物品，给出简洁行动建议。",
                schedule: "weekly",
                enabled: true,
                builtinKey: "weekly_chores_shopping",
                createdAt: now,
                updatedAt: now
            ),
            DotSkill(
                id: "builtin-weekend-events",
                name: "周末重庆活动精选",
                prompt: "查询未来 7 天重庆主城九区的活动，优先关注免费或高性价比且我收藏过的活动，推荐 2-3 个最值得去的选项。",
                schedule: "weekly",
                enabled: true,
                builtinKey: "weekend_cq_events",
                createdAt: now,
                updatedAt: now
            ),
            DotSkill(
                id: "builtin-monthly-finance",
                name: "月度消费核对",
                prompt: "查看我的财商概览与近期账本流水，汇总本月收支重点和值得注意的大额开销，给出极简复盘结论。",
                schedule: "monthly",
                enabled: true,
                builtinKey: "monthly_finance_check",
                createdAt: now,
                updatedAt: now
            ),
            DotSkill(
                id: "builtin-daily-work",
                name: "工作日报复盘",
                prompt: "查看我最近 5 条工作日报，提炼核心推进事项与尚未收尾的要点，如今日尚未填写日报则提醒我并帮我起草提纲。",
                schedule: "daily",
                enabled: true,
                builtinKey: "daily_work_review",
                createdAt: now,
                updatedAt: now
            ),
            DotSkill(
                id: "builtin-quote-serendipity",
                name: "名言闪念推送",
                prompt: "从我的名言卡片中挑选一条与当前状态最契合、且近期未回顾过的名言，附上一句简短启发。",
                schedule: "manual",
                enabled: true,
                builtinKey: "quote_serendipity",
                createdAt: now,
                updatedAt: now
            ),
        ]
        return DotWorkspace(profile: DotProfile(), skills: skills)
    }

    private func persist() {
        let env = LocalEnvelope(
            workspace: workspace,
            profileDirty: profileDirty,
            queuedMessages: queuedMessages,
            dirtyMemories: Array(dirtyMemories),
            dirtySkills: Array(dirtySkills)
        )
        if let data = try? Self.encoder.encode(env) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    var pendingApprovals: [DotApproval] {
        workspace.approvals.filter { $0.status == "pending" }
    }

    func approval(for id: String?) -> DotApproval? {
        guard let id else { return nil }
        return workspace.approvals.first { $0.id == id }
    }

    // MARK: - Sync (Offline-First Merge)

    func sync(session: AppSession) async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        await syncProfile(session: session)

        // 2. Push queued outgoing messages
        if !queuedMessages.isEmpty {
            var remaining: [DotMessage] = []
            for msg in queuedMessages {
                let cid = msg.clientId ?? msg.id
                if let remote = try? await session.authorized({ try await $0.sendDotMessage(content: msg.content, clientId: cid, accessToken: $1) }) {
                    mergeRemote(remote)
                } else {
                    remaining.append(msg)
                }
            }
            queuedMessages = remaining
            persist()
        }

        // 3. Pull remote workspace and merge preserving unsynced local records
        do {
            let remote = try await session.authorized { try await $0.dotWorkspace(accessToken: $1) }
            mergeRemote(remote)
            lastError = nil
        } catch {
            if session.isNetworkAvailable {
                lastError = appErrorMessage(error)
            }
        }
    }

    private func mergeRemote(_ remote: DotWorkspace) {
        if !profileDirty {
            workspace.profile = remote.profile
        }
        // Merge messages: remote + any still-queued local messages not yet echoed
        let remoteClientIds = Set(remote.messages.compactMap(\.clientId))
        let remoteIds = Set(remote.messages.map(\.id))
        let unsent = queuedMessages.filter { msg in
            let cid = msg.clientId ?? msg.id
            return !remoteClientIds.contains(cid) && !remoteIds.contains(msg.id)
        }
        workspace.messages = (remote.messages + unsent).sorted { $0.createdAt < $1.createdAt }
        DotMessageNotifier.notifyNewMessages(remote.messages, dotName: workspace.profile.name, scope: scope)
        workspace.activities = remote.activities
        workspace.approvals = remote.approvals
        workspace.pulses = remote.pulses
        if let weather = remote.weekendWeather {
            workspace.weekendWeather = weather
        }

        // Preserve dirty local memories
        if dirtyMemories.isEmpty {
            workspace.memories = remote.memories
        } else {
            let remoteMap = Dictionary(uniqueKeysWithValues: remote.memories.map { ($0.id, $0) })
            var merged = remote.memories.filter { !dirtyMemories.contains($0.id) }
            for local in workspace.memories where dirtyMemories.contains(local.id) {
                merged.append(local)
            }
            for (_, item) in remoteMap where !merged.contains(where: { $0.id == item.id }) {
                merged.append(item)
            }
            workspace.memories = merged.sorted { $0.updatedAt > $1.updatedAt }
        }

        if dirtySkills.isEmpty && !remote.skills.isEmpty {
            workspace.skills = remote.skills
        }
        persist()
    }

    // MARK: - Actions

    func updateProfile(_ mutate: (inout DotProfile) -> Void, session: AppSession) {
        var next = workspace.profile
        mutate(&next)
        let ascii = next.name.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        next.handle = "@metaself-\(ascii.isEmpty ? "dot" : ascii)"
        next.updatedAt = Date()
        workspace.profile = next
        profileDirty = true
        profileRevision += 1
        persist()

        profileSyncTask?.cancel()
        profileSyncTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            await syncProfile(session: session)
        }
    }

    func syncProfile(session: AppSession) async {
        guard profileDirty, session.isNetworkAvailable else { return }
        let profile = workspace.profile
        let revision = profileRevision
        let patch = DotProfilePatch(
            name: profile.name, shape: profile.shape, color: profile.color, eyes: profile.eyes,
            accessory: profile.accessory, instructions: profile.instructions, writePolicy: profile.writePolicy,
            quietHours: profile.quietHours, allowedDomains: profile.allowedDomains
        )
        if let synced = try? await session.authorized({ try await $0.updateDotProfile(patch, accessToken: $1) }),
           profileRevision == revision {
            workspace.profile = synced
            profileDirty = false
            persist()
        }
    }

    func sendMessage(_ raw: String, session: AppSession) async {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let clientId = UUID().uuidString
        let localMsg = DotMessage(
            id: clientId,
            clientId: clientId,
            role: "user",
            kind: "chat",
            content: text,
            createdAt: Date(),
            pendingSync: true
        )
        workspace.messages.append(localMsg)
        queuedMessages.append(localMsg)
        TelemetryStore.shared(for: scope).track(category: "action", name: "dot.message_sent", module: "dots")
        workspace.profile.status = "working"
        isSending = true
        lastError = nil
        persist()

        defer {
            isSending = false
            if workspace.profile.status == "working" {
                workspace.profile.status = pendingApprovals.isEmpty ? "idle" : "waiting_approval"
            }
            persist()
        }

        do {
            let remote = try await session.authorized {
                try await $0.sendDotMessage(content: text, clientId: clientId, accessToken: $1)
            }
            queuedMessages.removeAll { ($0.clientId ?? $0.id) == clientId }
            mergeRemote(remote)
            lastError = nil
        } catch {
            if session.isNetworkAvailable {
                lastError = appErrorMessage(error)
            }
        }
    }

    func runSkill(_ skill: DotSkill, session: AppSession) async {
        TelemetryStore.shared(for: scope).track(category: "action", name: "dot.skill_triggered", module: "dots", props: ["skill": skill.name])
        if skill.id.hasPrefix("builtin-") || skill.id.hasPrefix("local-") {
            await sendMessage("⚡ \(skill.name)\n\(skill.prompt)", session: session)
            return
        }
        isSending = true
        workspace.profile.status = "working"
        defer {
            isSending = false
            workspace.profile.status = pendingApprovals.isEmpty ? "idle" : "waiting_approval"
            persist()
        }
        do {
            let remote = try await session.authorized { try await $0.runDotSkill(id: skill.id, accessToken: $1) }
            mergeRemote(remote)
        } catch {
            await sendMessage("⚡ \(skill.name)\n\(skill.prompt)", session: session)
        }
    }

    func decideApproval(_ approval: DotApproval, decision: String, session: AppSession) async {
        TelemetryStore.shared(for: scope).track(category: "action", name: "dot.approval_tap", module: "dots", props: ["decision": decision])
        if let idx = workspace.approvals.firstIndex(where: { $0.id == approval.id }) {
            workspace.approvals[idx].status = decision == "approve" ? "approved" : "rejected"
            workspace.approvals[idx].decidedAt = Date()
            persist()
        }
        do {
            let remote = try await session.authorized {
                try await $0.decideDotApproval(id: approval.id, decision: decision, accessToken: $1)
            }
            mergeRemote(remote)
            lastError = nil
        } catch {
            if session.isNetworkAvailable {
                lastError = appErrorMessage(error)
            }
        }
    }

    func addMemory(content: String, category: String, session: AppSession) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let local = DotMemory(id: "local-\(UUID().uuidString)", content: trimmed, category: category, source: "user")
        workspace.memories.insert(local, at: 0)
        dirtyMemories.insert(local.id)
        persist()
        Task {
            if let synced = try? await session.authorized({ try await $0.createDotMemory(content: trimmed, category: category, accessToken: $1) }) {
                workspace.memories.removeAll { $0.id == local.id }
                dirtyMemories.remove(local.id)
                workspace.memories.insert(synced, at: 0)
                persist()
            }
        }
    }

    func updateMemory(_ memory: DotMemory, pinned: Bool? = nil, archived: Bool? = nil, content: String? = nil, session: AppSession) {
        guard let idx = workspace.memories.firstIndex(where: { $0.id == memory.id }) else { return }
        if let pinned { workspace.memories[idx].pinned = pinned }
        if let archived { workspace.memories[idx].archived = archived }
        if let content { workspace.memories[idx].content = content }
        workspace.memories[idx].updatedAt = Date()
        dirtyMemories.insert(memory.id)
        persist()
        guard !memory.id.hasPrefix("local-") else { return }
        Task {
            if let synced = try? await session.authorized({
                try await $0.updateDotMemory(id: memory.id, content: content, pinned: pinned, archived: archived, accessToken: $1)
            }) {
                if let i = workspace.memories.firstIndex(where: { $0.id == synced.id }) {
                    workspace.memories[i] = synced
                }
                dirtyMemories.remove(memory.id)
                persist()
            }
        }
    }

    func addSkill(name: String, prompt: String, schedule: String, session: AppSession) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !p.isEmpty else { return }
        let local = DotSkill(id: "local-\(UUID().uuidString)", name: n, prompt: p, schedule: schedule)
        workspace.skills.append(local)
        dirtySkills.insert(local.id)
        persist()
        Task {
            if let synced = try? await session.authorized({ try await $0.createDotSkill(name: n, prompt: p, schedule: schedule, accessToken: $1) }) {
                workspace.skills.removeAll { $0.id == local.id }
                dirtySkills.remove(local.id)
                workspace.skills.append(synced)
                persist()
            }
        }
    }

    func toggleSkill(_ skill: DotSkill, enabled: Bool, session: AppSession) {
        guard let idx = workspace.skills.firstIndex(where: { $0.id == skill.id }) else { return }
        workspace.skills[idx].enabled = enabled
        workspace.skills[idx].updatedAt = Date()
        dirtySkills.insert(skill.id)
        persist()
        guard !skill.id.hasPrefix("local-") && !skill.id.hasPrefix("builtin-") else { return }
        Task {
            if let synced = try? await session.authorized({ try await $0.updateDotSkill(id: skill.id, enabled: enabled, accessToken: $1) }) {
                if let i = workspace.skills.firstIndex(where: { $0.id == synced.id }) {
                    workspace.skills[i] = synced
                }
                dirtySkills.remove(skill.id)
                persist()
            }
        }
    }

    func feedbackPulse(_ pulse: TodayPulseCard, status: String, session: AppSession) {
        workspace.pulses.removeAll { $0.id == pulse.id }
        persist()
        Task {
            try? await session.authorized {
                try await $0.sendTodayPulseFeedback(id: pulse.id, status: status, accessToken: $1)
            }
        }
    }
}

// MARK: - Local iOS Notifications for All Proactive Dot Messages

extension Notification.Name {
    static let metaselfOpenDotsTab = Notification.Name("metaself.openDotsTab")
}

@MainActor
enum DotMessageNotifier {
    private static let maxStoredIds = 200
    private static var requestedAuthThisLaunch = false

    private static func storageKey(for scope: String) -> String {
        let digest = SHA256.hash(data: Data(scope.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        return "metaself.dots.notifiedMessageIds.v1.\(digest)"
    }

    static func notifyNewMessages(_ messages: [DotMessage], dotName: String, scope: String) {
        let key = storageKey(for: scope)
        let incoming = messages.filter { $0.role != "user" && $0.kind != "chat" }
        guard !incoming.isEmpty else { return }

        let defaults = UserDefaults.standard
        let existing = defaults.stringArray(forKey: key)
        var seen = Set(existing ?? [])
        let isFirstRun = existing == nil

        let cutoff = Date().addingTimeInterval(-2 * 3600)
        var toNotify: [DotMessage] = []
        for msg in incoming {
            if seen.contains(msg.id) { continue }
            seen.insert(msg.id)
            if isFirstRun {
                if msg.createdAt >= cutoff {
                    toNotify.append(msg)
                }
            } else {
                toNotify.append(msg)
            }
        }

        defaults.set(Array(seen.suffix(maxStoredIds)), forKey: key)
        guard !toNotify.isEmpty else { return }

        Task {
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined && !requestedAuthThisLaunch {
                requestedAuthThisLaunch = true
                _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
            }
            let updatedSettings = await center.notificationSettings()
            guard updatedSettings.authorizationStatus == .authorized ||
                  updatedSettings.authorizationStatus == .provisional ||
                  updatedSettings.authorizationStatus == .ephemeral else {
                return
            }

            let titleBase = dotName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Dot" : dotName
            // Notify at most the latest 3 new messages per sync batch to avoid spam
            for msg in toNotify.suffix(3) {
                let content = UNMutableNotificationContent()
                content.title = msg.kind == "approval" ? "\(titleBase) · 待审批" : titleBase
                content.body = plainPreview(from: msg.content)
                content.sound = .default
                content.userInfo = ["openDots": true]
                let req = UNNotificationRequest(
                    identifier: "metaself.dot.msg.\(msg.id)",
                    content: content,
                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 0.4, repeats: false)
                )
                try? await center.add(req)
            }
        }
    }

    private static func plainPreview(from markdown: String) -> String {
        let stripped = markdown
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "### ", with: "")
            .replacingOccurrences(of: "## ", with: "")
            .replacingOccurrences(of: "# ", with: "")
            .replacingOccurrences(of: "\n\n", with: " ")
            .replacingOccurrences(of: "\n- ", with: " · ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if stripped.count <= 140 { return stripped }
        return String(stripped.prefix(140)) + "…"
    }
}

// MARK: - Dot Quote Recommendation Algorithm (Spaced Repetition + Context + Privacy)

struct DotQuotePushRecord: Codable {
    var lastPushedAt: Date
    var pushCount: Int
}

enum DotQuoteRecommender {
    static let cooldownDays: Double = 14

    static func categoryLabel(_ category: PlayQuoteCategory) -> String {
        switch category {
        case .wangChuan: "王川"
        case .other: "他人名言"
        case .own: "自己的话"
        case .judgment: "个人判断"
        }
    }

    static func recommend(
        from quotes: [PlayQuote],
        targetHour: Int,
        history: [String: DotQuotePushRecord],
        excludingIDs: Set<String> = [],
        isPresentationMode: Bool,
        now: Date = Date()
    ) -> PlayQuote? {
        let eligible = quotes.filter { q in
            let trimmed = q.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !excludingIDs.contains(q.id) else { return false }
            if isPresentationMode && (q.category == .own || q.category == .judgment) {
                return false
            }
            return true
        }
        guard !eligible.isEmpty else { return nil }

        let cooldownSeconds = cooldownDays * 24 * 3600
        let cooled = eligible.filter { q in
            guard let rec = history[q.id] else { return true }
            return now.timeIntervalSince(rec.lastPushedAt) >= cooldownSeconds
        }
        let pool = cooled.isEmpty ? eligible : cooled

        let scored = pool.map { quote -> (PlayQuote, Double) in
            var score: Double = 0
            if let rec = history[quote.id] {
                let days = max(0, now.timeIntervalSince(rec.lastPushedAt) / 86400)
                score += min(26, days)
                score -= Double(min(18, rec.pushCount * 4))
            } else {
                score += 32
            }

            // Context weighting by target delivery hour
            switch targetHour {
            case 8...11:
                if quote.category == .wangChuan { score += 20 }
                else if quote.category == .judgment { score += 16 }
                else if quote.category == .other { score += 10 }
            case 12...17:
                if quote.category == .other { score += 16 }
                else if quote.category == .own { score += 14 }
                else if quote.category == .wangChuan { score += 10 }
            case 18...22:
                if quote.category == .own { score += 20 }
                else if quote.category == .judgment { score += 18 }
                else if quote.category == .wangChuan { score += 8 }
            default:
                break
            }

            // Lock-screen readability weighting
            let len = quote.text.trimmingCharacters(in: .whitespacesAndNewlines).count
            if (12...140).contains(len) { score += 15 }
            else if (141...260).contains(len) { score += 5 }

            // Mild jitter so top ties feel organic
            score += Double.random(in: 0..<6)
            return (quote, score)
        }

        return scored.max(by: { $0.1 < $1.1 })?.0
    }

    static func notificationSubtitle(for quote: PlayQuote) -> String {
        if quote.category == .other, let author = quote.author?.trimmingCharacters(in: .whitespacesAndNewlines), !author.isEmpty {
            return author
        }
        return categoryLabel(quote.category)
    }
}
