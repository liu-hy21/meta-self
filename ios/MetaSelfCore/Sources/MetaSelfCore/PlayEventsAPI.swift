import Foundation

public enum CityEventCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case music
    case art
    case theater
    case market
    case festival
    case outdoor
    case commercial
    case culture
    case tech

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .music: "音乐演出"
        case .art: "艺术展览"
        case .theater: "戏剧演艺"
        case .market: "创意市集"
        case .festival: "城市节庆"
        case .outdoor: "体育户外"
        case .commercial: "商业活动"
        case .culture: "文化体验"
        case .tech: "科技展会"
        }
    }

    public var shortTitle: String {
        switch self {
        case .music: "演出"
        case .art: "展览"
        case .theater: "戏剧"
        case .market: "市集"
        case .festival: "节庆"
        case .outdoor: "户外"
        case .commercial: "商业"
        case .culture: "文化"
        case .tech: "展会"
        }
    }

    public var symbol: String {
        switch self {
        case .music: "music.mic"
        case .art: "photo.artframe"
        case .theater: "theatermasks"
        case .market: "bag"
        case .festival: "sparkles"
        case .outdoor: "figure.run"
        case .commercial: "storefront"
        case .culture: "building.columns"
        case .tech: "cpu"
        }
    }
}

public enum ChongqingDistrict: String, Codable, CaseIterable, Identifiable, Sendable {
    case yuzhong = "渝中区"
    case jiangbei = "江北区"
    case yubei = "渝北区"
    case nanan = "南岸区"
    case shapingba = "沙坪坝区"
    case jiulongpo = "九龙坡区"
    case dadukou = "大渡口区"
    case beibei = "北碚区"
    case banan = "巴南区"

    public var id: String { rawValue }
    public var title: String { rawValue }
}

public struct CityEventSource: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let sourceName: String
    public let sourceType: String
    public let sourceUrl: String?
    public let publishedAt: Date?
    public let collectedAt: Date?
    public let verifiedAt: Date?
    public let verificationStatus: String
}

public struct CityEvent: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let category: String
    public let description: String
    public let coverUrl: String?
    public let startTime: Date
    public let endTime: Date?
    public let venue: String
    public let district: String
    public let address: String?
    public let organizer: String?
    public let priceMin: Double?
    public let priceMax: Double?
    public let priceType: String
    public let participationType: String?
    public let registrationUrl: String?
    public let tags: [String]
    public let status: String
    public let lifecycle: String?
    public var isFavorite: Bool
    public var favoritedAt: Date?
    public let sources: [CityEventSource]

    public var categoryEnum: CityEventCategory? {
        CityEventCategory(rawValue: category)
    }

    public var effectiveEndTime: Date {
        endTime ?? startTime.addingTimeInterval(3 * 60 * 60)
    }

    public var isEnded: Bool {
        Date() > effectiveEndTime
    }

    public var formattedPrice: String {
        if priceType == "free" { return "免费" }
        if priceType == "unknown" { return "待定" }
        if let min = priceMin, let max = priceMax, max > min {
            return "¥\(Int(min))—\(Int(max))"
        }
        if let min = priceMin {
            return min <= 0 ? "免费" : "¥\(Int(min))起"
        }
        return "付费"
    }

    public var detailPriceText: String {
        if priceType == "free" { return "免费入场" }
        if priceType == "unknown" { return "费用待确认" }
        if let min = priceMin, let max = priceMax, max > min {
            return "¥\(Int(min))—\(Int(max))"
        }
        if let min = priceMin {
            return min <= 0 ? "免费入场" : "¥\(Int(min))起"
        }
        return "付费参与"
    }

    public var officialURL: URL? {
        if let raw = registrationUrl, let url = URL(string: raw), !raw.isEmpty {
            return url
        }
        for src in sources {
            if let raw = src.sourceUrl, let url = URL(string: raw), !raw.isEmpty {
                return url
            }
        }
        return nil
    }
}

private struct CityEventFavoriteReceipt: Decodable {
    let eventId: String
    let isFavorite: Bool
}

extension APIClient {
    public func playEvents(accessToken: String, refresh: Bool = false) async throws -> [CityEvent] {
        var client = self
        if refresh && !offlineOnly { client.networkOnly = true }
        do {
            return try await client.send(["play", "events"], accessToken: accessToken)
        } catch {
            if let offlineStore, let bytes = await offlineStore.read("/play/events"),
               let cached: [CityEvent] = try? decode(bytes) {
                return cached
            }
            throw error
        }
    }

    public func setCityEventFavorite(id: String, isFavorite: Bool, accessToken: String) async throws {
        let body = try JSONEncoder().encode(["isFavorite": isFavorite])
        if !offlineOnly {
            let _: CityEventFavoriteReceipt = try await send(
                ["play", "events", id, "favorite"],
                method: "PUT",
                body: body,
                accessToken: accessToken
            )
        }
        if let offlineStore, let bytes = await offlineStore.read("/play/events"),
           var cached: [CityEvent] = try? decode(bytes) {
            if let idx = cached.firstIndex(where: { $0.id == id }) {
                cached[idx].isFavorite = isFavorite
                cached[idx].favoritedAt = isFavorite ? .now : nil
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                if let encoded = try? encoder.encode(["data": cached]) {
                    try? await offlineStore.storeLocalResponse(encoded, key: "/play/events")
                }
            }
        }
    }
}
