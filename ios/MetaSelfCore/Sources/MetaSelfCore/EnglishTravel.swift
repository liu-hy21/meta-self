import Foundation

public struct EnglishTravelScene: Decodable, Identifiable, Sendable {
    public struct Topic: Decodable, Identifiable, Sendable {
        public struct Phrase: Decodable, Sendable {
            public enum Role: String, Decodable, Sendable {
                case me, staff
            }

            public let en: String
            public let zh: String
            public let role: Role?
        }

        public let id: String
        public let title: String
        public let phrases: [Phrase]
    }

    public let id: String
    public let title: String
    public let subtitle: String
    public let topics: [Topic]

    public static func catalog() throws -> [EnglishTravelScene] {
        guard let resource = Bundle.module.url(forResource: "EnglishTravel", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([EnglishTravelScene].self, from: Data(contentsOf: resource))
    }
}
