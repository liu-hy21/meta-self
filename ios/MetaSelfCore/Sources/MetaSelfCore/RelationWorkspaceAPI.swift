import Foundation

public enum RelationKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case friend = "FRIEND", romance = "ROMANCE", family = "FAMILY", other = "OTHER"
    public var id: Self { self }
    public var title: String {
        switch self { case .friend: "朋友"; case .romance: "亲密"; case .family: "家人"; case .other: "其他" }
    }
}

public struct RelationInteraction: Decodable, Identifiable, Sendable {
    public let id: String
    public let occurredAt: Date
    public let note: String
    public let feelingScore: Int
}

public struct RelationArchive: Decodable, Sendable {
    public let available: Bool
    public let analysisStatus: String
    public let error: String?
    public let periodStart: String?
    public let periodEnd: String?
    public let messageCount: Int?
    public let metrics: RelationMetricsSummary?
}

public struct RelationPersonRecord: Decodable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let kinds: [RelationKind]
    public let archive: RelationArchive?
    public let birthDate: Date?
    public let zodiac: String?
    public let mbti: String?
    public let heightCm: Double?
    public let weightKg: Double?
    public let hometown: String?
    public let familySituation: String?
    public let undergraduate: String?
    public let graduate: String?
    public let major: String?
    public let company: String?
    public let jobTitle: String?
    public let phone: String?
    public let douyin: String?
    public let xiaohongshu: String?
    public let weibo: String?
    public let note: String?
    public let recentInteractions: [RelationInteraction]?

    /// A stable local-only record used by a named photo wall before its remote
    /// person has been created or resolved. Keeping this record deterministic
    /// lets offline drafts survive app relaunches and later sync to the same wall.
    public static func photoWallPlaceholder(name: String) -> RelationPersonRecord {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = trimmed.lowercased().unicodeScalars.map { scalar in
            CharacterSet.alphanumerics.contains(scalar) ? String(scalar) : "-"
        }.joined().split(separator: "-", omittingEmptySubsequences: true).joined(separator: "-")
        let safeKey = key.isEmpty ? "wall" : key
        return RelationPersonRecord(
            id: "local-wall-\(safeKey)",
            name: trimmed.isEmpty ? "照片墙" : trimmed,
            kinds: [.other],
            archive: nil,
            birthDate: nil,
            zodiac: nil,
            mbti: nil,
            heightCm: nil,
            weightKg: nil,
            hometown: nil,
            familySituation: nil,
            undergraduate: nil,
            graduate: nil,
            major: nil,
            company: nil,
            jobTitle: nil,
            phone: nil,
            douyin: nil,
            xiaohongshu: nil,
            weibo: nil,
            note: nil,
            recentInteractions: nil
        )
    }
}

public struct RelationLogRecord: Decodable, Identifiable, Sendable {
    public let id: String
    public let person: String?
    public let happened: String?
    public let feeling: Int?
    public let writtenOn: Date
}

public struct RelationChatMessage: Decodable, Identifiable, Sendable {
    public let id: String
    public let sourceId: String?
    public let time: String
    public let sender: String
    public let isSelf: Bool
    public let kind: String
    public let text: String
}

public struct RelationChatPage: Decodable, Sendable {
    public struct Metadata: Decodable, Sendable {
        public let available: Bool
        public let error: String?
    }
    public let messages: [RelationChatMessage]
    public let total: Int
    public let nextCursor: Int?
    public let meta: Metadata
}

