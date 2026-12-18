import Foundation
import LocalAuthentication
import MetaSelfCore
import Observation

enum HomeNavigationMode: String, Codable, CaseIterable {
    case domain
    case attention
}

enum PrivacyCard: String, CaseIterable, Codable, Identifiable {
    // 家庭
    case kitchen, chores, support, renovation, gifts, householdAssets
    // 玩转
    case finance, workflow, english, places, quotes, wardrobe
    // 个人
    case body, mind, work, ideas, digitalAssets, relation

    var id: String { rawValue }

    enum Section: String, CaseIterable, Identifiable {
        case family, play, personal
        var id: String { rawValue }
        var title: String {
            switch self {
            case .family: "家庭"
            case .play: "玩转"
            case .personal: "个人"
            }
        }
    }

    var section: Section {
        switch self {
        case .kitchen, .chores, .support, .renovation, .gifts, .householdAssets: .family
        case .finance, .workflow, .english, .places, .quotes, .wardrobe: .play
        case .body, .mind, .work, .ideas, .digitalAssets, .relation: .personal
        }
    }

    var title: String {
        switch self {
        case .kitchen: "厨房"
        case .chores: "家务"
        case .support: "客服"
        case .renovation: "我的住宅"
        case .gifts: "礼物"
        case .householdAssets: "家庭资产"
        case .finance: "财商"
        case .workflow: "全流程"
        case .english: "英语"
        case .places: "好吃加好玩"
        case .quotes: "名言"
        case .wardrobe: "衣橱"
        case .body: "身体"
        case .mind: "心态"
        case .work: "工作"
        case .ideas: "想法资产"
        case .digitalAssets: "数字资产"
        case .relation: "BC"
        }
    }

    var symbol: String {
        switch self {
        case .kitchen: "fork.knife"
        case .chores: "checklist"
        case .support: "headphones"
        case .renovation: "house"
        case .gifts: "gift"
        case .householdAssets: "square.grid.2x2"
        case .finance: "chart.xyaxis.line"
        case .workflow: "point.topleft.down.to.point.bottomright.curvepath"
        case .english: "bubble.left.and.bubble.right"
        case .places: "mappin.and.ellipse"
        case .quotes: "quote.opening"
        case .wardrobe: "hanger"
        case .body: "waveform.path.ecg"
        case .mind: "sun.horizon"
        case .work: "briefcase"
        case .ideas: "photo.stack"
        case .digitalAssets: "cube.transparent"
        case .relation: "person.2"
        }
    }

    static let defaultHidden: Set<PrivacyCard> = [
        .renovation, .gifts, .householdAssets, .workflow, .work, .relation
    ]

    static let maxHighFrequencyCount = 5

    /// Ordered default 5 high-frequency cards for Attention Mode.
    static let defaultHighFrequencyOrder: [PrivacyCard] = [
        .chores, .work, .places, .kitchen, .finance
    ]

    static let defaultHighFrequency: Set<PrivacyCard> = Set(defaultHighFrequencyOrder)

    static func cards(in section: Section) -> [PrivacyCard] {
        allCases.filter { $0.section == section }
    }
}

@MainActor @Observable
final class AppSession {
    private static let presentationModeKey = "metaself.privacy.presentationMode.v1"
    private static let hiddenCardsKey = "metaself.privacy.hiddenCards.v1"
    private static let navigationModeKey = "metaself.nav.mode.v1"
    private static let highFrequencyCardsKey = "metaself.attention.highCards.v2"

    private(set) var active: SavedSession?
    private(set) var sessionID: UUID?
    private(set) var isPresentationMode: Bool = UserDefaults.standard.bool(forKey: "metaself.privacy.presentationMode.v1")
    private(set) var hiddenPrivacyCards: Set<PrivacyCard> = AppSession.loadHiddenCards()
    private(set) var navigationMode: HomeNavigationMode = AppSession.loadNavigationMode()
    private(set) var highFrequencyCards: [PrivacyCard] = AppSession.loadHighFrequencyCards()
    private(set) var authenticatingPrivacy = false

