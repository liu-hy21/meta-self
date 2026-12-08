import MetaSelfCore
import SwiftData
import SwiftUI

struct LibraryScreen: View {
    var body: some View {
        List {
            Section("知识") {
                ForEach(LibraryArticleTopic.allCases) { topic in
                    NavigationLink { LibraryArticleScreen(topic: topic) } label: {
                        Label(topic.title, systemImage: "book.closed")
                            .padding(.vertical, 10)
                    }
                        .accessibilityIdentifier("library-topic-" + topic.rawValue)
                }
            }.metaselfRowSurface()
            Section("数据资产") {
                DisclosureGroup("绘制") {
                    NavigationLink("Blender") { assetPage("Blender", message: "此类资产暂未接入 iOS，请在网页版查看。") }
                    NavigationLink("draw.io") { assetPage("draw.io", message: "此类资产暂未接入 iOS，请在网页版查看。") }
                }
                NavigationLink("corp") { assetPage("corp", message: "此类资产暂未接入 iOS，请在网页版查看。") }
            }.metaselfRowSurface()
        }.metaselfSurface()
        .navigationTitle("资料库")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func assetPage(_ title: String, message: String) -> some View {
        ContentUnavailableView("暂不可用", systemImage: "archivebox", description: Text(message))
            .metaselfSurface()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

@MainActor
private struct LibraryArticleScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @State private var articles: [LibraryArticle]?
    @State private var loading = false
    @State private var editing = false
    @State private var message: String?
    @State private var revision = 0

    let topic: LibraryArticleTopic

    var body: some View {
        List {
            if !connectivity.isOnline {
                Label("离线 · 可查看缓存", systemImage: "wifi.slash").foregroundStyle(.secondary)
            }
            if let message {
                Text(message).foregroundStyle(.secondary)
                Button("重试") { Task { await load() } }.disabled(loading || !connectivity.isOnline)
            }
            if articles == nil && !loading && !connectivity.isOnline {
                ContentUnavailableView("暂无离线内容", systemImage: "wifi.slash", description: Text("联网后可载入或新增内容。"))
            }
            if let articles {
                if articles.isEmpty {
                    ContentUnavailableView {
                        Label("还没有内容", systemImage: "doc.text")
                    } description: {
                        Text("把值得保留的内容记在这里。")
                    } actions: {
                        Button("记一条", systemImage: "square.and.pencil") { editing = true }
                            .buttonStyle(.borderedProminent)
                            .disabled(!connectivity.isOnline)
                    }
                }
                ForEach(articles) { article in
                    Text(article.body)
                        .textSelection(.enabled)
                        .padding(.vertical, 5)
                }
            } else if loading {
                ProgressView("正在载入内容")
            }
        }.metaselfSurface()
        .navigationTitle(topic.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("记一条", systemImage: "square.and.pencil") { editing = true }
                .disabled(loading || articles == nil || !connectivity.isOnline)
        }
        .refreshable { await load() }
        .task { await load() }
        .onChange(of: connectivity.isOnline) { _, online in
            if online { Task { await load() } }
        }
        .sheet(isPresented: $editing) { LibraryArticleEditor(save: add) }
    }

    private func load() async {
        guard let active = session.active, let sessionID = session.sessionID, !loading else { return }
        let scope = cacheScope(active.scope)
        let requestRevision = revision
        if articles == nil {
            articles = try? AppCache(context: modelContext).load([LibraryArticle].self, scope: scope)
        }
        guard connectivity.isOnline else { return }
        loading = true
        message = nil
        defer { loading = false }
        do {
            let result = try await session.authorized { try await $0.libraryArticles(topic, accessToken: $1) }
            guard !Task.isCancelled, sessionID == session.sessionID, requestRevision == revision else { return }
            articles = result
            store(result, scope: scope)
        } catch {
            if !Task.isCancelled, sessionID == session.sessionID, requestRevision == revision {
                message = appErrorMessage(error)
            }
        }
    }

    private func add(_ body: String) async throws {
        guard let active = session.active, let sessionID = session.sessionID else { throw CancellationError() }
        let article = try await session.authorized { try await $0.addLibraryArticle(topic, body: body, accessToken: $1) }
        guard sessionID == session.sessionID, var current = articles else { throw CancellationError() }
        revision += 1
        message = nil
        if !current.contains(where: { $0.id == article.id }) {
            let lines = article.body.utf8.count(where: { $0 == 10 })
            let index = current.firstIndex(where: { $0.body.utf8.count(where: { $0 == 10 }) > lines }) ?? current.endIndex
            current.insert(article, at: index)
        }
        articles = current
        store(current, scope: cacheScope(active.scope))
    }

    private func cacheScope(_ account: String) -> String { "library-article:\(topic.rawValue):\(account)" }

    private func store(_ current: [LibraryArticle], scope: String) {
        do {
            try AppCache(context: modelContext).save(current, scope: scope)
        } catch {
            message = "本机知识缓存暂时无法更新。"
        }
    }
}

private struct LibraryArticleEditor: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var confirmingDiscard = false
    @State private var draft = ""
    @State private var saving = false
    @State private var message: String?

    let save: (String) async throws -> Void

    private var text: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("正文") {
                    TextEditor(text: $draft)
                        .frame(minHeight: 240)
                        .focused($focused)
                        .accessibilityLabel("正文")
                        .accessibilityIdentifier("library-article-body")
                }.metaselfRowSurface()
                if let message { Text(message).foregroundStyle(.secondary) }
            }.metaselfSurface().disabled(saving)
            .navigationTitle("记一条")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") {
                    if draft.isEmpty { dismiss() } else { confirmingDiscard = true }
                }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "保存中…" : "保存") { Task { await submit() } }
                        .disabled(saving || text.isEmpty || text.utf8.count > 65_535)
                }
            }
            .interactiveDismissDisabled(saving || !draft.isEmpty)
            .confirmationDialog("放弃未保存的内容？", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("放弃更改", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) { }
            }
            .task { focused = true }
        }
    }

    @MainActor
    private func submit() async {
        saving = true
        defer { saving = false }
        do {
            try await save(text)
            dismiss()
        } catch {
            message = appErrorMessage(error)
        }
    }
}
