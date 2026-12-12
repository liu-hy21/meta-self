import MetaSelfCore
import SwiftData
import SwiftUI

// MARK: - Data Model

enum MindKnotStatus: String, CaseIterable, Codable, Identifiable {
    case unresolved
    case easing
    case resolved

    var id: String { rawValue }

    var title: String {
        switch self {
        case .unresolved: "未解开"
        case .easing: "逐渐释怀"
        case .resolved: "已解开"
        }
    }

    var tint: Color {
        switch self {
        case .unresolved: MetaSelfStyle.hardwareRed
        case .easing: MetaSelfStyle.amber
        case .resolved: MetaSelfStyle.mint
        }
    }

    var symbol: String {
        switch self {
        case .unresolved: "circle.dashed"
        case .easing: "sun.haze"
        case .resolved: "checkmark.circle.fill"
        }
    }
}

struct MindKnot: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString.lowercased()
    var title: String
    var occurredAt: Date
    var status: MindKnotStatus
    var descriptionText: String
    var analysis: String
    var insight: String
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString.lowercased(),
        title: String = "",
        occurredAt: Date = .now,
        status: MindKnotStatus = .unresolved,
        descriptionText: String = "",
        analysis: String = "",
        insight: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.occurredAt = occurredAt
        self.status = status
        self.descriptionText = descriptionText
        self.analysis = analysis
        self.insight = insight
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var hasAnalysis: Bool { !analysis.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var hasInsight: Bool { !insight.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

// MARK: - Main Screen

@MainActor
struct MindWorkspaceScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.modelContext) private var modelContext

    @State private var knots: [MindKnot] = []
    @State private var filter: MindKnotStatus = .unresolved
    @State private var creating = false
    @State private var loaded = false

    private var cacheScope: String {
        let scope = session.active?.scope ?? "local"
        return "mind:knots:\(scope)"
    }

    private var filteredKnots: [MindKnot] {
        knots
            .filter { $0.status == filter }
            .sorted { lhs, rhs in
                if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
                return lhs.createdAt > rhs.createdAt
            }
    }

    private func count(for status: MindKnotStatus) -> Int {
        knots.filter { $0.status == status }.count
    }

    private func tabTitle(for status: MindKnotStatus) -> String {
        let n = count(for: status)
        return n > 0 ? "\(status.title) \(n)" : status.title
    }

    var body: some View {
        VStack(spacing: 0) {
            TactileSlidingTabs(
                options: MindKnotStatus.allCases,
                selection: filter,
                title: { tabTitle(for: $0) },
                dotColor: { $0.tint },
                identifier: { "mind-filter-" + $0.rawValue }
            ) { next in
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    filter = next
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 10)

            ScrollView {
                LazyVStack(spacing: HomeStyle.gap) {
                    ForEach(filteredKnots) { knot in
                        NavigationLink {
                            MindKnotDetailScreen(
                                knot: knot,
                                onUpdate: { updated in upsert(updated) },
                                onDelete: { id in delete(id) }
                            )
                        } label: {
                            MindKnotRowCard(knot: knot)
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .accessibilityIdentifier("mind-knot-" + knot.id)
                    }
                }
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.top, 4)
                .padding(.bottom, 36)
            }
        }
        .metaselfSurface()
        .navigationTitle("心态")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("记录心结", systemImage: "plus") { creating = true }
                    .labelStyle(.iconOnly)
                    .accessibilityIdentifier("mind-knot-add")
            }
        }
        .sheet(isPresented: $creating) {
            MindKnotCreateSheet { newKnot in
                upsert(newKnot)
            }
        }
        .task(id: cacheScope) {
            loadKnots()
        }
    }

    private func loadKnots() {
        let cache = AppCache(context: modelContext)
        knots = (try? cache.load([MindKnot].self, scope: cacheScope)) ?? []
        loaded = true
    }

    private func persist() {
        let cache = AppCache(context: modelContext)
        try? cache.save(knots, scope: cacheScope)
    }

    private func upsert(_ knot: MindKnot) {
        if let idx = knots.firstIndex(where: { $0.id == knot.id }) {
            knots[idx] = knot
        } else {
            knots.insert(knot, at: 0)
        }
        persist()
    }

    private func delete(_ id: String) {
        knots.removeAll { $0.id == id }
        persist()
    }
}

