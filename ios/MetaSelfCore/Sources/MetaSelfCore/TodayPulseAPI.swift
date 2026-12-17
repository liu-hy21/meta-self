import Foundation

public struct TodayPulseCard: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let body: String
    public let targetCard: String?
    public let priority: Int
    public let sourceAgent: String
    public let status: String
    public let feedbackNote: String?
    public let expiresAt: Date
    public let createdAt: Date
}

extension APIClient {
    public func todayPulses(accessToken: String, refresh: Bool = false) async throws -> [TodayPulseCard] {
        var client = self
        if refresh && !offlineOnly { client.networkOnly = true }
        do {
            return try await client.send(["today", "pulse"], accessToken: accessToken)
        } catch {
            if let offlineStore, let bytes = await offlineStore.read("/today/pulse"),
               let cached: [TodayPulseCard] = try? decode(bytes) {
                return cached
            }
            return []
        }
    }

    public func sendTodayPulseFeedback(
        id: String,
        status: String,
        feedbackNote: String? = nil,
        accessToken: String
    ) async throws {
        var payload: [String: String] = ["status": status]
        if let feedbackNote, !feedbackNote.isEmpty { payload["feedbackNote"] = feedbackNote }
        let body = try JSONEncoder().encode(payload)
        if !offlineOnly {
            let _: TodayPulseCard = try await send(
                ["today", "pulse", id, "feedback"],
                method: "PUT",
                body: body,
                accessToken: accessToken
            )
        }
        if let offlineStore, let bytes = await offlineStore.read("/today/pulse"),
           var cached: [TodayPulseCard] = try? decode(bytes) {
            cached.removeAll { $0.id == id }
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            if let encoded = try? encoder.encode(["data": cached]) {
                try? await offlineStore.storeLocalResponse(encoded, key: "/today/pulse")
            }
        }
    }
}