    /// Full mode shows all private details; Presentation mode restricts internal private data too.
    var showsPrivateDetails: Bool { !isPresentationMode }
    private(set) var restored = false
    private(set) var restoreFailed = false
    private(set) var working = false
    private(set) var message: String?
    private(set) var rememberedServer = ""
    private(set) var syncing = false
    private(set) var syncStage = ""
    private(set) var syncMessage: String?
    private(set) var needsAuthentication = false
    private(set) var dataRevision = 0
    private(set) var offlineStatus: OfflineStatus?
    var isNetworkAvailable = !UserDefaults.standard.bool(forKey: "metaself.offlineMode") {
        didSet { if !isNetworkAvailable { syncTask?.cancel() } }
    }
    @ObservationIgnored private(set) var offlineStore: OfflineStore?

    @ObservationIgnored private let vault = SessionVault(service: "com.metaself.app")
    @ObservationIgnored private var client: APIClient?
    @ObservationIgnored private var refreshTask: Task<SavedSession, Error>?
    @ObservationIgnored private var syncAgain = false
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    private static var stores: [String: OfflineStore] = [:]

    private static func store(for scope: String) throws -> OfflineStore {
        if let existing = stores[scope] { return existing }
        let created = try OfflineStore(scope: scope)
        stores[scope] = created
        return created
    }

    private static func loadHiddenCards() -> Set<PrivacyCard> {
        guard let data = UserDefaults.standard.data(forKey: hiddenCardsKey),
              let decoded = try? JSONDecoder().decode(Set<PrivacyCard>.self, from: data) else {
            return PrivacyCard.defaultHidden
        }
        return decoded
    }

    private static func loadNavigationMode() -> HomeNavigationMode {
        guard let raw = UserDefaults.standard.string(forKey: navigationModeKey),
              let mode = HomeNavigationMode(rawValue: raw) else {
            return .domain
        }
        return mode
    }

    private static func loadHighFrequencyCards() -> [PrivacyCard] {
        guard let data = UserDefaults.standard.data(forKey: highFrequencyCardsKey),
              let decoded = try? JSONDecoder().decode([PrivacyCard].self, from: data) else {
            return PrivacyCard.defaultHighFrequencyOrder
        }
        var seen = Set<PrivacyCard>()
        let unique = decoded.filter { seen.insert($0).inserted }
        return Array(unique.prefix(PrivacyCard.maxHighFrequencyCount))
    }

    func toggleNavigationMode() {
        navigationMode = navigationMode == .domain ? .attention : .domain
        UserDefaults.standard.set(navigationMode.rawValue, forKey: Self.navigationModeKey)
    }

    func isHighFrequency(_ card: PrivacyCard) -> Bool {
        highFrequencyCards.contains(card)
    }

    func highFrequencyOrder(of card: PrivacyCard) -> Int? {
        highFrequencyCards.firstIndex(of: card).map { $0 + 1 }
    }

    @discardableResult
    func setHighFrequency(_ enabled: Bool, for card: PrivacyCard) -> Bool {
        if enabled {
            if highFrequencyCards.contains(card) { return true }
            guard highFrequencyCards.count < PrivacyCard.maxHighFrequencyCount else { return false }
            highFrequencyCards.append(card)
        } else {
            highFrequencyCards.removeAll { $0 == card }
        }
        persistHighFrequencyCards()
        return true
    }

    func resetHighFrequencyCardsToDefault() {
        highFrequencyCards = PrivacyCard.defaultHighFrequencyOrder
        persistHighFrequencyCards()
    }

    var orderedHighFrequencyCards: [PrivacyCard] {
        Array(highFrequencyCards.prefix(PrivacyCard.maxHighFrequencyCount))
    }

    private func persistHighFrequencyCards() {
        if let data = try? JSONEncoder().encode(highFrequencyCards) {
            UserDefaults.standard.set(data, forKey: Self.highFrequencyCardsKey)
        }
    }

    func isCardVisible(_ card: PrivacyCard) -> Bool {
        !isPresentationMode || !hiddenPrivacyCards.contains(card)
    }

    func setCardHiddenInPresentationMode(_ card: PrivacyCard, hidden: Bool) {
        if hidden {
            hiddenPrivacyCards.insert(card)
        } else {
            hiddenPrivacyCards.remove(card)
        }
        if let data = try? JSONEncoder().encode(hiddenPrivacyCards) {
            UserDefaults.standard.set(data, forKey: Self.hiddenCardsKey)
        }
    }

