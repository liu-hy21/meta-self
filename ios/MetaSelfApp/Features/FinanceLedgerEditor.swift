import MetaSelfCore
import SwiftUI

struct LedgerEditorRequest: Identifiable {
    var existing: LedgerEntry?
    var type: LedgerKind = .expense
    var amountMinor: Int?
    var refundOf: LedgerEntry?
    let id = UUID()
}

@MainActor
struct FinanceLedgerEditor: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editingAmount: Bool
    @State private var type: LedgerKind
    @State private var amount: String
    @State private var category: LedgerCategory?
    @State private var isSalary: Bool
    @State private var date: Date
    @State private var remark: String
    @State private var error: String?
    @State private var confirmingDelete = false
    @State private var confirmDiscard = false
    @State private var saving = false
    let request: LedgerEditorRequest
    let ledger: FinanceLedger
    let save: (LedgerChange) async throws -> Void
    private let initialDate: Date

    init(request: LedgerEditorRequest, ledger: FinanceLedger, save: @escaping (LedgerChange) async throws -> Void) {
        self.request = request
        self.ledger = ledger
        self.save = save
        let existing = request.existing
        let date = existing.flatMap { LedgerDates.date($0.day) } ?? .now
        initialDate = date
        _type = State(initialValue: existing?.type ?? request.type)
        _amount = State(initialValue: (existing?.amountMinor ?? request.amountMinor).map(decimalEntry) ?? "")
        _category = State(initialValue: existing?.category ?? request.refundOf?.category)
        _isSalary = State(initialValue: existing?.isSalary ?? true)
        _date = State(initialValue: date)
        _remark = State(initialValue: existing?.remark ?? "")
    }

    private var original: LedgerEntry? {
        request.refundOf ?? ledger.entries.first { $0.id == request.existing?.refundOf }
    }
    private var entryTitle: String {
        if original != nil { return "记录退款" }
        return request.existing == nil ? "新增账单" : "编辑账单"
    }
    private var dirty: Bool {
        type != (request.existing?.type ?? request.type) ||
        amount != ((request.existing?.amountMinor ?? request.amountMinor).map(decimalEntry) ?? "") ||
        category != (request.existing?.category ?? request.refundOf?.category) ||
        isSalary != (request.existing?.isSalary ?? true) || remark != (request.existing?.remark ?? "") ||
        LedgerDates.day(date) != LedgerDates.day(initialDate)
    }
    private var valid: Bool {
        guard let minor = parseLedgerMinor(amount), minor > 0, remark.utf16.count <= 240 else { return false }
        return type != .expense || category != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                if let original {
                    Section("原消费") {
                        LabeledContent(original.title, value: original.category?.title ?? "")
                        LabeledContent("剩余可退", value: ledgerMoney(ledger.refundAllowance(for: original, excluding: request.existing?.id), visible: true))
                    }.financeRowSurface()
                } else {
                    TactileSlidingTabs(
                        options: [LedgerKind.expense, .income, .transfer],
                        selection: type,
                        title: { $0.title },
                        dotColor: {
                            switch $0 {
                            case .expense: MetaSelfStyle.amber
                            case .income: MetaSelfStyle.mint
                            case .transfer: MetaSelfStyle.violet
                            }
                        },
                        containerIdentifier: "ledger-entry-kind",
                        compact: true
                    ) { type = $0 }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                }
                Section(original != nil ? "退款金额（元）" : "\(type.title)金额（元）") {
                    HStack {
                        Text("¥")
                        TextField("0.00", text: $amount)
                            .keyboardType(.decimalPad)
                            .focused($editingAmount)
                            .accessibilityLabel("金额")
                            .accessibilityIdentifier("ledger-entry-amount")
                    }
                    .font(.title.bold().monospacedDigit())
                }.financeRowSurface()

                if type == .expense && original == nil {
                    Section("消费分类") {
                        ForEach(LedgerCategory.allCases) { value in
                            Button {
                                category = value
                            } label: {
                                HStack {
                                    Text(value.title)
                                    Spacer()
                                    if category == value { Image(systemName: "checkmark").accessibilityHidden(true) }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(category == value ? .isSelected : [])
                            .accessibilityIdentifier("ledger-category-" + value.rawValue)
                        }
                    }.financeRowSurface()
                }
                if type == .income {
                    Section { Toggle("工资收入", isOn: $isSalary) }.financeRowSurface()
                } else if type == .transfer {
                    Section {
                        LabeledContent("转出", value: "工资卡")
                        LabeledContent("转入", value: "绝对储蓄卡")
                    }.financeRowSurface()
                }

                Section {
                    DatePicker("交易日期", selection: $date, displayedComponents: .date)
                        .environment(\.calendar, LedgerDates.calendar)
                        .environment(\.timeZone, LedgerDates.calendar.timeZone)
                    TextField("备注（选填）", text: $remark)
                        .accessibilityIdentifier("ledger-entry-remark")
                }.financeRowSurface()

                if let error { Text(error).foregroundStyle(LedgerStyle.secondary) }
                if let existing = request.existing {
                    Section {
                        if existing.type == .expense && existing.refundOf == nil &&
                            ledger.refundAllowance(for: existing) > 0 {
                            Button("记录退款", systemImage: "arrow.uturn.backward") { refund = existing }
                        }
                        Button("删除账单", role: .destructive) { confirmingDelete = true }
                    }.financeRowSurface()
                }
            }
            .financeSurface()
            .defaultFocus($editingAmount, request.existing == nil)
            .disabled(saving)
            .navigationTitle(entryTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { if dirty { confirmDiscard = true } else { dismiss() } }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { submitEntry() }
                        .disabled(!valid || saving)
                        .accessibilityIdentifier("ledger-entry-save")
                }
            }
            .draftDismissProtection(dirty: dirty, busy: saving, confirming: $confirmDiscard) { dismiss() }
            .confirmationDialog("删除这笔账单？", isPresented: $confirmingDelete, titleVisibility: .visible) {
                if let existing = request.existing {
                    Button("删除", role: .destructive) { Task { await submit(.remove(existing.id)) } }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后会重新计算余额和统计。")
            }
            .sheet(item: $refund) { original in
                FinanceLedgerEditor(request: .init(type: .expense, refundOf: original), ledger: ledger) { change in
                    try await save(change)
                    dismiss()
                }
            }
        }
    }

    @State private var refund: LedgerEntry?

    private func submitEntry() {
        guard let minor = parseLedgerMinor(amount) else { return }
        let entry = LedgerEntry(
            id: request.existing?.id ?? UUID(), type: type, amountMinor: minor,
            category: type == .expense ? category : nil, isSalary: type == .income && isSalary,
            refundOf: original?.id, day: LedgerDates.day(date), remark: remark.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        Task { await submit(.save(entry)) }
    }

    private func submit(_ change: LedgerChange) async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do { try await save(change); dismiss() }
        catch { self.error = appErrorMessage(error) }
    }
}

