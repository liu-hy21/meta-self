import Foundation

public enum PlayPlaceCategory: String, CaseIterable, Identifiable, Sendable {
    case dining = "restaurants"
    case outing = "outings"

    public var id: Self { self }

    public init?(mutationPath: String) {
        let parts = mutationPath.split(separator: "/")
        guard parts.count == 2 || parts.count == 3, parts.first == "play" else { return nil }
        self.init(rawValue: String(parts[1]))
    }
}

public enum PlayOutingRange: String, Codable, CaseIterable, Identifiable, Sendable {
    case nearby = "NEARBY"
    case away = "AWAY"

    public var id: Self { self }
}

public enum PlayPlaceSyncSupport: Sendable {
    case unavailable, records, outingRanges

    public func allows(_ operation: OfflineOperation) -> Bool {
        switch self {
        case .unavailable: false
        case .outingRanges: true
        case .records:
            PlayPlaceCategory(mutationPath: operation.path) != .outing ||
                (try? JSONDecoder().decode(OutingRangeMutation.self, from: operation.body))?.travelRange == nil
        }
    }

    private struct OutingRangeMutation: Decodable {
        let travelRange: PlayOutingRange?
    }
}

public struct PlaySavedPlace: Decodable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let location: String?
    public let note: String?
    public let createdAt: Date
    public let travelRange: PlayOutingRange?
    private let dishes: String?
    private let activity: String?

    public var recommendation: String? { dishes ?? activity }
}

public struct PlaySavedPlaceDraft: Equatable, Sendable {
    public var name: String
    public var recommendation: String
    public var location: String
    public var note: String
    public var travelRange: PlayOutingRange?

    public init(_ place: PlaySavedPlace? = nil) {
        name = place?.name ?? ""
        recommendation = place?.recommendation ?? ""
        location = place?.location ?? ""
        note = place?.note ?? ""
        travelRange = place?.travelRange
    }

    public var hasName: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public var validationMessage: String? {
        if !hasName { return "请输入名称。" }
        if name.utf16.count > 120 { return "名称最多 120 字符。" }
        if max(recommendation.utf16.count, location.utf16.count) > 240 { return "推荐内容和地址各可填写 240 字符。" }
        if note.utf16.count > 2_000 { return "到访笔记最多 2,000 字符。" }
        return nil
    }
}

extension APIClient {
    public func playSavedPlaces(_ category: PlayPlaceCategory, accessToken: String) async throws -> [PlaySavedPlace] {
        do {
            return try await send(["play", category.rawValue], accessToken: accessToken)
        } catch OfflineError.unavailable where offlineStore != nil && offlineOnly {
            return []
        }
    }

    public func playPlaceSyncSupport(_ category: PlayPlaceCategory, accessToken: String) async throws -> PlayPlaceSyncSupport {
        do {
            let (bytes, response) = try await perform(["play", category.rawValue], accessToken: accessToken)
            let _: [PlaySavedPlace] = try decode(bytes)
            return response.value(forHTTPHeaderField: "X-MetaSelf-Outing-Ranges") == "1" ? .outingRanges : .records
        } catch APIError.httpStatus(let status) where status == 404 || status >= 500 {
            return .unavailable
        } catch APIError.server(let status, _, _, _) where status == 404 || status >= 500 {
            return .unavailable
        }
    }

    public func savePlayPlace(
        _ category: PlayPlaceCategory, id: String?, draft: PlaySavedPlaceDraft, accessToken: String
    ) async throws -> PlaySavedPlace {
        if let message = draft.validationMessage { throw InvalidPlayPlace(message: message) }
        let recommendationKey = category == .dining ? "dishes" : "activity"
        var fields = [
            "name": draft.name, recommendationKey: draft.recommendation,
            "location": draft.location, "note": draft.note,
        ]
        if category == .outing, let range = draft.travelRange { fields["travelRange"] = range.rawValue }
        let path = ["play", category.rawValue] + (id.map { [$0] } ?? [])
        return try await send(path, method: id == nil ? "POST" : "PATCH",
                              body: JSONEncoder().encode(fields), accessToken: accessToken)
    }
}

private struct InvalidPlayPlace: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
