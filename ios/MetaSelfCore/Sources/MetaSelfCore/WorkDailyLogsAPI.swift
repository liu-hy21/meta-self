import Foundation

public struct RemoteWorkDailyLog: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let dateKey: String
    public let content: String
    public let createdAt: Date
    public let updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id
        case dateKey = "date_key"
        case content
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

extension APIClient {
    public func workDailyLogs(accessToken: String) async throws -> [RemoteWorkDailyLog] {
        var client = self
        client.networkOnly = true
        return try await client.send(["work", "daily-logs"], accessToken: accessToken)
    }

    public func upsertWorkDailyLog(dateKey: String, content: String, accessToken: String) async throws {
        let body = try JSONEncoder().encode(["dateKey": dateKey, "content": content])
        var client = self
        client.networkOnly = true
        let _: [String: DotJSONValue] = try await client.send(["work", "daily-logs"], method: "POST", body: body, accessToken: accessToken)
    }
}
