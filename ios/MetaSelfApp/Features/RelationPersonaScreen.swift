import MetaSelfCore
import SwiftUI
import UniformTypeIdentifiers

struct RelationPersonaScreen: View {
    @Environment(AppSession.self) private var session
    let personId: String
    let personName: String
    @State private var snapshot: RelationPersonaSnapshot?
    @State private var role = "other"
    @State private var mode = "试聊"
    @State private var notes = ""
    @State private var input = ""
    @State private var history: [RelationPersonaTurn] = []
    @State private var test = 0
    @State private var result: RelationPersonaEvaluation?
    @State private var swapped = false
    @State private var revealed = false
    @State private var busy = false
    @State private var problem: String?
    @State private var export: PersonaExportDocument?
    @State private var exportName = ""
    @State private var exportFormat: UTType = .plainText
    @State private var exporting = false

    private var record: RelationPersonaRecord? { snapshot?.records.first { $0.pack.role == role } }

    var body: some View {
        List {
            tabs([("other", personName), ("self", "我")], selection: $role)
                .disabled(busy)
            if snapshot?.configured == false {
                NavigationLink("配置模型") { FinanceModelSettingsScreen() }
            }
            if let problem { Text(problem).foregroundStyle(.secondary) }
            if busy { ProgressView() }
            if let record {
                tabs(["试聊", "资料", "评测"].map { ($0, $0) }, selection: $mode)
                switch mode {
                case "资料": material(record)
                case "评测": evaluation(record)
                default: chat(record)
                }
            } else if snapshot != nil {
                Text("暂无该角色的资料。").foregroundStyle(.secondary)
            }
        }.metaselfSurface()
        .navigationTitle("角色模拟")
        .task(id: session.dataRevision) { await load() }
        .refreshable { await load() }
        .onChange(of: role) { _, _ in reset() }
        .onChange(of: test) { _, _ in result = nil; revealed = false }
        .toolbar {
            if record != nil {
                Menu("导出", systemImage: "square.and.arrow.up") {
                    Button("便携版 Markdown") { Task { await share(format: "md") } }
                    Button("完整资料 JSON") { Task { await share(format: "json") } }
                }.disabled(busy)
            }
        }
        .fileExporter(isPresented: $exporting, document: export, contentType: exportFormat, defaultFilename: exportName) { result in
            if case .failure(let error) = result { problem = appErrorMessage(error) }
        }
    }

