import Foundation

public enum LibraryArticleTopic: String, CaseIterable, Identifiable, Sendable {
    case ai, business, finance, subjectivity

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .ai: "AI"
        case .business: "商业"
        case .finance: "财商"
        case .subjectivity: "主体性"
        }
    }
}

public struct LibraryArticle: Codable, Identifiable, Sendable {
    public let id: String
    public let body: String
}

extension APIClient {
    public func libraryArticles(_ topic: LibraryArticleTopic, accessToken: String) async throws -> [LibraryArticle] {
        try await send(["library", "articles", topic.rawValue], accessToken: accessToken)
    }

    public func addLibraryArticle(_ topic: LibraryArticleTopic, body: String, accessToken: String) async throws -> LibraryArticle {
        try await send(["library", "articles", topic.rawValue], method: "POST",
                       body: JSONEncoder().encode(["body": body]), accessToken: accessToken)
    }
}

extension APIClient {
    public func exportContext(accessToken: String) async throws -> Data {
        let request = try makeRequest(["context-export"], accept: "text/markdown", accessToken: accessToken)
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else {
            throw responseError(status: response.statusCode, bytes: data)
        }
        guard response.mimeType == "text/markdown" else { throw APIError.invalidResponse }
        return data
    }
}
