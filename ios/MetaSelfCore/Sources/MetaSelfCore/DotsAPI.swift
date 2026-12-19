import Foundation

public enum DotJSONValue: Codable, Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: DotJSONValue])
    case array([DotJSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? container.decode(Double.self) {
            self = .number(n)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let arr = try? container.decode([DotJSONValue].self) {
            self = .array(arr)
        } else if let obj = try? container.decode([String: DotJSONValue].self) {
            self = .object(obj)
        } else {
            self = .null
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .string(s): try container.encode(s)
        case let .number(n): try container.encode(n)
        case let .bool(b): try container.encode(b)
        case let .object(o): try container.encode(o)
        case let .array(a): try container.encode(a)
        case .null: try container.encodeNil()
        }
    }

    public var displayString: String {
        switch self {
        case let .string(s): s
        case let .number(n): n.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(n)) : String(n)
        case let .bool(b): b ? "是" : "否"
        case let .array(a): a.map(\.displayString).joined(separator: "、")
        case let .object(o): o.map { "\($0.key): \($0.value.displayString)" }.joined(separator: "，")
        case .null: ""
        }
    }
}

public struct DotQuietHours: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var startHour: Int
    public var endHour: Int

    public init(enabled: Bool = false, startHour: Int = 23, endHour: Int = 8) {
        self.enabled = enabled
        self.startHour = startHour
        self.endHour = endHour
    }
}

public struct DotProfile: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var handle: String
    public var shape: String
    public var color: String
    public var eyes: String
    public var accessory: String
    public var instructions: String
    public var writePolicy: String
    public var quietHours: DotQuietHours
    public var allowedDomains: [String]
    public var status: String
    public var updatedAt: Date

    public init(
        id: String = "local-dot",
        name: String = "Dot",
        handle: String = "@metaself-dot",
        shape: String = "cloud",
        color: String = "cloudWhite",
        eyes: String = "dot",
        accessory: String = "none",
        instructions: String = "",
        writePolicy: String = "ask_every_write",
        quietHours: DotQuietHours = DotQuietHours(),
        allowedDomains: [String] = ["family", "play", "personal", "finance", "work"],
        status: String = "idle",
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.handle = handle
        self.shape = shape
        self.color = color
        self.eyes = eyes
        self.accessory = accessory
        self.instructions = instructions
        self.writePolicy = writePolicy
        self.quietHours = quietHours
        self.allowedDomains = allowedDomains
        self.status = status
        self.updatedAt = updatedAt
    }
}

public struct DotMessage: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var clientId: String?
    public var role: String
    public var kind: String
    public var content: String
    public var targetCard: String?
    public var approvalId: String?
    public var activityId: String?
    public var toolSteps: [String]
    public var createdAt: Date
    public var pendingSync: Bool?

    public init(
        id: String = UUID().uuidString,
        clientId: String? = nil,
        role: String,
        kind: String = "chat",
        content: String,
        targetCard: String? = nil,
        approvalId: String? = nil,
        activityId: String? = nil,
        toolSteps: [String] = [],
        createdAt: Date = Date(),
        pendingSync: Bool? = nil
    ) {
        self.id = id
        self.clientId = clientId
        self.role = role
        self.kind = kind
        self.content = content
        self.targetCard = targetCard
        self.approvalId = approvalId
        self.activityId = activityId
        self.toolSteps = toolSteps
        self.createdAt = createdAt
        self.pendingSync = pendingSync
    }
}

public struct DotActivity: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var summary: String
    public var status: String
    public var source: String
    public var skillId: String?
    public var targetCard: String?
    public var toolSteps: [String]
    public var startedAt: Date
    public var finishedAt: Date?

    public init(
        id: String = UUID().uuidString,
        title: String,
        summary: String,
        status: String = "completed",
        source: String = "builtin_llm",
        skillId: String? = nil,
        targetCard: String? = nil,
        toolSteps: [String] = [],
        startedAt: Date = Date(),
        finishedAt: Date? = Date()
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.status = status
        self.source = source
        self.skillId = skillId
        self.targetCard = targetCard
        self.toolSteps = toolSteps
        self.startedAt = startedAt
        self.finishedAt = finishedAt
    }
}

