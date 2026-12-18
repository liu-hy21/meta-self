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
            let lhsGuided = KitchenRecipe(ingredients: nil, cookingProcess: lhs.cookingProcess).hasNamedSteps
            let rhsGuided = KitchenRecipe(ingredients: nil, cookingProcess: rhs.cookingProcess).hasNamedSteps
            if lhsGuided != rhsGuided { return lhsGuided }
            let lhsHasSteps = hasCookingSteps(lhs)
            let rhsHasSteps = hasCookingSteps(rhs)
            if lhsHasSteps != rhsHasSteps { return lhsHasSteps }
            return kitchenNameOrder(lhs, rhs)
        }
        ScrollView {
            LazyVStack(spacing: HomeStyle.gap + 2) {
                if !easyDishes.isEmpty { quickRecipes(easyDishes) }

                TactileCard(ambientGlow: MetaSelfStyle.amber, showDotGrid: true) {
                    TactileSectionHeader(title: "菜谱", symbol: "fork.knife", tint: MetaSelfStyle.amber) {
                        catalogLink(kind: .dish, label: "全部菜谱", tint: MetaSelfStyle.amber)
                    }
                    if dishes.isEmpty {
                        Text("暂无菜谱").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                    } else {
                        difficultyChart(dishes)
                    }
                }

                TactileCard(ambientGlow: MetaSelfStyle.mint) {
                    TactileSectionHeader(title: "常备食材", symbol: "basket", tint: MetaSelfStyle.mint) { EmptyView() }
                    KitchenCardColumns {
                        ForEach(pantryKinds) { kind in
                            NavigationLink {
                                catalog(kind)
                            } label: {
                                KitchenTile(
                                    title: kind.displayTitle,
                                    count: sections[kind, default: []].count,
                                    symbol: kind.symbol,
                                    color: kind.accentColor
                                )
                            }
                            .buttonStyle(MetaSelfHomePressStyle())
                            .accessibilityIdentifier("kitchen-kind-" + kind.rawValue)
                        }
                    }
                }

                TactileCard(ambientGlow: MetaSelfStyle.violet) {
                    TactileSectionHeader(title: "厨房清洁", symbol: "sparkles", tint: MetaSelfStyle.violet) {
                        catalogLink(kind: .cleaning, label: "全部清洁项", tint: MetaSelfStyle.violet)
                    }
                    KitchenCardColumns {
                        ForEach(KitchenKind.cleaning.choices) { choice in
                            NavigationLink {
                                catalog(.cleaning, choice: choice)
                            } label: {
                                KitchenTile(
                                    title: choice.title,
                                    count: cleanings.filter { $0.group == choice }.count,
                                    color: MetaSelfStyle.violet
                                )
                            }
                            .buttonStyle(MetaSelfHomePressStyle())
                            .accessibilityIdentifier("kitchen-cadence-" + choice.rawValue)
                        }
                    }
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .metaselfSurface()
        .navigationTitle("厨房")
        .navigationBarTitleDisplayMode(.inline)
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

    private func quickRecipes(_ dishes: [KitchenEntry]) -> some View {
        TactileCard(ambientGlow: MetaSelfStyle.coral, isElevated: true, showDotGrid: true) {
            TactileSectionHeader(title: "简单做", symbol: "flame", tint: MetaSelfStyle.coral) {
                if dishes.count > 2 {
                    NavigationLink("全部") { catalog(.dish, choice: .low) }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.coral)
                        .frame(minHeight: 44)
                        .accessibilityLabel("全部简单做菜谱")
                }
            }
            VStack(spacing: 10) {
                ForEach(dishes.prefix(2)) { entry in
                    NavigationLink {
                        KitchenDetailScreen(workspace: $workspace, kind: .dish, id: entry.id, edit: edit)
                    } label: {
                        KitchenEntryRow(entry: entry, quickStart: true)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .accessibilityIdentifier("kitchen-easy-" + entry.id)
                }
            }
        }
    }

    private func catalogLink(kind: KitchenKind, label: String, tint: Color) -> some View {
        NavigationLink {
            catalog(kind)
        } label: {
            HStack(spacing: 4) {
                Text(label).font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(tint)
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
                        title: KitchenKind.dish.groupTitle(choice),
                        count: count,
                        color: choice.difficultyColor,
                        proportion: Double(count) / Double(maximum)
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
                    .foregroundStyle(kind.accentColor)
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
                                Text(entry.name)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(MetaSelfStyle.ink)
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
        .navigationBarTitleDisplayMode(.inline)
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
                VStack(alignment: .leading, spacing: 14) {
                    if kind == .dish {
                        let recipe = KitchenRecipe(ingredients: entry.ingredients, cookingProcess: entry.cookingProcess)
                        recipeMetadata(entry, recipe: recipe)
                        if recipe.hasNamedSteps {
                            guidedRecipe(recipe)
                        } else {
                            textCard("原材料", symbol: "basket", tint: MetaSelfStyle.mint, text: entry.ingredients)
                            textCard("烹饪流程", symbol: "list.bullet.rectangle", tint: MetaSelfStyle.amber, text: recipe.process)
                        }
                    } else {
                        textCard("说明", symbol: "text.alignleft", tint: kind.accentColor, text: entry.description)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.vertical, 14)
            } else {
                ContentUnavailableView("未找到条目", systemImage: kind.symbol)
                    .padding(.top, 44)
            }
        }
        .scrollIndicators(.hidden)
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

    private func recipeMetadata(_ entry: KitchenEntry, recipe: KitchenRecipe) -> some View {
        HStack(spacing: 10) {
            if let duration = recipe.duration {
                Label(duration, systemImage: "clock")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.amber)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .kitchenSubSurface(tint: MetaSelfStyle.amber, radius: 12)
                    .accessibilityIdentifier("kitchen-recipe-duration")
            }
            Text(kind.groupTitle(entry.group))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(entry.group.difficultyColor)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .kitchenSubSurface(tint: entry.group.difficultyColor, radius: 12)
        }
    }

    @ViewBuilder
    private func guidedRecipe(_ recipe: KitchenRecipe) -> some View {
        TactileCard(ambientGlow: MetaSelfStyle.amber) {
            TactileSectionHeader(title: "烹饪流程", symbol: "list.bullet.rectangle", tint: MetaSelfStyle.amber) { EmptyView() }
            ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                let content = recipe.content(for: step)
                if index > 0 { TactileDashedDivider() }
                VStack(alignment: .leading, spacing: 10) {
                    if let title = step.title {
                        HStack(spacing: 8) {
                            Text(String(format: "%02d", index + 1))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(MetaSelfStyle.amber)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .kitchenSubSurface(tint: MetaSelfStyle.amber, radius: 7)
                                .accessibilityHidden(true)

                            Text("\(index + 1). \(title)")
                                .font(.headline)
                                .foregroundStyle(MetaSelfStyle.ink)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("kitchen-recipe-step-\(index + 1)")
                        }
                    }
                    if !content.lines.isEmpty {
                        Text(content.lines.joined(separator: "\n"))
                            .font(.body)
                            .foregroundStyle(MetaSelfStyle.ink)
                            .lineSpacing(4)
                            .textSelection(.enabled)
                    }
                    if !content.ingredients.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            ingredientGroups(content.ingredients)
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .kitchenSubSurface(tint: MetaSelfStyle.mint, radius: 14)
                    }
                }
            }
        }
        if !recipe.standaloneIngredients.isEmpty {
            TactileCard(ambientGlow: MetaSelfStyle.mint) {
                TactileSectionHeader(title: "原材料", symbol: "basket", tint: MetaSelfStyle.mint) { EmptyView() }
                ingredientGroups(recipe.standaloneIngredients)
            }
        }
    }

    private func ingredientGroups(_ groups: [KitchenRecipe.Section]) -> some View {
        ForEach(Array(groups.enumerated()), id: \.offset) { _, section in
            VStack(alignment: .leading, spacing: 4) {
                if let title = section.title {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.mint)
                }
                Text(section.lines.joined(separator: "\n"))
                    .font(.subheadline)
                    .lineSpacing(2)
                    .foregroundStyle(MetaSelfStyle.ink)
                    .textSelection(.enabled)
            }
        }
    }

    private func textCard(_ title: String, symbol: String, tint: Color, text: String?) -> some View {
        TactileCard(ambientGlow: tint) {
            TactileSectionHeader(title: title, symbol: symbol, tint: tint) { EmptyView() }
            if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(text)
                    .foregroundStyle(MetaSelfStyle.ink)
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("未填写").foregroundStyle(MetaSelfStyle.secondary)
            }
        }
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
        VStack(alignment: .leading, spacing: 8) {
            if let symbol {
                HomeGlowIcon(symbol: symbol, tint: color, size: 16)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(MetaSelfStyle.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(count, format: .number)
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .foregroundStyle(MetaSelfStyle.ink)
                .monospacedDigit()
            if let proportion {
                TactileProgressTrack(fraction: proportion, tint: color, height: 5)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(12)
        .kitchenSubSurface(tint: color, radius: 15)
        .accessibilityElement(children: .combine)
    }
}

private struct KitchenEntryRow: View {
    let entry: KitchenEntry
    var quickStart = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.name)
                    .font(quickStart ? .headline : .subheadline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if entry.kind == .dish,
                   let duration = KitchenRecipe(ingredients: nil, cookingProcess: entry.cookingProcess).duration {
                    Label(duration, systemImage: "clock")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(MetaSelfStyle.amber)
                }
            }
            Spacer(minLength: 4)
            TactileChevronBadge()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(minHeight: 52)
        .kitchenSubSurface(tint: quickStart ? MetaSelfStyle.coral : entry.kind.accentColor, radius: 15)
    }
}

private struct KitchenSubSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let tint: Color
    let radius: CGFloat

    func body(content: Content) -> some View {
        if colorScheme == .dark {
            content.tactileRecessed(radius: radius)
        } else {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            content
                .background(
                    ZStack {
                        Color.white
                        tint.opacity(0.055)
                    }
                    .clipShape(shape)
                )
                .overlay {
                    shape.strokeBorder(tint.opacity(0.16), lineWidth: 0.9)
                }
        }
    }
}

private extension View {
    func kitchenSubSurface(tint: Color, radius: CGFloat) -> some View {
        modifier(KitchenSubSurfaceModifier(tint: tint, radius: radius))
    }
}

private extension KitchenChoice {
    var difficultyColor: Color {
        switch self {
        case .low: MetaSelfStyle.mint
        case .medium: MetaSelfStyle.amber
        case .high: MetaSelfStyle.hardwareRed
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

    var accentColor: Color {
        switch self {
        case .dish: MetaSelfStyle.amber
        case .seasoning: MetaSelfStyle.amber
        case .vegetable: MetaSelfStyle.mint
        case .meat: MetaSelfStyle.coral
        case .cleaning: MetaSelfStyle.violet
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
