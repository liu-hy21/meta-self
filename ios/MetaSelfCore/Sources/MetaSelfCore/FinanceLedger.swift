import Foundation

public enum LedgerKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case income = "INCOME", expense = "EXPENSE", transfer = "TRANSFER"
    public var id: Self { self }
    public var title: String {
        switch self {
        case .income: "收入"
        case .expense: "支出"
        case .transfer: "转账"
        }
    }
}

public enum LedgerCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case living = "LIVING", food = "FOOD", shopping = "SHOPPING", clothing = "CLOTHING"
    public var id: Self { self }
    public var title: String {
        switch self {
        case .living: "基础生活"
        case .food: "饮食"
        case .shopping: "日常购物"
        case .clothing: "衣物"
        }
    }
}

public struct LedgerEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var type: LedgerKind
    public var amountMinor: Int
    public var category: LedgerCategory?
    public var isSalary: Bool
    public var refundOf: UUID?
    public var day: String
    public var remark: String

    public init(id: UUID = UUID(), type: LedgerKind, amountMinor: Int, category: LedgerCategory? = nil,
                isSalary: Bool = false, refundOf: UUID? = nil, day: String, remark: String = "") {
        self.id = id
        self.type = type
        self.amountMinor = amountMinor
        self.category = category
        self.isSalary = isSalary
        self.refundOf = refundOf
        self.day = day
        self.remark = remark
    }

    public var expenseMinor: Int {
        guard type == .expense else { return 0 }
        return refundOf == nil ? amountMinor : -amountMinor
    }

    public var title: String {
        if !remark.isEmpty { return remark }
        if refundOf != nil { return "消费退款" }
        switch type {
        case .expense: return category?.title ?? "消费"
        case .income: return isSalary ? "工资收入" : "其他收入"
        case .transfer: return "强制储蓄"
        }
    }
}

public struct LedgerOpening: Codable, Equatable, Sendable {
    public var salaryMinor: Int
    public var savingsMinor: Int
    public init(salaryMinor: Int = 0, savingsMinor: Int = 0) {
        self.salaryMinor = salaryMinor
        self.savingsMinor = savingsMinor
    }
}

public struct LedgerBackup: Codable, Sendable {
    public let version: Int
    public let opening: LedgerOpening
    public let entries: [LedgerEntry]

    public init(opening: LedgerOpening, entries: [LedgerEntry]) {
        version = 1
        self.opening = opening
        self.entries = entries
    }
}

public enum LedgerError: LocalizedError {
    case invalidEntry, invalidOpening, invalidRefund, invalidBackup, conflictingBackup, tooLarge

    public var errorDescription: String? {
        switch self {
        case .invalidEntry: "请检查金额、交易日期和分类。"
        case .invalidOpening: "请检查两张卡的期初余额。"
        case .invalidRefund: "退款需关联原消费。同一笔消费的退款合计不能超过原金额，删除原消费前需先处理对应退款。"
        case .invalidBackup: "无法识别账本备份，请选择由半存导出的 JSON 文件。"
        case .conflictingBackup: "备份中有同一编号但内容不同的交易，或与本机期初余额不一致。现有账本已保留。"
        case .tooLarge: "这次导入的数据超出单个账本的容量。"
        }
    }
}

public struct LedgerChange: Codable, Sendable {
    enum Action: String, Codable { case save, remove, opening, restore }
    let action: Action
    var entry: LedgerEntry?
    var id: UUID?
    var opening: LedgerOpening?
    var backup: LedgerBackup?

    public static func save(_ entry: LedgerEntry) -> Self { Self(action: .save, entry: entry) }
    public static func remove(_ id: UUID) -> Self { Self(action: .remove, id: id) }
    public static func setOpening(_ opening: LedgerOpening) -> Self { Self(action: .opening, opening: opening) }
    public static func restore(_ backup: LedgerBackup) -> Self { Self(action: .restore, backup: backup) }
}

public struct FinanceLedger: Codable, Sendable {
    public static let maximumMinor = 99_999_999_999
    public static let maximumEntries = 20_000
    public internal(set) var revision: Int
    public private(set) var opening: LedgerOpening
    public private(set) var entries: [LedgerEntry]

    public init(revision: Int = 0, opening: LedgerOpening = .init(), entries: [LedgerEntry] = []) {
        self.revision = revision
        self.opening = opening
        self.entries = entries
    }

    public var backup: LedgerBackup { LedgerBackup(opening: opening, entries: entries) }

    public var salaryBalance: Int {
        opening.salaryMinor + entries.reduce(0) { sum, entry in
            switch entry.type {
            case .income: sum + entry.amountMinor
            case .expense: sum - entry.expenseMinor
            case .transfer: sum - entry.amountMinor
            }
        }
    }

    public var savingsBalance: Int {
        opening.savingsMinor + entries.reduce(0) { $0 + ($1.type == .transfer ? $1.amountMinor : 0) }
    }

    public var recentFirst: [LedgerEntry] {
        entries.enumerated().sorted {
            $0.element.day == $1.element.day ? $0.offset > $1.offset : $0.element.day > $1.element.day
        }.map(\.element)
    }

    public func refundAllowance(for entry: LedgerEntry, excluding id: UUID? = nil) -> Int {
        entry.amountMinor - entries.reduce(0) { $0 + ($1.refundOf == entry.id && $1.id != id ? $1.amountMinor : 0) }
    }

    public func totals(for prefix: String) -> LedgerTotals {
        LedgerTotals(entries: entries.filter { $0.day.hasPrefix(prefix) })
    }

