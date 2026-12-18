import CryptoKit
import Foundation
import MetaSelfCore
import Observation
import SwiftUI

// MARK: - Model

struct WorkDailyLog: Codable, Equatable, Identifiable {
    let id: String
    var dateKey: String   // "yyyy-MM-dd"
    var content: String
    let createdAt: Date
    var updatedAt: Date
}

enum WorkDailyLogError: LocalizedError {
    case emptyContent
    case duplicateDate(String)
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyContent:
            "请填写今日工作内容。"
        case let .duplicateDate(key):
            "\(key) 已有工作日志，每天最多一条，请选择其他日期。"
        case let .saveFailed(reason):
            "日志保存失败：\(reason)"
        }
    }
}

// MARK: - Local-First Store (No Delete Allowed)

@MainActor
@Observable
final class WorkDailyLogStore {
    let scope: String
    private(set) var logs: [WorkDailyLog] = []
    var lastError: String?

    @ObservationIgnored private let fileURL: URL
    private static var instances: [String: WorkDailyLogStore] = [:]

    static func shared(for scope: String) -> WorkDailyLogStore {
        if let existing = instances[scope] { return existing }
        let created = WorkDailyLogStore(scope: scope)
        instances[scope] = created
        return created
    }

    init(scope: String) {
        self.scope = scope
        let digest = SHA256.hash(data: Data(scope.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let base = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory
        let folder = base
            .appendingPathComponent("MetaSelfWorkDailyLogs", isDirectory: true)
            .appendingPathComponent(digest, isDirectory: true)
        self.fileURL = folder.appendingPathComponent("daily-logs.json")

        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? Self.decoder.decode([WorkDailyLog].self, from: data) {
            self.logs = Self.sorted(decoded)
        }
    }

    private static var encoder: JSONEncoder {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        return enc
    }

    private static var decoder: JSONDecoder {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }

    static func dateKey(for date: Date) -> String {
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    static func date(from dateKey: String) -> Date {
        let parts = dateKey.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return Date() }
        var comps = DateComponents()
        comps.year = parts[0]
        comps.month = parts[1]
        comps.day = parts[2]
        return Calendar.current.date(from: comps) ?? Date()
    }

    private static func sorted(_ items: [WorkDailyLog]) -> [WorkDailyLog] {
        items.sorted { lhs, rhs in
            if lhs.dateKey != rhs.dateKey { return lhs.dateKey > rhs.dateKey }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    func log(forDateKey key: String) -> WorkDailyLog? {
        logs.first { $0.dateKey == key }
    }

    private var isSyncing = false

    /// Offline-first merge sync: compares updatedAt with server so newer MCP edits are preserved
    /// while local-only or newer local offline logs are pushed up without losing data.
    func sync(session: AppSession) async {
        guard !isSyncing, session.isNetworkAvailable else { return }
        isSyncing = true
        defer { isSyncing = false }

        let remote = (try? await session.authorized({ try await $0.workDailyLogs(accessToken: $1) })) ?? []
        let remoteByDate = Dictionary(uniqueKeysWithValues: remote.map { ($0.dateKey, $0) })

        // 1. Push local-only or strictly newer local logs up to server
        for item in logs {
            if let existingRemote = remoteByDate[item.dateKey], existingRemote.updatedAt >= item.updatedAt {
                continue
            }
            try? await session.authorized { api, token in
                try await api.upsertWorkDailyLog(dateKey: item.dateKey, content: item.content, accessToken: token)
            }
        }

        // 2. Merge remote logs that are missing locally or strictly newer than local
        var changed = false
        for r in remote {
            if let idx = logs.firstIndex(where: { $0.dateKey == r.dateKey }) {
                if r.updatedAt > logs[idx].updatedAt && r.content != logs[idx].content {
                    logs[idx].content = r.content
                    logs[idx].updatedAt = r.updatedAt
                    changed = true
                }
            } else {
                logs.append(WorkDailyLog(id: r.id, dateKey: r.dateKey, content: r.content, createdAt: r.createdAt, updatedAt: r.updatedAt))
                changed = true
            }
        }
        if changed {
            logs = Self.sorted(logs)
            if let data = try? Self.encoder.encode(logs) {
                try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: fileURL, options: .atomic)
            }
        }
    }

    func todayLog() -> WorkDailyLog? {
        log(forDateKey: Self.dateKey(for: Date()))
    }

    func hasDuplicate(dateKey: String, excludingID: String?) -> Bool {
        logs.contains { $0.dateKey == dateKey && $0.id != excludingID }
    }

    func save(existingID: String?, date: Date, content: String) throws {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw WorkDailyLogError.emptyContent
        }
        let targetKey = Self.dateKey(for: date)
        if hasDuplicate(dateKey: targetKey, excludingID: existingID) {
            throw WorkDailyLogError.duplicateDate(targetKey)
        }

        let now = Date()
        var next = logs
        if let existingID, let idx = next.firstIndex(where: { $0.id == existingID }) {
            next[idx].dateKey = targetKey
            next[idx].content = trimmed
            next[idx].updatedAt = now
        } else {
            let created = WorkDailyLog(
                id: "work-log-\(UUID().uuidString.lowercased())",
                dateKey: targetKey,
                content: trimmed,
                createdAt: now,
                updatedAt: now
            )
            next.append(created)
        }
        let ordered = Self.sorted(next)
        do {
            let bytes = try Self.encoder.encode(ordered)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try bytes.write(to: fileURL, options: [.atomic, .completeFileProtection])
            logs = ordered
            lastError = nil
        } catch {
            lastError = error.localizedDescription
            throw WorkDailyLogError.saveFailed(error.localizedDescription)
        }
    }
}

// MARK: - Form Target Wrapper

private struct WorkDailyLogFormTarget: Identifiable {
    let id = UUID()
    let existing: WorkDailyLog?
}

// MARK: - Daily Log List View

struct WorkDailyLogSectionView: View {
    let store: WorkDailyLogStore
    @State private var formTarget: WorkDailyLogFormTarget?
    @State private var query = ""

    private var filteredLogs: [WorkDailyLog] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return store.logs }
        return store.logs.filter {
            $0.dateKey.localizedStandardContains(term) || $0.content.localizedStandardContains(term)
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            overviewCard
            if !store.logs.isEmpty {
                listCard
            }
        }
        .sheet(item: $formTarget) { target in
            WorkDailyLogFormSheet(store: store, existing: target.existing)
        }
    }

