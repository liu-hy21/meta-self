import MetaSelfCore
import SwiftUI

struct RelationPersonScreen: View {
    @Environment(AppSession.self) private var session
    let person: RelationPersonRecord
    let isPrimaryPerson: Bool
    let localWallName: String?
    @State private var detail: RelationPersonRecord?
    @State private var editing = false
    @State private var addingInteraction = false
    @State private var interaction = ""
    @State private var score = 3
    @State private var saving = false
    @State private var problem: String?

    private var activePerson: RelationPersonRecord { detail ?? person }
    private var activeId: String { activePerson.id }
    private var isPlaceholder: Bool { activeId.hasPrefix("local-wall-") }
    private var showsProfile: Bool { session.showsPrivateDetails }

    init(person: RelationPersonRecord, isPrimaryPerson: Bool, localWallName: String? = nil) {
        self.person = person
        self.isPrimaryPerson = isPrimaryPerson
        self.localWallName = localWallName
    }

    var body: some View {
        let record = detail ?? person
        RelationScreen(person: record, showsProfile: showsProfile, profile: profile(record), localWallName: localWallName)
            .navigationTitle(isPrimaryPerson ? "" : record.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .sheet(isPresented: $editing) {
                if showsProfile {
                    RelationPersonEditor(person: record) { detail = $0 }
                }
            }
            .task(id: showsProfile ? session.dataRevision : nil) {
                if showsProfile { await load() }
            }
    }

    private func profile(_ person: RelationPersonRecord) -> some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("人物档案").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("编辑") { editing = true }
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                }
                LabeledContent("分类", value: person.kinds.map(\.title).joined(separator: " · "))
                ForEach(RelationPersonField.allCases.filter { $0 != .name }) { field in
                    let value = field.value(person)
                    if !value.isEmpty { LabeledContent(field.title, value: value) }
                }
            }
            .padding(18)
            .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 24))

            VStack(alignment: .leading, spacing: 2) {
                NavigationLink {
                    RelationChatScreen(personId: person.id)
                } label: {
                    profileLink("聊天原文", symbol: "bubble.left.and.bubble.right")
                }
                Divider().padding(.leading, 54)
                NavigationLink {
                    RelationAnalysisScreen(personId: person.id)
                } label: {
                    profileLink("数据分析", symbol: "chart.bar.xaxis")
                }
                Divider().padding(.leading, 54)
                NavigationLink {
                    RelationReportScreen(personId: person.id)
                } label: {
                    profileLink("AI 分析", symbol: "sparkles")
                }
                Divider().padding(.leading, 54)
                NavigationLink {
                    RelationPersonaScreen(personId: person.id, personName: person.name)
                } label: {
                    profileLink("角色模拟", symbol: "person.2")
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 14)
            .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 24))

            VStack(alignment: .leading, spacing: 14) {
                Text("互动记录").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Button("记录互动", systemImage: "plus") { addingInteraction.toggle() }
                    .frame(minHeight: 44).disabled(saving)
                if addingInteraction {
                    TextField("互动内容", text: $interaction, axis: .vertical).disabled(saving)
                    Picker("感受", selection: $score) {
                        ForEach(1...5, id: \.self) { Text("\($0) 分").tag($0) }
                    }
                    .disabled(saving)
                    Button("保存互动") { Task { await saveInteraction() } }
                        .disabled(saving || interaction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ForEach(person.recentInteractions ?? []) { item in
                    Divider()
                    Text(item.note)
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text(item.occurredAt, style: .date)
                            Spacer()
                            Text("\(item.feelingScore) / 5")
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.occurredAt, style: .date)
                            Text("\(item.feelingScore) / 5")
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                if let problem {
                    Text(problem).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 24))
        }
    }

    private func profileLink(_ title: String, symbol: String) -> some View {
        Label {
            HStack {
                Text(title).font(.body.weight(.medium))
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .accessibilityHidden(true)
            }
        } icon: {
            Image(systemName: symbol).font(.body.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.accent)
                .frame(width: 36, height: 36)
                .background(MetaSelfStyle.selection, in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
        }
        .frame(minHeight: 58)
        .contentShape(Rectangle())
    }

    private func resolveRemoteId() async throws -> String {
        if !isPlaceholder { return activeId }
        let wallName = localWallName ?? person.name
        let resolved = try await session.authorized {
            try await $0.openRelationPhotoWall(named: wallName, token: $1)
        }
        detail = resolved
        return resolved.id
    }

    private func load() async {
        do {
            if isPlaceholder, !session.isNetworkAvailable { return }
            let targetId = try await resolveRemoteId()
            let updated = try await session.authorized { try await $0.relationPerson(targetId, token: $1) }
            try Task.checkCancellation()
            guard showsProfile else { return }
            detail = updated
            problem = nil
        } catch where !Task.isCancelled {
            if isPlaceholder {
                problem = nil
            } else {
                problem = appErrorMessage(error)
            }
        }
        catch {}
    }

    private func saveInteraction() async {
        saving = true
        defer { saving = false }
        do {
            let targetId = try await resolveRemoteId()
            _ = try await session.authorized { try await $0.addRelationInteraction(targetId, note: interaction, feelingScore: score, token: $1) }
            interaction = ""
            addingInteraction = false
            await load()
        } catch { problem = appErrorMessage(error) }
    }
}

