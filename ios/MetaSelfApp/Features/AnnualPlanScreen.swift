import MetaSelfCore
import SwiftData
import SwiftUI

@MainActor
struct AnnualPlanScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var workspace = PlanWorkspace()
    @State private var loadedScope: String?
    @State private var loadedSessionID: UUID?
    @State private var syncing = false
    @State private var syncAgain = false
    @State private var cacheFailed = false
    @State private var message: String?
    @State private var editor: EditorInput?
    @State private var conflictChoice: Bool?

    var body: some View {
        Group {
            if let content = workspace.visibleContent {
                List {
                    status
                    if let server = workspace.server, workspace.hasConflict {
                        Section("同步冲突") {
                            Text("服务器上的规划已更新。你的草稿已保留。")
                            NavigationLink("查看服务器版本") {
                                List {
                                    PlanConflictComparison(local: content, server: server.content)
                                }.metaselfSurface()
                                    .navigationTitle("服务器版本")
                                    .navigationBarTitleDisplayMode(.inline)
                            }
                            Button("使用服务器版本", role: .destructive) { conflictChoice = false }
                                .disabled(syncing)
                            Button("用草稿覆盖服务器", role: .destructive) { conflictChoice = true }
                                .disabled(!connectivity.isOnline || syncing)
                        }.metaselfRowSurface()
                    }
                    if content.contains(where: hasPlanDetails) {
                        PlanSections(content: content)
                    } else {
                        ContentUnavailableView("还没有年度规划", systemImage: "calendar", description: Text("点按编辑添加板块和子任务。"))
                    }
                }.metaselfSurface()
                .refreshable { await synchronize() }
            } else if syncing || loadedScope == nil && !cacheFailed {
                ProgressView("正在载入规划")
            } else {
                ContentUnavailableView {
                    Label("暂时无法查看规划", systemImage: "calendar")
                } description: {
                    Text(message ?? "请联网获取规划。获取后即可离线查看。")
                } actions: {
                    Button("重试") { Task { await open() } }
                        .frame(minHeight: 44)
                }
            }
        }
        .navigationTitle("2027 年规划")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem {
                if let content = workspace.visibleContent, let base = workspace.pending?.baseVersion ?? workspace.server?.version {
                    Button("编辑") { editor = EditorInput(content: content, baseVersion: base) }
                        .frame(minHeight: 44)
                        .disabled(syncing || cacheFailed)
                }
            }
        }
        .sheet(item: $editor, onDismiss: { requestSync() }) { draft in
            PlanEditor(content: draft.content) { content in
                try editWorkspace { $0.saveDraft(content, baseVersion: draft.baseVersion) }
                editor = nil
            }
        }
        .confirmationDialog(
            "确认处理同步冲突",
            isPresented: Binding(get: { conflictChoice != nil }, set: { if !$0 { conflictChoice = nil } }),
            titleVisibility: .visible
        ) {
            Button(conflictChoice == true ? "用本机草稿更新服务器" : "放弃本机草稿，使用服务器版本", role: .destructive) {
                if let choice = conflictChoice { resolveConflict(keepDraft: choice) }
                conflictChoice = nil
            }
            Button("取消", role: .cancel) { conflictChoice = nil }
        } message: {
            Text(conflictChoice == true ? "服务器上的规划将被当前草稿替换。" : "当前本机草稿将被丢弃，请先查看服务器版本。")
        }
        .task { await open() }
        .onChange(of: connectivity.isOnline) { _, online in
            if online { requestSync() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { requestSync() }
        }
    }

    @ViewBuilder private var status: some View {
        if workspace.server != nil || syncing || !connectivity.isOnline || workspace.pending != nil || message != nil {
            Section {
                if syncing { ProgressView("正在同步") }
                if !syncing && connectivity.isOnline && workspace.pending == nil && message == nil {
                    Label("已同步", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("年度规划已与服务器同步")
                }
                if !connectivity.isOnline { Label("当前离线", systemImage: "wifi.slash") }
                if workspace.pending != nil && !workspace.hasConflict {
                    Text("草稿已保存在本机，等待同步。")
                }
                if let message { Text(message).foregroundStyle(.secondary) }
                if message != nil && connectivity.isOnline && !syncing && !workspace.hasConflict {
                    Button("重试同步") { Task { await open() } }
                        .frame(minHeight: 44)
                }
            }.metaselfRowSurface()
                .accessibilityElement(children: .contain)
        }
    }

    private func open() async {
        guard let scope = session.active?.scope, let sessionID = session.sessionID else { return }
        if loadedSessionID != sessionID {
            do {
                workspace = try AppCache(context: modelContext).load(PlanWorkspace.self, scope: scope) ?? PlanWorkspace()
                loadedScope = scope
                loadedSessionID = sessionID
                cacheFailed = false
            } catch {
                cacheFailed = true
                message = "无法读取本机规划，请重试。"
                return
            }
        }
        await synchronize()
    }

    private func requestSync() {
        if syncing {
            syncAgain = true
        } else {
            Task { await synchronize() }
        }
    }

    private func synchronize() async {
        guard let sessionID = loadedSessionID, sessionID == session.sessionID,
              !syncing, editor == nil, connectivity.isOnline else { return }
        syncing = true
        message = nil
        defer {
            syncing = false
            if syncAgain {
                syncAgain = false
                requestSync()
            }
        }

        do {
            let latest = try await fetchPlan()
            try Task.checkCancellation()
            guard sessionID == session.sessionID else { return }
            try editWorkspace { $0.accept(latest) }
            if let draft = workspace.pending, !workspace.hasConflict {
                do {
                    let saved = try await session.authorized { api, token in
                        try await api.saveAnnualPlan(content: draft.content, version: draft.baseVersion, accessToken: token)
                    }
                    try Task.checkCancellation()
                    guard sessionID == session.sessionID else { return }
                    try editWorkspace { $0.accept(saved) }
                } catch APIError.server(409, "VERSION_CONFLICT", _, _) {
                    let current = try await fetchPlan()
                    try Task.checkCancellation()
                    guard sessionID == session.sessionID else { return }
                    try editWorkspace { $0.accept(current) }
                }
            }
        } catch is CancellationError {
            return
        } catch {
            guard sessionID == session.sessionID else { return }
            message = appErrorMessage(error)
        }
    }

    private func fetchPlan() async throws -> AnnualPlan {
        try await session.authorized { api, token in
            try await api.annualPlan(accessToken: token)
        }
    }

    private func editWorkspace(_ change: (inout PlanWorkspace) -> Void) throws {
        guard let scope = loadedScope, let loadedSessionID, loadedSessionID == session.sessionID else {
            throw AppSession.SessionError.unavailable
        }
        var next = workspace
        change(&next)
        try AppCache(context: modelContext).save(next, scope: scope)
        workspace = next
    }

    private func resolveConflict(keepDraft: Bool) {
        guard !syncing else { return }
        do {
            try editWorkspace {
                if keepDraft { $0.keepDraftAgainstLatestVersion() } else { $0.discardDraft() }
            }
            message = nil
            if keepDraft { Task { await synchronize() } }
        } catch {
            message = appErrorMessage(error)
        }
    }
}

