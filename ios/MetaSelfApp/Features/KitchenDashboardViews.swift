import MetaSelfCore
import SwiftUI

struct KitchenDashboard: View {
    @Binding var workspace: KitchenWorkspace?
    let edit: (KitchenEditorTarget) -> Void
    @State private var section = KitchenSection.dishes

    private enum KitchenSection: String, CaseIterable, Identifiable {
        case dishes = "菜谱", pantry = "食材", cleaning = "清洁"
        var id: Self { self }

        var accent: Color {
            switch self {
            case .dishes: MetaSelfStyle.amber
            case .pantry: MetaSelfStyle.mint
            case .cleaning: MetaSelfStyle.violet
            }
        }
    }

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
        VStack(spacing: 0) {
            TactileSlidingTabs(
                options: KitchenSection.allCases,
                selection: section,
                title: \.rawValue,
                dotColor: \.accent,
                identifier: { "kitchen-tab-\($0.rawValue)" },
                containerIdentifier: "kitchen-sections"
            ) { section = $0 }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 10)

            ScrollView {
                LazyVStack(spacing: 24) {
                    switch section {
                    case .dishes:
                        if !easyDishes.isEmpty { quickRecipes(easyDishes) }
                        dishesOverview(dishes)
                    case .pantry:
                        KitchenPanel("常备食材", ambientGlow: MetaSelfStyle.mint) {
                            VStack(spacing: 0) {
                                ForEach(Array(pantryKinds.enumerated()), id: \.element.id) { index, kind in
                                    if index > 0 { TactileDashedDivider() }
                                    NavigationLink {
                                        catalog(kind)
                                    } label: {
                                        KitchenNavRow(
                                            title: kind.displayTitle,
                                            value: "\(sections[kind, default: []].count) 项",
                                            symbol: kind.symbol,
                                            tint: kind.accentColor
                                        )
                                    }
                                    .buttonStyle(MetaSelfHomePressStyle())
                                    .accessibilityIdentifier("kitchen-kind-" + kind.rawValue)
                                }
                            }
                        }
                    case .cleaning:
                        KitchenPanel("厨房清洁", ambientGlow: MetaSelfStyle.violet) {
                            catalogLink(kind: .cleaning, label: "全部")
                        } content: {
                            let choices = KitchenKind.cleaning.choices
                            VStack(spacing: 0) {
                                ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
                                    if index > 0 { TactileDashedDivider() }
                                    NavigationLink {
                                        catalog(.cleaning, choice: choice)
                                    } label: {
                                        KitchenNavRow(
                                            title: choice.title,
                                            value: "\(cleanings.filter { $0.group == choice }.count) 项",
                                            tint: MetaSelfStyle.violet
                                        )
                                    }
                                    .buttonStyle(MetaSelfHomePressStyle())
                                    .accessibilityIdentifier("kitchen-cadence-" + choice.rawValue)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.top, 6)
                .padding(.bottom, 36)
            }
            .id(section)
            .scrollIndicators(.hidden)
            .transaction { $0.animation = nil }
        }
        .background(MetaSelfStyle.background)
        .foregroundStyle(MetaSelfStyle.ink)
        .navigationTitle("厨房")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(MetaSelfStyle.background, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(KitchenKind.allCases) { kind in
                        Button(kind.addTitle, systemImage: kind.symbol) { edit(.init(kind: kind, entry: nil)) }
                    }
                } label: {
                    Label("新增厨房记录", systemImage: "plus").labelStyle(.iconOnly)
                }
                .accessibilityIdentifier("kitchen-add-menu")
            }
        }
    }

    private func catalog(_ kind: KitchenKind, choice: KitchenChoice? = nil) -> some View {
        KitchenCatalogScreen(workspace: $workspace, kind: kind, choice: choice, edit: edit)
    }

    private func quickRecipes(_ dishes: [KitchenEntry]) -> some View {
        KitchenPanel("简单做", ambientGlow: MetaSelfStyle.amber) {
            if dishes.count > 2 {
                NavigationLink("全部") { catalog(.dish, choice: .low) }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .accessibilityLabel("全部简单做菜谱")
            }
        } content: {
            VStack(spacing: 0) {
                let top = Array(dishes.prefix(2))
                ForEach(Array(top.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 { TactileDashedDivider() }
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

    private func dishesOverview(_ dishes: [KitchenEntry]) -> some View {
        let counts = Dictionary(grouping: dishes, by: \.group).mapValues(\.count)
        let choices = KitchenKind.dish.choices
        let segments = choices.map { choice in
            FinanceSpectrumBar.Segment(
                id: choice.rawValue,
                weight: Double(counts[choice, default: 0]),
                color: choice.difficultyColor
            )
        }
        return KitchenPanel("菜谱", ambientGlow: MetaSelfStyle.amber) {
            catalogLink(kind: .dish, label: "全部")
        } content: {
            if dishes.isEmpty {
                Text("暂无菜谱").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
            } else {
                FinanceSpectrumBar(segments: segments, height: 8)
                    .padding(.vertical, 4)
                VStack(spacing: 0) {
                    ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
                        let count = counts[choice, default: 0]
                        if index > 0 { TactileDashedDivider() }
                        NavigationLink {
                            catalog(.dish, choice: choice)
                        } label: {
                            KitchenNavRow(
                                title: KitchenKind.dish.groupTitle(choice),
                                value: "\(count) 道",
                                tint: choice.difficultyColor
                            )
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .accessibilityIdentifier("kitchen-difficulty-" + choice.rawValue)
                    }
                }
            }
        }
    }

    private func catalogLink(kind: KitchenKind, label: String) -> some View {
        NavigationLink {
            catalog(kind)
        } label: {
            HStack(spacing: 4) {
                Text(label).font(.subheadline.weight(.medium))
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(MetaSelfStyle.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("kitchen-kind-" + kind.rawValue)
    }

    private func hasCookingSteps(_ dish: KitchenEntry) -> Bool {
        !(dish.cookingProcess ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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

        let filterOptions: [KitchenChoice?] = [nil] + kind.choices
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                TactileSlidingTabs(
                    options: filterOptions,
                    selection: choice,
                    title: { opt in opt.map { kind.groupTitle($0) } ?? "全部" },
                    dotColor: { _ in kind.accentColor },
                    containerIdentifier: "kitchen-filter",
                    compact: true,
                    scrollable: filterOptions.count > 4
                ) { choice = $0 }

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .accessibilityHidden(true)
                    TextField(
                        kind == .dish ? "搜索菜名或食材" : "搜索" + kind.displayTitle,
                        text: $query
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .tactileRecessed(radius: 16)

                if entries.isEmpty {
                    TactileCard(padding: 28, spacing: 10) {
                        HomeGlowIcon(symbol: search.isEmpty ? kind.symbol : "magnifyingglass", tint: kind.accentColor, size: 22)
                        Text(search.isEmpty ? "暂无记录" : "没有匹配结果")
                            .font(.subheadline)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }

                let displayedGroups = choice.map { [$0] } ?? (kind.choices + grouped.keys.filter { !kind.choices.contains($0) }.sorted { $0.rawValue < $1.rawValue })
                ForEach(displayedGroups) { option in
                    if let items = grouped[option] {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(kind.groupTitle(option))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.secondary)
                                .padding(.horizontal, 4)

                            TactileCard(padding: 18, spacing: 0) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { index, entry in
                                    if index > 0 { TactileDashedDivider() }
                                    NavigationLink {
                                        KitchenDetailScreen(workspace: $workspace, kind: entry.kind, id: entry.id, edit: edit)
                                    } label: {
                                        KitchenEntryRow(entry: entry)
                                    }
                                    .buttonStyle(MetaSelfHomePressStyle())
                                    .accessibilityIdentifier("kitchen-entry-" + entry.id)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .metaselfSurface()
        .navigationTitle(kind.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(kind.addTitle, systemImage: "plus") {
                    edit(.init(kind: kind, entry: nil, defaultChoice: choice))
                }
                .labelStyle(.iconOnly)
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
                        .accessibilityIdentifier("kitchen-edit-entry")
                }
            }
        }
    }

    private func recipeMetadata(_ entry: KitchenEntry, recipe: KitchenRecipe) -> some View {
        HStack(spacing: 12) {
            if let duration = recipe.duration {
                Label(duration, systemImage: "clock")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.amber)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(MetaSelfStyle.amber.opacity(0.12), in: Capsule())
                    .accessibilityIdentifier("kitchen-recipe-duration")
            }
            Text(kind.groupTitle(entry.group))
                .font(.caption.weight(.semibold))
                .foregroundStyle(entry.group.difficultyColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(entry.group.difficultyColor.opacity(0.12), in: Capsule())
        }
    }

    @ViewBuilder
    private func guidedRecipe(_ recipe: KitchenRecipe) -> some View {
        KitchenPanel("烹饪流程", ambientGlow: MetaSelfStyle.amber) {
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
                                .background(MetaSelfStyle.amber.opacity(0.12), in: Capsule())
                                .accessibilityHidden(true)

                            Text(title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.ink)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("kitchen-recipe-step-\(index + 1)")
                        }
                    }
                    if !content.lines.isEmpty {
                        Text(content.lines.joined(separator: "\n"))
                            .font(.body)
                            .foregroundStyle(MetaSelfStyle.ink)
                            .lineSpacing(5)
                            .textSelection(.enabled)
                    }
                    if !content.ingredients.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ingredientGroups(content.ingredients)
                        }
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(MetaSelfStyle.mint.opacity(0.45))
                                .frame(width: 2.5)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
        if !recipe.standaloneIngredients.isEmpty {
            KitchenPanel("原材料", ambientGlow: MetaSelfStyle.mint) {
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
        KitchenPanel(title, ambientGlow: tint) {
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

private struct KitchenPanel<Trailing: View, Content: View>: View {
    let title: String
    var ambientGlow: Color? = nil
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content
    @ScaledMetric(relativeTo: .headline) private var headingSize = 16

    init(
        _ title: String,
        ambientGlow: Color? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.ambientGlow = ambientGlow
        self.trailing = trailing
        self.content = content
    }

    init(
        _ title: String,
        ambientGlow: Color? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) where Trailing == EmptyView {
        self.init(title, ambientGlow: ambientGlow, trailing: { EmptyView() }, content: content)
    }

    var body: some View {
        TactileCard(
            radius: 18,
            padding: 24,
            spacing: 12,
            ambientGlow: ambientGlow,
            glowRadius: 135,
            isElevated: false,
            showDotGrid: false
        ) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: headingSize, weight: .semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                trailing()
            }
            content()
        }
    }
}

private struct KitchenNavRow: View {
    let title: String
    let value: String
    var symbol: String? = nil
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            if let symbol {
                HomeGlowIcon(symbol: symbol, tint: tint, size: 18)
            } else {
                Circle()
                    .fill(tint)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MetaSelfStyle.ink)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(MetaSelfStyle.secondary)
            TactileChevronBadge()
        }
        .padding(.vertical, 10)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

private struct KitchenEntryRow: View {
    let entry: KitchenEntry
    var quickStart = false

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(quickStart ? MetaSelfStyle.amber : entry.kind.accentColor)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.name)
                    .font(quickStart ? .headline : .subheadline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if entry.kind == .dish,
                   let duration = KitchenRecipe(ingredients: nil, cookingProcess: entry.cookingProcess).duration {
                    Label(duration, systemImage: "clock")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
            }
            Spacer(minLength: 4)
            TactileChevronBadge()
        }
        .padding(.vertical, 12)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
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
