import CryptoKit
import Foundation

public struct DigitalAsset: Codable, Identifiable, Sendable {
    public static let maximumBytes = 500 * 1024 * 1024 // 500 MB
    public static let chunkBytes = 16 * 1024 * 1024    // 16 MB per chunk

    public let id: String
    public let originalName: String
    public let sizeBytes: Int
    public let sha256: String
    public let createdAt: Date

    public var fileExtension: String { (originalName as NSString).pathExtension.lowercased() }
    fileprivate var cacheKey: String { "digital-asset/\(id)/\(sha256)" }
    public static func isUploadPath(_ path: String) -> Bool { path.hasPrefix("/digital-assets/upload/") }

    public init(id: String, originalName: String, sizeBytes: Int, sha256: String, createdAt: Date) {
        self.id = id
        self.originalName = originalName
        self.sizeBytes = sizeBytes
        self.sha256 = sha256
        self.createdAt = createdAt
    }
}

private struct PendingDigitalAssetUpload: Codable {
    let operationID: UUID
    let localItem: DigitalAsset
}

private struct DigitalAssetChunkInitRequest: Encodable {
    let operationId: String
    let originalName: String
    let totalBytes: Int
    let sha256: String
}

private struct DigitalAssetChunkInitResponse: Decodable {
    let uploadId: String?
    let existing: DigitalAsset?
}

public enum DigitalAssetError: LocalizedError {
    case invalidFile, invalidDownload, notDownloaded

    public var errorDescription: String? {
        switch self {
        case .invalidFile: "请选择名称有效、大小不超过 500 MB 的非空文件。"
        case .invalidDownload: "文件下载不完整，请重试。"
        case .notDownloaded: "此文件还未下载，联网后可保存到手机。"
        }
    }
}

public final class DigitalAssetDownload: Sendable {
    public let url: URL