struct RelationPersonEditor: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let person: RelationPersonRecord?
    let saved: (RelationPersonRecord) async -> Void
    @State private var fields: [String: String]
    @State private var kinds: Set<RelationKind>
    @State private var problem: String?
    @State private var dirty = false
    @State private var confirmingDiscard = false
    @State private var saving = false

    init(person: RelationPersonRecord?, saved: @escaping (RelationPersonRecord) async -> Void) {
        self.person = person
        self.saved = saved
        _kinds = State(initialValue: Set(person?.kinds ?? []))
        let values = person.map { person in
            Dictionary(uniqueKeysWithValues: RelationPersonField.allCases.map { ($0.rawValue, $0.value(person)) })
        } ?? [:]
        _fields = State(initialValue: values)
    }

    var body: some View {
        NavigationStack {
            Form {
                ForEach(person == nil ? [.name] : RelationPersonField.allCases) { field in
                    TextField(
                        field.title,
                        text: Binding(
                            get: { fields[field.rawValue] ?? "" },
                            set: { fields[field.rawValue] = $0 }
                        ),
                        axis: field == .note ? .vertical : .horizontal
                    )
                    .lineLimit(field == .note ? 3...8 : 1...1)
                    .keyboardType(field == .heightCm || field == .weightKg ? .decimalPad : (field == .phone ? .phonePad : .default))
                }
                Section("分类") {
                    ForEach(RelationKind.allCases) { kind in
                        Toggle(kind.title, isOn: Binding(get: { kinds.contains(kind) }, set: {
                            if $0 { kinds.insert(kind) } else { kinds.remove(kind) }
                        }))
                    }
                }.metaselfRowSurface()
            }.metaselfSurface()
            .disabled(saving)
            .navigationTitle(person == nil ? "新增人物" : "编辑人物")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") {
                        if dirty { confirmingDiscard = true } else { dismiss() }
                    }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "保存中…" : "保存") { Task { await save() } }
                        .disabled(saving)
                }
            }
            .alert("无法保存", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("知道了", role: .cancel) { problem = nil }
            } message: {
                Text(problem ?? "")
            }
        }
        .draftDismissProtection(dirty: dirty, busy: saving, confirming: $confirmingDiscard) { dismiss() }
            .onChange(of: fields) { _, _ in dirty = true }
            .onChange(of: kinds) { _, _ in dirty = true }
    }

    private func validate() -> String? {
        let name = fields["name", default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            return "请填写「姓名」，姓名不能为空。"
        }
        if person == nil && kinds.isEmpty {
            return "请至少选择一个「分类」（如朋友、恋人、家人或其他）。"
        }
        let birthDate = fields["birthDate", default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
        if !birthDate.isEmpty {
            let pattern = #"^\d{4}-\d{2}-\d{2}$"#
            if birthDate.range(of: pattern, options: .regularExpression) == nil {
                return "「生日」格式不正确，请使用 年-月-日（例如 1999-09-27）。"
            }
        }
        let heightRaw = fields["heightCm", default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
        if !heightRaw.isEmpty {
            guard let value = Double(heightRaw), value.isFinite, value > 0 else {
                return "「身高（厘米）」必须填写大于 0 的数字。"
            }
        }
        let weightRaw = fields["weightKg", default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
        if !weightRaw.isEmpty {
            guard let value = Double(weightRaw), value.isFinite, value > 0 else {
                return "「体重（公斤）」必须填写大于 0 的数字。"
            }
        }
        return nil
    }

    private func save() async {
        if let validationError = validate() {
            problem = validationError
            return
        }
        saving = true
        defer { saving = false }
        do {
            let selectedKinds = RelationKind.allCases.filter(kinds.contains)
            let updated: RelationPersonRecord
            if let existing = person, existing.id.hasPrefix("local-wall-") {
                let resolved = try await session.authorized {
                    try await $0.openRelationPhotoWall(named: existing.name, token: $1)
                }
                updated = try await session.authorized {
                    try await $0.saveRelationPerson(resolved.id, fields: fields, kinds: selectedKinds, token: $1)
                }
            } else {
                updated = try await session.authorized {
                    try await $0.saveRelationPerson(person?.id, fields: fields, kinds: selectedKinds, token: $1)
                }
            }
            await saved(updated)
            dismiss()
        } catch { problem = appErrorMessage(error) }
    }
}

private enum RelationPersonField: String, CaseIterable, Identifiable {
    case name, phone, douyin, xiaohongshu, weibo, birthDate, zodiac, mbti, heightCm, weightKg, hometown, familySituation, undergraduate, graduate, major, company, jobTitle, note
    var id: Self { self }
    var title: String {
        switch self {
        case .name: "姓名"
        case .phone: "手机号"
        case .douyin: "抖音"
        case .xiaohongshu: "小红书"
        case .weibo: "微博"
        case .birthDate: "生日（年-月-日）"
        case .zodiac: "星座"
        case .mbti: "MBTI"
        case .heightCm: "身高（厘米）"
        case .weightKg: "体重（公斤）"
        case .hometown: "家乡"
        case .familySituation: "家庭情况"
        case .undergraduate: "本科"
        case .graduate: "研究生"
        case .major: "专业"
        case .company: "公司"
        case .jobTitle: "职位"
        case .note: "备注"
        }
    }

    func value(_ person: RelationPersonRecord) -> String {
        switch self {
        case .name: person.name
        case .phone: person.phone ?? ""
        case .douyin: person.douyin ?? ""
        case .xiaohongshu: person.xiaohongshu ?? ""
        case .weibo: person.weibo ?? ""
        case .birthDate: person.birthDate.map { String($0.ISO8601Format().prefix(10)) } ?? ""
        case .zodiac: person.zodiac ?? ""
        case .mbti: person.mbti ?? ""
        case .heightCm: person.heightCm.map { String($0) } ?? ""
        case .weightKg: person.weightKg.map { String($0) } ?? ""
        case .hometown: person.hometown ?? ""
        case .familySituation: person.familySituation ?? ""
        case .undergraduate: person.undergraduate ?? ""
        case .graduate: person.graduate ?? ""
        case .major: person.major ?? ""
        case .company: person.company ?? ""
        case .jobTitle: person.jobTitle ?? ""
        case .note: person.note ?? ""
        }
    }
}
