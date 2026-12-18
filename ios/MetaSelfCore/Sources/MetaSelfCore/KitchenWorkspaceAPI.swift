import Foundation

public enum KitchenKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case dish, seasoning, vegetable, meat, cleaning

    public var id: Self { self }

    public var title: String {
        switch self {
        case .dish: "好吃的菜"
        case .seasoning: "调料"
        case .vegetable: "蔬菜"
        case .meat: "肉"
        case .cleaning: "厨房清洁"
        }
    }

    public var choices: [KitchenChoice] {
        switch self {
        case .dish: [.low, .medium, .high]
        case .cleaning: [.daily, .weekly, .monthly]
        case .seasoning, .vegetable, .meat: [.high, .medium, .low]
        }
    }

    public var fieldTitle: String {
        switch self {
        case .dish: "难度"
        case .cleaning: "频率"
        case .seasoning, .vegetable, .meat: "使用频度"
        }
    }

    public func groupTitle(_ choice: KitchenChoice) -> String {
        self == .dish ? "难度\(choice.title)" : choice.title
    }
}

public enum KitchenChoice: String, Codable, Identifiable, Sendable {
    case low = "LOW", medium = "MEDIUM", high = "HIGH"
    case daily = "DAILY", weekly = "WEEKLY", monthly = "MONTHLY"

    public var id: Self { self }

    public var title: String {
        switch self {
        case .low: "低"
        case .medium: "中"
        case .high: "高"
        case .daily: "每日"
        case .weekly: "每周"
        case .monthly: "每月"
        }
    }
}

public struct KitchenEntry: Codable, Identifiable, Sendable {
    public let id: String
    public let kind: KitchenKind
    public let name: String
    public let difficulty: KitchenChoice?
    public let cadence: KitchenChoice?
    public let usageFrequency: KitchenChoice?
    public let description: String?
    public let ingredients: String?
    public let cookingProcess: String?

    public var group: KitchenChoice {
        difficulty ?? cadence ?? usageFrequency ?? .medium
    }
}

public struct KitchenWorkspace: Codable, Sendable {
    public var items: [KitchenEntry]
}

public struct KitchenEntryDraft: Encodable, Sendable {
    public let kind: KitchenKind
    public let name: String
    public let difficulty: KitchenChoice?
    public let cadence: KitchenChoice?
    public let usageFrequency: KitchenChoice?
    public let description: String?
    public let ingredients: String?
    public let cookingProcess: String?

    public init(kind: KitchenKind, name: String, choice: KitchenChoice, description: String,
                ingredients: String, cookingProcess: String) {
        self.kind = kind
        self.name = name
        difficulty = kind == .dish ? choice : nil
        cadence = kind == .cleaning ? choice : nil
        usageFrequency = kind == .dish || kind == .cleaning ? nil : choice
        self.description = kind == .dish ? nil : description
        self.ingredients = kind == .dish ? ingredients : nil
        self.cookingProcess = kind == .dish ? cookingProcess : nil
    }
}

extension APIClient {
    public func kitchenWorkspace(accessToken: String, refresh: Bool = false) async throws -> KitchenWorkspace {
        var client = self
        if refresh && !offlineOnly { client.networkOnly = true }
        return try await client.send(["family", "kitchen"], accessToken: accessToken)
    }

    public func saveKitchenEntry(_ draft: KitchenEntryDraft, id: String?, accessToken: String) async throws -> KitchenEntry {
        let body = try JSONEncoder().encode(draft)
        if let id {
            return try await send(["family", "kitchen", draft.kind.rawValue, id], method: "PATCH", body: body, accessToken: accessToken)
        }
        return try await send(["family", "kitchen"], method: "POST", body: body, accessToken: accessToken)
    }

    public func deleteKitchenEntry(kind: KitchenKind, id: String, accessToken: String) async throws {
        var needsRemoteDelete = offlineOnly
        if !offlineOnly {
            do {
                _ = try await perform(["family", "kitchen", kind.rawValue, id], method: "DELETE", accessToken: accessToken)
            } catch APIError.server(404, _, _, _) {
                // Already removed on server; proceed to clean local cache.
            } catch APIError.httpStatus(404) {
                // Already removed on server; proceed to clean local cache.
            } catch is URLError {
                needsRemoteDelete = true
            }
        }
        if let offlineStore {
            try await offlineStore.applyLocalDeletion(
                itemID: id,
                deletePath: "/family/kitchen/\(kind.rawValue)/\(id)",
                workspaceKeys: ["/family/kitchen"],
                nestedArrayField: "items",
                enqueueRemoteDelete: needsRemoteDelete
            )
        }
    }
}
