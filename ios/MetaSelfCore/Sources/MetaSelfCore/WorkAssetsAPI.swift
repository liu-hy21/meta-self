import CryptoKit
import Foundation

public struct WorkAsset: Codable, Identifiable, Sendable {
    public static let maximumBytes = 150 * 1024 * 1024

    public let id: String
    public let originalName: String
    public let sizeBytes: Int
    public let sha256: String
    public let createdAt: Date
    public let parsedAt: Date?
    public let parserEngine: String?

    public var isNativeMarkdown: Bool { ["md", "markdown", "mdx"].contains(fileExtension) }
    public var isParsed: Bool { parsedAt != nil || isNativeMarkdown }
    public var fileExtension: String { (originalName as NSString).pathExtension.lowercased() }
    fileprivate var cacheKey: String { "work-asset/\(id)/\(sha256)" }
    fileprivate var markdownCacheKey: String { "work-asset-md/\(id)/\(sha256)" }
    public static func isUploadPath(_ path: String) -> Bool { path.hasPrefix("/work/assets/upload/") }

    public init(
        id: String, originalName: String, sizeBytes: Int, sha256: String, createdAt: Date,
        parsedAt: Date? = nil, parserEngine: String? = nil
    ) {
        self.id = id
        self.originalName = originalName
        self.sizeBytes = sizeBytes
        self.sha256 = sha256
        self.createdAt = createdAt
        self.parsedAt = parsedAt
        self.parserEngine = parserEngine
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        originalName = try c.decode(String.self, forKey: .originalName)
        sizeBytes = try c.decode(Int.self, forKey: .sizeBytes)
        sha256 = try c.decode(String.self, forKey: .sha256)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        parsedAt = try c.decodeIfPresent(Date.self, forKey: .parsedAt)
        parserEngine = try c.decodeIfPresent(String.self, forKey: .parserEngine)
    }

    public func withParsed(at date: Date, engine: String) -> WorkAsset {
        WorkAsset(
            id: id, originalName: originalName, sizeBytes: sizeBytes,
            sha256: sha256, createdAt: createdAt, parsedAt: date, parserEngine: engine
        )
    }
}

public struct WorkAssetParseResult: Codable, Sendable {
    public let asset: WorkAsset
    public let markdown: String
    public let parsedAt: Date
    public let parserEngine: String
}

private struct WorkAssetMarkdownPayload: Codable, Sendable {
    let markdown: String
    let parsedAt: Date
    let parserEngine: String
}

private struct PendingWorkAssetUpload: Codable {
    let operationID: UUID
    let localItem: WorkAsset
}

public enum WorkAssetError: LocalizedError {
    case invalidFile, invalidDownload, notDownloaded

    public var errorDescription: String? {
        switch self {
        case .invalidFile: "请选择名称有效、大小不超过 150 MB 的非空文件。"
        case .invalidDownload: "文件下载不完整，请重试。"
        case .notDownloaded: "此文件还未下载，联网后可保存到手机。"
        }
    }
}

public final class WorkAssetDownload: Sendable {
    public let url: URL

    fileprivate init(source: URL, originalName: String) throws {
        let unsafe = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/\\:"))
        let name = originalName.components(separatedBy: unsafe).joined(separator: "_")
        guard !name.isEmpty, name != ".", name != "..", name.utf8.count <= 255 else {
            throw WorkAssetError.invalidDownload
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        var directoryAttributes: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        #if os(iOS)
        directoryAttributes[.protectionKey] = FileProtectionType.complete
        #endif
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: directoryAttributes)
        let destination = directory.appendingPathComponent(name)
        do {
            try FileManager.default.copyItem(at: source, to: destination)
            var attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o600]
            #if os(iOS)
            attributes[.protectionKey] = FileProtectionType.complete
            #endif
            try FileManager.default.setAttributes(attributes, ofItemAtPath: destination.path)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
        url = destination
    }

    deinit { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
}

extension APIClient {
    public func workAssets(accessToken: String, refresh: Bool = false) async throws -> [WorkAsset] {
        var client = self
        if refresh && !offlineOnly { client.networkOnly = true }
        return try await client.send(["work", "assets"], accessToken: accessToken)
    }

    public func uploadWorkAsset(file: URL, operationID: UUID, accessToken: String) async throws -> WorkAsset {
        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }

