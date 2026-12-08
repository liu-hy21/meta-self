import Foundation

public struct FinanceWorkspace: Codable, Sendable {
    public let holdings: [FinanceHolding]
    public let logs: [FinanceHoldingLog]
    public let snapshots: [FinanceSnapshot]
    public let metrics: FinanceMetrics
    public let ideal: [FinanceIdealLayer]
    public let schwabTotalUsdMinor: Int
    public let goldMetrics: [FinanceGoldMetric]
    public let plans: FinancePlans
    public let expenses: FinanceExpenses
}

public struct FinanceHolding: Codable, Identifiable, Sendable {
    public var id: String { account }
    public let account: String
    public let label: String
    public let region: String
    public let currency: String
    public let currencyLabel: String
    public let inputKind: String
    public let formKey: String
    public let decimals: Int
    public let schwabGroup: Bool
    public let allocationKey: String?
    public let allocationLabel: String?
    public let allocationColor: String?
    public let rateToCny: Double
    public let subgroup: String?
    public let amountMinor: Int
    public let cnyMinor: Int
    public let quantityMinor: Int?
    public let priceMinor: Int?
    public let priceFetchedAt: String?
}

public struct FinanceHoldingLog: Codable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let currency: String
    public let previousAmountMinor: Int?
    public let newAmountMinor: Int
    public let totalCnyMinor: Int
    public let createdAt: String
}

public struct FinanceSnapshot: Codable, Identifiable, Sendable {
    public var id: String { day }
    public let day: String
    public let totalCnyMinor: Int
}

public struct FinanceMetrics: Codable, Sendable {
    public let totalCnyMinor: Int
    public let strategyBaseCnyMinor: Int
    public let liquidCashCnyMinor: Int
    public let configurableCashCnyMinor: Int
    public let cashFloorCnyMinor: Int
    public let cashFloorStatus: String
    public let cashShortfallCnyMinor: Int
    public let slices: [FinanceLayer]
    public let rules: [FinanceRule]
    public let layerStatus: [String: String]
}

public struct FinanceLayer: Codable, Identifiable, Sendable {
    public var id: String { key }
    public let key: String
    public let label: String
    public let cnyMinor: Int
    public let color: String
}

public struct FinanceRule: Codable, Identifiable, Sendable {
    public var id: String { key }
    public let key: String
    public let label: String
    public let layerKey: String?
    public let limitPct: Double
    public let currentCnyMinor: Int
    public let ratioPct: Double?
    public let status: String
}

public struct FinanceIdealLayer: Codable, Identifiable, Sendable {
    public var id: String { key }
    public let key: String
    public let label: String
    public let targetPct: Double
    public let detail: String?
}

public struct FinanceGoldMetric: Codable, Identifiable, Sendable {
    public var id: String { label }
    public let label: String
    public let value: Double
}

public struct FinanceQuote: Codable, Identifiable, Sendable {
    public var id: String { account }
    public let account: String
    public let priceMinor: Int?
    public let day: String?
    public let cached: Bool
}

public struct FinanceHoldingsResult: Decodable, Sendable {
    public let ok: Bool
    public let code: String?
    public let assets: [String]?
    public let fallbackAssets: [String]?
}

public struct FinancePlans: Codable, Sendable {
    public let qqq: FinancePlan?
    public let gold: FinancePlan?
}

public struct FinancePlan: Codable, Sendable {
    public let highPrice: Double
    public let firstDrawdownPct: Double
    public let fifthDrawdownPct: Double
    public let cash: Double
    public let rows: [FinancePlanRow]
}

public struct FinancePlanRow: Codable, Sendable {
    public let drawdown: Double
    public let triggerPrice: Double
    public let probability: Double
    public let allocation: Double
    public let shares: Double
    public let amountMinor: Int
    public let averageCost: Double
    public let loss: Double
}

public struct FinancePlanDraft: Encodable, Sendable {
    public var highPrice: String
    public var firstDrawdownPct: String
    public var fifthDrawdownPct: String
    public var cash: String

