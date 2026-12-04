import MetaSelfCore
import SwiftUI

struct KitchenDashboard: View {
    @Binding var workspace: KitchenWorkspace?
    let edit: (KitchenEditorTarget) -> Void

    private let pantryKinds: [KitchenKind] = [.seasoning, .vegetable, .meat]

    var body: some View {
        let sections = Dictionary(grouping: workspace?.items ?? [], by: \.kind)
        let dishes = sections[.dish, default: []]
        let cleanings = sections[.cleaning, default: []]
        let easyDishes = dishes.filter { $0.group == .low }.sorted { lhs, rhs in
            let lhsHasSteps = hasCookingSteps(lhs)
            let rhsHasSteps = hasCookingSteps(rhs)
            if lhsHasSteps != rhsHasSteps { return lhsHasSteps }
            return kitchenNameOrder(lhs, rhs)
        }
        ScrollView {
            LazyVStack(spacing: 16) {
                KitchenCard {
                    KitchenModuleHeader(title: "菜谱", symbol: "fork.knife") {
                        catalogLink(kind: .dish, label: "全部菜谱")
                    }
                    Text("\(dishes.count) 道")
                        .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .accessibilityLabel("共 \(dishes.count) 道菜")
                    if dishes.isEmpty {
                        Text("暂无菜谱").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                    } else {
                        difficultyChart(dishes)
                    }
                    if !easyDishes.isEmpty {
                        Divider()
                        Text("简单做").font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        ForEach(easyDishes.prefix(2)) { entry in
                            NavigationLink {
                                KitchenDetailScreen(workspace: $workspace, kind: .dish, id: entry.id, edit: edit)
                            } label: {
                                KitchenEntryRow(entry: entry)
                            }
                            .buttonStyle(MetaSelfHomePressStyle())
                            .accessibilityIdentifier("kitchen-easy-" + entry.id)
                        }
                    }
                }
                KitchenCard {
                    KitchenModuleHeader(title: "常备食材", symbol: "basket") { EmptyView() }
                    KitchenCardColumns {
                        ForEach(pantryKinds) { kind in
                            NavigationLink {
                                catalog(kind)
                            } label: {
                                KitchenTile(
                                    title: kind.displayTitle, count: sections[kind, default: []].count,
                                    symbol: kind.symbol, color: MetaSelfStyle.accent
                                )
                            }
                            .buttonStyle(MetaSelfHomePressStyle())
                            .accessibilityIdentifier("kitchen-kind-" + kind.rawValue)
                        }
                    }
                }
                KitchenCard {
                    KitchenModuleHeader(title: "厨房清洁", symbol: "sparkles") {
                        catalogLink(kind: .cleaning, label: "全部清洁项")
                    }
                    KitchenCardColumns {
                        ForEach(KitchenKind.cleaning.choices) { choice in
                            NavigationLink {
                                catalog(.cleaning, choice: choice)
                            } label: {
                                KitchenTile(
                                    title: choice.title,
                                    count: cleanings.filter { $0.group == choice }.count,
                                    color: MetaSelfStyle.accent
                                )
                            }
                            .buttonStyle(MetaSelfHomePressStyle())
                            .accessibilityIdentifier("kitchen-cadence-" + choice.rawValue)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .metaselfSurface()
        .navigationTitle("厨房")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(KitchenKind.allCases) { kind in
                        Button(kind.addTitle, systemImage: kind.symbol) { edit(.init(kind: kind, entry: nil)) }
                    }
                } label: {
                    Label("新增厨房记录", systemImage: "plus").labelStyle(.iconOnly)
                }
                .disabled(!connectivity.isOnline || !session.isNetworkAvailable)
                .accessibilityIdentifier("kitchen-add-menu")
            }
        }
    }

    @Environment(Connectivity.self) private var connectivity
    @Environment(AppSession.self) private var session

    private func catalog(_ kind: KitchenKind, choice: KitchenChoice? = nil) -> some View {
        KitchenCatalogScreen(workspace: $workspace, kind: kind, choice: choice, edit: edit)
    }

    private func catalogLink(kind: KitchenKind, label: String) -> some View {
        NavigationLink {
            catalog(kind)
        } label: {
            HStack(spacing: 5) {
                Text(label).font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(MetaSelfStyle.accent)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("kitchen-kind-" + kind.rawValue)
    }

    private func hasCookingSteps(_ dish: KitchenEntry) -> Bool {
        !(dish.cookingProcess ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func difficultyChart(_ dishes: [KitchenEntry]) -> some View {
        let counts = Dictionary(grouping: dishes, by: \.group).mapValues(\.count)
        let maximum = max(1, counts.values.max() ?? 1)
        return KitchenCardColumns {
            ForEach(KitchenKind.dish.choices) { choice in
                let count = counts[choice, default: 0]
                NavigationLink {
                    catalog(.dish, choice: choice)
                } label: {
                    KitchenTile(
                        title: KitchenKind.dish.groupTitle(choice), count: count,
                        color: choice.difficultyColor, proportion: Double(count) / Double(maximum)
                    )
                    .accessibilityLabel("\(KitchenKind.dish.groupTitle(choice))，\(count) 道")
                }
                .buttonStyle(MetaSelfHomePressStyle())
                .accessibilityIdentifier("kitchen-difficulty-" + choice.rawValue)
            }
        }
    }
}

struct KitchenCatalogScreen: View {
    @Environment(Connectivity.self) private var connectivity
    @Environment(AppSession.self) private var session
    @Binding var workspace: KitchenWorkspace?
    let kind: KitchenKind
    let edit: (KitchenEditorTarget) -> Void
    @State private var choice: KitchenChoice?
    @State private var query = ""

    init(workspace: Binding<KitchenWorkspace?>, kind: KitchenKind, choice: KitchenChoice?,
         edit: @escaping (KitchenEditorTarget) -> Void) {
        _workspace = workspace
        self.kind = kind
        _choice = State(initialValue: choice)
        self.edit = edit
    }

    var body: some View {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let entries = (workspace?.items ?? []).filter { entry in
            entry.kind == kind && (choice == nil || entry.group == choice)
                && (search.isEmpty || entry.name.localizedStandardContains(search)
                    || (entry.ingredients?.localizedStandardContains(search) ?? false))
        }.sorted(by: kitchenNameOrder)
        let grouped = Dictionary(grouping: entries, by: \.group)

        List {
            Section {
                Menu {
                    Picker(kind.fieldTitle, selection: $choice) {
                        Text("全部").tag(nil as KitchenChoice?)
                        ForEach(kind.choices) { option in
                            Text(kind.groupTitle(option)).tag(Optional(option))
                        }
                    }
                } label: {
                    HStack {
                        Label(choice.map { kind.groupTitle($0) } ?? "全部" + kind.fieldTitle,
                              systemImage: "line.3.horizontal.decrease")
                        Spacer()
                        Image(systemName: "chevron.down").font(.caption.weight(.semibold)).accessibilityHidden(true)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.accent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("kitchen-filter")
            }.metaselfRowSurface()

            if entries.isEmpty {
                ContentUnavailableView(
                    search.isEmpty ? "暂无记录" : "没有匹配结果",
                    systemImage: search.isEmpty ? kind.symbol : "magnifyingglass"
                )
                .listRowBackground(Color.clear)
            }
            let displayedGroups = choice.map { [$0] } ?? (kind.choices + grouped.keys.filter { !kind.choices.contains($0) }.sorted { $0.rawValue < $1.rawValue })
            ForEach(displayedGroups) { option in
                if let items = grouped[option] {
                    Section(kind.groupTitle(option)) {
                        ForEach(items) { entry in
                            NavigationLink {
                                KitchenDetailScreen(workspace: $workspace, kind: entry.kind, id: entry.id, edit: edit)
                            } label: {
                                Text(entry.name).font(.body.weight(.medium))
                                    .padding(.vertical, 6)
                            }
                            .accessibilityIdentifier("kitchen-entry-" + entry.id)
                        }
                    }.metaselfRowSurface()
                }
            }
        }
        .metaselfSurface()
        .navigationTitle(kind.displayTitle)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: kind == .dish ? "搜索菜名或食材" : "搜索" + kind.displayTitle)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(kind.addTitle, systemImage: "plus") {
                    edit(.init(kind: kind, entry: nil, defaultChoice: choice))
                }
                    .labelStyle(.iconOnly)
                    .disabled(!connectivity.isOnline || !session.isNetworkAvailable)
                    .accessibilityIdentifier("kitchen-catalog-add")
            }
        }
    }
}

struct KitchenDetailScreen: View {
    @Environment(Connectivity.self) private var connectivity
    @Environment(AppSession.self) private var session
    @Binding var workspace: KitchenWorkspace?
    let kind: KitchenKind
    let id: String
    let edit: (KitchenEditorTarget) -> Void

    private var entry: KitchenEntry? {
        workspace?.items.first { $0.kind == kind && $0.id == id }
    }

    var body: some View {
        ScrollView {
            if let entry {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 12) {
                        KitchenBadgeIcon(symbol: kind.symbol)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(entry.name)
                                .font(.title2.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                            Text(kind == .dish ? kind.groupTitle(entry.group) : kind.fieldTitle + " · " + entry.group.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    if kind == .dish {
                        textCard("原材料", symbol: "basket", text: entry.ingredients)
                        textCard("烹饪流程", symbol: "list.bullet.rectangle", text: entry.cookingProcess)
                    } else {
                        textCard("说明", symbol: "text.alignleft", text: entry.description)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            } else {
                ContentUnavailableView("未找到条目", systemImage: kind.symbol)
                    .padding(.top, 44)
            }
        }
        .metaselfSurface()
        .navigationTitle(entry?.name ?? kind.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let entry {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("编辑", systemImage: "square.and.pencil") { edit(.init(kind: kind, entry: entry)) }
                        .labelStyle(.iconOnly)
                        .disabled(!connectivity.isOnline || !session.isNetworkAvailable)
                        .accessibilityIdentifier("kitchen-edit-entry")
                }
            }
        }
    }

    private func textCard(_ title: String, symbol: String, text: String?) -> some View {
        KitchenCard {
            KitchenModuleHeader(title: title, symbol: symbol) { EmptyView() }
            if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(text).lineSpacing(5).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("未填写").foregroundStyle(MetaSelfStyle.secondary)
            }
        }
    }
}

private struct KitchenCard<Content: View>: View {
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

private struct KitchenModuleHeader<Action: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    let symbol: String
    @ViewBuilder let action: () -> Action

    var body: some View {
        let layout = dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            HStack(spacing: 10) {
                KitchenBadgeIcon(symbol: symbol)
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            action()
        }
    }
}

private struct KitchenBadgeIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(MetaSelfStyle.accent)
            .frame(width: 38, height: 38)
            .background(MetaSelfStyle.selection, in: RoundedRectangle(cornerRadius: 13))
            .accessibilityHidden(true)
    }
}

private struct KitchenCardColumns<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder let content: () -> Content

    var body: some View {
        let layout = dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        layout { content() }
    }
}

private struct KitchenTile: View {
    let title: String
    let count: Int
    var symbol: String? = nil
    let color: Color
    var proportion: Double? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let symbol {
                Image(systemName: symbol).font(.headline).foregroundStyle(color).accessibilityHidden(true)
            }
            Text(title).font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
            Text(count, format: .number)
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .monospacedDigit()
            if let proportion {
                GeometryReader { proxy in
                    Capsule().fill(color.opacity(0.12))
                        .overlay(alignment: .leading) {
                            Capsule().fill(color).frame(width: CGFloat(proportion) * proxy.size.width)
                        }
                }
                .frame(height: 5)
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(12)
        .background(MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 15))
        .contentShape(RoundedRectangle(cornerRadius: 15))
        .accessibilityElement(children: .combine)
    }
}

private struct KitchenEntryRow: View {
    let entry: KitchenEntry

    var body: some View {
        HStack(spacing: 10) {
            Text(entry.name).font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .background(MetaSelfStyle.selection, in: RoundedRectangle(cornerRadius: 13))
        .contentShape(RoundedRectangle(cornerRadius: 13))
    }
}

private extension KitchenChoice {
    var difficultyColor: Color {
        switch self {
        case .low: MetaSelfStyle.accent
        case .medium: MetaSelfStyle.adaptive(0x807047, 0xD6C59C)
        case .high: MetaSelfStyle.adaptive(0xA26650, 0xE5AC97)
        default: MetaSelfStyle.accent
        }
    }
}

private extension KitchenKind {
    var displayTitle: String {
        switch self {
        case .dish: "菜谱"
        case .meat: "肉类"
        default: title
        }
    }

    var symbol: String {
        switch self {
        case .dish: "fork.knife"
        case .seasoning: "drop"
        case .vegetable: "leaf"
        case .meat: "flame"
        case .cleaning: "sparkles"
        }
    }

    var addTitle: String {
        switch self {
        case .dish: "添加菜品"
        case .cleaning: "添加清洁项"
        default: "添加" + displayTitle
        }
    }
}

private func kitchenNameOrder(_ lhs: KitchenEntry, _ rhs: KitchenEntry) -> Bool {
    let order = lhs.name.compare(rhs.name, locale: Locale(identifier: "zh_CN"))
    return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
}