public struct DotApproval: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var summary: String
    public var actionTool: String
    public var actionArgs: [String: DotJSONValue]
    public var riskLevel: String
    public var status: String
    public var resultSummary: String?
    public var requestedBy: String
    public var decidedAt: Date?
    public var createdAt: Date

    public init(
        id: String = UUID().uuidString,
        title: String,
        summary: String,
        actionTool: String,
        actionArgs: [String: DotJSONValue] = [:],
        riskLevel: String = "medium",
        status: String = "pending",
        resultSummary: String? = nil,
        requestedBy: String = "builtin_llm",
        decidedAt: Date? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.actionTool = actionTool
        self.actionArgs = actionArgs
        self.riskLevel = riskLevel
        self.status = status
        self.resultSummary = resultSummary
        self.requestedBy = requestedBy
        self.decidedAt = decidedAt
        self.createdAt = createdAt
    }
}

public struct DotMemory: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var content: String
    public var category: String
    public var source: String
    public var pinned: Bool
    public var archived: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        content: String,
        category: String = "preference",
        source: String = "user",
        pinned: Bool = false,
        archived: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.content = content
        self.category = category
        self.source = source
        self.pinned = pinned
        self.archived = archived
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct DotSkill: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var prompt: String
    public var schedule: String
    public var enabled: Bool
    public var builtinKey: String?
    public var lastRunAt: Date?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        name: String,
        prompt: String,
        schedule: String = "manual",
        enabled: Bool = true,
        builtinKey: String? = nil,
        lastRunAt: Date? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.prompt = prompt
        self.schedule = schedule
        self.enabled = enabled
        self.builtinKey = builtinKey
        self.lastRunAt = lastRunAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct DotWeekendDayWeather: Codable, Equatable, Sendable {
    public var date: String
    public var weekdayLabel: String
    public var weatherCode: Int
    public var condition: String
    public var skyGroup: String
    public var tempMin: Int
    public var tempMax: Int
    public var precipProbMax: Int
    public var precipSumMm: Double
    public var avgDayCloudCover: Int?
    public var willRain: Bool
    public var rainLikelihood: String
    public var rainWindow: String?
}

public struct DotWeekendWeather: Codable, Equatable, Sendable {
    public var city: String
    public var timeZone: String
    public var weekendKey: String
    public var saturday: DotWeekendDayWeather
    public var sunday: DotWeekendDayWeather
    public var fetchedAt: String
}

public struct DotWorkspace: Codable, Equatable, Sendable {
    public var profile: DotProfile
    public var messages: [DotMessage]
    public var activities: [DotActivity]
    public var approvals: [DotApproval]
    public var memories: [DotMemory]
    public var skills: [DotSkill]
    public var pulses: [TodayPulseCard]
    public var weekendWeather: DotWeekendWeather?

    public init(
        profile: DotProfile = DotProfile(),
        messages: [DotMessage] = [],
        activities: [DotActivity] = [],
        approvals: [DotApproval] = [],
        memories: [DotMemory] = [],
        skills: [DotSkill] = [],
        pulses: [TodayPulseCard] = [],
        weekendWeather: DotWeekendWeather? = nil
    ) {
        self.profile = profile
        self.messages = messages
        self.activities = activities
        self.approvals = approvals
        self.memories = memories
        self.skills = skills
        self.pulses = pulses
        self.weekendWeather = weekendWeather
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        profile = try c.decodeIfPresent(DotProfile.self, forKey: .profile) ?? DotProfile()
        messages = try c.decodeIfPresent([DotMessage].self, forKey: .messages) ?? []
        activities = try c.decodeIfPresent([DotActivity].self, forKey: .activities) ?? []
        approvals = try c.decodeIfPresent([DotApproval].self, forKey: .approvals) ?? []
        memories = try c.decodeIfPresent([DotMemory].self, forKey: .memories) ?? []
        skills = try c.decodeIfPresent([DotSkill].self, forKey: .skills) ?? []
        pulses = try c.decodeIfPresent([TodayPulseCard].self, forKey: .pulses) ?? []
        weekendWeather = try c.decodeIfPresent(DotWeekendWeather.self, forKey: .weekendWeather)
    }
}

