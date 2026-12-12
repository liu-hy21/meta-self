import Foundation

public enum PlayVideoCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case practice = "实战"
    case steady = "稳住"
    case ideas = "理念"

    public var id: String { rawValue }
}

public struct PlayVideo: Codable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let category: PlayVideoCategory
    public let mime: String
    public let sizeBytes: Int
    public let createdAt: Date
}

public struct PlayVideoPage: Codable, Sendable {
    public let videos: [PlayVideo]
    public let selected: PlayVideo?
    public let page: Int
    public let totalPages: Int
    public let total: Int
}

private struct PlayVideoEdit: Encodable {
    let title: String
    let category: PlayVideoCategory
}

public enum PlayVideoFileError: LocalizedError {
    case size
    case format
    case name

    public var errorDescription: String? {
        switch self {
        case .size: "请选择不超过 500 MB 的非空视频。"
        case .format: "支持 MP4、WebM 和 MOV。"
        case .name: "文件名太长，请缩短后重试。"
        }
    }
}

/// The last owner removes the download and any local player page.
public final class PlayVideoDownload: Sendable {
    public let url: URL
    private let persistent: Bool

    fileprivate init(url: URL, persistent: Bool = false) { self.url = url; self.persistent = persistent }

    deinit { if !persistent { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) } }
}

private struct PendingPlayVideoUpload: Codable {
    let id: String
    let fileName: String
    let title: String
    let category: PlayVideoCategory
    let mime: String
    let ext: String
    let sizeBytes: Int
}

extension APIClient {
    public func playVideos(page: Int = 1, selectedID: String? = nil, accessToken: String) async throws -> PlayVideoPage {
        var query = [URLQueryItem(name: "page", value: String(page))]
        if !networkOnly, let bytes = await offlineStore?.read(OfflineStore.key(["library", "videos"], query: query)) {
            let cached: PlayVideoPage = try decode(bytes)
            return PlayVideoPage(videos: cached.videos, selected: selectedID.flatMap { id in cached.videos.first { $0.id == id } } ?? cached.selected,
                                 page: cached.page, totalPages: cached.totalPages, total: cached.total)
        }
        if let selectedID { query.append(URLQueryItem(name: "id", value: selectedID)) }
        return try await send(["library", "videos"], accessToken: accessToken, query: query)
    }

    public func updatePlayVideo(
        id: String, title: String, category: PlayVideoCategory, accessToken: String
    ) async throws -> PlayVideo {
        let body = try JSONEncoder().encode(PlayVideoEdit(title: title, category: category))
        return try await send(["library", "videos", id], method: "PATCH", body: body, accessToken: accessToken)
    }

    public func uploadPlayVideo(
        file: URL, title: String, category: PlayVideoCategory, accessToken: String
    ) async throws -> PlayVideo {
        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }
        let ext = file.pathExtension.lowercased()
        let mime: String
        switch ext {
        case "mp4": mime = "video/mp4"
        case "mov": mime = "video/quicktime"
        case "webm": mime = "video/webm"
        default: throw PlayVideoFileError.format
        }
        guard file.lastPathComponent.utf16.count <= 255 else { throw PlayVideoFileError.name }
        let values = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true,
              let size = values.fileSize, (1...500 * 1024 * 1024).contains(size) else {
            throw PlayVideoFileError.size
        }

        if offlineOnly {
            return try await enqueueOfflinePlayVideo(file: file, title: title, category: category, mime: mime, ext: ext, size: size)
        }

