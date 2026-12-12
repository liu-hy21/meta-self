import Foundation

public enum PlayQuoteCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case wangChuan = "WANG_CHUAN"
    case other = "OTHER"
    case own = "OWN"
    case judgment = "JUDGMENT"

    public var id: Self { self }
}

public struct PlayQuote: Codable, Identifiable, Sendable {
    public static let textLimit = 50_000
    public static let authorLimit = 120

    public let id: String
    public let category: PlayQuoteCategory
    public let text: String
    public let author: String?
    public let createdAt: Date
    public let summaryDay: String?
}

public struct PlayQuoteSyncSupport: OptionSet, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let summaryDay = Self(rawValue: 1 << 0)
    public static let judgment = Self(rawValue: 1 << 1)
    public static let editing = Self(rawValue: 1 << 2)
}

extension APIClient {
    private static let quoteJudgmentHeader = "X-MetaSelf-Quote-Judgment"
    private static let quoteCategoriesProfile = "application/json; profile=\"urn:metaself:play-quotes:v2\""

    public func playQuotes(accessToken: String) async throws -> [PlayQuote] {
        do {
            return try await send(
                ["play", "quotes"], accept: Self.quoteCategoriesProfile, accessToken: accessToken,
                headers: [Self.quoteJudgmentHeader: "1"]
            )
        } catch OfflineError.unavailable where offlineOnly && offlineStore != nil {
            return []
        }
    }

    public func playQuoteSyncSupport(accessToken: String) async throws -> PlayQuoteSyncSupport {
        do {
            let (_, response) = try await perform(
                ["play", "quotes"], accept: Self.quoteCategoriesProfile, accessToken: accessToken
            )
            var support: PlayQuoteSyncSupport = []
            if response.value(forHTTPHeaderField: "X-MetaSelf-Quote-Summary-Day") == "1" { support.insert(.summaryDay) }
            if response.value(forHTTPHeaderField: Self.quoteJudgmentHeader) == "1" { support.insert(.judgment) }
            if response.value(forHTTPHeaderField: "X-MetaSelf-Quote-Editing") == "1" { support.insert(.editing) }
            return support
        } catch APIError.httpStatus(let status) where status == 404 || status >= 500 {
            return []
        } catch APIError.server(let status, _, _, _) where status == 404 || status >= 500 {
            return []
        }
    }

    public func addPlayQuote(
        category: PlayQuoteCategory, text: String, author: String?, summaryDay: String? = nil, accessToken: String
    ) async throws -> PlayQuote {
        try await savePlayQuote(id: nil, category: category, text: text, author: author, summaryDay: summaryDay,
                                accessToken: accessToken)
    }

    public func updatePlayQuote(
        _ quote: PlayQuote, text: String, author: String?, summaryDay: String? = nil, accessToken: String
    ) async throws -> PlayQuote {
        try await savePlayQuote(id: quote.id, category: quote.category, text: text, author: author, summaryDay: summaryDay,
                                accessToken: accessToken)
    }

    private func savePlayQuote(
        id: String?, category: PlayQuoteCategory, text: String, author: String?, summaryDay: String?, accessToken: String
    ) async throws -> PlayQuote {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let attribution = category == .other ? author?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        guard !body.isEmpty, body.utf16.count <= PlayQuote.textLimit,
              (attribution?.utf16.count ?? 0) <= PlayQuote.authorLimit else {
            throw InvalidPlayQuote()
        }
        let input = PlayQuoteInput(
            category: category, text: body, author: attribution?.isEmpty == true ? nil : attribution,
            summaryDay: category == .own ? summaryDay : nil
        )
        let path = ["play", "quotes"] + (id.map { [$0] } ?? [])
        return try await send(path, method: id == nil ? "POST" : "PATCH",
                              body: JSONEncoder().encode(input), accessToken: accessToken)
    }
}

private struct InvalidPlayQuote: LocalizedError {
    var errorDescription: String? { "请输入有效的名言正文和作者。" }
}

extension OfflineOperation {
    public var requiredQuoteSupport: PlayQuoteSyncSupport {
        guard path == "/play/quotes" || path.hasPrefix("/play/quotes/") else { return [] }
        var required: PlayQuoteSyncSupport = method == "PATCH" ? .editing : []
        if let quote = try? JSONDecoder().decode(PlayQuoteInput.self, from: body) {
            if quote.category == .judgment { required.insert(.judgment) }
            if quote.summaryDay != nil { required.insert(.summaryDay) }
        }
        return required
    }
}

private struct PlayQuoteInput: Codable {
    let category: PlayQuoteCategory
    let text: String
    let author: String?
    let summaryDay: String?

    private enum CodingKeys: CodingKey { case category, text, author, summaryDay }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(category, forKey: .category)
        try fields.encode(text, forKey: .text)
        try fields.encode(author, forKey: .author)
        try fields.encodeIfPresent(summaryDay, forKey: .summaryDay)
    }
}
