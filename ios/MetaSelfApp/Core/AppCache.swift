import Foundation
import SwiftData

// 保留原模型名，兼容已保存的年度规划草稿。
@Model
final class CachedPlanWorkspace {
    @Attribute(.unique) var scope: String
    var payload: Data

    init(scope: String, payload: Data) {
        self.scope = scope
        self.payload = payload
    }
}

@MainActor
struct AppCache {
    let context: ModelContext

    func load<Value: Decodable>(_ type: Value.Type, scope: String) throws -> Value? {
        guard let item = try entry(scope: scope) else { return nil }
        return try JSONDecoder().decode(type, from: item.payload)
    }

    func save<Value: Encodable>(_ value: Value, scope: String) throws {
        let payload = try JSONEncoder().encode(value)
        if let item = try entry(scope: scope) {
            item.payload = payload
        } else {
            context.insert(CachedPlanWorkspace(scope: scope, payload: payload))
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func entry(scope: String) throws -> CachedPlanWorkspace? {
        var request = FetchDescriptor<CachedPlanWorkspace>(predicate: #Predicate { $0.scope == scope })
        request.fetchLimit = 1
        return try context.fetch(request).first
    }
}
