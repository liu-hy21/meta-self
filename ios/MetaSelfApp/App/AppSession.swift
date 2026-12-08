import Foundation
import MetaSelfCore
import Observation

@MainActor @Observable
final class AppSession {
    private(set) var active: SavedSession?
    private(set) var sessionID: UUID? {
        didSet {
            if sessionID != oldValue { showsPrivateDetails = false }
        }
    }
    private(set) var showsPrivateDetails = false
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

    func togglePrivateDetails() {
        guard sessionID != nil else { return }
        showsPrivateDetails.toggle()
    }

    func restore() {
        guard !restored else { return }
        loadFromVault()
    }

    func loadFromVault() {
        defer { restored = true }
        restoreFailed = false
        do {
            guard let saved = try vault.read() else {
                message = nil
                return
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
                saved = SavedSession(server: address, account: account, credentials: credentials)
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

    func signOut() async {
        guard !working, let client else { return }
        working = true
        message = nil
        defer { working = false }
        if let refreshTask { _ = try? await refreshTask.value }

        let token = active?.credentials.refreshToken
        do {
            try vault.clear()
        } catch {
            message = appErrorMessage(error)
            return
        }

        sessionID = nil
        active = nil
        self.client = nil
        offlineStore = nil
        offlineStatus = nil
        if let token {
            do {
                try await client.logout(refreshToken: token)
            } catch {
                message = "已从此设备退出。服务器会话将在令牌过期后失效。"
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
            let independentWrites = pending.filter { IdeaAsset.isUploadPath($0.path) || $0.path == FamilyGift.key }
            // Ledger revisions depend only on earlier ledger writes.
            let ledgerWrites = pending.filter { $0.path == "/finance/ledger" }
            let otherWrites = pending.filter {
                $0.path != "/finance/ledger" && !IdeaAsset.isUploadPath($0.path) && $0.path != FamilyGift.key
            }
            var placeSyncAvailability: [PlayPlaceCategory: PlayPlaceSyncSupport] = [:]
            var quoteSyncSupport: PlayQuoteSyncSupport?
            var ledgerAvailable: Bool?
            var ideasAvailable: Bool?
            var giftsAvailable: Bool?
            for operation in independentWrites + ledgerWrites + otherWrites {
                guard identity == sessionID else { return }
                let isIdeaUpload = IdeaAsset.isUploadPath(operation.path)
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
                    if ideasAvailable == nil {
                        ideasAvailable = try await remote.ideaAssetsAvailable(accessToken: account.credentials.accessToken)
                    }
                    guard ideasAvailable == true else { continue }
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
                // A failed dependency stays queued; never replay later edits over it.
                if operation.problem != nil { break }
                do {
                    try await remote.sendOfflineOperation(operation, token: account.credentials.accessToken)
                    try await offlineStore.acknowledge(operation.id)
                } catch APIError.server(let status, _, let message, _) where (400..<500).contains(status) && status != 401 && status != 429 {
                    try await offlineStore.markProblem(operation.id, message: message)
                    if operation.path == "/finance/ledger" { ledgerAvailable = false; continue }
                    if isIdeaUpload || isGift { continue }
                    break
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
    case is URLError:
        "无法连接服务器，请检查网络后重试。"
    case let error as LocalizedError:
        error.errorDescription ?? "暂时无法完成操作，请重试。"
    default:
        "暂时无法完成操作，请重试。"
    }
}
