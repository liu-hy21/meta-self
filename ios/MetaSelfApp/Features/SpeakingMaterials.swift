import SwiftUI
import MetaSelfCore
import UniformTypeIdentifiers

struct SpeakingLevel: Identifiable {
    let id: String
    let title: String
    let prompt: String
    let days: Int
    static let all = [
        Self(id:"L1", title:"个人职业", prompt:"用三句话介绍你的岗位、职责和一项最近的成果。", days:90),
        Self(id:"L2", title:"公司业务", prompt:"选一个公开产品，写下它服务谁、解决什么问题。", days:30),
        Self(id:"L3", title:"部门业务", prompt:"举例说明谁使用车云数据、需要什么、如何交付。", days:30),
        Self(id:"L4", title:"专业技术", prompt:"记录一个英文术语，用通俗的话解释它和技术取舍。", days:14),
        Self(id:"L5", title:"项目实践", prompt:"记录本周的一个难点、你的行动和可公开的结果。", days:7),
        Self(id:"L6", title:"职场沟通", prompt:"写下会议中最难回答的一句追问，以及你想表达的意思。", days:7)
    ]
    func current(_ rows: [SpeakingMaterial]) -> [SpeakingMaterial] {
        let removed = Set(rows.compactMap(\.replaces))
        return rows.filter { $0.level == id && !removed.contains($0.id) }.sorted { $0.createdAt > $1.createdAt }
    }
    static func due(_ rows: [SpeakingMaterial], at date: Date = .now) -> [Self] {
        all.filter { level in
            guard let latest = level.current(rows).first else { return true }
            return date.timeIntervalSince(latest.createdAt) >= Double(level.days) * 86400
        }
    }
}

extension Notification.Name {
    static let speakingUpdated = Notification.Name("metaself.speaking.updated")
}

struct SpeakingTodo: View {
    @Environment(AppSession.self) private var session
    @State private var due: SpeakingLevel?
    @State private var revision = 0

    var body: some View {
        Group {
            if let due, !session.isPresentationMode, session.isCardVisible(.work) {
                NavigationLink {
                    SpeakingMaterialsView(initial: due)
                } label: {
                    WorkSectionCard {
                        Label("口语待办 · " + due.id + " " + due.title, systemImage: "text.bubble")
                            .font(.headline)
                        Text(due.prompt).font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                            .multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(MetaSelfHomePressStyle())
                .accessibilityIdentifier("speaking-todo")
                .padding(.horizontal, HomeStyle.gutter)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .speakingUpdated)) { _ in revision += 1 }
        .task(id: "\(session.active?.scope ?? "")-\(session.dataRevision)-\(revision)-\(session.isPresentationMode)") {
            guard !session.isPresentationMode, session.isCardVisible(.work) else { due = nil; return }
            let rows = try? await session.authorized { try await $0.speakingMaterials(accessToken: $1) }
            if !Task.isCancelled { due = SpeakingLevel.due(rows ?? []).first }
        }
    }
}

struct SpeakingMaterialsView: View {
    @Environment(AppSession.self) private var session
    @State private var rows: [SpeakingMaterial] = []
    @State private var editing: SpeakingMaterial?
    @State private var editor: SpeakingLevel?
    @State private var loaded = false
    let initial: SpeakingLevel?
    init(initial: SpeakingLevel? = nil) { self.initial = initial }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if !session.isPresentationMode && session.isCardVisible(.work) {
                    ForEach(SpeakingLevel.all) { level in
                        WorkSectionCard {
                            HStack {
                                Text(level.id).foregroundStyle(MetaSelfStyle.info)
                                Text(level.title)
                                Spacer()
                                if SpeakingLevel.due(rows).contains(where: { $0.id == level.id }) {
                                    Text("待补充").font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                                }
                                Button { editing = nil; editor = level } label: {
                                    Image(systemName: "plus.circle").frame(width: 44,height: 44)
                                }.accessibilityLabel("新增" + level.title)
                            }.font(.headline)
                            Text(level.prompt).font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                            ForEach(level.current(rows)) { row in
                                Divider()
                                Button {
                                    editing = row
                                    editor = level
                                } label: {
                                    Text(row.text).multilineTextAlignment(.leading).lineLimit(3)
                                        .frame(maxWidth: .infinity,alignment: .leading)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
            }.padding(HomeStyle.gutter)
        }
        .metaselfSurface()
        .navigationTitle("口语素材")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task {
            await load()
            if !loaded { loaded = true; editor = initial }
        }
        .refreshable { await load() }
        .sheet(item: $editor) { level in
            SpeakingEditor(level: level, original: editing) { row in
                rows.removeAll { $0.id == row.id }
                rows.append(row)
                NotificationCenter.default.post(name: .speakingUpdated, object: nil)
                if let scope = session.active?.scope {
                    Task { await InboxScheduler.shared.refresh(scope: scope, session: session) }
                }
            }
        }
    }

    private func load() async {
        if let values = try? await session.authorized({ try await $0.speakingMaterials(accessToken: $1) }) {
            let known = Set(rows.map(\.id))
            rows += values.filter { !known.contains($0.id) }
        }
    }
}

private struct SpeakingEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    let level: SpeakingLevel
    let original: SpeakingMaterial?
    let saved: (SpeakingMaterial) -> Void
    @State private var text = ""
    @State private var importing = false
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(level.prompt) {
                    TextEditor(text: $text).frame(minHeight: 160).accessibilityIdentifier("speaking-text")
                    Button("导入 TXT 或 Markdown") { importing = true }.buttonStyle(.borderless)
                    Text("仅保存可向 ChatGPT 提供的脱敏内容。请移除姓名、内部代号、凭证和未公开数据。最多 4000 字。")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let error { Text(error).foregroundStyle(.red) }
                }
            }.navigationTitle(level.title).navigationBarTitleDisplayMode(.inline)
            .onAppear { if text.isEmpty { text = original?.text ?? "" } }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, UTType(filenameExtension: "md") ?? .text]) { result in
                do {
                    let url = try result.get()
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) <= 20000 else {
                        error = "请选择 20 KB 以内的文本。"; return
                    }
                    text += (text.isEmpty ? "" : "\n") + (try String(contentsOf: url, encoding: .utf8))
                    error = nil
                } catch { self.error = "请使用 UTF-8 文本文件。" }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saving = true
                        Task {
                            defer { saving = false }
                            do {
                                let row = try await session.authorized {
                                    try await $0.saveSpeakingMaterial(level: level.id, text: text.trimmingCharacters(in: .whitespacesAndNewlines), replaces: original?.id, accessToken: $1)
                                }
                                saved(row)
                                dismiss()
                            } catch { self.error = "未完成保存，请检查内容或同步状态。" }
                        }
                    }.disabled(saving || text.utf16.count > 4000 || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