    func resetPrivacyCardsToDefault() {
        hiddenPrivacyCards = PrivacyCard.defaultHidden
        if let data = try? JSONEncoder().encode(hiddenPrivacyCards) {
            UserDefaults.standard.set(data, forKey: Self.hiddenCardsKey)
        }
    }

    func enterPresentationMode() {
        guard !isPresentationMode else { return }
        isPresentationMode = true
        UserDefaults.standard.set(true, forKey: Self.presentationModeKey)
    }

    func authenticateAndExitPresentationMode() async {
        guard isPresentationMode, !authenticatingPrivacy else { return }
        authenticatingPrivacy = true
        defer { authenticatingPrivacy = false }

        let context = LAContext()
        context.localizedCancelTitle = "取消"
        let reason = "验证面容 ID 以恢复完整模式"
        var authError: NSError?

        let policy: LAPolicy
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &authError) {
            policy = .deviceOwnerAuthenticationWithBiometrics
        } else if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &authError) {
            policy = .deviceOwnerAuthentication
        } else {
            return
        }

        do {
            let success = try await context.evaluatePolicy(policy, localizedReason: reason)
            if success {
                isPresentationMode = false
                UserDefaults.standard.set(false, forKey: Self.presentationModeKey)
            }
        } catch {
            // Verification failed or cancelled: silently stay in presentation mode.
        }
    }

    func restore() async {
        guard !restored else { return }
        #if TODAY_CHECKS && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-today-fixture") {
            do {
                let fixture = try await TodaySimulatorChecks.run()
                active = fixture.0
                offlineStore = fixture.1
                client = fixture.2
                sessionID = UUID()
                restored = true
            } catch {
                fatalError("Today simulation failed: \(error)")
            }
            return
        }
        #endif
        loadFromVault()
    }

    func loadFromVault() {
        defer { restored = true }
        restoreFailed = false
        do {
            guard var saved = try vault.read() else {
                message = nil
                return
            }
            var vaultDirty = false
            if saved.storageScope == nil {
                if let resolved = Self.resolvedStorageScope(for: saved.account.id, defaultScope: saved.scope) {
                    saved.storageScope = resolved
                    vaultDirty = true
                }
            }
            UserDefaults.standard.set(saved.scope, forKey: Self.lastStorageScopeKey(for: saved.account.id))
            if let configured = Bundle.main.object(forInfoDictionaryKey: "MetaSelfServerURL") as? String,
               let configuredURL = try? normalizedAddress(configured),
               configuredURL != saved.server {
                let preservedScope = saved.scope
                saved = SavedSession(
                    server: configuredURL, account: saved.account, credentials: saved.credentials,
                    storageScope: preservedScope
                )
                vaultDirty = true
            }
            if vaultDirty {
                try? vault.save(saved)
            }
            rememberedServer = saved.server.absoluteString
            let store = try Self.store(for: saved.scope)
            offlineStore = store
            client = try APIClient(baseURL: saved.server).usingOfflineStore(store)
            needsAuthentication = saved.credentials.refreshExpiresAt <= Date()
            sessionID = UUID()
            active = saved
            message = nil
        } catch {
            restoreFailed = true
            message = "无法恢复已保存的会话，请解锁设备后重试。"
        }
    }

    func signIn(server: String, email: String, password: String) async {
        guard !working, active == nil || needsAuthentication else { return }
        working = true
        message = nil
        defer { working = false }

        do {
            let address = try normalizedAddress(server)
            let api = try APIClient(baseURL: address)
            let credentials = try await api.login(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            let saved: SavedSession
            do {
                let account = try await api.currentUser(accessToken: credentials.accessToken)
                let defaultScope = "\(address.absoluteString)\n\(account.id)"
                let preservedScope = Self.resolvedStorageScope(for: account.id, defaultScope: defaultScope)
                saved = SavedSession(
                    server: address,
                    account: account,
                    credentials: credentials,
                    storageScope: preservedScope
                )
                UserDefaults.standard.set(saved.scope, forKey: Self.lastStorageScopeKey(for: account.id))
                try vault.save(saved)
            } catch {
                try? await api.logout(refreshToken: credentials.refreshToken)
                throw error
            }

            restoreFailed = false
            rememberedServer = address.absoluteString
            let store = try Self.store(for: saved.scope)
            offlineStore = store
            client = api.usingOfflineStore(store)
            needsAuthentication = false
            sessionID = UUID()
            active = saved
            dataRevision += 1
            Task { await synchronize() }
        } catch {
            message = appErrorMessage(error)
        }
    }

    private static func lastStorageScopeKey(for accountId: String) -> String {
        "metaself.lastStorageScope.\(accountId)"
    }

    private static func resolvedStorageScope(for accountId: String, defaultScope: String) -> String? {
        if let remembered = UserDefaults.standard.string(forKey: lastStorageScopeKey(for: accountId)),
           !remembered.isEmpty,
           remembered != defaultScope,
           OfflineStore.hasExistingReplica(scope: remembered) {
            return remembered
        }
        let legacyScope = "http://192.168.1.93:3000\n\(accountId)"
        if defaultScope != legacyScope && OfflineStore.hasExistingReplica(scope: legacyScope) {
            return legacyScope
        }
        return nil
    }

    func signOut() async {
        refreshTask?.cancel()
        refreshTask = nil
        syncTask?.cancel()
        syncTask = nil
        working = false
        message = nil

        let previousClient = self.client
        let token = active?.credentials.refreshToken
        let previousScope = active?.scope
        try? vault.clear()

        sessionID = nil
        active = nil
        self.client = nil
        offlineStore = nil
        offlineStatus = nil
        needsAuthentication = false

        if let previousScope {
            Task { await InboxScheduler.shared.cancelNotifications(scope: previousScope) }
        }

        if let previousClient, let token {
            Task.detached {
                try? await previousClient.logout(refreshToken: token)
            }
        }
    }

    func authorized<Value>(_ operation: (APIClient, String) async throws -> Value) async throws -> Value {
        guard let active, let storedClient = client, let sessionID, !working else { throw SessionError.unavailable }
        let client = storedClient.disallowingNetwork(!isNetworkAvailable)
        let previousPending = await offlineStore?.status().pending.count ?? 0
        let previousMutation = await offlineStore?.mutationRevision() ?? 0
        do {
            let value = try await operation(client, active.credentials.accessToken)
            guard self.sessionID == sessionID else { throw CancellationError() }
            if let offlineStore {
                offlineStatus = await offlineStore.status()
                let changed = await offlineStore.mutationRevision() != previousMutation
                if (offlineStatus?.pending.count ?? 0) > previousPending || changed { Task { await synchronize() } }
            }
            return value
        } catch APIError.server(401, "UNAUTHORIZED", _, _) {
            guard self.sessionID == sessionID else { throw CancellationError() }
            let renewed = try await refresh(replacing: active.credentials.accessToken, using: client)
            return try await operation(client, renewed.credentials.accessToken)
        }
    }

    private func refresh(replacing accessToken: String, using client: APIClient) async throws -> SavedSession {
        guard let current = active, !working else { throw SessionError.unavailable }
        if current.credentials.accessToken != accessToken { return current }
        if let refreshTask { return try await refreshTask.value }

        let task = Task<SavedSession, Error> {
            defer { refreshTask = nil }
            do {
                let credentials = try await client.refresh(refreshToken: current.credentials.refreshToken)
                var updated = current
                updated.credentials = credentials
                active = updated
                try vault.save(updated)
                return updated
            } catch APIError.server(401, "UNAUTHORIZED", _, _) {
                needsAuthentication = true
                syncMessage = "需要重新登录才能同步，本机数据仍可使用。"
                throw SessionError.unavailable
            }
        }

        refreshTask = task
        return try await task.value
    }

    func synchronize() async {
        if syncTask != nil { syncAgain = true; return }
        let task = Task { await performSynchronization() }
        syncTask = task
        await task.value
        syncTask = nil
        if syncAgain {
            syncAgain = false
            Task { await synchronize() }
        }
    }

    private func performSynchronization() async {
        if syncing { syncAgain = true; return }
        guard !working, !needsAuthentication, isNetworkAvailable,
              let active, let client, let offlineStore, let identity = sessionID else { return }
        syncing = true
        syncMessage = nil
        defer { syncing = false; syncStage = "" }
        do {
            let account = active.credentials.accessExpiresAt.timeIntervalSinceNow <= 30
                ? try await refresh(replacing: active.credentials.accessToken, using: client) : active
            guard identity == sessionID else { return }
            let remote = client.usingOfflineStore(offlineStore, networkOnly: true)
            syncStage = "上传本机修改"
            let pending = await offlineStore.status().pending
            // These new records do not depend on queued edits in other modules.
            func isIndependent(_ operation: OfflineOperation) -> Bool {
                IdeaAsset.isUploadPath(operation.path)
                    || WardrobeItem.isUploadPath(operation.path)
                    || WorkAsset.isUploadPath(operation.path)
                    || DigitalAsset.isUploadPath(operation.path)
                    || operation.path.hasPrefix("/work/credentials/upload/")
                    || operation.path.hasPrefix("/body/reimbursements/upload/")
                    || operation.path.hasPrefix("/body/exams/upload/")
                    || operation.path.hasPrefix("/play/videos/upload/")
                    || operation.path.hasPrefix("/relation/photos/upload/")
                    || operation.path == FamilyGift.key
                    || (operation.method == "POST" && operation.path == "/play/quotes")
            }
            func moduleKey(for path: String) -> String {
                let parts = path.split(separator: "/").prefix(2)
                return "/" + parts.joined(separator: "/")
            }
            let independentWrites = pending.filter(isIndependent)
            // Ledger revisions depend only on earlier ledger writes.
            let ledgerWrites = pending.filter { $0.path == "/finance/ledger" }
            let otherWrites = pending.filter {
                $0.path != "/finance/ledger" && !isIndependent($0)
            }
            var placeSyncAvailability: [PlayPlaceCategory: PlayPlaceSyncSupport] = [:]
            var quoteSyncSupport: PlayQuoteSyncSupport?
            var ledgerAvailable: Bool?
            var ideaSyncSupport: IdeaAssetSyncSupport?
            var wardrobeAvailable: Bool?
            var giftsAvailable: Bool?
            var blockedModules: Set<String> = []
            for operation in independentWrites + ledgerWrites + otherWrites {
                guard identity == sessionID else { return }
                let independent = isIndependent(operation)
                let isIdeaUpload = IdeaAsset.isUploadPath(operation.path)
                let isWardrobeUpload = WardrobeItem.isUploadPath(operation.path)
                let isGift = operation.path == FamilyGift.key
                if isGift {
                    if operation.problem != nil { continue }
                    if giftsAvailable == nil {
                        giftsAvailable = try await remote.familyGiftsAvailable(accessToken: account.credentials.accessToken)
                    }
                    guard giftsAvailable == true else { continue }
                }
                if isIdeaUpload {
                    if operation.problem != nil { continue }
                    if ideaSyncSupport == nil {
                        ideaSyncSupport = try await remote.ideaAssetSyncSupport(accessToken: account.credentials.accessToken)
                    }
                    guard ideaSyncSupport?.allows(operation) == true else { continue }
                }
                if isWardrobeUpload {
                    if operation.problem != nil { continue }
                    if wardrobeAvailable == nil {
                        wardrobeAvailable = try await remote.wardrobeAvailable(accessToken: account.credentials.accessToken)
                    }
                    guard wardrobeAvailable == true else { continue }
                }
                if let category = PlayPlaceCategory(mutationPath: operation.path) {
                    // An older server can still sync the other modules while these records wait on-device.
                    if placeSyncAvailability[category] == nil {
                        placeSyncAvailability[category] = try await remote.playPlaceSyncSupport(category, accessToken: account.credentials.accessToken)
                    }
                    guard placeSyncAvailability[category]?.allows(operation) == true else { continue }
                }
                if operation.path == "/finance/ledger" {
                    if ledgerAvailable == nil {
                        ledgerAvailable = try await remote.financeLedgerAvailable(accessToken: account.credentials.accessToken)
                    }
                    guard ledgerAvailable == true else { continue }
                    // A conflict in this ledger holds subsequent revisions without blocking other modules.
                    if operation.problem != nil { ledgerAvailable = false; continue }
                }
                let requiredQuoteSupport = operation.requiredQuoteSupport
                if !requiredQuoteSupport.isEmpty {
                    if quoteSyncSupport == nil {
                        quoteSyncSupport = try await remote.playQuoteSyncSupport(accessToken: account.credentials.accessToken)
                    }
                    guard quoteSyncSupport?.isSuperset(of: requiredQuoteSupport) == true else { continue }
                }
                // A failed item only blocks subsequent dependent edits in the same module, never unrelated modules.
                if operation.problem != nil {
                    if !independent { blockedModules.insert(moduleKey(for: operation.path)) }
                    continue
                }
                if !independent && operation.method != "POST" && blockedModules.contains(moduleKey(for: operation.path)) {
                    continue
                }
                do {
                    try await remote.sendOfflineOperation(operation, token: account.credentials.accessToken)
                    try await offlineStore.acknowledge(operation.id)
                } catch APIError.server(let status, _, let message, _) where (400..<500).contains(status) && status != 401 && status != 429 {
                    try await offlineStore.markProblem(operation.id, message: message)
                    if operation.path == "/finance/ledger" { ledgerAvailable = false; continue }
                    if !independent { blockedModules.insert(moduleKey(for: operation.path)) }
                    continue
                }
            }
            let failures = try await remote.synchronizeOfflineData(token: account.credentials.accessToken) { [weak self] stage in
                await self?.updateSyncStage(stage, identity: identity)
            }
            guard identity == sessionID else { return }
            offlineStatus = await offlineStore.status()
            if !failures.isEmpty { syncMessage = "尚未完成下载：" + failures.joined(separator: "、") + "。已下载内容仍可使用。" }
            else if offlineStatus?.pending.isEmpty == false { syncMessage = "部分本机修改等待处理，内容已保留。" }
            dataRevision += 1
        } catch {
            if identity == sessionID {
                if Task.isCancelled {
                    syncMessage = isNetworkAvailable ? nil : "已暂停同步，本机数据仍可使用。"
                } else {
                    if case APIError.server(401, _, _, _) = error { needsAuthentication = true }
                    syncMessage = appErrorMessage(error)
                }
                offlineStatus = await offlineStore.status()
            }
        }
    }

    func refreshOfflineStatus() async {
        offlineStatus = await offlineStore?.status()
    }

    private func updateSyncStage(_ stage: String, identity: UUID) {
        if sessionID == identity { syncStage = stage }
    }

    private func normalizedAddress(_ value: String) throws -> URL {
        guard var parts = URLComponents(string: value.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw APIError.invalidServerURL
        }
        parts.scheme = parts.scheme?.lowercased()
        parts.host = parts.host?.lowercased()
        while parts.percentEncodedPath.hasSuffix("/") { parts.percentEncodedPath.removeLast() }
        if (parts.scheme == "https" && parts.port == 443) || (parts.scheme == "http" && parts.port == 80) {
            parts.port = nil
        }
        guard let url = parts.url else { throw APIError.invalidServerURL }
        return url
    }

    enum SessionError: LocalizedError {
        case unavailable

        var errorDescription: String? { "请重新登录后再试。" }
    }
}

func appErrorMessage(_ error: Error) -> String {
    switch error {
    case APIError.invalidServerURL:
        #if DEBUG
        "请输入完整服务器地址，例如 https://example.com 或 http://192.168.1.93:3000。"
        #else
        "请输入有效的 HTTPS 服务器地址。"
        #endif
    case APIError.server(_, _, let message, _):
        message
    case APIError.httpStatus(let status):
        "服务器返回状态码 \(status)，请稍后重试。"
    case APIError.invalidResponse:
        "服务器响应格式异常，请稍后重试。"
    case is URLError:
        "无法连接服务器，请检查网络后重试。"
    case let error as LocalizedError:
        error.errorDescription ?? "暂时无法完成操作，请重试。"
    default:
        "暂时无法完成操作，请重试。"
    }
}