    private var overviewCard: some View {
        let hasToday = store.todayLog() != nil
        return WorkSectionCard {
            Label("日报", systemImage: "doc.text")
                .font(.headline)
                .foregroundStyle(MetaSelfStyle.accent)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(store.logs.count)")
                    .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                Text("条日报").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
            }
            .accessibilityElement(children: .combine)

            Button {
                // Rule 3: If today already has a log, tapping Add opens today's log directly for editing.
                if let today = store.todayLog() {
                    formTarget = WorkDailyLogFormTarget(existing: today)
                } else {
                    formTarget = WorkDailyLogFormTarget(existing: nil)
                }
            } label: {
                Label(hasToday ? "编辑今日日报" : "新增日报", systemImage: hasToday ? "square.and.pencil" : "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(MetaSelfStyle.onAccent)
                    .background(MetaSelfStyle.accent, in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(MetaSelfHomePressStyle())
            .accessibilityIdentifier("work-daily-log-add")
        }
    }

    private var listCard: some View {
        WorkSectionCard {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .accessibilityHidden(true)
                TextField("搜索日期或工作内容", text: $query, prompt: Text("搜索日期或工作内容").foregroundStyle(MetaSelfStyle.secondary))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .font(.subheadline)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 12))

            if filteredLogs.isEmpty {
                Text("没有匹配的工作日志")
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(filteredLogs) { log in
                        Button {
                            formTarget = WorkDailyLogFormTarget(existing: log)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(log.dateKey)
                                        .font(.subheadline.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(MetaSelfStyle.ink)
                                    if log.dateKey == WorkDailyLogStore.dateKey(for: Date()) {
                                        Text("今日")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(MetaSelfStyle.mint)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(MetaSelfStyle.mint.opacity(0.14), in: Capsule())
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                Text(log.content)
                                    .font(.subheadline)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                                    .lineLimit(3)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(MetaSelfStyle.background.opacity(0.72), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .accessibilityIdentifier("work-daily-log-\(log.dateKey)")
                    }
                }
            }
        }
    }
}

// MARK: - Unified Create / Edit Form Sheet

struct WorkDailyLogFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: WorkDailyLogStore
    let existing: WorkDailyLog?

    @State private var selectedDate: Date
    @State private var content: String
    @State private var errorMessage: String?
    @State private var confirmingDiscard = false

    private let initialDateKey: String
    private let initialContent: String

    init(store: WorkDailyLogStore, existing: WorkDailyLog?) {
        self.store = store
        self.existing = existing
        let startDate = existing.map { WorkDailyLogStore.date(from: $0.dateKey) } ?? Date()
        let startContent = existing?.content ?? ""
        _selectedDate = State(initialValue: startDate)
        _content = State(initialValue: startContent)
        self.initialDateKey = WorkDailyLogStore.dateKey(for: startDate)
        self.initialContent = startContent
    }

    private var currentDateKey: String {
        WorkDailyLogStore.dateKey(for: selectedDate)
    }

    private var isDuplicateDate: Bool {
        store.hasDuplicate(dateKey: currentDateKey, excludingID: existing?.id)
    }

    private var isDirty: Bool {
        currentDateKey != initialDateKey || content != initialContent
    }

    private var canSave: Bool {
        !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isDuplicateDate
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("日期（必填）") {
                    DatePicker("日期", selection: $selectedDate, displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: "zh_Hans_CN"))
                        .accessibilityIdentifier("work-daily-log-date")
                    if isDuplicateDate {
                        Text("\(currentDateKey) 已有日报，每天最多一条，请更换日期。")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.hardwareRed)
                    }
                }
                .metaselfRowSurface()

                Section("今日工作（必填）") {
                    TextField("记录今日完成的工作、关键进展与待跟进事项…", text: $content, axis: .vertical)
                        .lineLimit(6...18)
                        .accessibilityIdentifier("work-daily-log-content")
                }
                .metaselfRowSurface()

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(MetaSelfStyle.hardwareRed)
                    }
                    .metaselfRowSurface()
                }
            }
            .metaselfSurface()
            .navigationTitle(existing == nil ? "新增日报" : "编辑日报")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if isDirty {
                            confirmingDiscard = true
                        } else {
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        submit()
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("work-daily-log-save")
                }
            }
            .interactiveDismissDisabled(isDirty)
            .confirmationDialog("放弃未保存的修改？", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("放弃修改", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            }
        }
    }

    private func submit() {
        do {
            try store.save(existingID: existing?.id, date: selectedDate, content: content)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
