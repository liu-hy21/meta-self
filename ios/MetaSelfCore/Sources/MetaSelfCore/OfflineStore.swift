import CryptoKit
import Foundation

public enum OfflineError: LocalizedError {
    case unavailable, conflict, unsupported, invalidData
    public var errorDescription: String? {
        switch self {
        case .unavailable: "这份数据还没有下载到手机，请联网同步一次。"
        case .conflict: "服务器已有其他修改。本机内容已保留，请在同步设置中处理。"
        case .unsupported: "这个操作需要联网完成。"
        case .invalidData: "本机数据无法读取，原文件已保留，请重试。"
        }
    }
}

public struct OfflineOperation: Codable, Identifiable, Sendable {
    public let id: String
    public let path: String
    public let method: String
    public let body: Data
    public let base: Data?
    public let result: Data
    public let createdAt: Date
    public var problem: String?
}

public struct OfflineStatus: Sendable {
    public let responses: Int
    public let pending: [OfflineOperation]
    public let lastSync: Date?
    public let bytes: Int
}

/// A private durable replica, not URLCache. One atomic state write commits optimistic
/// records and their outbox together. Files are namespaced by server AND account.
public actor OfflineStore {
    private struct State: Codable {
        var responses: [String: Data] = [:]
        var pending: [OfflineOperation] = []
        var lastSync: Date?
        var recovered: [OfflineOperation]?
    }
    public let directory: URL
    private var state: State
    private let file: URL
    private var remoteMutationCount = 0

    public func mutationRevision() -> Int { remoteMutationCount }
    public func noteRemoteMutation() { remoteMutationCount += 1 }

    public static func hasExistingReplica(scope: String, root: URL? = nil) -> Bool {
        guard let base = try? root ?? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                              appropriateFor: nil, create: false)
            .appendingPathComponent("MetaSelfOffline", isDirectory: true) else { return false }
        let file = base
            .appendingPathComponent(Self.digest(Data(scope.utf8)), isDirectory: true)
            .appendingPathComponent("replica.json")
        return FileManager.default.fileExists(atPath: file.path)
    }

    public init(scope: String, root: URL? = nil) throws {
        let root = try root ?? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                     appropriateFor: nil, create: true)
            .appendingPathComponent("MetaSelfOffline", isDirectory: true)
        directory = root.appendingPathComponent(Self.digest(Data(scope.utf8)), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        file = directory.appendingPathComponent("replica.json")
        if FileManager.default.fileExists(atPath: file.path) {
            #if os(iOS)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: file.path)
            #endif
            do {
                var loaded = try JSONDecoder().decode(State.self, from: Data(contentsOf: file))
                let compacted = Self.coalesceChoreCompletions(loaded.pending)
                if compacted.count != loaded.pending.count {
                    loaded.pending = compacted
                    state = loaded
                    try? commit(loaded)
                } else {
                    state = loaded
                }
            }
            catch { throw OfflineError.invalidData }
        } else { state = State() }
    }

    public static func key(_ path: [String], query: [URLQueryItem] = []) -> String {
        var parts = URLComponents()
        parts.path = "/" + path.joined(separator: "/")
        if !query.isEmpty {
            parts.queryItems = query.sorted { ($0.name, $0.value ?? "") < ($1.name, $1.value ?? "") }
        }
        return parts.string ?? parts.path
    }

    public func read(_ key: String) -> Data? { state.responses[key] }

    public func assetURL(key: String, ext: String, expectedSize: Int? = nil) throws -> URL? {
        let url = assetPath(key: key, ext: ext)
        let manifest = url.appendingPathExtension("sha256")
        guard FileManager.default.fileExists(atPath: url.path),
              let checksum = try? String(contentsOf: manifest, encoding: .utf8) else { return nil }
        if let expectedSize, try url.resourceValues(forKeys: [.fileSizeKey]).fileSize != expectedSize { return nil }
        guard try fileDigest(url) == checksum else { return nil }
        return url
    }

    public func saveAsset(source: URL, key: String, ext: String) throws -> URL {
        let target = assetPath(key: key, ext: ext)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        let checksum = try fileDigest(source)
        let staging = directory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.copyItem(at: source, to: staging)
        defer { try? FileManager.default.removeItem(at: staging) }
        #if os(iOS)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: staging.path)
        #endif
        if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
        try FileManager.default.moveItem(at: staging, to: target)
        try Data(checksum.utf8).write(to: target.appendingPathExtension("sha256"), options: .atomic)
        return target
    }

    public func saveAsset(data: Data, key: String, ext: String) throws {
        let staging = directory.appendingPathComponent(UUID().uuidString)
        #if os(iOS)
        try data.write(to: staging, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: staging, options: .atomic)
        #endif
        defer { try? FileManager.default.removeItem(at: staging) }
        _ = try saveAsset(source: staging, key: key, ext: ext)
    }

    public func relationLivePhotoFiles(id: String, format: RelationLivePhotoFormat) throws -> RelationLivePhotoFiles? {
        guard let still = try assetURL(key: "relation-live/\(id)/still", ext: format.fileExtension),
              let video = try assetURL(key: "relation-live/\(id)/video", ext: "mov") else { return nil }
        return RelationLivePhotoFiles(format: format, still: still, video: video)
    }

    public func saveRelationLivePhotoFiles(_ files: RelationLivePhotoFiles, id: String) throws -> RelationLivePhotoFiles {
        let still = try saveAsset(source: files.still, key: "relation-live/\(id)/still", ext: files.format.fileExtension)
        let video = try saveAsset(source: files.video, key: "relation-live/\(id)/video", ext: "mov")
        return RelationLivePhotoFiles(format: files.format, still: still, video: video)
    }

    public func removeRelationLivePhotoDraft(_ id: UUID, format: RelationLivePhotoFormat) {
        for (part, ext) in [("still", format.fileExtension), ("video", "mov")] {
            let file = assetPath(key: "relation-live/\(id.uuidString)/\(part)", ext: ext)
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.removeItem(at: file.appendingPathExtension("sha256"))
        }
    }

    func archiveCredentialPhoto(data: Data, key: String, ext: String) throws {
        if let existing = try assetURL(key: key, ext: ext, expectedSize: data.count) {
            guard try fileDigest(existing) == Self.digest(data) else { throw OfflineError.conflict }
            return
        }
        try saveAsset(data: data, key: key, ext: ext)
    }

    private func assetPath(key: String, ext: String) -> URL {
        let suffix = ext.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return directory.appendingPathComponent("assets", isDirectory: true)
            .appendingPathComponent(Self.digest(Data(key.utf8)), isDirectory: true)
            .appendingPathComponent("file").appendingPathExtension(suffix)
    }

    private func fileDigest(_ url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var digest = SHA256()
        while let data = try file.read(upToCount: 1024 * 1024), !data.isEmpty { digest.update(data: data) }
        return digest.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public func removeAssetFile(key: String, ext: String) {
        let file = assetPath(key: key, ext: ext)
        try? FileManager.default.removeItem(at: file)
        try? FileManager.default.removeItem(at: file.appendingPathExtension("sha256"))
    }

    public func keysMatching(prefix: String, suffix: String) -> [String] {
        state.responses.keys.filter { $0.hasPrefix(prefix) && $0.hasSuffix(suffix) }
    }

    public func hasPendingOperation(paths: [String], ids: [String] = []) -> Bool {
        state.pending.contains { op in
            paths.contains(op.path) || ids.contains(op.id)
        }
    }

    public func pendingDeletedIDs(prefix: String) -> Set<String> {
        Set(
            state.pending
                .filter { $0.method == "DELETE" && $0.path.hasPrefix(prefix) }
                .map { String($0.path.dropFirst(prefix.count)) }
        )
    }

    /// Removes a deleted item directly from local cached responses (bypassing non-destructive merge),
    /// removes its cached binary file on disk, cancels any pending local upload for the same item,
    /// and enqueues a `DELETE` operation when offline so the server deletes it upon reconnect.
    public func applyLocalDeletion(
        itemID: String,
        deletePath: String,
        workspaceKeys: [String],
        nestedArrayField: String? = nil,
        cancelPendingPaths: [String] = [],
        cancelPendingIDs: [String] = [],
        deleteAsset: (key: String, ext: String)? = nil,
        enqueueRemoteDelete: Bool
    ) throws {
        var next = state

        for key in workspaceKeys {
            guard let bytes = next.responses[key],
                  var obj = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] else {
                continue
            }
            if let field = nestedArrayField,
               var dataDict = obj["data"] as? [String: Any],
               var items = dataDict[field] as? [[String: Any]] {
                let before = items.count
                items.removeAll { ($0["id"] as? String) == itemID }
                if items.count != before {
                    dataDict[field] = items
                    obj["data"] = dataDict
                    next.responses[key] = try JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
                }
            } else if var items = obj["data"] as? [[String: Any]] {
                let before = items.count
                items.removeAll { ($0["id"] as? String) == itemID }
                if items.count != before {
                    obj["data"] = items
                    next.responses[key] = try JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
                }
            }
        }

        let cancelledPendingUpload = next.pending.contains { op in
            op.method != "DELETE" && (cancelPendingPaths.contains(op.path) || cancelPendingIDs.contains(op.id))
        }
        if cancelledPendingUpload {
            next.pending.removeAll { op in
                op.method != "DELETE" && (cancelPendingPaths.contains(op.path) || cancelPendingIDs.contains(op.id))
            }
        }

        if let deleteAsset {
            removeAssetFile(key: deleteAsset.key, ext: deleteAsset.ext)
        }

        if enqueueRemoteDelete && !cancelledPendingUpload && !itemID.hasPrefix("local-") {
            let alreadyQueued = next.pending.contains { $0.method == "DELETE" && $0.path == deletePath }
            if !alreadyQueued {
                next.pending.append(
                    OfflineOperation(
                        id: UUID().uuidString.lowercased(),
                        path: deletePath,
                        method: "DELETE",
                        body: Data(),
                        base: nil,
                        result: Data(),
                        createdAt: .now
                    )
                )
            }
        }

        try commit(next)
        remoteMutationCount += 1
    }

    public func removeWardrobeItem(id: String) throws {
        try applyLocalDeletion(
            itemID: id,
            deletePath: WardrobeItem.key + "/" + id,
            workspaceKeys: [WardrobeItem.key],
            cancelPendingPaths: [WardrobeItem.key + "/" + id],
            cancelPendingIDs: [id],
            enqueueRemoteDelete: false
        )
    }

    public func save(_ bytes: Data, key: String) throws {
        // Remote refresh cannot overwrite a locally edited workspace.
        if key != "/work/speaking", key != IdeaAsset.key, key != WardrobeItem.key,
           state.pending.contains(where: { Self.workspace(for: $0.path) == key }) { return }
        var response = bytes
        if key == "/work/speaking", let previous = state.responses[key] {
            func rows(_ data: Data) throws -> [[String: Any]] {
                guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let values = object["data"] as? [[String: Any]] else { throw OfflineError.invalidData }
                return values
            }
            let local = try rows(previous)
            let ids = Set(local.compactMap { $0["id"] as? String })
            let merged = local + (try rows(bytes)).filter { !ids.contains($0["id"] as? String ?? "") }
            response = try JSONSerialization.data(withJSONObject: ["data": merged], options: [.sortedKeys])
        } else if key == IdeaAsset.key, let previous = state.responses[key] {
            let incoming = try IdeaEnvelope<[IdeaAsset]>.read(bytes)
            let local = try IdeaEnvelope<[IdeaAsset]>.read(previous)
            let ids = Set(local.map(\.id))
            response = try IdeaEnvelope(data: (local + incoming.filter { !ids.contains($0.id) })
                .sorted(by: IdeaAsset.newestFirst)).encoded()
        } else if key == WardrobeItem.key, let previous = state.responses[key] {
            let pendingDeletedIDs = Set(
                state.pending
                    .filter { $0.method == "DELETE" && $0.path.hasPrefix(WardrobeItem.key + "/") }
                    .map { String($0.path.dropFirst((WardrobeItem.key + "/").count)) }
            )
            let incoming = try GalleryEnvelope<[WardrobeItem]>.read(bytes)
                .filter { !pendingDeletedIDs.contains($0.id) }
            let ids = Set(incoming.map(\.id))
            let local = try GalleryEnvelope<[WardrobeItem]>.read(previous)
                .filter { !pendingDeletedIDs.contains($0.id) }
            let localSeason = Dictionary(uniqueKeysWithValues: local.map { ($0.id, $0.season) })
            let mergedIncoming = incoming.map { item in
                item.season == nil ? item.withSeason(localSeason[item.id] ?? nil) : item
            }
            response = try GalleryEnvelope(data: (mergedIncoming + local.filter { !ids.contains($0.id) })
                .sorted(by: WardrobeItem.newestFirst)).encoded()
        } else if key == "/work/assets", let previous = state.responses[key] {
            if let incomingEnv = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
               let incomingList = incomingEnv["data"] as? [[String: Any]],
               let prevEnv = try? JSONSerialization.jsonObject(with: previous) as? [String: Any],
               let prevList = prevEnv["data"] as? [[String: Any]] {
                let prevByID = Dictionary(
                    prevList.compactMap { item -> (String, [String: Any])? in
                        guard let id = item["id"] as? String else { return nil }
                        return (id, item)
                    },
                    uniquingKeysWith: { first, _ in first }
                )
                var mergedList = incomingList.map { remoteItem -> [String: Any] in
                    guard let id = remoteItem["id"] as? String, let localItem = prevByID[id] else { return remoteItem }
                    var combined = remoteItem
                    if combined["parsedAt"] == nil || combined["parsedAt"] is NSNull, let parsedAt = localItem["parsedAt"] {
                        combined["parsedAt"] = parsedAt
                    }
                    if combined["parserEngine"] == nil || combined["parserEngine"] is NSNull, let engine = localItem["parserEngine"] {
                        combined["parserEngine"] = engine
                    }
                    return combined
                }
                let incomingIDs = Set(incomingList.compactMap { $0["id"] as? String })
                let localOnly = prevList.filter { item in
                    guard let id = item["id"] as? String else { return false }
                    return !incomingIDs.contains(id)
                }
                if !localOnly.isEmpty {
                    mergedList.insert(contentsOf: localOnly, at: 0)
                }
                var mergedEnv = incomingEnv
                mergedEnv["data"] = mergedList
                response = try JSONSerialization.data(withJSONObject: mergedEnv, options: [.sortedKeys])
            }
        } else if key == Self.workWorkspaceKey, let previous = state.responses[key] {
            let savedCredentials = try Self.workPayload(previous).credentials
            if !savedCredentials.isEmpty {
                var incoming = try Self.workPayload(bytes)
                let ids = Set(incoming.credentials.compactMap { $0["id"] as? String })
                incoming.credentials.insert(contentsOf: savedCredentials.filter {
                    guard let id = $0["id"] as? String else { return false }
                    return !ids.contains(id)
                }, at: 0)
                response = try Self.encodeWorkPayload(incoming)
            }
        } else if key == Self.reimbursementKey, let previous = state.responses[key] {
            let old = try Self.reimbursementRows(previous)
            let fresh = try Self.reimbursementRows(response)
            let ids = Set(fresh.compactMap { $0["id"] as? String })
            let preserved = old.filter { row in
                guard let id = row["id"] as? String else { return false }
                return !ids.contains(id)
            }
            response = try JSONSerialization.data(withJSONObject: ["data": fresh + preserved], options: [.sortedKeys])
        } else if let previous = state.responses[key],
                  let merged = Self.mergePreservingLocalRecords(incoming: bytes, previous: previous) {
            response = merged
        }
        // Never allow a remote refresh to resurrect items that are locally queued for deletion.
        if key.hasPrefix("/relation/people/"), key.hasSuffix("/photos") {
            let pendingDeletedPhotoIDs = Set(
                state.pending
                    .filter { $0.method == "DELETE" && $0.path.hasPrefix("/relation/photo/") }
                    .map { String($0.path.dropFirst("/relation/photo/".count)) }
            )
            if !pendingDeletedPhotoIDs.isEmpty,
               var obj = try? JSONSerialization.jsonObject(with: response) as? [String: Any],
               var list = obj["data"] as? [[String: Any]] {
                list.removeAll { item in
                    guard let id = item["id"] as? String else { return false }
                    return pendingDeletedPhotoIDs.contains(id)
                }
                obj["data"] = list
                if let filtered = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]) {
                    response = filtered
                }
            }
        }
        guard state.responses[key] != response else { return }
        var next = state
        next.responses[key] = response
        try commit(next)
    }

    func rememberReimbursement(_ record: BodyReimbursement) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let row = try JSONSerialization.jsonObject(with: encoder.encode(record)) as? [String: Any] else {
            throw OfflineError.invalidData
        }
        let rows = try state.responses[Self.reimbursementKey].map(Self.reimbursementRows) ?? []
        let updated = [row] + rows.filter { $0["id"] as? String != record.id }
        try storeLocalResponse(JSONSerialization.data(withJSONObject: ["data": updated], options: [.sortedKeys]), key: Self.reimbursementKey)
    }

    /// Universal non-destructive merge: remote refresh can add new items, but never delete
    /// or wipe existing local offline records (arrays of objects with `id` either at `data`
    /// or inside top-level array fields of `data`).
    private static func mergePreservingLocalRecords(incoming: Data, previous: Data) -> Data? {
        guard let incomingObj = try? JSONSerialization.jsonObject(with: incoming) as? [String: Any],
              let prevObj = try? JSONSerialization.jsonObject(with: previous) as? [String: Any] else {
            return nil
        }

        // Case 1: { "data": [ { "id": ... }, ... ] }
        if let incomingArr = incomingObj["data"] as? [[String: Any]],
           let prevArr = prevObj["data"] as? [[String: Any]] {
            guard !prevArr.isEmpty else { return nil }
            let incomingIDs = Set(incomingArr.compactMap { $0["id"] as? String })
            let localOnly = prevArr.filter { item in
                guard let id = item["id"] as? String else { return false }
                return !incomingIDs.contains(id)
            }
            guard !localOnly.isEmpty else { return nil }
            var merged = incomingObj
            merged["data"] = incomingArr + localOnly
            return try? JSONSerialization.data(withJSONObject: merged, options: [.sortedKeys])
        }

        // Case 2: { "data": { "logs": [...], "items": [...], ... } }
        if var incomingDict = incomingObj["data"] as? [String: Any],
           let prevDict = prevObj["data"] as? [String: Any] {
            var changed = false
            for (field, prevVal) in prevDict {
                guard let prevArr = prevVal as? [[String: Any]], !prevArr.isEmpty else { continue }
                let incomingArr = (incomingDict[field] as? [[String: Any]]) ?? []
                let incomingIDs = Set(incomingArr.compactMap { $0["id"] as? String })
                let localOnly = prevArr.filter { item in
                    guard let id = item["id"] as? String else { return false }
                    return !incomingIDs.contains(id)
                }
                if !localOnly.isEmpty {
                    incomingDict[field] = incomingArr + localOnly
                    changed = true
                }
            }
            guard changed else { return nil }
            var merged = incomingObj
            merged["data"] = incomingDict
            return try? JSONSerialization.data(withJSONObject: merged, options: [.sortedKeys])
        }

        return nil
    }

    private static let reimbursementKey = key(["body", "reimbursements"])

    private static func reimbursementRows(_ bytes: Data) throws -> [[String: Any]] {
        guard let envelope = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let rows = envelope["data"] as? [[String: Any]] else { throw OfflineError.invalidData }
        return rows
    }

    func rememberCredentialPhoto(_ photo: WorkCredential) throws {
        let key = Self.workWorkspaceKey
        var workspace: WorkPayload = try state.responses[key].map { try Self.workPayload($0) } ?? ([:], [])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let record = try JSONSerialization.jsonObject(with: encoder.encode(photo)) as? [String: Any] else {
            throw OfflineError.invalidData
        }
        workspace.credentials.removeAll { $0["id"] as? String == photo.id }
        workspace.credentials.insert(record, at: 0)
        var next = state
        next.responses[key] = try Self.encodeWorkPayload(workspace)
        try commit(next)
    }

    private static let workWorkspaceKey = key(["work", "workspace"])
    private typealias WorkPayload = (data: [String: Any], credentials: [[String: Any]])

    private static func workPayload(_ bytes: Data) throws -> WorkPayload {
        guard let envelope = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let data = envelope["data"] as? [String: Any],
              let credentials = data["credentials"] as? [[String: Any]] else {
            throw OfflineError.invalidData
        }
        return (data, credentials)
    }

    private static func encodeWorkPayload(_ workspace: WorkPayload) throws -> Data {
        var data = workspace.data
        data["credentials"] = workspace.credentials
        if data["logs"] == nil { data["logs"] = [] }
        return try JSONSerialization.data(withJSONObject: ["data": data], options: [.sortedKeys])
    }

    public func status() -> OfflineStatus {
        OfflineStatus(responses: state.responses.count, pending: state.pending, lastSync: state.lastSync,
                      bytes: state.responses.values.reduce(0) { $0 + $1.count })
    }

    public func markSynced() throws {
        var next = state; next.lastSync = .now; try commit(next)
    }

    public func markProblem(_ id: String, message: String) throws {
        var next = state
        if let index = next.pending.firstIndex(where: { $0.id == id }) { next.pending[index].problem = message }
        try commit(next)
    }

    public func retry(_ id: String) throws {
        var next = state
        if let index = next.pending.firstIndex(where: { $0.id == id }) { next.pending[index].problem = nil }
        try commit(next)
    }

    public func acknowledge(_ id: String) throws {
        var next = state
        next.pending.removeAll { $0.id == id }
        try commit(next)
    }

    public func resolve(_ id: String, serverBase: String?, keepLocal: Bool) throws {
        guard let operation = state.pending.first(where: { $0.id == id }) else { return }
        let related = state.pending.filter { $0.path == operation.path }
        // Keep an independent recovery file before a user resolves local edits.
        let recovery = directory.appendingPathComponent("recovery-\(UUID().uuidString).json")
        let backup = try JSONEncoder().encode(related)
        #if os(iOS)
        try backup.write(to: recovery, options: [.atomic, .completeFileProtection])
        #else
        try backup.write(to: recovery, options: .atomic)
        #endif
        var next = state
        next.recovered = (next.recovered ?? []) + related
        next.pending.removeAll { $0.path == operation.path }
        if keepLocal {
            guard operation.method != "POST", let serverBase else { throw OfflineError.conflict }
            var merged: [String: Any] = [:]
            for item in related {
                let fields = try JSONSerialization.jsonObject(with: item.body) as? [String: Any] ?? [:]
                merged.merge(fields) { _, latest in latest }
            }
            next.pending.append(OfflineOperation(id: UUID().uuidString, path: operation.path, method: operation.method,
                body: try JSONSerialization.data(withJSONObject: merged, options: [.sortedKeys]),
                base: Data(serverBase.utf8), result: operation.result, createdAt: .now))
        }
        try commit(next)
    }

    public func exportReplica() throws -> URL {
        // A consistent point-in-time export, including pending operations.
        let url = directory.appendingPathComponent("MetaSelf-offline-export.json")
        #if os(iOS)
        try JSONEncoder().encode(state).write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try JSONEncoder().encode(state).write(to: url, options: .atomic)
        #endif
        return url
    }

    public static func supports(_ path: [String], method: String) -> Bool {
        let key = path.joined(separator: "/")
        if path == FamilyGift.path { return method == "POST" }
        if ["mind/profile", "work/profile"].contains(key) { return method == "PATCH" }
        if path.count == 3 && path.starts(with: ["play", "quotes"]) { return method == "PATCH" }
        if PlayPlaceCategory(mutationPath: key) != nil { return method == (path.count == 2 ? "POST" : "PATCH") }
        if ["mind/logs", "work/logs", "work/speaking", "family/chores", "family/support", "family/assets", "play/quotes"].contains(key) {
            return method == "POST"
        }
        if path.count == 4 && path.starts(with: ["family", "chores"]) && path.last == "completion" { return method == "PUT" }
        return path.count == 3 && path[0] == "family" && ["chores", "support", "assets"].contains(path[1]) && method == "PATCH"
    }

    private static func isChoreCompletion(_ path: String, method: String) -> Bool {
        method == "PUT" && path.hasPrefix("/family/chores/") && path.hasSuffix("/completion")
    }

    private static func coalesceChoreCompletions(_ operations: [OfflineOperation]) -> [OfflineOperation] {
        var latestIndexByPath: [String: Int] = [:]
        for (index, op) in operations.enumerated() where isChoreCompletion(op.path, method: op.method) {
            latestIndexByPath[op.path] = index
        }
        guard !latestIndexByPath.isEmpty else { return operations }
        return operations.enumerated().compactMap { index, op in
            if isChoreCompletion(op.path, method: op.method) {
                return latestIndexByPath[op.path] == index ? op : nil
            }
            return op
        }
    }

    /// Build a response with the same shape as the existing API so feature views
    /// consume the local record immediately. All queueable writes go through this,
    /// even online, to survive a crash between server commit and acknowledgement.
    public func enqueue(path: [String], method: String, body: Data) throws -> Data {
        guard Self.supports(path, method: method),
              var fields = try JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            throw OfflineError.unsupported
        }
        let pathKey = "/" + path.joined(separator: "/")
        let workspaceKey = Self.workspace(for: pathKey)
        let isSpeaking = workspaceKey == "/work/speaking"
        let isQuote = workspaceKey == "/play/quotes"
        let isSavedPlace = PlayPlaceCategory(mutationPath: workspaceKey) != nil
        let isAsset = workspaceKey == "/family/assets"
        let isGift = workspaceKey == FamilyGift.key
        let arrayResponse = isSpeaking || isQuote || isSavedPlace || isAsset || isGift || path.starts(with: ["family", "support"])
        var envelope: [String: Any]
        if let bytes = state.responses[workspaceKey],
           let cached = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] {
            envelope = cached
        } else if (isSpeaking || isQuote || isSavedPlace || isAsset || isGift) && method == "POST" {
            envelope = ["data": []]
        } else {
            throw OfflineError.unavailable
        }
        let operationID = UUID().uuidString
        for (key, value) in fields {
            if let text = value as? String { fields[key] = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? NSNull() : text.trimmingCharacters(in: .whitespacesAndNewlines) as Any }
        }
        let isProfile = path.last == "profile"
        let createdAt = Date.now
        let now = createdAt.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        var root = envelope["data"] as? [String: Any] ?? [:]
        var base: [String: Any]?
        let field = path[0] == "family" ? "items" : "logs"
        var items: [[String: Any]] = arrayResponse
            ? (envelope["data"] as? [[String: Any]] ?? [])
            : (root[field] as? [[String: Any]] ?? [])

        if isProfile {
            base = root["profile"] as? [String: Any]
            var merged = base ?? [:]
            for (key, value) in fields { merged[key] = value }
            if path[0] == "mind" { merged["updatedAt"] = now }
            fields = merged
            root["profile"] = merged
        } else if method == "PATCH" || method == "PUT" {
            let recordID = method == "PUT" ? path[path.count - 2] : path.last
            guard let index = items.firstIndex(where: { $0["id"] as? String == recordID }) else { throw OfflineError.unavailable }
            base = items[index]
            var merged = items[index]
            if method == "PUT" {
                let completed = fields["completed"] as? Bool ?? false
                merged["completedAt"] = completed ? now as Any : NSNull()
                merged["completedThisWeek"] = completed
            } else { for (key, value) in fields { merged[key] = value } }
            fields = merged; items[index] = merged
        } else {
            if !isSpeaking { fields["id"] = operationID }
            if isSpeaking || isQuote || isSavedPlace || isGift {
                fields["createdAt"] = now
            } else if path[0] == "family" && path[1] == "chores" {
                fields["doneOn"] = now; fields["completedAt"] = NSNull(); fields["completedThisWeek"] = false
            } else if path[0] != "family" { fields["writtenOn"] = now }
            items.insert(fields, at: 0)
        }
        if !isProfile {
            if arrayResponse { envelope["data"] = items }
            else { root[field] = items }
        }
        if !arrayResponse { envelope["data"] = root }
        let result = try JSONSerialization.data(withJSONObject: ["data": fields], options: [.sortedKeys])
        let operation = OfflineOperation(id: operationID, path: pathKey, method: method, body: body,
                                        base: try base.map { try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]) },
                                        result: result, createdAt: createdAt)
        var next = state
        next.responses[workspaceKey] = try JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys])
        if Self.isChoreCompletion(pathKey, method: method) {
            next.pending.removeAll { $0.method == "PUT" && $0.path == pathKey }
        }
        next.pending.append(operation)
        try commit(next)
        remoteMutationCount += 1
        return result
    }

    func enqueueLedger(_ change: LedgerChange) throws -> FinanceLedger {
        let current = try state.responses[APIClient.ledgerKey].map {
            try JSONDecoder().decode(LedgerEnvelope.self, from: $0).data
        } ?? FinanceLedger()
        let updated = try current.applying(change)
        let body = try JSONEncoder().encode(LedgerRequest(revision: current.revision, change: change))
        guard body.count <= 4_000_000 else { throw LedgerError.tooLarge }
        let response = try JSONEncoder().encode(LedgerEnvelope(data: updated))
        var next = state
        next.responses[APIClient.ledgerKey] = response
        next.pending.append(OfflineOperation(
            id: UUID().uuidString, path: APIClient.ledgerKey, method: "POST", body: body,
            base: nil, result: Data(), createdAt: .now
        ))
        try commit(next)
        remoteMutationCount += 1
        return updated
    }

    func enqueueIdea(text: String, image: Data?, format: IdeaAsset.Format?) throws -> IdeaAsset {
        let idea = IdeaAsset(id: UUID().uuidString.lowercased(), text: text, mime: format,
                             sizeBytes: image?.count ?? 0, sha256: Self.digest(image ?? Data()), createdAt: .now)
        let current = try state.responses[IdeaAsset.key].map(IdeaEnvelope<[IdeaAsset]>.read) ?? []
        let record = try IdeaEnvelope(data: idea).encoded()
        var next = state
        next.responses[IdeaAsset.key] = try IdeaEnvelope(data: [idea] + current).encoded()
        next.pending.append(OfflineOperation(id: idea.id, path: idea.assetKey, method: "PUT",
                                             body: record, base: nil, result: record, createdAt: idea.createdAt))
        // Keep the outbox and metadata small. The referenced image is durable before the record becomes visible.
        if let image, let format {
            try saveAsset(data: image, key: idea.assetKey, ext: format.fileExtension)
        }
        try commit(next)
        remoteMutationCount += 1
        return idea
    }

    func enqueueWardrobe(category: WardrobeCategory, season: WardrobeSeason = .transitional, name: String?, photos: [WardrobePhoto]) throws -> [WardrobeItem] {
        let added = photos.map { photo in
            WardrobeItem(id: UUID().uuidString.lowercased(), category: category, season: season, name: name, mime: photo.format,
                         sizeBytes: photo.bytes.count, sha256: Self.digest(photo.bytes), createdAt: .now)
        }
        let current = try state.responses[WardrobeItem.key].map(GalleryEnvelope<[WardrobeItem]>.read) ?? []
        var next = state
        next.responses[WardrobeItem.key] = try GalleryEnvelope(data: (added + current)
            .sorted(by: WardrobeItem.newestFirst)).encoded()
        for item in added {
            let record = try GalleryEnvelope(data: item).encoded()
            next.pending.append(OfflineOperation(id: item.id, path: item.assetKey, method: "PUT",
                                                 body: record, base: nil, result: record, createdAt: item.createdAt))
        }
        do {
            for (item, photo) in zip(added, photos) {
                try saveAsset(data: photo.bytes, key: item.assetKey, ext: item.mime.fileExtension)
            }
            try commit(next)
        } catch {
            for item in added {
                let file = assetPath(key: item.assetKey, ext: item.mime.fileExtension)
                try? FileManager.default.removeItem(at: file)
                try? FileManager.default.removeItem(at: file.appendingPathExtension("sha256"))
            }
            throw error
        }
        remoteMutationCount += 1
        return added
    }

    func updateWardrobeSeason(id: String, season: WardrobeSeason) throws -> [WardrobeItem] {
        let current = try state.responses[WardrobeItem.key].map(GalleryEnvelope<[WardrobeItem]>.read) ?? []
        let updated = current.map { $0.id == id ? $0.withSeason(season) : $0 }
        var next = state
        next.responses[WardrobeItem.key] = try GalleryEnvelope(data: updated).encoded()
        try commit(next)
        return updated
    }

    func storeLocalResponse(_ bytes: Data, key: String) throws {
        var next = state
        next.responses[key] = bytes
        try commit(next)
    }

    func enqueueBinaryUpload(id: String, path: String, body: Data, createdAt: Date = .now) throws {
        var next = state
        next.pending.removeAll { $0.id == id }
        next.pending.append(OfflineOperation(id: id, path: path, method: "POST",
                                             body: body, base: nil, result: body, createdAt: createdAt))
        try commit(next)
        remoteMutationCount += 1
    }

    private static func workspace(for path: String) -> String {
        if path == FamilyGift.key || path == "/work/speaking" { return path }
        if IdeaAsset.isUploadPath(path) { return IdeaAsset.key }
        if WardrobeItem.isUploadPath(path) { return WardrobeItem.key }
        if WorkAsset.isUploadPath(path) { return "/work/assets" }
        if path == "/digital-assets" || path.hasPrefix("/digital-assets/") { return "/digital-assets" }
        if path == "/family/kitchen" || path.hasPrefix("/family/kitchen/") { return "/family/kitchen" }
        if path.hasPrefix("/relation/photo/") { return "/relation/photos" }
        if path.hasPrefix("/work/credentials/upload/") { return "/work/workspace" }
        if path.hasPrefix("/body/reimbursements/upload/") { return "/body/reimbursements" }
        if path.hasPrefix("/body/exams/upload/") { return "/body/workspace?offline=1" }
        if path.hasPrefix("/play/videos/upload/") { return "/library/videos?page=1" }
        if path.hasPrefix("/relation/photos/upload/") { return "/relation/photos" }
        if path == APIClient.ledgerKey { return path }
        if path == "/play/quotes" || path.hasPrefix("/play/quotes/") { return "/play/quotes" }
        if let category = PlayPlaceCategory(mutationPath: path) { return "/play/" + category.rawValue }
        if path == "/family/assets" || path.hasPrefix("/family/assets/") { return "/family/assets" }
        if path.hasPrefix("/mind/") { return "/mind?page=1" }
        if path.hasPrefix("/work/") { return "/work/workspace" }
        if path.hasPrefix("/family/support") { return "/family/support" }
        if path == "/family/chores" || path.hasPrefix("/family/chores/") { return "/family/chores" }
        return path
    }

    private func commit(_ next: State) throws {
        let bytes = try JSONEncoder().encode(next)
        #if os(iOS)
        try bytes.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try bytes.write(to: file, options: .atomic)
        #endif
        state = next // Never publish an optimistic save before disk commit succeeds.
    }

    public static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
}
