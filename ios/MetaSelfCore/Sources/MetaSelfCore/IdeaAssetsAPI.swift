import Foundation

public enum GalleryImageFormat: String, Codable, Sendable {
    case png = "image/png"
    case jpeg = "image/jpeg"

    var fileExtension: String { self == .png ? "png" : "jpg" }
}

public struct IdeaAsset: Codable, Identifiable, Sendable {
    public typealias Format = GalleryImageFormat
    public static let maxImageBytes = 4 * 1024 * 1024
    public static let maxTextLength = 4_000
    public let id: String
    public let text: String
    public let mime: Format
    public let sizeBytes: Int
    public let sha256: String
    public let createdAt: Date

    static let path = ["personal", "ideas"]
    static let key = OfflineStore.key(path)
    var assetKey: String { Self.key + "/" + id }

    public static func isUploadPath(_ path: String) -> Bool {
        path.hasPrefix(key + "/")
    }

    static func newestFirst(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.createdAt == rhs.createdAt { return lhs.id > rhs.id }
        return lhs.createdAt > rhs.createdAt
    }
}

public enum IdeaAssetError: LocalizedError {
    case missingText, invalidImage

    public var errorDescription: String? {
        switch self {
        case .missingText: "请填写想法，最多 4000 字。"
        case .invalidImage: "无法读取图片，请重新选择。"
        }
    }
}

typealias IdeaEnvelope<Value: Codable> = GalleryEnvelope<Value>

struct GalleryEnvelope<Value: Codable>: Codable {
    let data: Value

    static func read(_ bytes: Data) throws -> Value {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(value) { return date }
            return try Date.ISO8601FormatStyle().parse(value)
        }
        return try decoder.decode(Self.self, from: bytes).data
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var value = encoder.singleValueContainer()
            try value.encode(date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        return try encoder.encode(self)
    }
}

extension APIClient {
    public func ideaAssetsAvailable(accessToken: String) async throws -> Bool {
        guard !offlineOnly else { return false }
        do {
            let (_, response) = try await perform(IdeaAsset.path, method: "HEAD", accessToken: accessToken)
            return response.value(forHTTPHeaderField: "X-MetaSelf-Ideas") == "1"
        } catch APIError.httpStatus(let status) where status == 404 || status == 405 {
            return false
        } catch APIError.server(let status, _, _, _) where status == 404 || status == 405 {
            return false
        }
    }

    public func ideaAssets(accessToken: String, refresh: Bool = false) async throws -> [IdeaAsset] {
        if let offlineStore, (!refresh || offlineOnly) {
            guard let bytes = await offlineStore.read(IdeaAsset.key) else { return [] }
            return try decode(bytes)
        }
        var client = self
        client.networkOnly = true
        let remote: [IdeaAsset] = try await client.send(IdeaAsset.path, accessToken: accessToken)
        guard let bytes = await offlineStore?.read(IdeaAsset.key) else { return remote }
        return try decode(bytes)
    }

    public func addIdea(text: String, image: Data, format: IdeaAsset.Format) async throws -> IdeaAsset {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf16.count <= IdeaAsset.maxTextLength else { throw IdeaAssetError.missingText }
        guard (1...IdeaAsset.maxImageBytes).contains(image.count) else { throw IdeaAssetError.invalidImage }
        guard let offlineStore else { throw OfflineError.unavailable }
        return try await offlineStore.enqueueIdea(text: text, image: image, format: format)
    }

    public func ideaImageFile(_ idea: IdeaAsset, accessToken: String) async throws -> URL {
        guard let offlineStore else { throw OfflineError.unavailable }
        if let url = try await offlineStore.assetURL(key: idea.assetKey, ext: idea.mime.fileExtension, expectedSize: idea.sizeBytes) {
            return url
        }
        guard !offlineOnly else { throw OfflineError.unavailable }
        let (data, response) = try await perform(IdeaAsset.path + [idea.id], accept: idea.mime.rawValue, accessToken: accessToken)
        guard response.mimeType == idea.mime.rawValue, data.count == idea.sizeBytes, OfflineStore.digest(data) == idea.sha256 else {
            throw APIError.invalidResponse
        }
        try await offlineStore.saveAsset(data: data, key: idea.assetKey, ext: idea.mime.fileExtension)
        guard let url = try await offlineStore.assetURL(key: idea.assetKey, ext: idea.mime.fileExtension, expectedSize: idea.sizeBytes) else {
            throw OfflineError.unavailable
        }
        return url
    }

    func uploadIdea(_ operation: OfflineOperation, token: String) async throws {
        let idea: IdeaAsset = try decode(operation.result)
        guard !offlineOnly,
              let photo = try await offlineStore?.assetURL(key: idea.assetKey, ext: idea.mime.fileExtension, expectedSize: idea.sizeBytes) else {
            throw OfflineError.unavailable
        }
        let saved: IdeaAsset = try await uploadGalleryImage(
            to: IdeaAsset.path + [idea.id], file: photo, format: idea.mime,
            fields: [("text", idea.text)], date: idea.createdAt, token: token
        )
        guard saved.id == idea.id, saved.text == idea.text, saved.sha256 == idea.sha256,
              saved.sizeBytes == idea.sizeBytes, saved.mime == idea.mime else { throw APIError.invalidResponse }
    }

    func uploadGalleryImage<Value: Decodable>(
        to path: [String], file: URL, format: GalleryImageFormat,
        fields: [(String, String)], date: Date, token: String
    ) async throws -> Value {
        let boundary = UUID().uuidString
        var body = Data()
        let createdAt = date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        for (name, value) in fields + [("createdAt", createdAt)] {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"image\"; filename=\"image.\(format.fileExtension)\"\r\nContent-Type: \(format.rawValue)\r\n\r\n".utf8))
        body.append(try Data(contentsOf: file, options: .mappedIfSafe))
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return try await send(path, method: "PUT", body: body,
                              contentType: "multipart/form-data; boundary=\(boundary)", accessToken: token)
    }
}