        let name = file.lastPathComponent.precomposedStringWithCanonicalMapping
        let values = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true, let size = values.fileSize,
              (1...WorkAsset.maximumBytes).contains(size), !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              name.unicodeScalars.count <= 191, name.utf8.count <= 255 else {
            throw WorkAssetError.invalidFile
        }

        // True offline-first: save locally & enqueue immediately (< 50ms); AppSession syncs in background when online.
        return try await enqueueOfflineWorkAsset(file: file, name: name, size: size, operationID: operationID)
    }

    func syncPendingWorkAssetUpload(_ operation: OfflineOperation, token: String) async throws {
        guard !offlineOnly, let offlineStore else { throw OfflineError.unavailable }
        let pending = try JSONDecoder().decode(PendingWorkAssetUpload.self, from: operation.body)
        let local = pending.localItem
        guard let file = try await offlineStore.assetURL(key: local.cacheKey, ext: local.fileExtension, expectedSize: local.sizeBytes) else {
            throw OfflineError.unavailable
        }
        _ = try await performWorkAssetUpload(
            file: file, name: local.originalName, size: local.sizeBytes,
            operationID: pending.operationID, accessToken: token, replacingLocalID: local.id
        )
    }

    private func enqueueOfflineWorkAsset(file: URL, name: String, size: Int, operationID: UUID) async throws -> WorkAsset {
        guard let offlineStore else { throw OfflineError.unavailable }
        let sha256 = try workAssetDigest(file)
        let localItem = WorkAsset(
            id: "local-\(operationID.uuidString.lowercased())",
            originalName: name,
            sizeBytes: size,
            sha256: sha256,
            createdAt: .now
        )
        _ = try await offlineStore.saveAsset(source: file, key: localItem.cacheKey, ext: localItem.fileExtension)
        try await offlineStore.rememberWorkAsset(localItem, replacingID: nil)
        let payload = try JSONEncoder().encode(PendingWorkAssetUpload(operationID: operationID, localItem: localItem))
        try await offlineStore.enqueueBinaryUpload(
            id: operationID.uuidString.lowercased(),
            path: "/work/assets/upload/\(operationID.uuidString.lowercased())",
            body: payload,
            createdAt: localItem.createdAt
        )
        return localItem
    }