    public func applying(_ change: LedgerChange) throws -> Self {
        var next = self
        switch change.action {
        case .save:
            guard let entry = change.entry else { throw LedgerError.invalidEntry }
            if let index = next.entries.firstIndex(where: { $0.id == entry.id }) { next.entries[index] = entry }
            else { next.entries.append(entry) }
        case .remove:
            guard let id = change.id else { throw LedgerError.invalidEntry }
            next.entries.removeAll { $0.id == id }
        case .opening:
            guard let opening = change.opening else { throw LedgerError.invalidOpening }
            next.opening = opening
        case .restore:
            guard let backup = change.backup, backup.version == 1 else { throw LedgerError.invalidBackup }
            if next.opening == LedgerOpening() { next.opening = backup.opening }
            else if next.opening != backup.opening { throw LedgerError.conflictingBackup }
            var indexed = Dictionary(uniqueKeysWithValues: next.entries.map { ($0.id, $0) })
            for entry in backup.entries {
                if let old = indexed[entry.id], old != entry { throw LedgerError.conflictingBackup }
                if indexed[entry.id] == nil { next.entries.append(entry) }
                indexed[entry.id] = entry
            }
        }
        try next.validate()
        next.revision += 1
        return next
    }

    public func validate() throws {
        guard (0...Self.maximumMinor).contains(opening.salaryMinor),
              (0...Self.maximumMinor).contains(opening.savingsMinor) else { throw LedgerError.invalidOpening }
        guard entries.count <= Self.maximumEntries else { throw LedgerError.tooLarge }
        var indexed: [UUID: LedgerEntry] = [:]
        for entry in entries {
            guard indexed.updateValue(entry, forKey: entry.id) == nil,
                  (1...Self.maximumMinor).contains(entry.amountMinor),
                  entry.remark.utf16.count <= 240, Self.isDay(entry.day),
                  (entry.type == .expense) == (entry.category != nil),
                  !entry.isSalary || entry.type == .income,
                  entry.refundOf == nil || entry.type == .expense else { throw LedgerError.invalidEntry }
        }
        var refunded: [UUID: Int] = [:]
        for entry in entries {
            guard let originalID = entry.refundOf else { continue }
            guard let original = indexed[originalID], original.type == .expense, original.refundOf == nil,
                  original.category == entry.category, original.day <= entry.day else { throw LedgerError.invalidRefund }
            refunded[originalID, default: 0] += entry.amountMinor
            guard refunded[originalID, default: 0] <= original.amountMinor else { throw LedgerError.invalidRefund }
        }
    }

    private static func isDay(_ day: String) -> Bool {
        let style = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day().dateSeparator(.dash)
        guard day.count == 10, let parsed = try? style.parse(day) else { return false }
        return parsed.formatted(style) == day
    }
}

public struct LedgerTotals: Sendable {
    public private(set) var income = 0
    public private(set) var wage = 0
    public private(set) var expenses = 0
    public private(set) var saved = 0
    public private(set) var categories: [LedgerCategory: Int] = [:]

    public var target: Int { wage / 2 }
    public var budget: Int { wage - target }
    public var remaining: Int { budget - expenses }
    public var savingsGap: Int { max(0, target - saved) }
    public var savingsProgress: Double? { target > 0 ? Double(saved) / Double(target) : nil }
    public var budgetProgress: Double? { budget > 0 ? Double(expenses) / Double(budget) : nil }

    public init(entries: [LedgerEntry]) {
        for entry in entries {
            switch entry.type {
            case .income:
                income += entry.amountMinor
                if entry.isSalary { wage += entry.amountMinor }
            case .expense:
                expenses += entry.expenseMinor
                if let category = entry.category { categories[category, default: 0] += entry.expenseMinor }
            case .transfer:
                saved += entry.amountMinor
            }
        }
    }
}

struct LedgerRequest: Codable, Sendable {
    let revision: Int
    let change: LedgerChange
}

struct LedgerEnvelope: Codable {
    let data: FinanceLedger
}

extension APIClient {
    static let ledgerPath = ["finance", "ledger"]
    static let ledgerKey = "/finance/ledger"

    public func financeLedger(accessToken: String) async throws -> FinanceLedger {
        do {
            return try await send(Self.ledgerPath, accessToken: accessToken)
        } catch OfflineError.unavailable where offlineOnly && offlineStore != nil {
            return FinanceLedger()
        } catch APIError.server(let status, _, _, _) where status == 404 || status == 503 {
            guard !networkOnly, offlineStore != nil else { throw APIError.httpStatus(status) }
            return FinanceLedger()
        } catch APIError.httpStatus(let status) where (status == 404 || status == 503) && !networkOnly && offlineStore != nil {
            return FinanceLedger()
        } catch let error as URLError where !networkOnly && offlineStore != nil {
            guard [.cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet, .timedOut].contains(error.code) else { throw error }
            return FinanceLedger()
        }
    }

    public func changeFinanceLedger(_ change: LedgerChange, accessToken: String) async throws -> FinanceLedger {
        if let offlineStore, !networkOnly { return try await offlineStore.enqueueLedger(change) }
        let current = try await financeLedger(accessToken: accessToken)
        let request = LedgerRequest(revision: current.revision, change: change)
        return try await send(Self.ledgerPath, method: "POST", body: JSONEncoder().encode(request), accessToken: accessToken)
    }

    public func financeLedgerAvailable(accessToken: String) async throws -> Bool {
        do {
            let (_, response) = try await perform(Self.ledgerPath, method: "HEAD", accessToken: accessToken)
            return response.value(forHTTPHeaderField: "X-MetaSelf-Ledger") == "1"
        } catch APIError.server(let status, _, _, _) where status == 404 || status == 405 || status >= 500 {
            return false
        } catch APIError.httpStatus(let status) where status == 404 || status == 405 || status >= 500 {
            return false
        }
    }
}
