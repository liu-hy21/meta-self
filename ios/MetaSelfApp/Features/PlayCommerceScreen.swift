import MetaSelfCore
import SwiftData
import SwiftUI

@MainActor
struct PlayCommerceScreen: View {
    private let guide = try? PlayGuide.load()

    var body: some View {
        List {
            Section {
            if let guide {
                NavigationLink("搭讪") { PlayApproachScreen(guide: guide) }
                NavigationLink("去哪玩") { PlayPlacesScreen() }
                NavigationLink("玩的节奏") { PlayRhythmScreen(categories: guide.categories) }
            } else {
                NavigationLink("去哪玩") { PlayPlacesScreen() }
                Text("无法打开搭讪与节奏资料。").foregroundStyle(.secondary)
            }
            }.metaselfRowSurface()
        }.metaselfSurface()
        .navigationTitle("玩商")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct PlayApproachScreen: View {
    let guide: PlayGuide
    @State private var selection = 0

    var body: some View {
        List {
            if !guide.stages.isEmpty {
                let stage = guide.stages[selection]
                Section {
                    Picker("搭讪流程", selection: $selection) {
                        ForEach(guide.stages.indices, id: \.self) { index in
                            Text(guide.stages[index].title).tag(index)
                        }
                    }
                }.metaselfRowSurface()
                Section(stage.title) {
                    LabeledContent("时机", value: stage.time)
                    Text(stage.goal)
                    ForEach(Array(stage.actions.enumerated()), id: \.offset) { index, action in
                        Text("\(index + 1). \(action)")
                    }
                }.metaselfRowSurface()
                Section("示例") {
                    Text(stage.example).textSelection(.enabled)
                }.metaselfRowSurface()
                Section("继续的条件") { Text(stage.next) }.metaselfRowSurface()
                Section("结束与边界") { Text(stage.stop) }.metaselfRowSurface()
                Section {
                    if let key = stage.link, let category = guide.categories.first(where: { $0.key == key }) {
                        NavigationLink("记录自己的做法") {
                            PlayRhythmScreen(categories: guide.categories, newCategory: category)
                        }
                    } else {
                        NavigationLink("查看去哪玩") { PlayPlacesScreen() }
                    }
                    HStack {
                        Button("上一步") { selection -= 1 }.disabled(selection == 0)
                        Spacer()
                        Button("下一步") { selection += 1 }.disabled(selection == guide.stages.count - 1)
                    }
                    .buttonStyle(.borderless)
                }.metaselfRowSurface()
            }
        }.metaselfSurface()
        .navigationTitle("搭讪")
        .navigationBarTitleDisplayMode(.inline)
    }
}

@MainActor
private struct PlayRhythmScreen: View {
    private struct Editor: Identifiable {
        let category: PlayGuide.Category
        var entry: PlayRhythmEntry?
        var id: String { entry?.id ?? category.key }
    }

    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @State private var entries: [PlayRhythmEntry]?
    @State private var editor: Editor?
    @State private var errorMessage: String?
    @State private var loading = false
    @State private var revision = 0
    @State private var savedCategory: String?
    let categories: [PlayGuide.Category]

    init(categories: [PlayGuide.Category], newCategory: PlayGuide.Category? = nil) {
        self.categories = categories
        _editor = State(initialValue: newCategory.map { Editor(category: $0) })
    }

    var body: some View {
        List {
            if !connectivity.isOnline {
                Label("离线 · 显示上次载入的内容", systemImage: "wifi.slash")
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.secondary)
                Button("重试") { Task { await load() } }
                    .disabled(!connectivity.isOnline || loading)
            }
            if loading && entries == nil { ProgressView("正在载入内容") }
            ForEach(categories) { category in
                Section(category.label) {
                    let notes = (entries ?? []).filter { $0.category == category.key }
                    if notes.isEmpty && entries != nil { Text("暂无内容").foregroundStyle(.secondary) }
                    ForEach(notes) { entry in
                        DisclosureGroup(entry.title) {
                            Text(entry.content).textSelection(.enabled)
                            Button("编辑") { editor = Editor(category: category, entry: entry) }
                                .accessibilityLabel("编辑" + entry.title)
                        }
                    }
                    Button("新增", systemImage: "plus") {
                        savedCategory = nil
                        editor = Editor(category: category)
                    }
                    .accessibilityLabel("新增" + category.label + "内容")
                    .disabled(!connectivity.isOnline)
                    if savedCategory == category.key {
                        Label("已保存", systemImage: "checkmark.circle").foregroundStyle(.secondary)
                    }
                }.metaselfRowSurface()
            }
        }.metaselfSurface()
        .navigationTitle("玩的节奏")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editor) { item in
            PlayEditorScreen(
                title: (item.entry == nil ? "新增 · " : "编辑 · ") + item.category.label,
                fields: [.init("title", "标题", required: true), .init("content", "正文", .long, required: true)],
                values: ["title": item.entry?.title ?? "", "content": item.entry?.content ?? ""]
            ) { fields in
                guard let title = fields["title"], let content = fields["content"] else { throw APIError.invalidResponse }
                let saved = try await session.authorized { api, token in
                    try await api.savePlayRhythm(id: item.entry?.id, category: item.category.key,
                                                title: title, content: content, accessToken: token)
                }
                revision += 1
                if let index = entries?.firstIndex(where: { $0.id == saved.id }) {
                    entries?[index] = saved
                } else {
                    entries = (entries ?? []) + [saved]
                }
                if let scope, let entries {
                    do {
                        try AppCache(context: modelContext).save(entries, scope: scope)
                    } catch {
                        errorMessage = "无法更新本机的节奏缓存。"
                    }
                }
                await load()
                savedCategory = item.category.key
            }
        }
        .task(id: session.dataRevision) { await load() }
        .refreshable { await load() }
        .onChange(of: connectivity.isOnline) { _, online in
            if online { Task { await load() } }
        }
    }

    private var scope: String? {
        session.active.map { "play-rhythm:\($0.scope)" }
    }

    private func load() async {
        guard let scope, let sessionID = session.sessionID, !loading else { return }
        let cache = AppCache(context: modelContext)
        if entries == nil { entries = try? cache.load([PlayRhythmEntry].self, scope: scope) }
        errorMessage = nil
        loading = true
        let startedRevision = revision
        defer { loading = false }
        do {
            let fresh = try await session.authorized { api, token in
                try await api.playRhythm(accessToken: token)
            }
            try Task.checkCancellation()
            guard sessionID == session.sessionID, startedRevision == revision else { return }
            entries = fresh
            try cache.save(fresh, scope: scope)
        } catch {
            guard !Task.isCancelled, sessionID == session.sessionID else { return }
            errorMessage = appErrorMessage(error)
        }
    }
}
