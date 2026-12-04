import Foundation

public enum FamilyChoreCadence: String, Codable, CaseIterable, Identifiable, Sendable {
    case daily = "DAILY"
    case weekly = "WEEKLY"
    case monthly = "MONTHLY"

    public var id: Self { self }

    public var label: String {
        switch self {
        case .daily: "日常"
        case .weekly: "每周"
        case .monthly: "每月"
        }
    }
}

public struct FamilyChore: Codable, Identifiable, Sendable {
    public let id: String
    public let text: String
    public let cadence: FamilyChoreCadence
    public let doneOn: Date
    public let completedAt: Date?
    public let completedThisWeek: Bool
}

public struct FamilyChoreWorkspace: Codable, Sendable {
    public var items: [FamilyChore]
    public let weekEndsAt: Date
}

public struct FamilySupportEntry: Codable, Identifiable, Sendable {
    public let id: String
    public let device: String
    public let contact: String?
}

extension APIClient {
    public func familyChores(accessToken: String) async throws -> FamilyChoreWorkspace {
        try await send(["family", "chores"], accessToken: accessToken)
    }

    public func saveFamilyChore(
        id: String?, cadence: FamilyChoreCadence, text: String, accessToken: String
    ) async throws -> FamilyChore {
        let path = ["family", "chores"] + (id.map { [$0] } ?? [])
        let body = try JSONEncoder().encode(ChoreDraft(cadence: cadence, text: text))
        return try await send(path, method: id == nil ? "POST" : "PATCH", body: body, accessToken: accessToken)
    }

    public func setFamilyChoreCompleted(id: String, completed: Bool, accessToken: String) async throws -> FamilyChore {
        let body = try JSONEncoder().encode(ChoreCompletion(completed: completed))
        return try await send(["family", "chores", id, "completion"], method: "PUT", body: body, accessToken: accessToken)
    }

    public func familySupport(accessToken: String) async throws -> [FamilySupportEntry] {
        try await send(["family", "support"], accessToken: accessToken)
    }

    public func saveFamilySupport(id: String?, device: String, contact: String, accessToken: String) async throws -> FamilySupportEntry {
        let path = ["family", "support"] + (id.map { [$0] } ?? [])
        let body = try JSONEncoder().encode(SupportDraft(device: device, contact: contact))
        return try await send(path, method: id == nil ? "POST" : "PATCH", body: body, accessToken: accessToken)
    }
}

private struct ChoreDraft: Encodable {
    let cadence: FamilyChoreCadence
    let text: String
}

private struct ChoreCompletion: Encodable {
    let completed: Bool
}

private struct SupportDraft: Encodable {
    let device: String
    let contact: String
}
