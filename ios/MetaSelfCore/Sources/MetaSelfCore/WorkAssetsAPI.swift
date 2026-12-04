import CryptoKit
import Foundation

public struct WorkAsset: Codable, Identifiable, Sendable {
    public static let maximumBytes = 50 * 1024 * 1024

    public let id: String
    public let originalName: String
    public let sizeBytes: Int
    public let sha256: String
    public let createdAt: Date

    public var fileExtension: String { (originalName as NSString).pathExtension.lowercased() }
    fileprivate var cacheKey: String { "work-asset/\(id)/\(sha256)" }
}

public enum WorkAssetError: LocalizedError {
    case invalidFile, invalidDownload, notDownloaded

    public var errorDescription: String? {
        switch self {
        case .invalidFile: "请选择名称有效、大小不超过 50 MB 的非空文件。"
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
        if offlineOnly { throw OfflineError.unavailable }
        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }

        let name = file.lastPathComponent.precomposedStringWithCanonicalMapping
        let values = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true, let size = values.fileSize,
              (1...WorkAsset.maximumBytes).contains(size), !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              name.unicodeScalars.count <= 191, name.utf8.count <= 255 else {
            throw WorkAssetError.invalidFile
        }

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
            try? await offlineStore.rememberWorkAsset(item)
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
    fileprivate func rememberWorkAsset(_ item: WorkAsset) throws {
        let key = Self.key(["work", "assets"])
        guard let bytes = read(key),
              var envelope = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              var assets = envelope["data"] as? [[String: Any]] else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let record = try JSONSerialization.jsonObject(with: encoder.encode(item))
        guard let record = record as? [String: Any] else { return }
        assets.removeAll { ($0["id"] as? String) == item.id }
        assets.insert(record, at: 0)
        envelope["data"] = assets
        try save(JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys]), key: key)
    }
}

private func workAssetDigest(_ url: URL) throws -> String {
    let file = try FileHandle(forReadingFrom: url)
    defer { try? file.close() }
    var hash = SHA256()
    while let bytes = try file.read(upToCount: 1024 * 1024), !bytes.isEmpty { hash.update(data: bytes) }
    return hash.finalize().map { String(format: "%02x", $0) }.joined()
}
