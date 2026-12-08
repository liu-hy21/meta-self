import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { test } from "node:test";
import { applyLedgerChange, ledgerRequest } from "./finance-ledger";

test("ledger revisions protect writes and refunds cannot exceed or outlive an expense", () => {
  const initial = { revision: 0, opening: { salaryMinor: 0, savingsMinor: 0 }, entries: [] };
  const purchase = { id: randomUUID(), type: "EXPENSE", amountMinor: 3500, isSalary: false, category: "FOOD", day: "2026-12-01", remark: "" };
  const first = applyLedgerChange(initial, ledgerRequest.parse({ revision: 0, change: { action: "save", entry: purchase } }));
  assert.throws(() => applyLedgerChange(first, ledgerRequest.parse({ revision: 0, change: { action: "remove", id: purchase.id } })),
    { code: "SYNC_CONFLICT" });
  const refund = { ...purchase, id: randomUUID(), amountMinor: 1200, refundOf: purchase.id, day: "2026-12-02" };
  const second = applyLedgerChange(first, ledgerRequest.parse({ revision: 1, change: { action: "save", entry: refund } }));
  assert.throws(() => applyLedgerChange(second, ledgerRequest.parse({ revision: 2, change: { action: "remove", id: purchase.id } })),
    { code: "INVALID_REQUEST" });
  const duplicateRefund = { ...refund, id: randomUUID(), amountMinor: 2400 };
  assert.throws(() => applyLedgerChange(second, ledgerRequest.parse({ revision: 2, change: { action: "save", entry: duplicateRefund } })),
    { code: "INVALID_REQUEST" });
  const imported = applyLedgerChange(second, ledgerRequest.parse({
    revision: 2, change: { action: "restore", backup: { version: 1, opening: second.opening, entries: second.entries } },
  }));
  assert.equal(imported.entries.length, 2);
  assert.equal(ledgerRequest.safeParse({
    revision: 2, change: { action: "save", entry: { ...refund, type: "INCOME", category: null } },
  }).success, false);
});
