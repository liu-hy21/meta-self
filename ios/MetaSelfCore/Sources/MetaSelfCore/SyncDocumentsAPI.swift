import Foundation

public struct SyncDocumentEnvelope: Decodable, Sendable {
    public let key: String
    public let exists: Bool
    public let payload: DotJSONValue?
    public let updatedAt: Date?
}

public struct SyncDocumentReceipt: Decodable, Sendable {
    public let key: String
    public let updatedAt: Date
}

extension APIClient {
    public func fetchSyncDocument(key: String, accessToken: String) async throws -> Data? {
        var client = self
        client.networkOnly = true
        let env: SyncDocumentEnvelope = try await client.send(["sync", "documents", key], accessToken: accessToken)
        guard env.exists, let payload = env.payload, payload != .null else { return nil }
        return try JSONEncoder().encode(payload)
    }

    public func putSyncDocument(key: String, rawJSONPayload: Data, accessToken: String) async throws {
        // Wrap raw JSON object/array directly inside {"payload": <rawJSONPayload>} without re-encoding keys/types
        var body = Data("{\"payload\":".utf8)
        body.append(rawJSONPayload)
        body.append(Data("}".utf8))
        var client = self
        client.networkOnly = true
        let _: SyncDocumentReceipt = try await client.send(
            ["sync", "documents", key],
            method: "PUT",
            body: body,
            accessToken: accessToken
        )
    }

    public func updateWidgetClientState(
        weatherLow: Int?,
        weatherHigh: Int?,
        weatherRain: Bool,
        outfitConfirmed: Bool,
        outfitDay: String,
        accessToken: String
    ) async throws {
        struct Payload: Encodable {
            let weatherLow: Int?
            let weatherHigh: Int?
            let weatherRain: Bool
            let outfitConfirmed: Bool
            let outfitDay: String
        }
        struct Ok: Decodable { let ok: Bool }
        let body = try JSONEncoder().encode(
            Payload(
                weatherLow: weatherLow,
                weatherHigh: weatherHigh,
                weatherRain: weatherRain,
                outfitConfirmed: outfitConfirmed,
                outfitDay: outfitDay
            )
        )
        var client = self
        client.networkOnly = true
        let _: Ok = try await client.send(["widget", "status"], method: "PUT", body: body, accessToken: accessToken)
    }
}