    private func performWorkAssetUpload(
        file: URL, name: String, size: Int, operationID: UUID, accessToken: String, replacingLocalID: String?
    ) async throws -> WorkAsset {
        let headerCharacters = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        guard let encodedName = name.addingPercentEncoding(withAllowedCharacters: headerCharacters) else {
            throw WorkAssetError.invalidFile
        }
        var request = try makeRequest(
            ["work", "assets"], method: "POST", contentType: "application/octet-stream",
            accessToken: accessToken
        )
        request.setValue(encodedName, forHTTPHeaderField: "X-Work-Asset-Filename")
        request.setValue(operationID.uuidString, forHTTPHeaderField: "X-Work-Asset-Operation")
        let (bytes, response) = try await session.upload(for: request, fromFile: file)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw responseError(status: http.statusCode, bytes: bytes)
        }
        let item: WorkAsset = try decode(bytes)
        if let offlineStore {
            if item.sizeBytes == size, (try? workAssetDigest(file)) == item.sha256 {
                _ = try? await offlineStore.saveAsset(source: file, key: item.cacheKey, ext: item.fileExtension)
            }
            try? await offlineStore.rememberWorkAsset(item, replacingID: replacingLocalID)
            await offlineStore.noteRemoteMutation()
        }
        return item
    }

    public func downloadWorkAsset(_ item: WorkAsset, accessToken: String) async throws -> WorkAssetDownload {
        if let saved = try await cachedWorkAsset(item) {
            return try WorkAssetDownload(source: saved, originalName: item.originalName)
        }
        let source = try await fetchWorkAsset(item, accessToken: accessToken)
        defer { try? FileManager.default.removeItem(at: source) }
        if let offlineStore {
            _ = try await offlineStore.saveAsset(source: source, key: item.cacheKey, ext: item.fileExtension)
        }
        return try WorkAssetDownload(source: source, originalName: item.originalName)
    }

    public func cacheWorkAsset(_ item: WorkAsset, accessToken: String) async throws {
        guard let offlineStore else { throw OfflineError.unavailable }
        if try await cachedWorkAsset(item) != nil { return }
        let source = try await fetchWorkAsset(item, accessToken: accessToken)
        defer { try? FileManager.default.removeItem(at: source) }
        _ = try await offlineStore.saveAsset(source: source, key: item.cacheKey, ext: item.fileExtension)
    }

    public func parseWorkAssetOnServer(_ item: WorkAsset, accessToken: String) async throws -> WorkAssetParseResult {
        guard !offlineOnly else { throw OfflineError.unavailable }
        let result: WorkAssetParseResult = try await send(["work", "assets", item.id, "parse"], method: "POST", accessToken: accessToken)
        if let offlineStore {
            try? await offlineStore.saveAsset(data: Data(result.markdown.utf8), key: result.asset.markdownCacheKey, ext: "md")
            try? await offlineStore.rememberWorkAsset(result.asset, replacingID: item.id)
        }
        return result
    }

    public func saveLocalParsedWorkAsset(_ item: WorkAsset, markdown: String, engine: String) async throws -> WorkAsset {
        guard let offlineStore else { throw OfflineError.unavailable }
        let updated = item.withParsed(at: .now, engine: engine)
        try await offlineStore.saveAsset(data: Data(markdown.utf8), key: updated.markdownCacheKey, ext: "md")
        try await offlineStore.rememberWorkAsset(updated, replacingID: item.id)
        return updated
    }

    public func loadWorkAssetMarkdown(_ item: WorkAsset, accessToken: String) async throws -> String? {
        if let url = try await offlineStore?.assetURL(key: item.markdownCacheKey, ext: "md"),
           let data = try? Data(contentsOf: url),
           let text = String(data: data, encoding: .utf8) {
            return text
        }
        guard !offlineOnly, !item.id.hasPrefix("local-") else { return nil }
        let payload: WorkAssetMarkdownPayload = try await send(["work", "assets", item.id, "markdown"], accessToken: accessToken)
        try? await offlineStore?.saveAsset(data: Data(payload.markdown.utf8), key: item.markdownCacheKey, ext: "md")
        return payload.markdown
    }

    private func cachedWorkAsset(_ item: WorkAsset) async throws -> URL? {
        try await offlineStore?.assetURL(key: item.cacheKey, ext: item.fileExtension, expectedSize: item.sizeBytes)
    }

    private func fetchWorkAsset(_ item: WorkAsset, accessToken: String) async throws -> URL {
        if offlineOnly { throw WorkAssetError.notDownloaded }
        let request = try makeRequest(
            ["work", "assets", item.id], accept: "application/octet-stream", accessToken: accessToken
        )
        let (source, response) = try await session.download(for: request)
        do {
            guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
            guard (200..<300).contains(http.statusCode) else {
                let file = try? FileHandle(forReadingFrom: source)
                defer { try? file?.close() }
                let message = (try? file?.read(upToCount: 65_536)) ?? Data()
                throw responseError(status: http.statusCode, bytes: message)
            }
            let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize
            guard http.mimeType?.lowercased() == "application/octet-stream",
                  size == item.sizeBytes, (1...WorkAsset.maximumBytes).contains(item.sizeBytes),
                  try workAssetDigest(source) == item.sha256 else { throw WorkAssetError.invalidDownload }
            return source
        } catch {
            try? FileManager.default.removeItem(at: source)
            throw error
        }
    }
}

extension OfflineStore {
    fileprivate func rememberWorkAsset(_ item: WorkAsset, replacingID: String?) throws {
        let key = Self.key(["work", "assets"])
        var envelope: [String: Any]
        var assets: [[String: Any]]
        if let bytes = read(key),
           let parsed = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
           let list = parsed["data"] as? [[String: Any]] {
            envelope = parsed
            assets = list
        } else {
            envelope = [:]
            assets = []
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let record = try JSONSerialization.jsonObject(with: encoder.encode(item))
        guard let record = record as? [String: Any] else { return }
        assets.removeAll { ($0["id"] as? String) == item.id || (replacingID != nil && ($0["id"] as? String) == replacingID) }
        assets.insert(record, at: 0)
        envelope["data"] = assets
        try storeLocalResponse(JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys]), key: key)
    }
}

private func workAssetDigest(_ url: URL) throws -> String {
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    var hash = SHA256()
    while let bytes = try file.read(upToCount: 1024 * 1024), !bytes.isEmpty { hash.update(data: bytes) }
    return hash.finalize().map { String(format: "%02x", $0) }.joined()
}