    public init(plan: FinancePlan?) {
        let style = FloatingPointFormatStyle<Double>.number.locale(Locale(identifier: "en_US_POSIX"))
            .grouping(.never).precision(.fractionLength(0...2))
        highPrice = plan?.highPrice.formatted(style) ?? ""
        firstDrawdownPct = plan?.firstDrawdownPct.formatted(style) ?? ""
        fifthDrawdownPct = plan?.fifthDrawdownPct.formatted(style) ?? ""
        cash = plan?.cash.formatted(style) ?? ""
    }
}

public enum FinancePlanKind: String, Sendable {
    case qqq, gold
}

private struct FinancePlanResult: Decodable {
    let plan: FinancePlan?
    let error: String?

    init(from decoder: Decoder) throws {
        enum Key: String, CodingKey { case ok, error }
        let values = try decoder.container(keyedBy: Key.self)
        if try values.decode(Bool.self, forKey: .ok) {
            plan = try FinancePlan(from: decoder)
            error = nil
        } else {
            plan = nil
            error = try values.decode(String.self, forKey: .error)
        }
    }
}

public struct FinanceExpenses: Codable, Sendable {
    public let records: [FinanceExpense]
    public let total: Int
    public let page: Int
    public let pageCount: Int
    public let years: [FinanceExpenseYear]
    public let selectedYear: Int?
    public let selectedYearTotalMinor: Int?
    public let selectedYearTypeTotals: [FinanceExpenseTypeTotal]
}

public struct FinanceExpenseYear: Codable, Identifiable, Sendable {
    public var id: Int { year }
    public let year: Int
    public let totalMinor: Int
}

public struct FinanceExpenseTypeTotal: Codable, Identifiable, Sendable {
    public var id: FinanceExpenseType { type }
    public let type: FinanceExpenseType
    public let amountMinor: Int
    public let status: String?
}

public enum FinanceExpenseType: String, Codable, CaseIterable, Identifiable, Sendable {
    case travel = "TRAVEL", item = "ITEM", outfit = "OUTFIT", date = "DATE", medical = "MEDICAL", daily = "DAILY"
    public var id: Self { self }
    public var label: String {
        switch self {
        case .travel: "旅游"
        case .item: "物件"
        case .outfit: "穿搭"
        case .date: "约会"
        case .medical: "医疗"
        case .daily: "基本日常"
        }
    }
}

public struct FinanceExpense: Codable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let type: FinanceExpenseType
    public let amountMinor: Int
    public let occurredOn: String
}

public struct FinanceExpenseDraft: Encodable, Sendable {
    public let title: String
    public let amountYuan: String
    public let occurredOn: String
    public let type: FinanceExpenseType

    public init(title: String, amountYuan: String, occurredOn: String, type: FinanceExpenseType) {
        self.title = title
        self.amountYuan = amountYuan
        self.occurredOn = occurredOn
        self.type = type
    }
}

public struct FinanceChatMessage: Encodable, Sendable {
    public enum Role: String, Encodable, Sendable { case user, assistant }
    public let role: Role
    public let content: String

    public init(role: Role, content: String) {
        self.role = role
        self.content = content
    }
}

private struct FinanceChatRequest: Encodable {
    let year: Int?
    let history: [FinanceChatMessage]
    let mode: String

    func encode(to encoder: Encoder) throws {
        enum Key: String, CodingKey { case year, history, mode }
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(year, forKey: .year)
        try container.encode(history, forKey: .history)
        try container.encode(mode, forKey: .mode)
    }
}

public struct FinanceIssue: LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

private struct FinanceChatEvent: Decodable {
    let type: String
    let text: String?
    let message: String?
    let toolSteps: [String]?
}

extension APIClient {
    public func finance(year: Int? = nil, page: Int = 1, accessToken: String) async throws -> FinanceWorkspace {
        var query = [URLQueryItem(name: "page", value: String(page))]
        if let year { query.append(URLQueryItem(name: "year", value: String(year))) }
        let offlineQuery = query + [URLQueryItem(name: "offline", value: "1")]
        if !networkOnly, let bytes = await offlineStore?.read(OfflineStore.key(["finance"], query: offlineQuery)) {
            return try decode(bytes)
        }
        if networkOnly { query = offlineQuery }
        return try await send(["finance"], accessToken: accessToken, query: query)
    }

    public func financeQuotes(accessToken: String) async throws -> [FinanceQuote] {
        try await send(["finance", "holdings"], accessToken: accessToken)
    }

