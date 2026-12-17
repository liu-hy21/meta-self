import Foundation

public enum WardrobeCategory: String, CaseIterable, Codable, Sendable {
    case outerwear, top, trousers, shoes, hat, accessories, other

    public var title: String {
        switch self {
        case .outerwear: "外套"
        case .top: "上衣"
        case .trousers: "裤子"
        case .shoes: "鞋子"
        case .hat: "帽子"
        case .accessories: "配饰"
        case .other: "其他"
        }
    }
}

public enum WardrobeSeason: String, CaseIterable, Codable, Sendable {
    case transitional, summer, winter

    public var title: String {
        switch self {
        case .transitional: "春秋"
        case .summer: "夏"
        case .winter: "冬"
        }
    }

    public static var current: Self {
        switch Calendar(identifier: .gregorian).component(.month, from: .now) {
        case 6...8: .summer
        case 12, 1, 2: .winter
        default: .transitional
        }
    }
}

public struct WardrobeItem: Codable, Identifiable, Sendable {
    public static let maxBatchCount = 12
    public static let maxNameLength = 60
    public let id: String
    public let category: WardrobeCategory
    public let season: WardrobeSeason?
    public let name: String?
    public let mime: GalleryImageFormat
    public let sizeBytes: Int
    public let sha256: String
    public let attributesJSON: Data?
    public let createdAt: Date

    public var effectiveSeason: WardrobeSeason { season ?? .transitional }
    public var title: String { name ?? category.title }
    static let path = ["play", "wardrobe"]
    static let key = OfflineStore.key(path)
    var assetKey: String { Self.key + "/" + id }