private struct EditorInput: Identifiable {
    let id = UUID()
    let content: [AnnualPlan.Section]
    let baseVersion: Int
}

private func hasPlanDetails(_ group: AnnualPlan.Section) -> Bool {
    !group.name.isEmpty || group.tasks.contains { task in
        !task.title.isEmpty || task.steps.contains { !$0.isEmpty }
    }
}

private struct PlanSections: View {
    let content: [AnnualPlan.Section]

    var body: some View {
        ForEach(content.indices.filter { hasPlanDetails(content[$0]) }, id: \.self) { index in
            let group = content[index]
            Section(group.name.isEmpty ? "板块 \(index + 1)" : group.name) {
                ForEach(group.tasks.indices.filter { index in
                    let task = group.tasks[index]
                    return !task.title.isEmpty || task.steps.contains { !$0.isEmpty }
                }, id: \.self) { taskIndex in
                    let task = group.tasks[taskIndex]
                    VStack(alignment: .leading, spacing: 8) {
                        Text(task.title.isEmpty ? "子任务 \(taskIndex + 1)" : task.title).font(.headline)
                        ForEach(task.steps.indices.filter { !task.steps[$0].isEmpty }, id: \.self) { step in
                            Text(task.steps[step]).foregroundStyle(.secondary)
                        }
                    }
                }
            }.metaselfRowSurface()
        }
    }
}