    public func saveFinanceHoldings(_ fields: [String: String], accessToken: String) async throws -> FinanceHoldingsResult {
        let data = try JSONEncoder().encode(["fields": fields])
        return try await send(["finance", "holdings"], method: "PUT", body: data, accessToken: accessToken)
    }

    public func saveFinancePlan(_ draft: FinancePlanDraft, kind: FinancePlanKind, accessToken: String) async throws -> FinancePlan {
        let data = try JSONEncoder().encode(draft)
        let result: FinancePlanResult = try await send(
            ["finance", "plans", kind.rawValue], method: "PUT", body: data, accessToken: accessToken
        )
        guard let plan = result.plan else { throw FinanceIssue(result.error ?? "无法保存买入计划。") }
        return plan
    }

    public func saveFinanceExpense(_ draft: FinanceExpenseDraft, id: String?, accessToken: String) async throws -> FinanceExpense {
        let data = try JSONEncoder().encode(draft)
        let path = ["finance", "expenses"]
        if let id {
            return try await send(path + [id], method: "PATCH", body: data, accessToken: accessToken)
        }
        return try await send(path, method: "POST", body: data, accessToken: accessToken)
    }

    public func chatAboutFinance(
        year: Int?, history: [FinanceChatMessage], followup: Bool, accessToken: String,
        onDelta: @MainActor @Sendable (String) -> Void
    ) async throws -> [String] {
        let data = try JSONEncoder().encode(FinanceChatRequest(year: year, history: history, mode: followup ? "followup" : "initial"))
        let request = try makeRequest(
            ["finance", "expenses", "chat"], method: "POST", body: data, contentType: "application/json",
            accept: "application/x-ndjson", accessToken: accessToken
        )
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
                if data.count == 16_384 { break }
            }
            throw responseError(status: http.statusCode, bytes: data)
        }
        guard http.mimeType == "application/x-ndjson" else { throw APIError.invalidResponse }

        let decoder = JSONDecoder()
        for try await line in bytes.lines where !line.isEmpty {
            let event = try decoder.decode(FinanceChatEvent.self, from: Data(line.utf8))
            switch event.type {
            case "delta": if let text = event.text { await onDelta(text) }
            case "done": return event.toolSteps ?? []
            case "error": throw FinanceIssue(event.message ?? "分析失败，请重试。")
            default: continue
            }
        }
        throw FinanceIssue("分析连接已中断，请重试。")
    }
}

public struct FinanceModelStatus: Codable, Sendable {
    public let configured: Bool
    public let apiKeyMasked: String
    public let baseUrl: String
    public let model: String
    public let reasoningEffort: String
    public let source: String
}

public struct FinanceModelDraft: Encodable, Sendable {
    public var apiKey = ""
    public var baseUrl = "https://api.deepseek.com/v1"
    public var model = ""
    public var reasoningEffort = "auto"
    public var clearStoredKey = false

    public init() {}
}

private struct FinanceModelSaveResult: Decodable {
    let ok: Bool
    let status: FinanceModelStatus?
    let error: String?
}

private struct FinanceModelListResult: Decodable {
    let ok: Bool
    let models: [String]?
    let error: String?
}

extension APIClient {
    public func financeModelStatus(accessToken: String) async throws -> FinanceModelStatus {
        try await send(["finance", "model"], accessToken: accessToken)
    }

    public func saveFinanceModel(_ draft: FinanceModelDraft, accessToken: String) async throws -> FinanceModelStatus {
        let body = try JSONEncoder().encode(draft)
        let result: FinanceModelSaveResult = try await send(["finance", "model"], method: "PUT", body: body, accessToken: accessToken)
        guard result.ok, let status = result.status else { throw FinanceIssue(result.error ?? "无法保存模型配置。") }
        return status
    }

    public func financeModelChoices(_ draft: FinanceModelDraft, accessToken: String) async throws -> [String] {
        let body = try JSONEncoder().encode(["apiKey": draft.apiKey, "baseUrl": draft.baseUrl])
        let result: FinanceModelListResult = try await send(["finance", "model", "models"], method: "POST", body: body, accessToken: accessToken)
        guard result.ok, let models = result.models else { throw FinanceIssue(result.error ?? "无法获取模型列表。") }
        return models
    }
}