// MARK: - List Row Card

private struct MindKnotRowCard: View {
    let knot: MindKnot

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(knot.title)
                .font(.headline)
                .foregroundStyle(MetaSelfStyle.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !knot.descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(knot.descriptionText)
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }

            Label {
                Text(knot.occurredAt, format: .dateTime.year().month().day())
                    .font(.caption.monospacedDigit())
            } icon: {
                Image(systemName: "calendar")
                    .font(.caption2)
            }
            .foregroundStyle(MetaSelfStyle.secondary)
        }
        .padding(HomeStyle.inset + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.canvasRadius, ambientGlow: knot.status.tint)
    }
}

private struct MindKnotStatusBadge: View {
    let status: MindKnotStatus

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(status.tint)
                .frame(width: 6, height: 6)
            Text(status.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(status.tint)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(status.tint.opacity(0.12), in: Capsule())
        .overlay {
            Capsule().strokeBorder(status.tint.opacity(0.32), lineWidth: 0.7)
        }
    }
}

// MARK: - Detail Screen

private struct MindKnotDetailScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State var knot: MindKnot
    let onUpdate: (MindKnot) -> Void
    let onDelete: (String) -> Void

    @State private var editing = false
    @State private var confirmingDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomeStyle.gap) {
                // Header card: Title, Occurred Date, Quick Status Switcher
                TactileCard(radius: HomeStyle.canvasRadius, padding: HomeStyle.inset, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 10) {
                            Text(knot.title)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            MindKnotStatusBadge(status: knot.status)
                        }
                        HStack(spacing: 6) {
                            Image(systemName: "calendar")
                                .font(.caption)
                            Text("产生时间：\(knot.occurredAt.formatted(date: .numeric, time: .omitted))")
                                .font(.caption.monospacedDigit())
                        }
                        .foregroundStyle(MetaSelfStyle.secondary)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("心结状态")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(MetaSelfStyle.secondary)
                        TactileSlidingTabs(
                            options: MindKnotStatus.allCases,
                            selection: knot.status,
                            title: { $0.title },
                            dotColor: { $0.tint },
                            identifier: { "mind-detail-status-" + $0.rawValue }
                        ) { next in
                            guard next != knot.status else { return }
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                knot.status = next
                                knot.updatedAt = .now
                            }
                            onUpdate(knot)
                        }
                    }
                }

                // 1. 心结描述
                sectionCard(
                    title: "心结描述",
                    subtitle: "事件背景与内心感受",
                    content: knot.descriptionText,
                    emptyHint: "暂未填写事件背景与内心感受",
                    actionTitle: "编辑描述"
                )

                // 2. 心结分析
                sectionCard(
                    title: "心结分析",
                    subtitle: "真正困扰自己的原因",
                    content: knot.analysis,
                    emptyHint: "随着思考逐步补充真正困扰自己的核心与深层原因",
                    actionTitle: "补充分析"
                )

                // 3. 解结感悟
                sectionCard(
                    title: "解结感悟",
                    subtitle: "解决方式、认知改变与最终感悟",
                    content: knot.insight,
                    emptyHint: "记录应对方式、认知转变与释怀后的最终感悟",
                    actionTitle: "写下感悟"
                )

                Button(role: .destructive) {
                    confirmingDelete = true
                } label: {
                    HStack {
                        Spacer()
                        Label("删除这条心结", systemImage: "trash")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                    }
                    .foregroundStyle(MetaSelfStyle.hardwareRed)
                    .frame(minHeight: 46)
                    .tactileSurface(MetaSelfStyle.surface, radius: 14)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .metaselfSurface()
        .navigationTitle("心结详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") { editing = true }
                    .accessibilityIdentifier("mind-knot-edit")
            }
        }
        .sheet(isPresented: $editing) {
            MindKnotEditorSheet(knot: knot) { updated in
                knot = updated
                onUpdate(updated)
            }
        }
        .confirmationDialog("确定删除这条心结吗？", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                onDelete(knot.id)
                dismiss()
            }
            Button("取消", role: .cancel) {}
        }
    }

    private func sectionCard(
        title: String,
        subtitle: String,
        content: String,
        emptyHint: String,
        actionTitle: String
    ) -> some View {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return TactileCard(radius: HomeStyle.canvasRadius, padding: HomeStyle.inset, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(MetaSelfStyle.ink)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
                Spacer()
            }

            if trimmed.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(emptyHint)
                        .font(.subheadline)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(actionTitle) { editing = true }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .tactileRecessed(radius: 10)
                }
            } else {
                Text(trimmed)
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - Create Sheet (Minimal: Title + Description only)

private struct MindKnotCreateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var descriptionText = ""
    @State private var occurredAt: Date = .now

    let onCreate: (MindKnot) -> Void

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("一句话概括困扰", text: $title)
                        .accessibilityIdentifier("mind-create-title")
                } header: {
                    Text("心结名称")
                }

                Section {
                    TextEditor(text: $descriptionText)
                        .frame(minHeight: 130)
                        .accessibilityIdentifier("mind-create-description")
                } header: {
                    Text("心结描述")
                } footer: {
                    Text("记录事件背景与内心感受即可，心结分析与解结感悟可随着思考逐步完善。")
                }

                Section("产生时间") {
                    DatePicker("产生时间", selection: $occurredAt, displayedComponents: .date)
                        .labelsHidden()
                }
            }
            .navigationTitle("记录心结")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let now = Date.now
                        let knot = MindKnot(
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            occurredAt: occurredAt,
                            status: .unresolved,
                            descriptionText: descriptionText.trimmingCharacters(in: .whitespacesAndNewlines),
                            analysis: "",
                            insight: "",
                            createdAt: now,
                            updatedAt: now
                        )
                        onCreate(knot)
                        dismiss()
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("mind-create-save")
                }
            }
        }
    }
}

