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
            ? AnyLayout(VStackLayout(spacing: HomeStyle.gap))
            : AnyLayout(HStackLayout(alignment: .top, spacing: HomeStyle.gap))
        VStack(spacing: HomeStyle.gap + 2) {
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
        let tint = cadence == .daily ? MetaSelfStyle.amber : MetaSelfStyle.info
        let symbol = cadence == .daily ? "sun.max" : "calendar"
        return TactileCard(radius: HomeStyle.radius, padding: 16, spacing: 14, ambientGlow: tint, glowRadius: 110) {
            HStack(spacing: 8) {
                HomeGlowIcon(symbol: symbol, tint: tint, size: 19)
                Spacer(minLength: 0)
                TactileChevronBadge()
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(cadence.label + "家务")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.secondary)
                Text("\(count) 项")
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct WeeklyChorePanel: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    let pending: [FamilyChore]
    let completed: [FamilyChore]
    let working: Bool
    let add: () -> Void
    let edit: (FamilyChore) -> Void
    let complete: (FamilyChore, Bool) -> Void
    private var total: Int { pending.count + completed.count }

    var body: some View {
        TactileCard(
            radius: HomeStyle.canvasRadius,
            padding: 18,
            spacing: 14,
            ambientGlow: MetaSelfStyle.mint,
            glowRadius: 155,
            isElevated: true,
            showDotGrid: true
        ) {
            progressHeader
            TactileDashedDivider()
            if total == 0 {
                Text("还没有每周家务").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                Button(action: add) {
                    Label("新增每周家务", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .tactileRecessed(radius: 14)
                }
                .buttonStyle(MetaSelfHomePressStyle())
                .disabled(working)
            } else {
                if pending.isEmpty {
                    Label("本周家务已全部完成", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.mint)
                        .padding(.vertical, 4)
                } else {
                    Text("待完成")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .accessibilityAddTraits(.isHeader)
                    choreRows(pending, done: false)
                }
                if !completed.isEmpty {
                    TactileDashedDivider()
                    Text("已完成 · \(completed.count) 项")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .accessibilityAddTraits(.isHeader)
                    choreRows(completed, done: true)
                }
            }
        }
    }

    private var progressHeader: some View {
        let layout = dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    HomeGlowIcon(symbol: "checklist", tint: MetaSelfStyle.mint, size: 18)
                    Text("本周家务")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .accessibilityAddTraits(.isHeader)
                }
                if total > 0 {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(completed.count) / \(total)")
                            .font(.system(.largeTitle, design: .rounded).weight(.bold))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                        Text("已完成")
                            .font(.caption.weight(.medium))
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
            Circle()
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07),
                    lineWidth: 7
                )
            Circle()
                .inset(by: 3.5)
                .trim(from: 0, to: fraction)
                .stroke(MetaSelfStyle.mint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: colorScheme == .dark ? MetaSelfStyle.mint.opacity(0.55) : .clear, radius: 6)
            Image(systemName: fraction == 1 ? "checkmark" : "calendar")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(MetaSelfStyle.mint)
        }
        .frame(width: 76, height: 76)
        .accessibilityHidden(true)
    }

    private func choreRows(_ items: [FamilyChore], done: Bool) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { chore in
                if chore.id != items.first?.id { TactileDashedDivider() }
                HStack(spacing: 6) {
                    Button {
                        complete(chore, !done)
                    } label: {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(done ? MetaSelfStyle.mint : MetaSelfStyle.muted)
                            .shadow(
                                color: done && colorScheme == .dark ? MetaSelfStyle.mint.opacity(0.45) : .clear,
                                radius: 5
                            )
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
        .navigationBarTitleDisplayMode(.inline)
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
                    .strikethrough(subdued, color: MetaSelfStyle.muted)
                    .lineLimit(3)
                Spacer(minLength: 4)
                Image(systemName: "pencil")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            .padding(.trailing, 4)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("编辑家务 " + chore.text)
        .accessibilityIdentifier("chores-edit-" + chore.id)
    }
}
