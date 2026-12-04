import Foundation

public struct PlayGuide: Decodable, Sendable {
    public struct Stage: Decodable, Sendable, Identifiable {
        public var id: String { title }
        public let title: String
        public let time: String
        public let goal: String
        public let actions: [String]
        public let example: String
        public let next: String
        public let stop: String
        public let link: String?
    }

    public struct Category: Decodable, Sendable, Identifiable {
        public var id: String { key }
        public let key: String
        public let label: String
    }

    public let stages: [Stage]
    public let categories: [Category]

    public static func load() throws -> Self {
        guard let url = Bundle.module.url(forResource: "PlayGuide", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}

public struct PlayRhythmEntry: Codable, Sendable, Identifiable {
    public let id: String
    public let category: String
    public let title: String
    public let content: String
}

extension APIClient {
    public func createPlayTrip(fields: [String: String], accessToken: String) async throws -> PlayTrip {
        try await send(["play", "trips"], method: "POST", body: JSONEncoder().encode(fields), accessToken: accessToken)
    }

    public func createPlayTripEntry(tripID: String, fields: [String: String], accessToken: String) async throws -> PlayTripEntry {
        try await send(["play", "trips", tripID, "entries"], method: "POST",
                       body: JSONEncoder().encode(fields), accessToken: accessToken)
    }

    public func createPlayDistrict(fields: [String: String], accessToken: String) async throws -> PlayDistrict {
        try await send(["play", "districts"], method: "POST", body: JSONEncoder().encode(fields), accessToken: accessToken)
    }

    public func playRhythm(accessToken: String) async throws -> [PlayRhythmEntry] {
        try await send(["play", "rhythm"], accessToken: accessToken)
    }

    public func savePlayRhythm(id: String?, category: String, title: String, content: String,
                               accessToken: String) async throws -> PlayRhythmEntry {
        let fields = ["category": category, "title": title, "content": content]
        let path = ["play", "rhythm"] + (id.map { [$0] } ?? [])
        return try await send(path, method: id == nil ? "POST" : "PATCH",
                              body: JSONEncoder().encode(fields), accessToken: accessToken)
    }
}