private struct PlanEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var content: [AnnualPlan.Section]
    @State private var initialContent: [AnnualPlan.Section]?
    @State private var confirmingDiscard = false
    @State private var revealedTasks: Set<String> = []
    @State private var revealedSteps: Set<String> = []
    @State private var message: String?
    let save: ([AnnualPlan.Section]) throws -> Void

    var body: some View {
        NavigationStack {
            Form {
                if let message { Text(message).foregroundStyle(.secondary) }
                ForEach(content.indices, id: \.self) { index in
                    DisclosureGroup(content[index].name.isEmpty ? "板块 \(index + 1)" : content[index].name) {
                        TextField("板块名称", text: $content[index].name)
                        ForEach(content[index].tasks.indices.filter { taskIndex in
                            let task = content[index].tasks[taskIndex]
                            return !task.title.isEmpty || task.steps.contains { !$0.isEmpty }
                                || revealedTasks.contains("\(index)-\(taskIndex)")
                        }, id: \.self) { taskIndex in
                            VStack(alignment: .leading, spacing: 12) {
                                Text("子任务 \(taskIndex + 1)").font(.headline)
                                TextField("任务名称", text: $content[index].tasks[taskIndex].title, axis: .vertical)
                                    .accessibilityLabel("子任务 \(taskIndex + 1)")
                                ForEach(content[index].tasks[taskIndex].steps.indices.filter { step in
                                    !content[index].tasks[taskIndex].steps[step].isEmpty
                                        || revealedSteps.contains("\(index)-\(taskIndex)-\(step)")
                                }, id: \.self) { step in
                                    LabeledContent("行动 \(step + 1)") {
                                        TextField("填写行动", text: $content[index].tasks[taskIndex].steps[step], axis: .vertical)
                                            .accessibilityLabel("行动 \(step + 1)")
                                    }
                                }
                                if let step = content[index].tasks[taskIndex].steps.indices.first(where: {
                                    content[index].tasks[taskIndex].steps[$0].isEmpty
                                        && !revealedSteps.contains("\(index)-\(taskIndex)-\($0)")
                                }) {
                                    Button("添加行动", systemImage: "plus") {
                                        revealedSteps.insert("\(index)-\(taskIndex)-\(step)")
                                    }
                                }
                            }
                            .padding(.vertical, 8)
                        }
                        if let taskIndex = content[index].tasks.indices.first(where: {
                            let task = content[index].tasks[$0]
                            return task.title.isEmpty && task.steps.allSatisfy(\.isEmpty)
                                && !revealedTasks.contains("\(index)-\($0)")
                        }) {
                            Button("添加子任务", systemImage: "plus") {
                                revealedTasks.insert("\(index)-\(taskIndex)")
                            }
                        }
                    }.metaselfRowSurface()
                }
            }.metaselfSurface()
            .navigationTitle("编辑年度规划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if content != initialContent { confirmingDiscard = true }
                        else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存草稿") { saveDraft() }
                }
            }
        }
        .onAppear { if initialContent == nil { initialContent = content } }
        .interactiveDismissDisabled(content != initialContent)
        .confirmationDialog("放弃本次修改？", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        } message: {
            Text("尚未保存的输入将被丢弃。")
        }
    }

    private func saveDraft() {
        guard content.allSatisfy({ group in
            group.name.utf16.count <= 80 && group.tasks.allSatisfy { task in
                task.title.utf16.count <= 3_000 && task.steps.allSatisfy { $0.utf16.count <= 3_000 }
            }
        }) else {
            message = "板块名称最多 80 字，每个子任务或行动最多 3000 字。"
            return
        }
        do { try save(content) }
        catch { message = "草稿未能写入本机，请重试。输入内容仍在编辑器中。" }
    }
}


private struct PlanConflictComparison: View {
    let local: [AnnualPlan.Section]
    let server: [AnnualPlan.Section]

    var body: some View {
        ForEach(0..<max(local.count, server.count), id: \.self) { index in
            let localSection = local.indices.contains(index) ? local[index] : nil
            let serverSection = server.indices.contains(index) ? server[index] : nil
            if localSection != serverSection {
                Section("板块 \(index + 1) · 有差异") {
                    version("本机草稿", section: localSection)
                    version("服务器版本", section: serverSection)
                }.metaselfRowSurface()
            }
        }
    }

    private func version(_ title: String, section: AnnualPlan.Section?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            if let section {
                Text(section.name.isEmpty ? "未命名板块" : section.name)
                ForEach(section.tasks.indices, id: \.self) { index in
                    let task = section.tasks[index]
                    if !task.title.isEmpty || task.steps.contains(where: { !$0.isEmpty }) {
                        Text(task.title.isEmpty ? "未命名子任务" : task.title).font(.subheadline.weight(.semibold))
                        ForEach(task.steps.indices.filter { !task.steps[$0].isEmpty }, id: \.self) { step in
                            Text(task.steps[step]).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Text("此版本没有该板块").foregroundStyle(.secondary)
            }
        }
        .textSelection(.enabled)
        .padding(.vertical, 8)
    }
}