    fileprivate init(source: URL, originalName: String) throws {
        let unsafe = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/\\:"))
        let name = originalName.components(separatedBy: unsafe).joined(separator: "_")
        guard !name.isEmpty, name != ".", name != "..", name.utf8.count <= 255 else {
            throw DigitalAssetError.invalidDownload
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
    public func digitalAssets(accessToken: String, refresh: Bool = false) async throws -> [DigitalAsset] {
        var client = self
        if refresh && !offlineOnly { client.networkOnly = true }
        let items: [DigitalAsset]
        do {
            items = try await client.send(["digital-assets"], accessToken: accessToken)
        } catch {
            if let offlineStore, let cached = try? await cachedDigitalAssets(in: offlineStore) {
                items = cached
            } else {
                items = []
            }
        }
        if let offlineStore {
            let pendingDeleted = await offlineStore.pendingDeletedIDs(prefix: "/digital-assets/")
            if !pendingDeleted.isEmpty {
                return items.filter { !pendingDeleted.contains($0.id) }
            }
        }
        return items
    }

    public func hasDownloadedDigitalAsset(_ asset: DigitalAsset) async -> Bool {
        guard let offlineStore else { return false }
        return (try? await offlineStore.assetURL(key: asset.cacheKey, ext: "bin", expectedSize: asset.sizeBytes)) != nil
    }

    public func uploadDigitalAsset(fileURL: URL, originalName: String, accessToken: String) async throws -> DigitalAsset {
        guard let offlineStore else { throw OfflineError.unavailable }
        let safeName = originalName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !safeName.isEmpty, safeName.utf8.count <= 190 else { throw DigitalAssetError.invalidFile }

        let values = try fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile != false,
              let sizeBytes = values.fileSize,
              sizeBytes > 0,
              sizeBytes <= DigitalAsset.maximumBytes else {
            throw DigitalAssetError.invalidFile
        }

        let sha256 = try Self.streamingSHA256(of: fileURL)
        let operationID = UUID()
        let localID = "local-\(operationID.uuidString.lowercased())"
        let localItem = DigitalAsset(
            id: localID,
            originalName: safeName,
            sizeBytes: sizeBytes,
            sha256: sha256,
            createdAt: .now
        )

        // Save file to local offline store first (offline-first ironclad rule)
        try await offlineStore.saveAsset(source: fileURL, key: localItem.cacheKey, ext: "bin")

        // Update local cached list immediately
        var current = (try? await cachedDigitalAssets(in: offlineStore)) ?? []
        current.removeAll { $0.id == localItem.id }
        current.insert(localItem, at: 0)
        try await storeDigitalAssets(current, in: offlineStore)

        // Enqueue for background / immediate sync
        let pending = PendingDigitalAssetUpload(operationID: operationID, localItem: localItem)
        let body = try JSONEncoder().encode(pending)
        try await offlineStore.enqueueBinaryUpload(
            id: operationID.uuidString.lowercased(),
            path: "/digital-assets/upload/\(operationID.uuidString.lowercased())",
            body: body,
            createdAt: .now
        )

        return localItem
    }

    func syncPendingDigitalAssetUpload(_ operation: OfflineOperation, token: String) async throws {
        guard !offlineOnly, let offlineStore else { throw OfflineError.unavailable }
        let pending = try JSONDecoder().decode(PendingDigitalAssetUpload.self, from: operation.body)
        guard let sourceURL = try await offlineStore.assetURL(
            key: pending.localItem.cacheKey,
            ext: "bin",
            expectedSize: pending.localItem.sizeBytes
        ) else {
            throw OfflineError.unavailable
        }

        let uploaded: DigitalAsset
        if pending.localItem.sizeBytes <= DigitalAsset.chunkBytes {
            uploaded = try await uploadDigitalAssetDirect(
                sourceURL: sourceURL,
                operationID: pending.operationID,
                originalName: pending.localItem.originalName,
                token: token
            )
        } else {
            uploaded = try await uploadDigitalAssetChunked(
                sourceURL: sourceURL,
                operationID: pending.operationID,
                originalName: pending.localItem.originalName,
                totalBytes: pending.localItem.sizeBytes,
                sha256: pending.localItem.sha256,
                token: token
            )
        }

        // Copy cached file under the server's permanent ID key
        try await offlineStore.saveAsset(source: sourceURL, key: uploaded.cacheKey, ext: "bin")

        // Replace local- item with server item in cached list
        var current = (try? await cachedDigitalAssets(in: offlineStore)) ?? []
        current.removeAll { $0.id == pending.localItem.id || $0.id == uploaded.id }
        current.insert(uploaded, at: 0)
        try await storeDigitalAssets(current, in: offlineStore)
    }

    private func uploadDigitalAssetDirect(
        sourceURL: URL,
        operationID: UUID,
        originalName: String,
        token: String
    ) async throws -> DigitalAsset {
        let boundary = "MetaSelf-\(UUID().uuidString)"
        let fileData = try Data(contentsOf: sourceURL, options: .mappedIfSafe)
        var body = Data()
        for (name, value) in [("operationId", operationID.uuidString.lowercased()), ("originalName", originalName)] {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(originalName)\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
        body.append(fileData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        return try await send(
            ["digital-assets"],
            method: "POST",
            body: body,
            contentType: "multipart/form-data; boundary=\(boundary)",
            accessToken: token
        )
    }

    private func uploadDigitalAssetChunked(
        sourceURL: URL,
        operationID: UUID,
        originalName: String,
        totalBytes: Int,
        sha256: String,
        token: String
    ) async throws -> DigitalAsset {
        let initBody = try JSONEncoder().encode(
            DigitalAssetChunkInitRequest(
                operationId: operationID.uuidString.lowercased(),
                originalName: originalName,
                totalBytes: totalBytes,
                sha256: sha256
            )
        )
        let initResp: DigitalAssetChunkInitResponse = try await send(
            ["digital-assets", "uploads", "init"],
            method: "POST",
            body: initBody,
            accessToken: token
        )
        if let existing = initResp.existing {
            return existing
        }
        guard let uploadId = initResp.uploadId else {
            throw APIError.invalidResponse
        }

        let handle = try FileHandle(forReadingFrom: sourceURL)
        defer { try? handle.close() }

        let chunkSize = DigitalAsset.chunkBytes
        var chunkIndex = 0
        var offset: UInt64 = 0
        while offset < UInt64(totalBytes) {
            try Task.checkCancellation()
            try handle.seek(toOffset: offset)
            let chunk = try handle.read(upToCount: chunkSize) ?? Data()
            guard !chunk.isEmpty else { break }
            _ = try await perform(
                ["digital-assets", "uploads", uploadId],
                method: "PUT",
                body: chunk,
                contentType: "application/octet-stream",
                accessToken: token,
                query: [URLQueryItem(name: "index", value: String(chunkIndex))]
            )
            offset += UInt64(chunk.count)
            chunkIndex += 1
        }

        return try await send(
            ["digital-assets", "uploads", uploadId, "complete"],
            method: "POST",
            body: Data("{}".utf8),
            accessToken: token
        )
    }

    public func downloadDigitalAsset(_ asset: DigitalAsset, accessToken: String) async throws -> DigitalAssetDownload {
        if let offlineStore,
           let cached = try await offlineStore.assetURL(key: asset.cacheKey, ext: "bin", expectedSize: asset.sizeBytes) {
            return try DigitalAssetDownload(source: cached, originalName: asset.originalName)
        }
        guard !offlineOnly else { throw DigitalAssetError.notDownloaded }

        let request = try makeRequest(["digital-assets", asset.id], accept: "*/*", accessToken: accessToken)
        let (temporary, response) = try await session.download(for: request)
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.httpStatus(http.statusCode)
        }
        let downloadedSize = (try? temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard downloadedSize == asset.sizeBytes else { throw DigitalAssetError.invalidDownload }

        if let offlineStore {
            try await offlineStore.saveAsset(source: temporary, key: asset.cacheKey, ext: "bin")
            if let saved = try await offlineStore.assetURL(key: asset.cacheKey, ext: "bin", expectedSize: asset.sizeBytes) {
                return try DigitalAssetDownload(source: saved, originalName: asset.originalName)
            }
        }
        return try DigitalAssetDownload(source: temporary, originalName: asset.originalName)
    }

    public func deleteDigitalAsset(_ asset: DigitalAsset, accessToken: String) async throws {
        let isLocalOnly = asset.id.hasPrefix("local-")
        let cancelUploadPath: String? = isLocalOnly
            ? "/digital-assets/upload/\(asset.id.dropFirst("local-".count))"
            : nil

        if !offlineOnly, !isLocalOnly {
            do {
                _ = try await perform(["digital-assets", asset.id], method: "DELETE", accessToken: accessToken)
            } catch APIError.server(404, _, _, _) {
                // Already removed on server; proceed to clean local cache.
            } catch APIError.httpStatus(404) {
                // Already removed on server; proceed to clean local cache.
            }
        }
        if let offlineStore {
            try await offlineStore.applyLocalDeletion(
                itemID: asset.id,
                deletePath: "/digital-assets/\(asset.id)",
                workspaceKeys: ["/digital-assets"],
                cancelPendingPaths: cancelUploadPath.map { [$0] } ?? [],
                cancelPendingIDs: isLocalOnly ? [String(asset.id.dropFirst("local-".count))] : [],
                deleteAsset: (key: asset.cacheKey, ext: "bin"),
                enqueueRemoteDelete: offlineOnly && !isLocalOnly
            )
        }
    }

    private func cachedDigitalAssets(in store: OfflineStore) async throws -> [DigitalAsset] {
        guard let bytes = await store.read("/digital-assets") else { return [] }
        return try decode(bytes)
    }

    private func storeDigitalAssets(_ assets: [DigitalAsset], in store: OfflineStore) async throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(["data": assets])
        try await store.storeLocalResponse(data, key: "/digital-assets")
    }

    private static func streamingSHA256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        let bufferSize = 4 * 1024 * 1024
        while true {
            let chunk = try handle.read(upToCount: bufferSize) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
