import Foundation

public enum PlayQuoteCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case wangChuan = "WANG_CHUAN"
    case other = "OTHER"

    public var id: Self { self }
}

public struct PlayQuote: Codable, Identifiable, Sendable {
    public static let textLimit = 2_000
    public static let authorLimit = 120

    public let id: String
    public let category: PlayQuoteCategory
    public let text: String
    public let author: String?
    public let createdAt: Date
}

extension APIClient {
    public func playQuotes(accessToken: String) async throws -> [PlayQuote] {
        do {
            return try await send(["play", "quotes"], accessToken: accessToken)
        } catch OfflineError.unavailable where offlineOnly && offlineStore != nil {
            return []
        }
    }

    public func addPlayQuote(
        category: PlayQuoteCategory, text: String, author: String?, accessToken: String
    ) async throws -> PlayQuote {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let attribution = category == .other ? author?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        guard !body.isEmpty, body.utf16.count <= PlayQuote.textLimit,
              (attribution?.utf16.count ?? 0) <= PlayQuote.authorLimit else {
            throw InvalidPlayQuote()
        }
        let input = PlayQuoteInput(category: category, text: body, author: attribution?.isEmpty == true ? nil : attribution)
        return try await send(
            ["play", "quotes"], method: "POST", body: JSONEncoder().encode(input), accessToken: accessToken
        )
    }
}

private struct InvalidPlayQuote: LocalizedError {
    var errorDescription: String? { "请输入有效的名言正文和作者。" }
}

private struct PlayQuoteInput: Encodable {
    let category: PlayQuoteCategory
    let text: String
    let author: String?
}