public struct DotProfilePatch: Codable, Sendable {
    public var name: String?
    public var shape: String?
    public var color: String?
    public var eyes: String?
    public var accessory: String?
    public var instructions: String?
    public var writePolicy: String?
    public var quietHours: DotQuietHours?
    public var allowedDomains: [String]?

    public init(
        name: String? = nil,
        shape: String? = nil,
        color: String? = nil,
        eyes: String? = nil,
        accessory: String? = nil,
        instructions: String? = nil,
        writePolicy: String? = nil,
        quietHours: DotQuietHours? = nil,
        allowedDomains: [String]? = nil
    ) {
        self.name = name
        self.shape = shape
        self.color = color
        self.eyes = eyes
        self.accessory = accessory
        self.instructions = instructions
        self.writePolicy = writePolicy
        self.quietHours = quietHours
        self.allowedDomains = allowedDomains
    }
}

extension APIClient {
    public func dotWorkspace(accessToken: String) async throws -> DotWorkspace {
        var client = self
        if !offlineOnly { client.networkOnly = true }
        return try await client.send(["dots", "workspace"], accessToken: accessToken)
    }

    public func updateDotProfile(_ patch: DotProfilePatch, accessToken: String) async throws -> DotProfile {
        let body = try JSONEncoder().encode(patch)
        return try await send(["dots", "profile"], method: "PATCH", body: body, accessToken: accessToken)
    }

    public func sendDotMessage(content: String, clientId: String, accessToken: String) async throws -> DotWorkspace {
        let body = try JSONEncoder().encode(["content": content, "clientId": clientId])
        var client = self
        client.networkOnly = true
        return try await client.send(["dots", "messages"], method: "POST", body: body, accessToken: accessToken)
    }

    public func decideDotApproval(id: String, decision: String, note: String? = nil, accessToken: String) async throws -> DotWorkspace {
        var payload = ["decision": decision]
        if let note, !note.isEmpty { payload["note"] = note }
        let body = try JSONEncoder().encode(payload)
        var client = self
        client.networkOnly = true
        return try await client.send(["dots", "approvals", id, "decide"], method: "POST", body: body, accessToken: accessToken)
    }

    public func createDotMemory(content: String, category: String, pinned: Bool = false, accessToken: String) async throws -> DotMemory {
        struct Payload: Encodable { let content: String; let category: String; let pinned: Bool }
        let body = try JSONEncoder().encode(Payload(content: content, category: category, pinned: pinned))
        return try await send(["dots", "memories"], method: "POST", body: body, accessToken: accessToken)
    }

    public func updateDotMemory(id: String, content: String? = nil, category: String? = nil, pinned: Bool? = nil, archived: Bool? = nil, accessToken: String) async throws -> DotMemory {
        struct Payload: Encodable { let content: String?; let category: String?; let pinned: Bool?; let archived: Bool? }
        let body = try JSONEncoder().encode(Payload(content: content, category: category, pinned: pinned, archived: archived))
        return try await send(["dots", "memories", id], method: "PATCH", body: body, accessToken: accessToken)
    }

    public func createDotSkill(name: String, prompt: String, schedule: String, accessToken: String) async throws -> DotSkill {
        struct Payload: Encodable { let name: String; let prompt: String; let schedule: String }
        let body = try JSONEncoder().encode(Payload(name: name, prompt: prompt, schedule: schedule))
        return try await send(["dots", "skills"], method: "POST", body: body, accessToken: accessToken)
    }

    public func updateDotSkill(id: String, name: String? = nil, prompt: String? = nil, schedule: String? = nil, enabled: Bool? = nil, accessToken: String) async throws -> DotSkill {
        struct Payload: Encodable { let name: String?; let prompt: String?; let schedule: String?; let enabled: Bool? }
        let body = try JSONEncoder().encode(Payload(name: name, prompt: prompt, schedule: schedule, enabled: enabled))
        return try await send(["dots", "skills", id], method: "PATCH", body: body, accessToken: accessToken)
    }

    public func runDotSkill(id: String, accessToken: String) async throws -> DotWorkspace {
        var client = self
        client.networkOnly = true
        return try await client.send(["dots", "skills", id, "run"], method: "POST", body: Data("{}".utf8), accessToken: accessToken)
    }
}