        do {
            return try await performPlayVideoUpload(
                file: file, fileName: file.lastPathComponent, title: title, category: category, mime: mime, accessToken: accessToken
            )
        } catch is URLError {
            return try await enqueueOfflinePlayVideo(file: file, title: title, category: category, mime: mime, ext: ext, size: size)
        }
    }

    func syncPendingPlayVideoUpload(_ operation: OfflineOperation, token: String) async throws {
        guard !offlineOnly, let offlineStore else { throw OfflineError.unavailable }
        let pending = try JSONDecoder().decode(PendingPlayVideoUpload.self, from: operation.body)
        let key = "video/\(pending.id)/\(pending.sizeBytes)"
        guard let file = try await offlineStore.assetURL(key: key, ext: pending.ext, expectedSize: pending.sizeBytes) else {
            throw OfflineError.unavailable
        }
        let saved = try await performPlayVideoUpload(
            file: file, fileName: pending.fileName, title: pending.title,
            category: pending.category, mime: pending.mime, accessToken: token
        )
        let savedKey = "video/\(saved.id)/\(saved.sizeBytes)"
        _ = try? await offlineStore.saveAsset(source: file, key: savedKey, ext: pending.ext)
    }

    private func enqueueOfflinePlayVideo(
        file: URL, title: String, category: PlayVideoCategory, mime: String, ext: String, size: Int
    ) async throws -> PlayVideo {
        guard let offlineStore else { throw OfflineError.unavailable }
        let localID = "local-\(UUID().uuidString.lowercased())"
        let key = "video/\(localID)/\(size)"
        _ = try await offlineStore.saveAsset(source: file, key: key, ext: ext)
        let local = PlayVideo(
            id: localID, title: title.isEmpty ? file.lastPathComponent : title,
            category: category,
            mime: mime, sizeBytes: size, createdAt: .now
        )
        let payload = try JSONEncoder().encode(
            PendingPlayVideoUpload(
                id: localID, fileName: file.lastPathComponent, title: title,
                category: category, mime: mime, ext: ext, sizeBytes: size
            )
        )
        try await offlineStore.enqueueBinaryUpload(
            id: localID, path: "/play/videos/upload/\(localID)", body: payload, createdAt: local.createdAt
        )
        return local
    }

    private func performPlayVideoUpload(
        file: URL, fileName: String, title: String, category: PlayVideoCategory, mime: String, accessToken: String
    ) async throws -> PlayVideo {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        var request = try makeRequest(["library", "videos"], method: "POST", contentType: mime, accessToken: accessToken)
        request.setValue(fileName.addingPercentEncoding(withAllowedCharacters: allowed), forHTTPHeaderField: "X-MetaSelf-Video-Name")
        request.setValue(title.addingPercentEncoding(withAllowedCharacters: allowed), forHTTPHeaderField: "X-MetaSelf-Video-Title")
        request.setValue(category.rawValue.addingPercentEncoding(withAllowedCharacters: allowed), forHTTPHeaderField: "X-MetaSelf-Video-Category")

        let (bytes, response) = try await session.upload(for: request, fromFile: file)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard http.statusCode == 200 else { throw responseError(status: http.statusCode, bytes: bytes) }
        return try decodePlayVideo(bytes)
    }

    public func downloadPlayVideo(_ video: PlayVideo, accessToken: String) async throws -> PlayVideoDownload {
        let key = "video/\(video.id)/\(video.sizeBytes)"
        let suffix = video.mime == "video/webm" ? "webm" : video.mime == "video/quicktime" ? "mov" : "mp4"
        if let saved = try await offlineStore?.assetURL(key: key, ext: suffix, expectedSize: video.sizeBytes) {
            return PlayVideoDownload(url: saved, persistent: true)
        }
        if offlineOnly { throw OfflineError.unavailable }
        let request = try makeRequest(["library", "videos", video.id], accept: "video/*", accessToken: accessToken)
        let (temporary, response) = try await session.download(for: request)
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard http.statusCode == 200 else {
            let file = try FileHandle(forReadingFrom: temporary)
            defer { try? file.close() }
            let bytes = try file.read(upToCount: 65_536) ?? Data()
            throw responseError(status: http.statusCode, bytes: bytes)
        }
        let ext: String
        switch http.mimeType {
        case "video/mp4": ext = "mp4"
        case "video/quicktime": ext = "mov"
        case "video/webm": ext = "webm"
        default: throw APIError.invalidResponse
        }
        guard try temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize == video.sizeBytes else { throw APIError.invalidResponse }
        if let offlineStore {
            let saved = try await offlineStore.saveAsset(source: temporary, key: key, ext: ext)
            return PlayVideoDownload(url: saved, persistent: true)
        }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MetaSelfVideo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let saved = directory.appendingPathComponent("video.\(ext)")
        do {
            try FileManager.default.moveItem(at: temporary, to: saved)
            return PlayVideoDownload(url: saved)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    private func decodePlayVideo(_ bytes: Data) throws -> PlayVideo {
        struct Envelope: Decodable { let data: PlayVideo }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            return try Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(value)
        }
        guard let envelope = try? decoder.decode(Envelope.self, from: bytes) else { throw APIError.invalidResponse }
        return envelope.data
    }
}
