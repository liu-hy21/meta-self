import CryptoKit
import Foundation
import MetaSelfCore
import Observation

@MainActor
@Observable
final class TelemetryStore {
    private static var cache: [String: TelemetryStore] = [:]
    static var active: TelemetryStore?

    static func shared(for scope: String) -> TelemetryStore {
        if let existing = cache[scope] {
            active = existing
            return existing
        }
        let store = TelemetryStore(scope: scope)
        cache[scope] = store
        active = store
        return store
    }

    let scope: String
    var pendingEvents: [OpsTelemetryEvent] = []
    var recentLocalEvents: [OpsTelemetryEvent] = []
    var isFlushing = false

    private(set) var sessionId = UUID().uuidString
    private var foregroundStartedAt: Date?
    private let fileURL: URL
    private let maxQueueSize = 5000
    private let maxRecentSize = 200

    private struct Envelope: Codable {
        var pending: [OpsTelemetryEvent]
        var recent: [OpsTelemetryEvent]
    }

    private init(scope: String) {
        self.scope = scope
        let digest = SHA256.hash(data: Data(scope.utf8)).map { String(format: "%02x", $0) }.joined()
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("MetaSelfOps", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("\(digest).json")

        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? Self.decoder.decode(Envelope.self, from: data) {
            self.pendingEvents = Array(decoded.pending.suffix(maxQueueSize))
            self.recentLocalEvents = Array(decoded.recent.suffix(maxRecentSize))
        }
    }

    private static var encoder: JSONEncoder {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        return enc
    }

    private static var decoder: JSONDecoder {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }

    private func persist() {
        let env = Envelope(pending: pendingEvents, recent: recentLocalEvents)
        if let data = try? Self.encoder.encode(env) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    func track(
        source: String = "ios",
        category: String,
        name: String,
        level: String = "info",
        module: String? = nil,
        success: Bool = true,
        durationMs: Int? = nil,
        errorCode: String? = nil,
        props: [String: String]? = nil
    ) {
        let mappedProps = props?.mapValues { DotJSONValue.string($0) }
        let event = OpsTelemetryEvent(
            source: source,
            category: category,
            name: name,
            level: level,
            module: module,
            success: success,
            durationMs: durationMs,
            errorCode: errorCode,
            sessionId: sessionId,
            props: mappedProps,
            occurredAt: Date()
        )
        pendingEvents.append(event)
        if pendingEvents.count > maxQueueSize {
            pendingEvents.removeFirst(pendingEvents.count - maxQueueSize)
        }
        recentLocalEvents.insert(event, at: 0)
        if recentLocalEvents.count > maxRecentSize {
            recentLocalEvents.removeLast(recentLocalEvents.count - maxRecentSize)
        }
        persist()
    }

    func markForeground() {
        sessionId = UUID().uuidString
        foregroundStartedAt = Date()
        track(category: "lifecycle", name: "app.foreground", module: "app")
    }

    func markBackground() {
        let duration: Int?
        if let start = foregroundStartedAt {
            duration = max(0, Int(Date().timeIntervalSince(start) * 1000))
        } else {
            duration = nil
        }
        foregroundStartedAt = nil
        track(category: "lifecycle", name: "app.background", module: "app", durationMs: duration)
    }

    func flush(session: AppSession) async {
        guard !isFlushing, !pendingEvents.isEmpty else { return }
        isFlushing = true
        defer { isFlushing = false }

        while !pendingEvents.isEmpty {
            let batch = Array(pendingEvents.prefix(100))
            do {
                _ = try await session.authorized { api, token in
                    try await api.uploadOpsEvents(batch, accessToken: token)
                }
                pendingEvents.removeFirst(min(batch.count, pendingEvents.count))
                persist()
            } catch {
                break
            }
        }
    }

    func localFallbackSummary(window: String) -> OpsSummary {
        let errors = recentLocalEvents.filter { !$0.success || $0.level == "error" }.count
        let score = max(60, 100 - errors * 5)
        return OpsSummary(
            window: window,
            healthScore: score,
            totalEvents: pendingEvents.count,
            apiSuccessRate: 100,
            mcpCalls: 0,
            openAlerts: 0,
            apiP95Ms: 0,
            llmCalls: 0,
            alerts: [],
            notes: []
        )
    }
}
