import MetaSelfCore
import SwiftData
import SwiftUI

@MainActor
struct MindWorkspaceScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @State private var workspace: MindWorkspace?
    @State private var editor: MindEditor.Kind?
    @State private var loading = false
    @State private var revision = 0
    @State private var message: String?

    var body: some View {
        List {
            if let message {
                Section {
                    Text(message)
                    Button("重试") { Task { await load() } }.disabled(loading)
                }.metaselfRowSurface()
            }
            if !connectivity.isOnline {
                Label("离线 · 显示上次载入的内容", systemImage: "wifi.slash").foregroundStyle(.secondary)
            }

            if let workspace {
                Section("心态日志") {
                    Button("写一条") { editor = .log }.disabled(loading)
                    if workspace.logs.isEmpty {
                        Text("还没有心态日志").foregroundStyle(.secondary)
                    }
                    ForEach(workspace.logs) { log in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(log.writtenOn, format: .dateTime.year().month().day().hour().minute())
                                .font(.caption).foregroundStyle(.secondary)
                            if let emotion = log.emotion { value("情绪", emotion) }
                            if let psyche = log.psyche { value("心理", psyche) }
                        }
                        .padding(.vertical, 4)
                    }
                    if workspace.hasMore {
                        Button("加载更多") { Task { await load(page: workspace.page + 1) } }
                            .disabled(loading)
                    }
                }.metaselfRowSurface()
            }
            if let workspace {
                Section("情绪") {
                    value("常见情绪", workspace.profile?.emotionWords)
                    value("通常强度", workspace.profile?.emotionLevel.map(String.init))
                    Button("修改情绪") { editor = .emotion }.disabled(loading)
                }.metaselfRowSurface()
                Section("心理") {
                    value("当前状态", workspace.profile?.psycheNote)
                    value("主要压力", workspace.profile?.stressNote)
                    Button("修改心理") { editor = .psyche }.disabled(loading)
                }.metaselfRowSurface()
            } else if loading {
                ProgressView("正在载入心态")
            }

            NavigationLink("NPD · 识别与应对") { MindGuideScreen() }

        }.metaselfSurface()
        .navigationTitle("心态")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await session.synchronize(); await load() }
        .task(id: session.dataRevision) { await load() }
        .onChange(of: connectivity.isOnline) { _, online in if online { Task { await load() } } }
        .sheet(item: $editor) { kind in
            MindEditor(kind: kind, profile: workspace?.profile, onSaved: apply)
        }
    }

    private func value(_ label: String, _ text: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(text ?? "未填").fixedSize(horizontal: false, vertical: true)
        }
    }

    private func load(page: Int = 1) async {
        guard let active = session.active, let sessionID = session.sessionID, !loading else { return }
        let scope = "mind:\(active.scope)"
        let cache = AppCache(context: modelContext)
        let initialRevision = revision
        if workspace == nil { workspace = try? cache.load(MindWorkspace.self, scope: scope) }
        loading = true
        message = nil
        defer { loading = false }
        do {
            var incoming = try await session.authorized { api, token in
                try await api.mindWorkspace(page: page, accessToken: token)
            }
            try Task.checkCancellation()
            guard sessionID == session.sessionID, initialRevision == revision else { return }
            if page == 1 {
                workspace = incoming
                store(incoming, scope: scope)
            } else if let previous = workspace {
                let known = Set(previous.logs.map(\.id))
                incoming.logs = previous.logs + incoming.logs.filter { !known.contains($0.id) }
                workspace = incoming
            }
        } catch {
            if !Task.isCancelled && sessionID == session.sessionID && initialRevision == revision {
                message = appErrorMessage(error)
            }
        }
    }

    private func apply(_ result: MindSave) {
        guard var current = workspace, let active = session.active else { return }
        revision += 1
        message = nil
        switch result {
        case .profile(let profile):
            current.profile = profile
        case .log(let log):
            current.logs.insert(log, at: 0)
        }
        workspace = current
        current.hasMore = current.hasMore || current.logs.count > 30
        current.logs = Array(current.logs.prefix(30))
        current.page = 1
        store(current, scope: "mind:\(active.scope)")
    }

    private func store(_ value: MindWorkspace, scope: String) {
        do {
            try AppCache(context: modelContext).save(value, scope: scope)
        } catch {
            message = "无法更新本机的心态缓存。"
        }
    }
}

private enum MindSave {
    case profile(MindProfile)
    case log(MindLog)
}

private struct MindEditor: View {
    enum Kind: String, Identifiable {
        case emotion = "修改情绪", psyche = "修改心理", log = "写心态日志"
        var id: String { rawValue }
    }

    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var first: String
    @State private var second: String
    @State private var level: Int?
    @State private var dirty = false
    @State private var confirmingDiscard = false
    @State private var saving = false
    @State private var message: String?
    let kind: Kind
    let onSaved: (MindSave) -> Void

