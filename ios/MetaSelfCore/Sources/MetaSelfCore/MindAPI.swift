import Foundation

public struct MindProfile: Codable, Sendable {
    public let emotionWords: String?
    public let emotionLevel: Int?
    public let psycheNote: String?
    public let stressNote: String?
    public let updatedAt: Date
}

public struct MindLog: Codable, Identifiable, Sendable {
    public let id: String
    public let emotion: String?
    public let psyche: String?
    public let writtenOn: Date
}

public struct MindWorkspace: Codable, Sendable {
    public var profile: MindProfile?
    public var logs: [MindLog]
    public var page: Int
    public var hasMore: Bool
}

public enum MindProfileUpdate: Encodable, Sendable {
    case emotion(words: String, level: Int?)
    case psyche(note: String, stress: String)

    private enum Field: String, CodingKey { case emotionWords, emotionLevel, psycheNote, stressNote }

    public func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: Field.self)
        switch self {
        case let .emotion(words, level):
            try fields.encode(words, forKey: .emotionWords)
            try fields.encode(level, forKey: .emotionLevel)
        case let .psyche(note, stress):
            try fields.encode(note, forKey: .psycheNote)
            try fields.encode(stress, forKey: .stressNote)
        }
    }
}

public struct MindGuide: Decodable, Sendable {
    public struct Reference: Decodable, Sendable {
        public let title: String
        public let url: URL
    }

    public let introduction: String
    public let harm: [[String]]
    public let traits: [[String]]
    public let traitsNote: String
    public let recognition: [[String]]
    public let responses: [[String]]
    public let safety: String
    public let references: [Reference]

    public static func load() throws -> MindGuide {
        guard let url = Bundle.module.url(forResource: "MindGuide", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}

extension APIClient {
    public func mindWorkspace(page: Int = 1, accessToken: String) async throws -> MindWorkspace {
        try await send(["mind"], accessToken: accessToken, query: [URLQueryItem(name: "page", value: String(page))])
    }

    public func saveMindProfile(_ update: MindProfileUpdate, accessToken: String) async throws -> MindProfile {
        try await send(["mind", "profile"], method: "PATCH", body: JSONEncoder().encode(update), accessToken: accessToken)
    }

    public func addMindLog(emotion: String, psyche: String, accessToken: String) async throws -> MindLog {
        let body = try JSONEncoder().encode(["emotion": emotion, "psyche": psyche])
        return try await send(["mind", "logs"], method: "POST", body: body, accessToken: accessToken)
    }
}