public struct RelationMetricsSummary: Decodable, Sendable {
    public struct Quantity: Decodable, Sendable {
        public struct Person: Decodable, Sendable {
            public let animatedEmojiDailyAverage: Double
            public let animatedEmojiDailyMax: Int
            public let imageDailyAverage: Double
            public let imageDailyMax: Int
            public let messageDailyAverage: Double
            public let messageDailyMax: Int
            public let initiationCount: Int
            public let initiationShare: Double?
        }
        public let mine: Person
        public let other: Person
        private enum CodingKeys: String, CodingKey {
            case mine = "self", other, openingCount, coveredDays
        }
        public let openingCount: Int
        public let coveredDays: Int
    }
    public struct Timing: Decodable, Sendable {
        public struct Person: Decodable, Sendable {
            public let longestSilenceHours: Double
            public let replySpeedAverageMinutes: Double?
            public let replySampleCount: Int
        }
        public let mine: Person
        public let other: Person
        private enum CodingKeys: String, CodingKey {
            case mine = "self", other, quietHours
        }
        public let quietHours: String
    }
    public struct Sides: Decodable, Sendable {
        public let mine: Int
        public let other: Int
        private enum CodingKeys: String, CodingKey { case mine = "self", other }
    }

    public struct Coverage: Decodable, Sendable {
        public let start: String?
        public let end: String?
        public let activeDays: Int
        public let coveredDays: Int
        public let nonSystemMessages: Int
    }

    public struct Content: Decodable, Sendable {
        public let textMessages: Int
        public let textChars: Int
        public let mediaRate: Double
    }

    public struct Initiation: Decodable, Sendable {
        public let mine: Int
        public let other: Int
        public let selfRate: Double?
        public let otherRate: Double?
        public let bidirectional: Int
        private enum CodingKeys: String, CodingKey {
            case mine = "self", other, selfRate, otherRate, bidirectional
        }
    }

    public struct Rounds: Decodable, Sendable {
        public let total: Int
        public let mine: Int
        public let other: Int
        public let medianMessages: Double?
        public let medianTextChars: Double?
        private enum CodingKeys: String, CodingKey {
            case mine = "self", other, total, medianMessages, medianTextChars
        }
    }

    public struct Reply: Decodable, Sendable {
        public let selfToOtherMedianMinutes: Double?
        public let otherToSelfMedianMinutes: Double?
        public let selfToOtherP90Minutes: Double?
        public let otherToSelfP90Minutes: Double?
        public let selfToOtherSampleCount: Int
        public let otherToSelfSampleCount: Int
    }

    public struct DayPoint: Decodable, Sendable {
        public let day: String
        public let total: Int
    }

    public struct WeekPoint: Decodable, Sendable {
        public let label: String
        public let mine: Int
        public let other: Int
        private enum CodingKeys: String, CodingKey { case mine = "self", other, label }
    }

    public struct Temperature: Decodable, Sendable {
        public let label: String
        public let score: Double
    }

    public struct Activity: Decodable, Sendable {
        public let weekday: Int?
        public let hour: Int
        public let total: Int
    }

    public struct Session: Decodable, Identifiable, Sendable {
        public let id: String
        public let start: String
        public let end: String
        public let initiator: String
        public let messageCount: Int
        public let roundCount: Int
        public let evidenceIds: [String]
    }

    public struct Silence: Decodable, Sendable {
        public struct Segment: Decodable, Sendable {
            public let start: String
            public let end: String
            public let minutes: Double
            public let evidenceIds: [String]
        }
        public let longestMinutes: Double
        public let segments: [Segment]
    }

    public let totalMessages: Int
    public let activeDays: Int
    public let quantity: Quantity
    public let time: Timing
    public let senderTotals: Sides?
    public let coverage: Coverage?
    public let content: Content?
    public let initiation: Initiation?
    public let rounds: Rounds?
    public let response: Reply?
    public let dailyTrend: [DayPoint]?
    public let weeklyTrend: [WeekPoint]?
    public let temperatureTrend: [Temperature]?
    public let typeCounts: [String: Int]?
    public let hourlyActivity: [Activity]?
    public let weekdayHourlyActivity: [Activity]?
    public let sessions: [Session]?
    public let silence: Silence?
}

public struct RelationLedgerEntry: Decodable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let calculation: String
}

public struct RelationAnalysisSnapshot: Decodable, Sendable {
    public let archive: RelationArchive?
    public let ledger: [RelationLedgerEntry]
}

public struct RelationAIReport: Decodable, Sendable {
    public struct Evidence: Decodable, Sendable {
        public let messageIds: [String]

        private enum CodingKeys: String, CodingKey { case messageIds }