    init(kind: Kind, profile: MindProfile?, onSaved: @escaping (MindSave) -> Void) {
        self.kind = kind
        self.onSaved = onSaved
        _first = State(initialValue: kind == .emotion ? profile?.emotionWords ?? "" : kind == .psyche ? profile?.psycheNote ?? "" : "")
        _second = State(initialValue: kind == .psyche ? profile?.stressNote ?? "" : "")
        _level = State(initialValue: profile?.emotionLevel)
    }

    var body: some View {
        NavigationStack {
            Form {
                switch kind {
                case .emotion:
                    TextField("常见情绪", text: $first, axis: .vertical)
                        .lineLimit(3...6).accessibilityIdentifier("常见情绪")
                    Picker("通常强度", selection: $level) {
                        Text("未填").tag(Int?.none)
                        ForEach(1...5, id: \.self) { Text(String($0)).tag(Int?.some($0)) }
                    }
                case .psyche:
                    TextField("当前状态", text: $first, axis: .vertical).lineLimit(3...6)
                    TextField("主要压力", text: $second, axis: .vertical).lineLimit(3...6)
                case .log:
                    TextField("情绪", text: $first, axis: .vertical).lineLimit(3...6)
                    TextField("心理", text: $second, axis: .vertical).lineLimit(3...6)
                }
                if let message { Text(message).foregroundStyle(.secondary) }
            }.metaselfSurface()
            .disabled(saving)
            .navigationTitle(kind.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if dirty { confirmingDiscard = true } else { dismiss() }
                    }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "保存中…" : "保存") { Task { await save() } }
                        .disabled(saving || emptyLog)
                }
            }
            .draftDismissProtection(dirty: dirty, busy: saving, confirming: $confirmingDiscard) { dismiss() }
            .onChange(of: first) { _, _ in dirty = true }
            .onChange(of: second) { _, _ in dirty = true }
            .onChange(of: level) { _, _ in dirty = true }
        }
    }

    private var emptyLog: Bool {
        kind == .log && first.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && second.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @MainActor
    private func save() async {
        guard !saving, let sessionID = session.sessionID else { return }
        saving = true
        message = nil
        defer { saving = false }
        do {
            let result: MindSave
            switch kind {
            case .emotion:
                let profile = try await session.authorized { try await $0.saveMindProfile(.emotion(words: first, level: level), accessToken: $1) }
                result = .profile(profile)
            case .psyche:
                let profile = try await session.authorized { try await $0.saveMindProfile(.psyche(note: first, stress: second), accessToken: $1) }
                result = .profile(profile)
            case .log:
                let log = try await session.authorized { try await $0.addMindLog(emotion: first, psyche: second, accessToken: $1) }
                result = .log(log)
            }
            guard sessionID == session.sessionID else { return }
            onSaved(result)
            dismiss()
        } catch {
            message = appErrorMessage(error)
        }
    }
}

private struct MindGuideScreen: View {
    private let guide = try? MindGuide.load()

    var body: some View {
        Group {
            if let guide {
                ScrollViewReader { proxy in
                    List {
                        Section {
                            Text(guide.introduction)
                            Button("查看应对") { proxy.scrollTo("response", anchor: .top) }
                        }.metaselfRowSurface()
                        Section("对他人的伤害") { reading(guide.harm) }.metaselfRowSurface()
                        Section("症状与特征") {
                            reading(guide.traits)
                            Text(guide.traitsNote).font(.footnote).foregroundStyle(.secondary)
                        }.metaselfRowSurface()
                        Section("如何识别") { reading(guide.recognition) }.metaselfRowSurface()
                        Section {
                            ForEach(guide.responses, id: \.self) { row in
                                if row.count == 3 {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(row[0]).font(.headline)
                                        Text("“\(row[1])”").textSelection(.enabled)
                                        Text(row[2]).foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                            DisclosureGroup("出现威胁、跟踪或暴力时") { Text(guide.safety) }
                        } header: {
                            Text("应对与反击").id("response")
                        }
                        Section {
                            DisclosureGroup("参考资料") {
                                ForEach(guide.references, id: \.url) { reference in
                                    Link(reference.title, destination: reference.url)
                                }
                            }
                        }.metaselfRowSurface()
                    }.metaselfSurface()
                }
            } else {
                ContentUnavailableView("无法载入专题", systemImage: "book.closed")
            }
        }
        .metaselfSurface()
        .navigationTitle("NPD · 识别与应对")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func reading(_ rows: [[String]]) -> some View {
        ForEach(rows, id: \.self) { row in
            if row.count == 2 {
                DisclosureGroup(row[0]) {
                    Text(row[1]).foregroundStyle(.secondary)
                }
            }
        }
    }
}
