import Foundation

public struct OpsTelemetryEvent: Codable, Equatable, Identifiable, Sendable {
    public var id: String { clientId }
    public let clientId: String
    public let source: String
    public let category: String
    public let name: String
    public let level: String
    public let module: String?
    public let success: Bool
    public let durationMs: Int?
    public let errorCode: String?
    public let sessionId: String?
    public let props: [String: DotJSONValue]?
    public let occurredAt: Date

    public init(
        clientId: String = UUID().uuidString,
        source: String = "ios",
        category: String,
        name: String,
        level: String = "info",
        module: String? = nil,
        success: Bool = true,
        durationMs: Int? = nil,
        errorCode: String? = nil,
        sessionId: String? = nil,
        props: [String: DotJSONValue]? = nil,
        occurredAt: Date = Date()
    ) {
        self.clientId = clientId
        self.source = source
        self.category = category
        self.name = name
        self.level = level
        self.module = module
        self.success = success
        self.durationMs = durationMs
        self.errorCode = errorCode
        self.sessionId = sessionId
        self.props = props
        self.occurredAt = occurredAt
    }
}

public struct OpsAlert: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let code: String
    public let severity: String
    public let title: String
    public let detail: String
    public let source: String
    public var status: String
    public let occurrenceCount: Int
    public let firstSeenAt: Date
    public let lastSeenAt: Date
    public let resolvedAt: Date?
}

public struct OpsNote: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let content: String
    public let tag: String
    public let author: String
    public let createdAt: Date
}

public struct OpsSummary: Codable, Equatable, Sendable {
    public let window: String
    public let healthScore: Int
    public let totalEvents: Int
    public let apiSuccessRate: Double
    public let mcpCalls: Int
    public let openAlerts: Int
    public let apiP95Ms: Int
    public let llmCalls: Int
    public let alerts: [OpsAlert]
    public let notes: [OpsNote]

    public init(
        window: String = "7d",
        healthScore: Int = 100,
        totalEvents: Int = 0,
        apiSuccessRate: Double = 100,
        mcpCalls: Int = 0,
        openAlerts: Int = 0,
        apiP95Ms: Int = 0,
        llmCalls: Int = 0,
        alerts: [OpsAlert] = [],
        notes: [OpsNote] = []
    ) {
        self.window = window
        self.healthScore = healthScore
        self.totalEvents = totalEvents
        self.apiSuccessRate = apiSuccessRate
        self.mcpCalls = mcpCalls
        self.openAlerts = openAlerts
        self.apiP95Ms = apiP95Ms
        self.llmCalls = llmCalls
        self.alerts = alerts
        self.notes = notes
    }
}

public struct OpsEventRecord: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let source: String
    public let category: String
    public let name: String
    public let level: String
    public let module: String?
    public let success: Bool
    public let durationMs: Int?
    public let statusCode: Int?
    public let errorCode: String?
    public let occurredAt: Date
}

public struct OpsEventsPage: Codable, Equatable, Sendable {
    public let total: Int
    public let items: [OpsEventRecord]
}

public struct OpsBatchAck: Codable, Equatable, Sendable {
    public let accepted: Int
}

extension APIClient {
    public func uploadOpsEvents(_ events: [OpsTelemetryEvent], accessToken: String) async throws -> OpsBatchAck {
        struct Payload: Encodable { let events: [OpsTelemetryEvent] }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let body = try enc.encode(Payload(events: events))
        var client = self
        client.networkOnly = true
        return try await client.send(["ops", "events", "batch"], method: "POST", body: body, accessToken: accessToken)
    }

    public func opsSummary(window: String, accessToken: String) async throws -> OpsSummary {
        var client = self
        client.networkOnly = true
        return try await client.send(
            ["ops", "summary"],
            accessToken: accessToken,
            query: [URLQueryItem(name: "window", value: window)]
        )
    }

    public func opsEvents(source: String? = nil, level: String? = nil, limit: Int = 50, accessToken: String) async throws -> OpsEventsPage {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let source, !source.isEmpty { query.append(URLQueryItem(name: "source", value: source)) }
        if let level, !level.isEmpty { query.append(URLQueryItem(name: "level", value: level)) }
        var client = self
        client.networkOnly = true
        return try await client.send(["ops", "events"], accessToken: accessToken, query: query)
    }

    public func runOpsDiagnostics(accessToken: String) async throws -> OpsSummary {
        var client = self
        client.networkOnly = true
        return try await client.send(["ops", "diagnostics", "run"], method: "POST", body: Data("{}".utf8), accessToken: accessToken)
    }

    public func updateOpsAlert(id: String, status: String, accessToken: String) async throws -> OpsAlert {
        let body = try JSONEncoder().encode(["status": status])
        var client = self
        client.networkOnly = true
        return try await client.send(["ops", "alerts", id], method: "PATCH", body: body, accessToken: accessToken)
    }
}
