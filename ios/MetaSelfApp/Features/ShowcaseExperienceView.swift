import SwiftUI

struct ShowcaseIssuesView: View {
    let store: ShowcaseStore

    @State private var editingIssue: ShowcaseIssue?
    @State private var showingNewIssue = false

    private var openIssues: [ShowcaseIssue] {
        store.workspace.issues.filter { $0.status == .open }
    }

    private var resolvedIssues: [ShowcaseIssue] {
        store.workspace.issues.filter { $0.status == .resolved }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TactileCard(padding: 20, spacing: 14) {
                TactileSectionHeader(title: "待解决", symbol: "exclamationmark.bubble", tint: MetaSelfStyle.coral) {
                    Button {
                        showingNewIssue = true
                    } label: {
                        Label("记录问题", systemImage: "plus")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.onAccent)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .background(MetaSelfStyle.accent, in: Capsule())
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                }

                if openIssues.isEmpty {
                    Text("暂无待解决的展示面问题")
                        .font(.subheadline)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(openIssues.enumerated()), id: \.element.id) { index, issue in
                            if index > 0 { TactileDashedDivider() }
                            issueRow(issue)
                        }
                    }
                }
            }

            if !resolvedIssues.isEmpty {
                TactileCard(padding: 20, spacing: 14) {
                    TactileSectionHeader(title: "已解决", symbol: "checkmark.circle", tint: MetaSelfStyle.mint) {
                        Text("\(resolvedIssues.count) 条")
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }

                    VStack(spacing: 0) {
                        ForEach(Array(resolvedIssues.enumerated()), id: \.element.id) { index, issue in
                            if index > 0 { TactileDashedDivider() }
                            issueRow(issue)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showingNewIssue) {
            ShowcaseIssueEditorSheet(store: store, existing: nil)
        }
        .sheet(item: $editingIssue) { issue in
            ShowcaseIssueEditorSheet(store: store, existing: issue)
        }
    }

    private func issueRow(_ issue: ShowcaseIssue) -> some View {
        let resolved = issue.status == .resolved

        return HStack(alignment: .top, spacing: 10) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    store.toggleIssueStatus(id: issue.id)
                }
            } label: {
                Image(systemName: resolved ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(resolved ? MetaSelfStyle.mint : MetaSelfStyle.coral)
                    .padding(.top, 1)
            }
            .buttonStyle(.plain)

            Button {
                editingIssue = issue
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(issue.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(resolved ? MetaSelfStyle.secondary : MetaSelfStyle.ink)
                            .strikethrough(resolved, color: MetaSelfStyle.secondary)
                            .multilineTextAlignment(.leading)

                        Spacer(minLength: 4)

                        if let platform = issue.platform {
                            HStack(spacing: 4) {
                                Circle().fill(platform.tint).frame(width: 6, height: 6)
                                Text(platform.title)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(MetaSelfStyle.secondary)
                            }
                        }
                    }

                    if !issue.detail.isEmpty {
                        Text(issue.detail)
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 12)
    }
}

private struct ShowcaseIssueEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: ShowcaseStore
    let existing: ShowcaseIssue?

    @State private var title: String
    @State private var detail: String
    @State private var platform: ShowcasePlatform?
    @State private var confirmingDelete = false

    init(store: ShowcaseStore, existing: ShowcaseIssue?) {
        self.store = store
        self.existing = existing
        _title = State(initialValue: existing?.title ?? "")
        _detail = State(initialValue: existing?.detail ?? "")
        _platform = State(initialValue: existing?.platform)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("问题") {
                    TextField("简述当前展示面问题", text: $title)
                    Picker("平台", selection: $platform) {
                        Text("全部平台").tag(nil as ShowcasePlatform?)
                        ForEach(ShowcasePlatform.allCases) { p in
                            Text(p.title).tag(Optional(p))
                        }
                    }
                }
                .metaselfRowSurface()

                Section("详情与改进思路") {
                    TextField("补充现象、原因或改进方向（可选）", text: $detail, axis: .vertical)
                        .lineLimit(4...10)
                }
                .metaselfRowSurface()

                if let existing {
                    Section {
                        Button("删除该问题", role: .destructive) {
                            confirmingDelete = true
                        }
                    }
                    .metaselfRowSurface()
                    .confirmationDialog("确认删除这个问题？", isPresented: $confirmingDelete, titleVisibility: .visible) {
                        Button("删除", role: .destructive) {
                            store.deleteIssue(id: existing.id)
                            dismiss()
                        }
                        Button("取消", role: .cancel) { }
                    }
                }
            }
            .metaselfSurface()
            .navigationTitle(existing == nil ? "记录问题" : "编辑问题")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.upsertIssue(id: existing?.id, title: title, detail: detail, platform: platform)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