// MARK: - Full Editor Sheet (Progressive Refinement)

private struct MindKnotEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MindKnot

    let onSave: (MindKnot) -> Void

    init(knot: MindKnot, onSave: @escaping (MindKnot) -> Void) {
        _draft = State(initialValue: knot)
        self.onSave = onSave
    }

    private var canSave: Bool {
        !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !draft.descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基础信息") {
                    TextField("一句话概括困扰", text: $draft.title)
                    DatePicker("产生时间", selection: $draft.occurredAt, displayedComponents: .date)
                    Picker("心结状态", selection: $draft.status) {
                        ForEach(MindKnotStatus.allCases) { status in
                            Text(status.title).tag(status)
                        }
                    }
                }

                Section {
                    TextEditor(text: $draft.descriptionText)
                        .frame(minHeight: 110)
                } header: {
                    Text("心结描述")
                } footer: {
                    Text("事件背景与内心感受")
                }

                Section {
                    TextEditor(text: $draft.analysis)
                        .frame(minHeight: 110)
                } header: {
                    Text("心结分析")
                } footer: {
                    Text("真正困扰自己的原因")
                }

                Section {
                    TextEditor(text: $draft.insight)
                        .frame(minHeight: 110)
                } header: {
                    Text("解结感悟")
                } footer: {
                    Text("解决方式、认知改变与最终感悟")
                }
            }
            .navigationTitle("完善心结")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var updated = draft
                        updated.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.descriptionText = draft.descriptionText.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.analysis = draft.analysis.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.insight = draft.insight.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.updatedAt = .now
                        onSave(updated)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}
