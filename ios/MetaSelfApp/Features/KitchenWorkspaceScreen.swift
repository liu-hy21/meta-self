import MetaSelfCore
import SwiftData
import SwiftUI

@MainActor
struct KitchenWorkspaceScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @State private var workspace: KitchenWorkspace?
    @State private var editor: KitchenEditorTarget?
    @State private var loading = false
    @State private var revision = 0
    @State private var message: String?
    private let dishID: String?

    private var online: Bool { connectivity.isOnline && session.isNetworkAvailable }

    init(dishID: String? = nil) {
        self.dishID = dishID
    }

    var body: some View {
        Group {
            if workspace != nil {
                if let dishID {
                    KitchenDetailScreen(workspace: $workspace, kind: .dish, id: dishID, edit: openEditor)
                } else {
                    KitchenDashboard(workspace: $workspace, edit: openEditor)
                }
            } else {
                Group {
                    if loading || (message == nil && online) {
                        ProgressView("正在载入厨房")
                    } else {
                        ContentUnavailableView("暂无厨房资料", systemImage: "fork.knife")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(MetaSelfStyle.background)
                .navigationTitle(dishID == nil ? "厨房" : "菜品")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !online || message != nil {
                VStack(alignment: .leading, spacing: 6) {
                    if !online {
                        Label(workspace == nil ? "离线 · 联网后载入" : "离线 · 显示上次载入的资料", systemImage: "wifi.slash")
                    }
                    if let message {
                        Text(message)
                        if online {
                            Button("重试") { Task { await load() } }.disabled(loading)
                        }
                    }
                }
                .font(.footnote)
                .foregroundStyle(MetaSelfStyle.secondary)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(MetaSelfStyle.background)
            }
        }
        .task(id: session.dataRevision) { await load() }
        .refreshable { await session.synchronize(); await load() }
        .onChange(of: online) { _, online in if online { Task { await load() } } }
        .sheet(item: $editor) { target in
            KitchenEntryEditor(target: target, onSave: { draft in
                try await save(draft, id: target.entry?.id)
            }, onDelete: delete)
        }
    }

    private func openEditor(_ target: KitchenEditorTarget) {
        guard online else { return }
        editor = target
    }

    private func load() async {
        guard let active = session.active, let sessionID = session.sessionID, !loading else { return }
        let scope = cacheKey(active.scope)
        let previousRevision = revision
        if workspace == nil {
            workspace = try? AppCache(context: modelContext).load(KitchenWorkspace.self, scope: scope)
        }
        loading = true
        message = nil
        defer { loading = false }
        do {
            let incoming = try await session.authorized { api, token in
                try await api.kitchenWorkspace(accessToken: token)
            }
            try Task.checkCancellation()
            guard sessionID == session.sessionID, previousRevision == revision else { return }
            store(incoming, scope: scope)
        } catch {
            if !Task.isCancelled && sessionID == session.sessionID && previousRevision == revision {
                message = appErrorMessage(error)
            }
        }
    }

    private func save(_ draft: KitchenEntryDraft, id: String?) async throws {
        guard let sessionID = session.sessionID, let active = session.active else { throw CancellationError() }
        let item = try await session.authorized { api, token in
            try await api.saveKitchenEntry(draft, id: id, accessToken: token)
        }
        guard sessionID == session.sessionID, var updated = workspace else { return }
        updated.items.removeAll { $0.id == item.id && $0.kind == item.kind }
        updated.items.append(item)
        revision += 1
        store(updated, scope: cacheKey(active.scope))
    }

    private func delete(_ entry: KitchenEntry) async throws {
        guard let sessionID = session.sessionID, let active = session.active else { throw CancellationError() }
        try await session.authorized { api, token in
            try await api.deleteKitchenEntry(kind: entry.kind, id: entry.id, accessToken: token)
        }
        guard sessionID == session.sessionID, var updated = workspace else { return }
        updated.items.removeAll { $0.id == entry.id && $0.kind == entry.kind }
        revision += 1
        store(updated, scope: cacheKey(active.scope))
    }

    private func cacheKey(_ scope: String) -> String { "kitchen:" + scope }

    private func store(_ value: KitchenWorkspace, scope: String) {
        workspace = value
        message = nil
        do {
            try AppCache(context: modelContext).save(value, scope: scope)
        } catch {
            message = "无法更新本机的厨房缓存。"
        }
    }
}

struct KitchenEditorTarget: Identifiable {
    let kind: KitchenKind
    let entry: KitchenEntry?
    let defaultChoice: KitchenChoice?

    init(kind: KitchenKind, entry: KitchenEntry?, defaultChoice: KitchenChoice? = nil) {
        self.kind = kind
        self.entry = entry
        self.defaultChoice = defaultChoice
    }

    var id: String { entry?.id ?? kind.rawValue }

    var initialChoice: KitchenChoice {
        if let selected = entry?.group ?? defaultChoice { return selected }
        switch kind {
        case .dish: return .low
        case .cleaning: return .daily
        default: return .medium
        }
    }
}

@MainActor
private struct KitchenEntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Connectivity.self) private var connectivity
    @Environment(AppSession.self) private var session
    @State private var name: String
    @State private var choice: KitchenChoice
    @State private var description: String
    @State private var ingredients: String
    @State private var cookingProcess: String
    @State private var saving = false
    @State private var confirmingDeletion = false
    @State private var confirmingDiscard = false
    @State private var message: String?

    let target: KitchenEditorTarget
    let onSave: (KitchenEntryDraft) async throws -> Void
    let onDelete: (KitchenEntry) async throws -> Void

    init(target: KitchenEditorTarget, onSave: @escaping (KitchenEntryDraft) async throws -> Void,
         onDelete: @escaping (KitchenEntry) async throws -> Void) {
        self.target = target
        self.onSave = onSave
        self.onDelete = onDelete
        let entry = target.entry
        _name = State(initialValue: entry?.name ?? "")
        _choice = State(initialValue: target.initialChoice)
        _description = State(initialValue: entry?.description ?? "")
        _ingredients = State(initialValue: entry?.ingredients ?? "")
        _cookingProcess = State(initialValue: entry?.cookingProcess ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("名称（必填）") {
                    TextField("输入名称", text: $name).accessibilityIdentifier("kitchen-name")
                }.metaselfRowSurface()
                Picker(target.kind.fieldTitle, selection: $choice) {
                    ForEach(target.kind.choices) { item in Text(item.title).tag(item) }
                }
                .accessibilityIdentifier("kitchen-editor-choice")
                if target.kind == .dish {
                    Section("原材料") { TextField("输入原材料", text: $ingredients, axis: .vertical).lineLimit(3...9) }.metaselfRowSurface()
                    Section("烹饪流程") { TextField("输入步骤", text: $cookingProcess, axis: .vertical).lineLimit(3...9) }.metaselfRowSurface()
                } else {
                    Section("说明") { TextField("输入说明", text: $description, axis: .vertical).lineLimit(3...9) }.metaselfRowSurface()
                }
                if target.entry != nil {
                    Button("删除", role: .destructive) { confirmingDeletion = true }
                        .disabled(saving || !connectivity.isOnline || !session.isNetworkAvailable)
                }
                if let message { Text(message).foregroundStyle(.secondary) }
            }
            .disabled(saving)
            .metaselfSurface()
            .navigationTitle(target.entry == nil ? "新增" : "编辑")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { if isDirty { confirmingDiscard = true } else { dismiss() } }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await submit() } }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !connectivity.isOnline || !session.isNetworkAvailable || saving)
                }
            }
            .confirmationDialog("删除这条厨房记录？", isPresented: $confirmingDeletion, titleVisibility: .visible) {
                if let entry = target.entry {
                    Button("删除", role: .destructive) { Task { await perform { try await onDelete(entry) } } }
                }
            }
            .interactiveDismissDisabled(saving || isDirty)
            .confirmationDialog("放弃未保存的修改？", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("放弃修改", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            }
        }
    }

    private var isDirty: Bool {
        let entry = target.entry
        let originalChoice = target.initialChoice
        return name != (entry?.name ?? "") || choice != originalChoice
            || description != (entry?.description ?? "") || ingredients != (entry?.ingredients ?? "")
            || cookingProcess != (entry?.cookingProcess ?? "")
    }

    private func submit() async {
        let draft = KitchenEntryDraft(
            kind: target.kind, name: name, choice: choice, description: description,
            ingredients: ingredients, cookingProcess: cookingProcess
        )
        await perform { try await onSave(draft) }
    }

    private func perform(_ action: () async throws -> Void) async {
        guard !saving else { return }
        saving = true
        message = nil
        defer { saving = false }
        do {
            try await action()
            dismiss()
        } catch {
            message = appErrorMessage(error)
        }
    }
}