@MainActor
struct LedgerOpeningEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var salary: String
    @State private var savings: String
    @State private var busy = false
    @State private var error: String?
    let save: (LedgerChange) async throws -> Void

    init(existing: LedgerOpening, save: @escaping (LedgerChange) async throws -> Void) {
        _salary = State(initialValue: decimalEntry(existing.salaryMinor))
        _savings = State(initialValue: decimalEntry(existing.savingsMinor))
        self.save = save
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("工资卡（元）") {
                        TextField("0.00", text: $salary)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            .accessibilityLabel("工资卡期初余额")
                    }
                    LabeledContent("绝对储蓄卡（元）") {
                        TextField("0.00", text: $savings)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            .accessibilityLabel("绝对储蓄卡期初余额")
                    }
                } header: {
                    Text("第一笔账单之前的余额")
                }.financeRowSurface()
                if let error { Text(error).foregroundStyle(.secondary) }
            }
            .financeSurface()
            .disabled(busy)
            .navigationTitle("期初余额")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await submit() } }
                        .disabled(busy || parseLedgerMinor(salary) == nil || parseLedgerMinor(savings) == nil)
                }
            }
            .interactiveDismissDisabled(busy)
        }
    }

    private func submit() async {
        guard !busy, let salary = parseLedgerMinor(salary), let savings = parseLedgerMinor(savings) else { return }
        busy = true
        defer { busy = false }
        do { try await save(.setOpening(.init(salaryMinor: salary, savingsMinor: savings))); dismiss() }
        catch { self.error = appErrorMessage(error) }
    }
}

private func parseLedgerMinor(_ text: String) -> Int? {
    let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
    guard normalized.range(of: #"^\d{1,9}(?:\.\d{0,2})?$"#, options: .regularExpression) != nil,
          let amount = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
    else { return nil }
    let minor = NSDecimalNumber(decimal: amount * 100).intValue
    return (0...FinanceLedger.maximumMinor).contains(minor) ? minor : nil
}