        public init(from decoder: Decoder) throws {
            if let fields = try? decoder.container(keyedBy: CodingKeys.self) {
                messageIds = (try? fields.decode([String].self, forKey: .messageIds)) ?? []
            } else {
                let value = try decoder.singleValueContainer()
                messageIds = (try? value.decode([String].self)) ?? []
            }
        }
    }

    public let evidenceJson: Evidence?
    public let id: String
    public let model: String
    public let contentMarkdown: String
    public let createdAt: Date
}

public struct RelationReportSnapshot: Decodable, Sendable {
    public struct Topic: Decodable, Sendable {
        public let word: String
        public let count: Int
        public let evidenceIds: [String]
    }
    public let ready: Bool
    public let topics: [Topic]
    public let report: RelationAIReport?
    public let configured: Bool
}

public struct RelationPersonaRecord: Decodable, Identifiable, Sendable {
    public struct Pack: Decodable, Sendable {
        public struct Example: Decodable, Sendable {
            public let context: [RelationChatMessage]
            public let reply: [RelationChatMessage]
        }
        public struct Claim: Decodable, Sendable {
            public let kind: String
            public let text: String
            public let evidence: [String]
            public let caveat: String?
        }
        public struct Statistics: Decodable, Sendable {
            public let messages: Int
            public let averageLength: Double
            public let questionRate: Double
        }
        public let role: String
        public let name: String
        public let counterpart: String
        public let cutoff: String
        public let sourceCount: Int
        public let model: String
        public let notes: String
        public let stats: Statistics
        public let claims: [Claim]
        public let examples: [Example]
        public let tests: [Example]
    }
    public let id: String
    public let pack: Pack
}

public struct RelationPersonaSnapshot: Decodable, Sendable {
    public let records: [RelationPersonaRecord]
    public let configured: Bool
}

public struct RelationPersonaTurn: Codable, Sendable {
    public let role: String
    public let content: String
    public init(role: String, content: String) { self.role = role; self.content = content }
}

public struct RelationPersonaEvaluation: Decodable, Sendable {
    public let baseline: String
    public let simulated: String
    public let actual: String
}

public struct RelationPersonaExport: Decodable, Sendable {
    public let title: String
    public let text: String
}

extension APIClient {
    public func relationPeople(token: String) async throws -> [RelationPersonRecord] {
        if !offlineOnly {
            var remote = self
            remote.networkOnly = true
            do {
                return try await remote.send(["relation", "people"], accessToken: token)
            } catch {
                if let offlineStore, let cached = await offlineStore.read("/relation/people"),
                   let decoded: [RelationPersonRecord] = try? decode(cached) {
                    return decoded
                }
                throw error
            }
        }
        return try await send(["relation", "people"], accessToken: token)
    }

    public func relationPerson(_ id: String, token: String) async throws -> RelationPersonRecord {
        if !offlineOnly {
            var remote = self
            remote.networkOnly = true
            do {
                return try await remote.send(relationPath(id), accessToken: token)
            } catch {
                if let offlineStore, let cached = await offlineStore.read("/relation/people/\(id)"),
                   let decoded: RelationPersonRecord = try? decode(cached) {
                    return decoded
                }
                throw error
            }
        }
        return try await send(relationPath(id), accessToken: token)
    }

    public func openRelationPhotoWall(named name: String, token: String) async throws -> RelationPersonRecord {
        // Recheck on the server before creating a wall from an older cached directory.
        var remote = self
        remote.networkOnly = true
        let people = try await remote.relationPeople(token: token)
        if let existing = people.first(where: { RelationDirectory.matches($0.name, name) }) {
            return existing
        }
        try Task.checkCancellation()
        return try await remote.saveRelationPerson(nil, fields: ["name": name], kinds: [.other], token: token)
    }