    public init(id: String, category: WardrobeCategory, season: WardrobeSeason? = .transitional, name: String?,
                mime: GalleryImageFormat, sizeBytes: Int, sha256: String, attributesJSON: Data? = nil, createdAt: Date) {
        self.id = id
        self.category = category
        self.season = season
        self.name = name
        self.mime = mime
        self.sizeBytes = sizeBytes
        self.sha256 = sha256
        self.attributesJSON = attributesJSON
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, category, season, name, mime, sizeBytes, sha256, attributes, createdAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        category = try c.decode(WardrobeCategory.self, forKey: .category)
        season = try c.decodeIfPresent(WardrobeSeason.self, forKey: .season)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        mime = try c.decode(GalleryImageFormat.self, forKey: .mime)
        sizeBytes = try c.decode(Int.self, forKey: .sizeBytes)
        sha256 = try c.decode(String.self, forKey: .sha256)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        if let raw = try? c.decodeIfPresent(WardrobeJSONValue.self, forKey: .attributes) {
            attributesJSON = try? JSONEncoder().encode(raw)
        } else {
            attributesJSON = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(category, forKey: .category)
        try c.encodeIfPresent(season, forKey: .season)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encode(mime, forKey: .mime)
        try c.encode(sizeBytes, forKey: .sizeBytes)
        try c.encode(sha256, forKey: .sha256)
        try c.encode(createdAt, forKey: .createdAt)
        if let attributesJSON, let raw = try? JSONDecoder().decode(WardrobeJSONValue.self, from: attributesJSON) {
            try c.encode(raw, forKey: .attributes)
        }
    }

    func withSeason(_ season: WardrobeSeason?) -> Self {
        Self(id: id, category: category, season: season, name: name,
             mime: mime, sizeBytes: sizeBytes, sha256: sha256, attributesJSON: attributesJSON, createdAt: createdAt)
    }

    public static func isUploadPath(_ path: String) -> Bool { path.hasPrefix(key + "/") }
    static func newestFirst(_ lhs: Self, _ rhs: Self) -> Bool {
        lhs.createdAt == rhs.createdAt ? lhs.id > rhs.id : lhs.createdAt > rhs.createdAt
    }
}

private enum WardrobeJSONValue: Codable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([WardrobeJSONValue])
    case object([String: WardrobeJSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Int.self) { self = .int(v) }
        else if let v = try? c.decode(Double.self) { self = .double(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([WardrobeJSONValue].self) { self = .array(v) }
        else if let v = try? c.decode([String: WardrobeJSONValue].self) { self = .object(v) }
        else { throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unsupported JSON") }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case let .bool(v): try c.encode(v)
        case let .int(v): try c.encode(v)
        case let .double(v): try c.encode(v)
        case let .string(v): try c.encode(v)
        case let .array(v): try c.encode(v)
        case let .object(v): try c.encode(v)
        }
    }
}

public struct WardrobePhoto: Sendable {
    let bytes: Data
    let format: GalleryImageFormat

    public init(bytes: Data, format: GalleryImageFormat) {
        self.bytes = bytes
        self.format = format
    }
}

public enum WardrobeError: LocalizedError {
    case nameTooLong, invalidPhotos

    public var errorDescription: String? {
        switch self {
        case .nameTooLong: "衣物名称最多 60 字。"
        case .invalidPhotos: "请选择 1–12 张可读取的衣物照片。"
        }
    }
}

extension APIClient {
    public func wardrobeAvailable(accessToken: String) async throws -> Bool {
        guard !offlineOnly else { return false }
        do {
            let (_, response) = try await perform(WardrobeItem.path, method: "HEAD", accessToken: accessToken)
            return response.value(forHTTPHeaderField: "X-MetaSelf-Wardrobe") == "1"
        } catch APIError.httpStatus(let status) where status == 404 || status == 405 {
            return false
        } catch APIError.server(let status, _, _, _) where status == 404 || status == 405 {
            return false
        }
    }

    public func wardrobeItems(accessToken: String, refresh: Bool = false) async throws -> [WardrobeItem] {
        if let offlineStore, !refresh || offlineOnly {
            guard let bytes = await offlineStore.read(WardrobeItem.key) else { return [] }
            return try decode(bytes)
        }
        var remote = self
        remote.networkOnly = true
        let items: [WardrobeItem] = try await remote.send(WardrobeItem.path, accessToken: accessToken)
        guard let bytes = await offlineStore?.read(WardrobeItem.key) else { return items }
        return try decode(bytes)
    }

    public func addWardrobeItems(category: WardrobeCategory, season: WardrobeSeason = .transitional, name: String?, photos: [WardrobePhoto]) async throws -> [WardrobeItem] {
        let title = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (title?.utf16.count ?? 0) <= WardrobeItem.maxNameLength else { throw WardrobeError.nameTooLong }
        guard (1...WardrobeItem.maxBatchCount).contains(photos.count),
              photos.allSatisfy({ (1...IdeaAsset.maxImageBytes).contains($0.bytes.count) }) else {
            throw WardrobeError.invalidPhotos
        }
        guard let offlineStore else { throw OfflineError.unavailable }
        return try await offlineStore.enqueueWardrobe(category: category, season: season, name: title == "" ? nil : title, photos: photos)
    }

    public func updateWardrobeItemSeason(id: String, season: WardrobeSeason) async throws -> [WardrobeItem] {
        guard let offlineStore else { throw OfflineError.unavailable }
        return try await offlineStore.updateWardrobeSeason(id: id, season: season)
    }

    public func deleteWardrobeItem(id: String, accessToken: String) async throws {
        let uploadPath = WardrobeItem.key + "/" + id
        let cachedItem: WardrobeItem? = if let offlineStore,
            let bytes = await offlineStore.read(WardrobeItem.key),
            let items = try? GalleryEnvelope<[WardrobeItem]>.read(bytes) {
            items.first { $0.id == id }
        } else {
            nil
        }
        let isPendingLocalUpload: Bool = if let offlineStore {
            await offlineStore.hasPendingOperation(paths: [uploadPath], ids: [id])
        } else {
            false
        }

        if !offlineOnly, !isPendingLocalUpload {
            do {
                _ = try await perform(WardrobeItem.path + [id], method: "DELETE", accessToken: accessToken)
            } catch APIError.server(404, _, _, _) {
                // Already removed on server; proceed to clean local cache.
            } catch APIError.httpStatus(404) {
                // Already removed on server; proceed to clean local cache.
            }
        }
        if let offlineStore {
            try await offlineStore.applyLocalDeletion(
                itemID: id,
                deletePath: uploadPath,
                workspaceKeys: [WardrobeItem.key],
                cancelPendingPaths: [uploadPath],
                cancelPendingIDs: [id],
                deleteAsset: cachedItem.map { (key: $0.assetKey, ext: $0.mime.fileExtension) },
                enqueueRemoteDelete: offlineOnly && !isPendingLocalUpload
            )
        }
    }

    public func wardrobeImageFile(_ item: WardrobeItem, accessToken: String) async throws -> URL {
        guard let offlineStore else { throw OfflineError.unavailable }
        let ext = item.mime.fileExtension
        if let url = try await offlineStore.assetURL(key: item.assetKey, ext: ext, expectedSize: item.sizeBytes) { return url }
        guard !offlineOnly else { throw OfflineError.unavailable }
        let (data, response) = try await perform(WardrobeItem.path + [item.id], accept: item.mime.rawValue, accessToken: accessToken)
        guard response.mimeType == item.mime.rawValue, data.count == item.sizeBytes, OfflineStore.digest(data) == item.sha256 else {
            throw APIError.invalidResponse
        }
        try await offlineStore.saveAsset(data: data, key: item.assetKey, ext: ext)
        guard let url = try await offlineStore.assetURL(key: item.assetKey, ext: ext, expectedSize: item.sizeBytes) else {
            throw OfflineError.unavailable
        }
        return url
    }

    func uploadWardrobeItem(_ operation: OfflineOperation, token: String) async throws {
        let item: WardrobeItem = try decode(operation.result)
        guard !offlineOnly,
              let file = try await offlineStore?.assetURL(key: item.assetKey, ext: item.mime.fileExtension, expectedSize: item.sizeBytes) else {
            throw OfflineError.unavailable
        }
        let saved: WardrobeItem = try await uploadGalleryImage(
            to: WardrobeItem.path + [item.id], file: file, format: item.mime,
            fields: [("name", item.name ?? ""), ("category", item.category.rawValue), ("season", item.effectiveSeason.rawValue)], date: item.createdAt, token: token
        )
        guard saved.id == item.id, saved.category == item.category, saved.name == item.name, saved.mime == item.mime,
              saved.sizeBytes == item.sizeBytes, saved.sha256 == item.sha256 else { throw APIError.invalidResponse }
    }
}
