import Foundation

public struct PlanWorkspace: Codable, Sendable {
    public struct Draft: Codable, Sendable {
        public let content: [AnnualPlan.Section]
        public let baseVersion: Int
    }

    public private(set) var server: AnnualPlan?
    public private(set) var pending: Draft?

    public init(server: AnnualPlan? = nil) {
        self.server = server
    }

    public var visibleContent: [AnnualPlan.Section]? {
        pending?.content ?? server?.content
    }

    public var hasConflict: Bool {
        guard let pending, let server else { return false }
        return pending.baseVersion != server.version
    }

    public mutating func saveDraft(_ content: [AnnualPlan.Section], baseVersion: Int) {
        pending = content == server?.content ? nil : Draft(content: content, baseVersion: baseVersion)
    }

    public mutating func accept(_ plan: AnnualPlan) {
        guard plan.version >= (server?.version ?? 0) else { return }
        server = plan
        if pending?.content == plan.content { pending = nil }
    }

    public mutating func keepDraftAgainstLatestVersion() {
        guard let pending, let server else { return }
        saveDraft(pending.content, baseVersion: server.version)
    }

    public mutating func discardDraft() {
        pending = nil
    }
}