    public func saveRelationPerson(_ id: String?, fields: [String: String], kinds: [RelationKind], token: String) async throws -> RelationPersonRecord {
        var values: [String: Any] = ["name": (fields["name"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)]
        if !kinds.isEmpty {
            values["kinds"] = kinds.map(\.rawValue)
        }
        if id != nil {
            for key in ["birthDate", "zodiac", "mbti", "hometown", "familySituation", "undergraduate", "graduate", "major", "company", "jobTitle", "phone", "douyin", "xiaohongshu", "weibo", "note"] {
                let trimmed = fields[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                values[key] = trimmed.isEmpty ? NSNull() : trimmed
            }
            for key in ["heightCm", "weightKg"] {
                let raw = (fields[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if raw.isEmpty {
                    values[key] = NSNull()
                } else if let value = Double(raw), value.isFinite, value > 0 {
                    values[key] = value
                } else {
                    throw APIError.invalidResponse
                }
            }
        }
        return try await relationWrite(relationPath(id), method: id == nil ? "POST" : "PUT", values, token: token)
    }

    public func relationPhotoWorkspace(
        _ person: RelationPersonRecord, token: String, refresh: Bool = false
    ) async throws -> RelationPeopleAndPhotos {
        let client = refresh && !offlineOnly
            ? offlineStore.map { usingOfflineStore($0, networkOnly: true) } ?? self
            : self
        let photos = try await client.relationPhotos(person.id, token: token)
        return RelationPeopleAndPhotos(people: [RelationPersonSummary(id: person.id, name: person.name)], photos: photos)
    }

    public func relationPhotos(_ id: String, token: String) async throws -> [RelationPhotoSummary] {
        try await send(relationPath(id, "photos"), accessToken: token)
    }

    public func deleteRelationPhoto(_ id: String, token: String) async throws {
        let isLocalOnly = id.hasPrefix("local-")
        let cancelPath: String? = isLocalOnly ? "/relation/photos/upload/\(id.dropFirst("local-".count))" : nil
        if !offlineOnly, !isLocalOnly {
            do {
                _ = try await perform(["relation", "photo", id], method: "DELETE", accessToken: token)
            } catch APIError.server(404, _, _, _) {
                // Already removed on server; proceed to clean local cache.
            } catch APIError.httpStatus(404) {
                // Already removed on server; proceed to clean local cache.
            }
        }
        if let offlineStore {
            let photoKeys = await offlineStore.keysMatching(prefix: "/relation/people/", suffix: "/photos")
            try await offlineStore.applyLocalDeletion(
                itemID: id,
                deletePath: "/relation/photo/\(id)",
                workspaceKeys: photoKeys,
                cancelPendingPaths: cancelPath.map { [$0] } ?? [],
                cancelPendingIDs: isLocalOnly ? [String(id.dropFirst("local-".count))] : [],
                enqueueRemoteDelete: offlineOnly && !isLocalOnly
            )
        }
    }

    public func relationLog(token: String) async throws -> [RelationLogRecord] {
        try await send(["relation", "log"], accessToken: token)
    }

    public func addRelationLog(person: String, happened: String, feeling: Int?, token: String) async throws -> RelationLogRecord {
        var values: [String: Any] = [:]
        if !person.isEmpty { values["person"] = person }
        if !happened.isEmpty { values["happened"] = happened }
        if let feeling { values["feeling"] = feeling }
        return try await relationWrite(["relation", "log"], values, token: token)
    }

    public func addRelationInteraction(_ id: String, note: String, feelingScore: Int, token: String) async throws -> RelationInteraction {
        try await relationWrite(relationPath(id, "interaction"), ["note": note, "feelingScore": feelingScore], token: token)
    }

    public func relationChat(_ id: String, filters: [String: String], token: String) async throws -> RelationChatPage {
        if !networkOnly, let local = try await localRelationChat(id, filters: filters) { return local }
        return try await send(relationPath(id, "chat"), accessToken: token, query: filters.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) })
    }

    public func relationAnalysis(_ id: String, token: String) async throws -> RelationAnalysisSnapshot {
        try await send(relationPath(id, "analysis"), accessToken: token)
    }

    public func runRelationAnalysis(_ id: String, token: String) async throws {
        let _: RelationAnalysisReceipt = try await send(relationPath(id, "analysis"), method: "POST", accessToken: token)
    }

    public func saveRelationLedger(_ personId: String, id: String?, name: String, calculation: String, token: String) async throws -> RelationLedgerEntry {
        var values = ["name": name, "calculation": calculation]
        values["id"] = id
        return try await relationWrite(relationPath(personId, "ledger"), values, token: token)
    }

    public func relationReport(_ id: String, token: String) async throws -> RelationReportSnapshot {
        try await send(relationPath(id, "report"), accessToken: token)
    }

    public func runRelationReport(_ id: String, token: String) async throws -> RelationAIReport {
        try await send(relationPath(id, "report"), method: "POST", accessToken: token)
    }

    public func relationPersona(_ id: String, token: String) async throws -> RelationPersonaSnapshot {
        try await send(relationPath(id, "persona"), accessToken: token)
    }

    public func saveRelationPersonaNotes(_ personId: String, id: String, notes: String, token: String) async throws {
        let _: RelationNotes = try await relationWrite(relationPath(personId, "persona"), ["action": "notes", "id": id, "notes": notes], token: token)
    }

    public func relationPersonaChat(_ personId: String, id: String, history: [RelationPersonaTurn], token: String) async throws -> [String] {
        let payload = history.map { ["role": $0.role, "content": $0.content] }
        let result: RelationReplies = try await relationWrite(relationPath(personId, "persona"), ["action": "chat", "id": id, "history": payload], token: token)
        return result.replies
    }

    public func evaluateRelationPersona(_ personId: String, id: String, index: Int, token: String) async throws -> RelationPersonaEvaluation {
        try await relationWrite(relationPath(personId, "persona"), ["action": "evaluate", "id": id, "index": index], token: token)
    }

    public func exportRelationPersona(_ personId: String, id: String, format: String, token: String) async throws -> RelationPersonaExport {
        try await relationWrite(relationPath(personId, "persona"), ["action": "export", "id": id, "format": format], token: token)
    }

    private func relationPath(_ id: String?, _ feature: String? = nil) -> [String] {
        ["relation", "people"] + [id, feature].compactMap { $0 }
    }

    private func relationWrite<T: Decodable>(_ path: [String], method: String = "POST", _ values: [String: Any], token: String) async throws -> T {
        try await send(path, method: method, body: JSONSerialization.data(withJSONObject: values), accessToken: token)
    }
}

private struct RelationOkay: Decodable { let ok: Bool }
private struct RelationAnalysisReceipt: Decodable { let analysisStatus: String }
private struct RelationNotes: Decodable { let notes: String }
private struct RelationReplies: Decodable { let replies: [String] }

public struct RelationPhotoWorkspace: Codable, Sendable {
    public var snapshot: RelationPeopleAndPhotos?
    public var drafts: [RelationPhotoDraft] = []
    public var queued = false

    private enum CodingKeys: String, CodingKey { case snapshot, drafts, draft, queued }

    public init() {}

    public mutating func removeDraft(_ id: UUID? = nil) {
        if let id {
            drafts.removeAll { $0.clientOperationId == id }
        } else {
            drafts.removeAll()
        }
        if drafts.isEmpty { queued = false }
    }

    /// Rebinds locally queued photos to the server person once a named wall
    /// has been resolved online. Existing JPEG data and operation IDs remain
    /// untouched, so retrying is safe and idempotent from the client side.
    public mutating func assignDraftPerson(_ personID: String) {
        for index in drafts.indices {
            drafts[index].personId = personID
        }
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        snapshot = try fields.decodeIfPresent(RelationPeopleAndPhotos.self, forKey: .snapshot)
        if let saved = try fields.decodeIfPresent([RelationPhotoDraft].self, forKey: .drafts) {
            drafts = saved
        } else if let previous = try fields.decodeIfPresent(RelationPhotoDraft.self, forKey: .draft) {
            drafts = [previous]
        }
        queued = try fields.decodeIfPresent(Bool.self, forKey: .queued) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encodeIfPresent(snapshot, forKey: .snapshot)
        try fields.encode(drafts, forKey: .drafts)
        try fields.encode(queued, forKey: .queued)
    }
}
