import MetaSelfCore
import SwiftUI

struct ChoresDashboard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var workspace: FamilyChoreWorkspace?
    let weekStart: Date
    let working: Bool
    let add: (FamilyChoreCadence) -> Void
    let edit: (FamilyChore) -> Void
    let complete: (FamilyChore, Bool) -> Void

    var body: some View {
        let groups = Dictionary(grouping: workspace?.items ?? [], by: \.cadence)
        let weekly = groups[.weekly, default: []]
        let pending = weekly.filter { !isDone($0) }
        let completed = weekly.filter(isDone).sorted {
            ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast)
        }
        let layout = dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        VStack(spacing: 16) {
            WeeklyChorePanel(
                pending: pending, completed: completed, working: working,
                add: { add(.weekly) }, edit: edit, complete: complete
            )
            layout {
                ForEach([FamilyChoreCadence.daily, .monthly]) { cadence in
                    NavigationLink {
                        ChoreCadenceScreen(workspace: $workspace, cadence: cadence, working: working, add: add, edit: edit)
                    } label: {
                        cadenceTile(cadence, count: groups[cadence, default: []].count)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .accessibilityIdentifier("chores-cadence-" + cadence.rawValue)
                }
            }
        }
    }

    private func isDone(_ item: FamilyChore) -> Bool {
        item.completedAt.map { $0 >= weekStart } ?? false
    }

    private func cadenceTile(_ cadence: FamilyChoreCadence, count: Int) -> some View {
        ChorePanel {
            HStack(spacing: 8) {
                ChoreIcon(cadence == .daily ? "sun.max" : "calendar")
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(cadence.label + "家务").font(.headline)
                Text("\(count) 项")
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .monospacedDigit()
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct WeeklyChorePanel: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let pending: [FamilyChore]
    let completed: [FamilyChore]
    let working: Bool
    let add: () -> Void
    let edit: (FamilyChore) -> Void
    let complete: (FamilyChore, Bool) -> Void
    @State private var showingRemaining = false
    @State private var showingCompleted = false

    private let previewLimit = 3
    private var total: Int { pending.count + completed.count }

    var body: some View {
        ChorePanel {
            progressHeader
            Divider()
            if total == 0 {
                Text("还没有每周家务").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                Button("新增每周家务", systemImage: "plus", action: add)
                    .buttonStyle(.bordered)
                    .disabled(working)
            } else {
                if pending.isEmpty {
                    Label("本周家务已全部完成", systemImage: "checkmark.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.accent)
                        .padding(.vertical, 4)
                } else {
                    Text("待完成").font(.headline).accessibilityAddTraits(.isHeader)
                    choreRows(pending.prefix(previewLimit), done: false)
                    if pending.count > previewLimit {
                        DisclosureGroup(isExpanded: $showingRemaining) {
                            choreRows(pending.dropFirst(previewLimit), done: false)
                                .padding(.top, 6)
                        } label: {
                            Text("还有 \(pending.count - previewLimit) 项待完成")
                                .frame(minHeight: 44)
                        }
                        .font(.subheadline.weight(.medium))
                    }
                }
                if !completed.isEmpty {
                    Divider()
                    DisclosureGroup(isExpanded: $showingCompleted) {
                        choreRows(completed[...], done: true)
                            .padding(.top, 6)
                    } label: {
                        Text("已完成 · \(completed.count) 项").frame(minHeight: 44)
                    }
                    .font(.subheadline.weight(.medium))
                    .accessibilityIdentifier("chores-completed")
                }
            }
        }
    }

    private var progressHeader: some View {
        let layout = dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ChoreIcon("checklist")
                    Text("本周家务")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                }
                if total > 0 {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(completed.count) / \(total)")
                            .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                        Text("已完成")
                            .font(.subheadline)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("本周已完成 \(completed.count) 项，共 \(total) 项")
                    .accessibilityIdentifier("chores-week-progress")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if total > 0 {
                progressRing(fraction: Double(completed.count) / Double(total))
            }
        }
    }

    private func progressRing(fraction: Double) -> some View {
        ZStack {
            Circle().strokeBorder(MetaSelfStyle.highlight, lineWidth: 7)
            Circle().inset(by: 3.5)
                .trim(from: 0, to: fraction)
                .stroke(MetaSelfStyle.accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: fraction == 1 ? "checkmark" : "calendar")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(MetaSelfStyle.accent)
        }
        .frame(width: 76, height: 76)
        .accessibilityHidden(true)
    }

    private func choreRows(_ items: ArraySlice<FamilyChore>, done: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { chore in
                if chore.id != items.first?.id { Divider() }
                HStack(spacing: 6) {
                    Button {
                        complete(chore, !done)
                    } label: {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(done ? MetaSelfStyle.accent : MetaSelfStyle.secondary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel((done ? "撤销完成 " : "标记完成 ") + chore.text)
                    .accessibilityIdentifier("chores-completion-" + chore.id)
                    ChoreEditRow(chore: chore, subdued: done) { edit(chore) }
                }
                .disabled(working)
            }
        }
    }
}

private struct ChoreCadenceScreen: View {
    @Binding var workspace: FamilyChoreWorkspace?
    let cadence: FamilyChoreCadence
    let working: Bool
    let add: (FamilyChoreCadence) -> Void
    let edit: (FamilyChore) -> Void

    var body: some View {
        let items = workspace?.items.filter { $0.cadence == cadence } ?? []
        List {
            if items.isEmpty {
                ContentUnavailableView("暂无" + cadence.label + "家务", systemImage: "checklist")
                    .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(items) { chore in
                        ChoreEditRow(chore: chore) { edit(chore) }
                            .disabled(working)
                    }
                }.metaselfRowSurface()
            }
        }
        .metaselfSurface()
        .navigationTitle(cadence.label + "家务")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("新增家务", systemImage: "plus") { add(cadence) }
                    .labelStyle(.iconOnly)
                    .disabled(working)
                    .accessibilityIdentifier("chores-cadence-add")
            }
        }
    }
}

private struct ChoreEditRow: View {
    let chore: FamilyChore
    var subdued = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(chore.text)
                    .foregroundStyle(subdued ? MetaSelfStyle.secondary : MetaSelfStyle.ink)
                    .lineLimit(3)
                Spacer(minLength: 4)
                Image(systemName: "pencil")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.accent)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            .padding(.trailing, 3)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("编辑家务 " + chore.text)
        .accessibilityIdentifier("chores-edit-" + chore.id)
    }
}

private struct ChorePanel<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(MetaSelfStyle.border, lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
    }
}

private struct ChoreIcon: View {
    let symbol: String

    init(_ symbol: String) { self.symbol = symbol }

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(MetaSelfStyle.accent)
            .frame(width: 38, height: 38)
            .background(MetaSelfStyle.selection, in: RoundedRectangle(cornerRadius: 13))
            .accessibilityHidden(true)
    }
}
