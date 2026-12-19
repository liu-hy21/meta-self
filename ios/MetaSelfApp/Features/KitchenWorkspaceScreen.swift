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
                Group {
                    if let dishID {
                        KitchenDetailScreen(workspace: $workspace, kind: .dish, id: dishID, edit: openEditor)
                    } else {
                        KitchenDashboard(workspace: $workspace, edit: openEditor)
                    }
                }
                .metaselfReveal()
            } else {
                Group {
                    if loading || (message == nil && online) {
                        ProgressView("正在载入厨房")
                    } else {
                        ContentUnavailableView("暂无厨房资料", systemImage: "fork.knife")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .metaselfSurface()
                .navigationTitle(dishID == nil ? "厨房" : "菜品")
                .navigationBarTitleDisplayMode(.inline)
                .metaselfReveal()
            }
        }
        .metaselfAnimation(value: workspace != nil)
        .safeAreaInset(edge: .top, spacing: 0) {
            if !online || message != nil {
                TactileStatusBanner(
                    offlineText: !online ? (workspace == nil ? "离线 · 联网后载入" : "离线 · 显示上次载入的资料") : nil,
                    errorText: message,
                    canRetry: online,
                    busy: loading,
                    onRetry: { Task { await load() } }
                )
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.vertical, 8)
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
        editor = target
    }

    private func load() async {
        guard let active = session.active, let sessionID = session.sessionID, !loading else { return }
        let scope = cacheKey(active.scope)
        let previousRevision = revision
        if workspace == nil {
            workspace = try? AppCache(context: modelContext).load(KitchenWorkspace.self, scope: scope)
        }
        let shouldRefresh = online
        loading = true
        message = nil
        defer { loading = false }
        do {
            let incoming = try await session.authorized { api, token in
                try await api.kitchenWorkspace(accessToken: token, refresh: shouldRefresh)
            }
            try Task.checkCancellation()
            guard sessionID == session.sessionID, previousRevision == revision else { return }
            store(incoming, scope: scope)
        } catch {
            if !Task.isCancelled && sessionID == session.sessionID && previousRevision == revision {
                let problem = appErrorMessage(error)
                if workspace == nil, shouldRefresh,
                   let cached = try? await session.authorized({ api, token in
                       try await api.disallowingNetwork(true).kitchenWorkspace(accessToken: token)
                   }), sessionID == session.sessionID, previousRevision == revision, !Task.isCancelled {
                    store(cached, scope: scope)
                }
                guard sessionID == session.sessionID, previousRevision == revision, !Task.isCancelled else { return }
                message = problem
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
    @State private var duration: String
    @State private var guidedRecipe: KitchenGuidedRecipeDraft?
    @State private var saving = false
    @State private var confirmingDeletion = false
    @State private var confirmingDiscard = false
    @State private var message: String?

    let target: KitchenEditorTarget
    let onSave: (KitchenEntryDraft) async throws -> Void
    let onDelete: (KitchenEntry) async throws -> Void
    private let initialGuidedRecipe: KitchenGuidedRecipeDraft?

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
        let recipe = KitchenRecipe(ingredients: entry?.ingredients, cookingProcess: entry?.cookingProcess)
        _cookingProcess = State(initialValue: recipe.process)
        _duration = State(initialValue: recipe.duration ?? "")
        let guided = KitchenGuidedRecipeDraft(recipe: recipe, isNew: entry == nil && target.kind == .dish)
        initialGuidedRecipe = guided
        _guidedRecipe = State(initialValue: guided)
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
                    Section {
                        TextField("用时（选填）", text: $duration, prompt: Text("例如 10–15 分钟"))
                            .accessibilityIdentifier("kitchen-duration")
                    }.metaselfRowSurface()
                    if let guided = Binding($guidedRecipe) {
                        KitchenGuidedRecipeFields(draft: guided)
                    } else {
                        Section("原材料") {
                            TextField("输入原材料", text: $ingredients, axis: .vertical).lineLimit(3...9)
                        }.metaselfRowSurface()
                        Section("烹饪流程") {
                            TextField("输入步骤", text: $cookingProcess, axis: .vertical).lineLimit(3...9)
                        }.metaselfRowSurface()
                    }
                } else {
                    Section("说明") { TextField("输入说明", text: $description, axis: .vertical).lineLimit(3...9) }.metaselfRowSurface()
                }
                if target.entry != nil {
                    Button("删除", role: .destructive) { confirmingDeletion = true }
                        .disabled(saving)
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
        let recipe = KitchenRecipe(ingredients: entry?.ingredients, cookingProcess: entry?.cookingProcess)
        return name != (entry?.name ?? "") || choice != originalChoice
            || description != (entry?.description ?? "") || ingredients != (entry?.ingredients ?? "")
            || cookingProcess != recipe.process || duration != (recipe.duration ?? "")
            || guidedRecipe != initialGuidedRecipe
    }

    private func submit() async {
        let changedRecipe = guidedRecipe == initialGuidedRecipe ? nil : guidedRecipe
        let draft = KitchenEntryDraft(
            kind: target.kind, name: name, choice: choice, description: description,
            ingredients: changedRecipe?.encodedIngredients ?? ingredients,
            cookingProcess: KitchenRecipe.cookingProcess(duration: duration, steps: changedRecipe?.encodedSteps ?? cookingProcess)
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

private struct KitchenGuidedRecipeDraft: Equatable {
    struct Group: Identifiable, Equatable {
        let id = UUID()
        var title = ""
        var amounts = ""
    }

    struct Step: Identifiable, Equatable {
        let id = UUID()
        var title = ""
        var instructions = ""
        var groups: Set<UUID> = []
    }

    var groups: [Group] = []
    var steps: [Step] = []

    init?(recipe: KitchenRecipe, isNew: Bool) {
        if isNew {
            steps = [Step()]
            return
        }
        let titles = recipe.ingredients.compactMap(\.title)
        guard recipe.hasNamedSteps, recipe.steps.allSatisfy({ $0.title != nil }),
              titles.count == recipe.ingredients.count, Set(titles).count == titles.count else { return nil }
        let groups = recipe.ingredients.compactMap { section in
            section.title.map { Group(title: $0, amounts: section.lines.joined(separator: "\n")) }
        }
        let ids = Dictionary(uniqueKeysWithValues: groups.map { ($0.title, $0.id) })
        self.groups = groups
        steps = recipe.steps.compactMap { section in
            guard let title = section.title else { return nil }
            let content = recipe.content(for: section)
            return Step(title: title, instructions: content.lines.joined(separator: "\n"),
                        groups: Set(content.ingredients.compactMap { $0.title.flatMap { ids[$0] } }))
        }
    }

    var encodedIngredients: String {
        let titles = groupTitles
        return groups.compactMap { group in
            titles[group.id].map { "【\($0)】\n\(group.amounts)" }
        }.joined(separator: "\n\n")
    }

    var encodedSteps: String {
        let titles = groupTitles
        return steps.enumerated().compactMap { index, step in
            let body = step.instructions.trimmingCharacters(in: .whitespacesAndNewlines)
            let linked = groups.filter { step.groups.contains($0.id) }.compactMap { titles[$0.id] }
            let title = step.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty || !body.isEmpty || !linked.isEmpty else { return nil }
            if body.isEmpty && linked.isEmpty { return title }
            let ingredients = linked.isEmpty ? "" : "用料：" + linked.joined(separator: "、")
            return ["【\(title.isEmpty ? "步骤 \(index + 1)" : title)】", body, ingredients]
                .filter { !$0.isEmpty }.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    private var groupTitles: [UUID: String] {
        var names: [UUID: String] = [:]
        var used: Set<String> = []
        for (index, group) in groups.enumerated() where !group.amounts.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let title = group.title.replacingOccurrences(of: "、", with: "／").trimmingCharacters(in: .whitespacesAndNewlines)
            let base = title.isEmpty ? "用料 \(index + 1)" : title
            var name = base
            var suffix = 2
            while !used.insert(name).inserted {
                name = "\(base)（\(suffix)）"
                suffix += 1
            }
            names[group.id] = name
        }
        return names
    }
}

private struct KitchenGuidedRecipeFields: View {
    @Binding var draft: KitchenGuidedRecipeDraft

    var body: some View {
        Section("用料") {
            ForEach($draft.groups) { $group in
                VStack(alignment: .leading, spacing: 8) {
                    TextField("分组名称（例如 碗底）", text: $group.title)
                        .font(.body.weight(.semibold))
                    TextField("材料和用量", text: $group.amounts, axis: .vertical).lineLimit(2...6)
                }
                .padding(.vertical, 4)
            }
            .onDelete { draft.groups.remove(atOffsets: $0) }
            Button("添加用料组", systemImage: "plus") { draft.groups.append(.init()) }
        }.metaselfRowSurface()
        Section("烹饪步骤") {
            ForEach($draft.steps) { $step in
                VStack(alignment: .leading, spacing: 8) {
                    TextField("步骤名称", text: $step.title)
                        .font(.body.weight(.semibold))
                    TextField("这一步怎么做", text: $step.instructions, axis: .vertical).lineLimit(2...6)
                    if !draft.groups.isEmpty {
                        Menu {
                            ForEach(Array(draft.groups.enumerated()), id: \.element.id) { index, group in
                                Toggle(group.title.isEmpty ? "用料 \(index + 1)" : group.title,
                                       isOn: Binding(get: { step.groups.contains(group.id) }, set: { selected in
                                           if selected { step.groups.insert(group.id) }
                                           else { step.groups.remove(group.id) }
                                       }))
                            }
                        } label: {
                            let names = draft.groups.enumerated().compactMap { index, group in
                                step.groups.contains(group.id) ? (group.title.isEmpty ? "用料 \(index + 1)" : group.title) : nil
                            }
                            Label(names.isEmpty ? "关联用料" : names.joined(separator: "、"), systemImage: "link")
                                .font(.subheadline)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .onDelete { draft.steps.remove(atOffsets: $0) }
            Button("添加步骤", systemImage: "plus") { draft.steps.append(.init()) }
        }.metaselfRowSurface()
    }
}
