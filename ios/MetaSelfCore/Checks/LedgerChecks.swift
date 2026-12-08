import Foundation
import MetaSelfCore

enum LedgerChecks {
    static func run() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let client = try APIClient(baseURL: URL(string: "http://127.0.0.1:3000")!)
        let store = try OfflineStore(scope: "ledger-qa", root: root)
        let local = client.usingOfflineStore(store).disallowingNetwork(true)
        func change(_ change: LedgerChange) async throws -> FinanceLedger {
            try await local.changeFinanceLedger(change, accessToken: "local")
        }
        let opening = LedgerOpening(salaryMinor: 200_000, savingsMinor: 9_000_000)
        _ = try await change(.setOpening(opening))
        let wage = LedgerEntry(type: .income, amountMinor: 1_500_000, isSalary: true, day: "2026-12-01")
        let transfer = LedgerEntry(type: .transfer, amountMinor: 750_000, day: "2026-12-01")
        let expense = LedgerEntry(type: .expense, amountMinor: 270_800, category: .food, day: "2026-12-06")
        let refund = LedgerEntry(type: .expense, amountMinor: 2_800, category: .food, refundOf: expense.id, day: "2026-12-07")
        let otherIncome = LedgerEntry(type: .income, amountMinor: 100, day: "2026-12-07")
        for entry in [wage, transfer, expense, refund, otherIncome] { _ = try await change(.save(entry)) }

        let reopened = try OfflineStore(scope: "ledger-qa", root: root)
        let saved = try await client.usingOfflineStore(reopened).disallowingNetwork(true).financeLedger(accessToken: "local")
        let month = saved.totals(for: "2026-12")
        try expect(saved.revision == 6 && month.target == 750_000 && month.saved == month.target,
                   "Transfers and a fixed target must survive a restart")
        try expect(month.income == 1_500_100 && month.expenses == 268_000 && month.categories[.food] == 268_000,
                   "Refunds reduce the original spending category without counting as income")
        try expect(saved.salaryBalance == 682_100 && month.remaining == 482_000 && saved.savingsBalance == 9_750_000,
                   "Carryover and other income only affect actual balances")
        do {
            _ = try saved.applying(.remove(expense.id))
            throw LedgerCheckFailure(message: "An original expense cannot be deleted while a refund points to it")
        } catch LedgerError.invalidRefund {}
        let importAgain = try saved.applying(.restore(saved.backup))
        try expect(importAgain.entries.count == saved.entries.count, "A backup import must not duplicate records")
        let restored = try FinanceLedger().applying(.restore(saved.backup))
        try expect(restored.backup.opening == opening && restored.salaryBalance == saved.salaryBalance,
                   "The export restores balances and all records")
        let pending = await reopened.status().pending
        try expect(pending.count == 6 && pending.allSatisfy { $0.path == "/finance/ledger" },
                   "Each edit belongs in the durable ledger outbox")
        print("Ledger checks passed: independent balances and budgets, refunds, outbox and backups.")
    }

    private static func expect(_ condition: Bool, _ message: String) throws {
        if !condition { throw LedgerCheckFailure(message: message) }
    }
}

private struct LedgerCheckFailure: Error { let message: String }