    private func tabs(_ entries: [(String, String)], selection: Binding<String>) -> some View {
        HStack(spacing: 8) {
            ForEach(entries, id: \.0) { entry in
                let selected = selection.wrappedValue == entry.0
                Button { selection.wrappedValue = entry.0 } label: {
                    Text(entry.1)
                        .font(.subheadline.weight(selected ? .semibold : .regular))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? Color.accentColor.opacity(0.15) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func chat(_ record: RelationPersonaRecord) -> some View {
        Section("试聊") {
            if history.isEmpty {
                Text("开始和 \(record.pack.name) 聊天").foregroundStyle(.secondary)
                Menu("试聊示例") {
                    ForEach(["早", "在干嘛", "上次我们说过的", "我们经历过什么"], id: \.self) { suggestion in
                        Button(suggestion) { input = suggestion }
                    }
                }
            }
            ForEach(Array(history.enumerated()), id: \.offset) { _, turn in
                VStack(alignment: .leading, spacing: 4) {
                    Text(turn.role == "user" ? record.pack.counterpart : record.pack.name).font(.footnote).foregroundStyle(.secondary)
                    Text(turn.content).textSelection(.enabled)
                }
            }
            TextField("试聊消息", text: $input, axis: .vertical)
            Button("发送") { Task { await send(record) } }
                .disabled(busy || snapshot?.configured != true || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || input.count > 4000)
            if !history.isEmpty {
                Button("重新开始") { history = [] }.disabled(busy)
            }
        }.metaselfRowSurface()
    }

    @ViewBuilder
    private func material(_ record: RelationPersonaRecord) -> some View {
        let pack = record.pack
        Section("表达统计") {
            LabeledContent("资料截至", value: pack.cutoff)
            LabeledContent("原文", value: "\(pack.sourceCount) 条")
            LabeledContent("文字消息", value: "\(pack.stats.messages) 条")
            LabeledContent("平均字数", value: pack.stats.averageLength.formatted())
            LabeledContent("含问号消息", value: pack.stats.questionRate.formatted(.percent))
            LabeledContent("资料模型", value: pack.model)
        }.metaselfRowSurface()
        Section("角色资料") {
            ForEach(Array(pack.claims.enumerated()), id: \.offset) { _, claim in
                VStack(alignment: .leading, spacing: 5) {
                    Text(claim.text)
                    if let caveat = claim.caveat { Text(caveat).font(.footnote).foregroundStyle(.secondary) }
                    ForEach(claim.evidence, id: \.self) { source in
                        NavigationLink("原文 \(source)") { RelationChatScreen(personId: personId, messageId: source) }
                    }
                }
            }
        }.metaselfRowSurface()
        Section("修订与补充") {
            TextField("修订与补充", text: $notes, axis: .vertical).lineLimit(3...9)
            Button("保存修订") { Task { await saveNotes(record) } }
                .disabled(busy || notes.count > 12000)
        }.metaselfRowSurface()
        Section("对话样例") {
            ForEach(Array(pack.examples.enumerated()), id: \.offset) { index, sample in
                DisclosureGroup("样例 \(index + 1)") {
                    ForEach(sample.context + sample.reply) { message in
                        NavigationLink {
                            RelationChatScreen(personId: personId, messageId: message.sourceId ?? message.id)
                        } label: { RelationMessageRow(message: message) }
                    }
                }
            }
        }.metaselfRowSurface()
    }

    @ViewBuilder
    private func evaluation(_ record: RelationPersonaRecord) -> some View {
        Section("留出会话盲测") {
            if record.pack.tests.indices.contains(test) {
                Picker("测试会话", selection: $test) {
                    ForEach(record.pack.tests.indices, id: \.self) { Text("测试会话 \($0 + 1)").tag($0) }
                }.disabled(busy)
                ForEach(record.pack.tests[test].context) { RelationMessageRow(message: $0) }
                Button("生成盲测") { Task { await evaluate(record) } }
                    .disabled(busy || snapshot?.configured != true)
                if let result {
                    LabeledContent("A", value: swapped ? result.simulated : result.baseline)
                    LabeledContent("B", value: swapped ? result.baseline : result.simulated)
                    Button("揭晓来源与原回复") { revealed = true }
                    if revealed {
                        Text(swapped ? "A：角色资料，B：基础提示" : "A：基础提示，B：角色资料")
                        Text(result.actual)
                    }
                }
            } else {
                Text("暂无留出测试样本。")
            }
        }.metaselfRowSurface()
    }

    private func load() async {
        await perform {
            let oldId = record?.id
            snapshot = try await session.authorized { try await $0.relationPersona(personId, token: $1) }
            if oldId != record?.id { reset() }
        }
    }

    private func reset() {
        notes = record?.pack.notes ?? ""
        input = ""
        history = []
        test = 0
        result = nil
        revealed = false
    }

    private func send(_ record: RelationPersonaRecord) async {
        let turns = history + [RelationPersonaTurn(role: "user", content: input.trimmingCharacters(in: .whitespacesAndNewlines))]
        await perform {
            let replies = try await session.authorized {
                try await $0.relationPersonaChat(personId, id: record.id, history: Array(turns.suffix(39)), token: $1)
            }
            history = turns + replies.map { RelationPersonaTurn(role: "assistant", content: $0) }
            input = ""
        }
    }

    private func saveNotes(_ record: RelationPersonaRecord) async {
        await perform {
            try await session.authorized { try await $0.saveRelationPersonaNotes(personId, id: record.id, notes: notes, token: $1) }
        }
    }

    private func evaluate(_ record: RelationPersonaRecord) async {
        await perform {
            result = try await session.authorized { try await $0.evaluateRelationPersona(personId, id: record.id, index: test, token: $1) }
            swapped = Bool.random()
            revealed = false
        }
    }

    private func share(format: String) async {
        guard let record else { return }
        await perform {
            let file = try await session.authorized { try await $0.exportRelationPersona(personId, id: record.id, format: format, token: $1) }
            export = PersonaExportDocument(text: file.text)
            exportName = "\(file.title).\(format)"
            exportFormat = format == "json" ? .json : UTType(filenameExtension: "md") ?? .plainText
            exporting = true
        }
    }

    private func perform(_ action: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await action()
            problem = nil
        } catch where !Task.isCancelled { problem = appErrorMessage(error) }
        catch {}
    }
}

private struct PersonaExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText, .json, UTType(filenameExtension: "md") ?? .plainText] }
    let text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents,
              let text = String(data: contents, encoding: .utf8) else { throw CocoaError(.fileReadCorruptFile) }
        self.text = text
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
