import Foundation

public struct FamilyPlanDraft: Encodable, Sendable {
    public static let categories = ["吃饭", "清洁", "洗衣", "补货", "其他"]

    public var name: String
    public var category: String
    public var materials: String
    public var steps: String

    public init(plan: FamilyPlan? = nil) {
        name = plan?.name ?? ""
        category = plan?.category ?? Self.categories[0]
        materials = plan?.materials ?? ""
        steps = plan?.steps ?? ""
    }
}

extension APIClient {
    public func saveFamilyPlan(_ draft: FamilyPlanDraft, id: String?, accessToken: String) async throws -> FamilyPlan {
        let path = ["family", "lazy-plans"] + (id.map { [$0] } ?? [])
        return try await send(path, method: id == nil ? "POST" : "PATCH", body: JSONEncoder().encode(draft), accessToken: accessToken)
    }
}
