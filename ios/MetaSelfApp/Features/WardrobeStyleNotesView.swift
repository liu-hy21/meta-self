import SwiftUI
import UIKit

/// Attention-tiered Redesign of 穿搭经验:
/// - Tier 1 (`今日速查`): Zero-clutter morning decision (Pant/Shoe -> Instant Outfit Answer + 6 swipeable formulas).
/// - Tier 2 (`逛街指南`): Focused shopping reference by category (Fit Verdict + Priority Brands + Collapsible Avoids + Keywords + Full Brand Matrix/Tiers).
/// - Tier 3 (`我的档案`): Calm maintenance archive (Body Profile, 12 Measurements Sheet, Personal Notes, Purchase Rules, Color Rules & Matrix Editor).
struct WardrobeStyleNotesView: View {
    let store: WardrobeStudioStore

    enum MainTab: String, CaseIterable, Identifiable {
        case today = "今日速查"
        case shopping = "逛街指南"
        case archive = "我的档案"
        var id: String { rawValue }
    }

    enum LookupMode: String, CaseIterable, Identifiable {
        case byPant = "按裤定全身"
        case byShoe = "按鞋反查"
        var id: String { rawValue }
    }

    enum ShoppingScope: String, CaseIterable, Identifiable {
        case bottom = "裤装"
        case top = "上装"
        case shoes = "鞋履"
        case allBrands = "全品牌"
        var id: String { rawValue }
    }

    @State private var mainTab: MainTab = .today
    @State private var lookupMode: LookupMode = .byPant
    @State private var selectedPantID: String = "p0" // Default: 黑色 -> immediate answer on open
    @State private var selectedShoeID: String = "s0" // Default: 白色

    @State private var shoppingScope: ShoppingScope = .bottom
    @State private var brandPriority: BrandPriority?
    @State private var brandQuery = ""
    @State private var copiedKeyword: String?

    @State private var showingMeasurementsSheet = false
    @State private var showingMatrixEditor = false
    @State private var editingProfile = false
    @State private var editingColorRules = false
    @State private var editingNote: WardrobeStyleNote?
    @State private var addingNote = false
    @State private var editingBrand: BrandRuleRecord?
    @State private var addingBrand = false

    private var guide: WardrobeStyleGuide { store.guide }

    private var pantColors: [ReferencePaletteColor] {
        guide.palette.filter { $0.category == .bottom }
    }

    private var shoeColors: [ReferencePaletteColor] {
        guide.palette.filter { $0.category == .shoes }
    }

    var body: some View {
        VStack(spacing: 0) {
            TactileSlidingTabs(
                options: MainTab.allCases,
                selection: mainTab,
                title: { $0.rawValue },
                identifier: { "wardrobe-guide-tier-" + $0.rawValue }
            ) { mainTab = $0 }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch mainTab {
                    case .today: todayDecisionTab
                    case .shopping: shoppingGuideTab
                    case .archive: archiveTab
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .sheet(isPresented: $showingMeasurementsSheet) { MeasurementsArchiveSheet(store: store) }
        .sheet(isPresented: $showingMatrixEditor) { CompatibilityMatrixEditorSheet(store: store) }
        .sheet(isPresented: $editingProfile) { ProfileEditorSheet(profile: guide.profile, store: store) }
        .sheet(isPresented: $editingColorRules) { ColorRulesEditorSheet(rules: store.colorRules, store: store) }
        .sheet(isPresented: $addingNote) { StyleNoteEditorSheet(note: nil, store: store) }
        .sheet(item: $editingNote) { n in StyleNoteEditorSheet(note: n, store: store) }
        .sheet(isPresented: $addingBrand) { BrandRuleEditorSheet(rule: nil, store: store) }
        .sheet(item: $editingBrand) { r in BrandRuleEditorSheet(rule: r, store: store) }
    }

    // MARK: - Tier 1: 今日速查 (Pure Morning Result)

    private var todayDecisionTab: some View {
        Group {
            // Mode Switch + Color Selector + Instant Verdict
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    ForEach(LookupMode.allCases) { mode in
                        let active = lookupMode == mode
                        Button {
                            withAnimation(.snappy(duration: 0.22)) { lookupMode = mode }
                        } label: {
                            Text(mode.rawValue)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .foregroundStyle(active ? MetaSelfStyle.onAccent : MetaSelfStyle.secondary)
                                .background(active ? MetaSelfStyle.accent : MetaSelfStyle.background, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Text(lookupMode == .byPant ? "选裤色看全身" : "选鞋色看裤装")
                        .font(.caption2)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }

                if lookupMode == .byPant {
                    pantQuickSelector
                    pantResultView
                } else {
                    shoeQuickSelector
                    shoeResultView
                }
            }
            .padding(16)
            .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
            }

            // 6 Ready-to-Wear Formulas (Horizontal Swipe Deck)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("直接照穿公式")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("左右滑动 · \(guide.styles.count) 套")
                        .font(.caption2)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                .padding(.horizontal, 4)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(guide.styles) { style in
                            formulaDeckCard(style)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var pantQuickSelector: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 10) {
            ForEach(pantColors) { c in
                let selected = c.id == selectedPantID
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selectedPantID = c.id }
                } label: {
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(WardrobeColorHarmony.swiftUIColor(hex: c.hex))
                            .frame(height: 36)
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(selected ? MetaSelfStyle.accent : MetaSelfStyle.border, lineWidth: selected ? 2.5 : 1)
                            }
                            .overlay(alignment: .topTrailing) {
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 13))
                                        .foregroundStyle(MetaSelfStyle.accent)
                                        .background(Circle().fill(MetaSelfStyle.surface).padding(1))
                                        .padding(3)
                                }
                            }
                        Text(c.name.replacingOccurrences(of: "色", with: ""))
                            .font(.caption2.weight(selected ? .bold : .medium))
                            .foregroundStyle(selected ? MetaSelfStyle.ink : MetaSelfStyle.secondary)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var shoeQuickSelector: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 10) {
            ForEach(shoeColors) { c in
                let selected = c.id == selectedShoeID
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selectedShoeID = c.id }
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(WardrobeColorHarmony.swiftUIColor(hex: c.hex))
                            .frame(width: 22, height: 22)
                            .overlay { Circle().strokeBorder(MetaSelfStyle.border, lineWidth: 1) }
                        Text(c.name.replacingOccurrences(of: "色", with: ""))
                            .font(.caption.weight(selected ? .bold : .medium))
                            .foregroundStyle(selected ? MetaSelfStyle.ink : MetaSelfStyle.secondary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(selected ? MetaSelfStyle.surfaceElevated : MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(selected ? MetaSelfStyle.accent : MetaSelfStyle.border, lineWidth: selected ? 1.8 : 1)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var pantResultView: some View {
        let pant = pantColors.first { $0.id == selectedPantID } ?? pantColors.first
        let priorityShoes = pant.map { p in shoeColors.filter { matchLevel(pantID: p.id, shoeID: $0.id) == 2 } } ?? []
        let conditionalShoes = pant.map { p in shoeColors.filter { matchLevel(pantID: p.id, shoeID: $0.id) == 1 } } ?? []
        let priorityTops = pant.map { priorityTopColors(forPantName: $0.name) } ?? []

        return VStack(alignment: .leading, spacing: 14) {
            Divider().overlay(MetaSelfStyle.border)

            if let pant {
                HStack(spacing: 8) {
                    Circle()
                        .fill(WardrobeColorHarmony.swiftUIColor(hex: pant.hex))
                        .frame(width: 14, height: 14)
                        .overlay { Circle().strokeBorder(MetaSelfStyle.border, lineWidth: 1) }
                    Text("穿\(pant.name)裤子时")
                        .font(.headline)
                    Spacer()
                    Text(pant.priority)
                        .font(.caption2.monospaced().weight(.bold))
                        .foregroundStyle(MetaSelfStyle.mint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(MetaSelfStyle.mint.opacity(0.14), in: Capsule())
                }

                // 1. Shoes Result (Highest Morning Priority!)
                VStack(alignment: .leading, spacing: 8) {
                    Text("鞋履优先配")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.mint)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 8)], alignment: .leading, spacing: 8) {
                        ForEach(priorityShoes) { shoe in
                            colorAnswerChip(name: shoe.name, hex: shoe.hex, emphasized: true)
                        }
                    }
                    if !conditionalShoes.isEmpty {
                        Text("需结合上装：\(conditionalShoes.map(\.name).joined(separator: "、"))")
                            .font(.caption2)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }

                // 2. Tops Result (from v1.0 topMatrix where value == 2)
                if !priorityTops.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("上装优先配")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 8)], alignment: .leading, spacing: 8) {
                            ForEach(priorityTops, id: \.name) { top in
                                colorAnswerChip(name: top.name, hex: top.hex, emphasized: false)
                            }
                        }
                    }
                }
            }
        }
    }

    private var shoeResultView: some View {
        let shoe = shoeColors.first { $0.id == selectedShoeID } ?? shoeColors.first
        let priorityPants = shoe.map { s in pantColors.filter { matchLevel(pantID: $0.id, shoeID: s.id) == 2 } } ?? []
        let conditionalPants = shoe.map { s in pantColors.filter { matchLevel(pantID: $0.id, shoeID: s.id) == 1 } } ?? []

        return VStack(alignment: .leading, spacing: 14) {
            Divider().overlay(MetaSelfStyle.border)

            if let shoe {
                HStack(spacing: 8) {
                    Circle()
                        .fill(WardrobeColorHarmony.swiftUIColor(hex: shoe.hex))
                        .frame(width: 14, height: 14)
                        .overlay { Circle().strokeBorder(MetaSelfStyle.border, lineWidth: 1) }
                    Text("穿\(shoe.name)鞋子时")
                        .font(.headline)
                    Spacer()
                    Text(shoe.priority)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.mint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(MetaSelfStyle.mint.opacity(0.14), in: Capsule())
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("裤装优先配")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.mint)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], alignment: .leading, spacing: 8) {
                        ForEach(priorityPants) { p in
                            colorAnswerChip(name: p.name, hex: p.hex, emphasized: true)
                        }
                    }
                    if !conditionalPants.isEmpty {
                        Text("需结合上装：\(conditionalPants.map(\.name).joined(separator: "、"))")
                            .font(.caption2)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
            }
        }
    }

    private func colorAnswerChip(name: String, hex: String, emphasized: Bool) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(WardrobeColorHarmony.swiftUIColor(hex: hex))
                .frame(width: 14, height: 14)
                .overlay { Circle().strokeBorder(MetaSelfStyle.border, lineWidth: 1) }
            Text(name)
                .font(.caption.weight(emphasized ? .semibold : .medium))
                .foregroundStyle(MetaSelfStyle.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(emphasized ? MetaSelfStyle.background : MetaSelfStyle.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            if emphasized {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(MetaSelfStyle.mint.opacity(0.35), lineWidth: 1)
            }
        }
    }

    private func formulaDeckCard(_ style: StyleFormulaRecord) -> some View {
        let parts = style.outfitFormula.components(separatedBy: " / ")
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(style.name)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(style.priority)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(style.priority == "主力" ? MetaSelfStyle.mint : MetaSelfStyle.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(MetaSelfStyle.background, in: Capsule())
            }
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(parts.enumerated()), id: \.offset) { idx, part in
                    HStack(spacing: 6) {
                        Text(idx == 0 ? "上" : idx == 1 ? "裤" : "鞋")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .frame(width: 18, height: 18)
                            .background(MetaSelfStyle.background, in: Circle())
                        Text(part)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .lineLimit(1)
                    }
                }
            }
            Text(style.description)
                .font(.caption2)
                .foregroundStyle(MetaSelfStyle.secondary)
                .lineLimit(1)
        }
        .padding(14)
        .frame(width: 210, alignment: .leading)
        .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
        }
    }

    // MARK: - Tier 2: 逛街指南 (Focused Shopping Decisions)

    private var shoppingGuideTab: some View {
        Group {
            // Focused Scope Selector
            HStack(spacing: 8) {
                ForEach(ShoppingScope.allCases) { scope in
                    let active = shoppingScope == scope
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { shoppingScope = scope }
                    } label: {
                        Text(scope.rawValue)
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(active ? MetaSelfStyle.onAccent : MetaSelfStyle.ink)
                            .background(active ? MetaSelfStyle.accent : MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 11))
                            .overlay {
                                if !active {
                                    RoundedRectangle(cornerRadius: 11)
                                        .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }

            switch shoppingScope {
            case .bottom: shoppingCategoryView(category: .bottom)
            case .top: shoppingCategoryView(category: .top)
            case .shoes: shoppingCategoryView(category: .shoes)
            case .allBrands: allBrandsDirectoryView
            }
        }
    }

    private func shoppingCategoryView(category: StudioCategory) -> some View {
        let primaryFit = guide.fits.first { $0.category == category && $0.status == "首选" }
        let otherFits = guide.fits.filter { $0.category == category && $0.status != "首选" }
        let categoryRules = guide.brandRules.filter { $0.category == category }
        let buyBrands = categoryRules.filter { $0.priority == .primary || $0.priority == .supplement || $0.priority == .reference }
        let avoidBrands = categoryRules.filter { $0.priority == .avoid || $0.priority == .caution }
        let categoryNotes = guide.purchaseRules.filter { $0.category == category.rawValue }

        return Group {
            // 1. Hero Fit Verdict Card
            if let primaryFit {
                sectionCard {
                    HStack {
                        Text("首选版型 · \(primaryFit.fitName)")
                            .font(.headline)
                        Spacer()
                        Text("首选")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(MetaSelfStyle.mint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(MetaSelfStyle.mint.opacity(0.14), in: Capsule())
                    }
                    Text(primaryFit.criteria)
                        .font(.subheadline)
                        .foregroundStyle(MetaSelfStyle.secondary)

                    if let ex = primaryFit.exclusions, !ex.isEmpty {
                        Label(ex, systemImage: "xmark.octagon.fill")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.hardwareRed.opacity(0.9))
                    }

                    if category == .bottom {
                        Divider().overlay(MetaSelfStyle.border)
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("单腿平铺宽参考（cm）").font(.caption2).foregroundStyle(MetaSelfStyle.secondary)
                                Text("大腿 30–33 · 膝 22–25 · 裤脚 20–23")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.amber)
                            }
                            Spacer()
                            Button("12 项实测") { showingMeasurementsSheet = true }
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(MetaSelfStyle.background, in: Capsule())
                        }
                    }

                    if !categoryNotes.isEmpty {
                        Divider().overlay(MetaSelfStyle.border)
                        ForEach(categoryNotes) { rule in
                            HStack(alignment: .top, spacing: 8) {
                                Text(rule.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(rule.severity == "个人约束" ? MetaSelfStyle.amber : MetaSelfStyle.ink)
                                    .frame(width: 52, alignment: .leading)
                                Text(rule.text)
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                            }
                        }
                    }

                    if !otherFits.isEmpty {
                        DisclosureGroup("其他版型对照（\(otherFits.count) 种）") {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(otherFits) { fit in
                                    HStack(alignment: .top, spacing: 8) {
                                        Text(fit.fitName).font(.caption.weight(.semibold))
                                        Text(fit.status)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(fit.status == "排除" ? MetaSelfStyle.hardwareRed : MetaSelfStyle.amber)
                                        Text(fit.criteria).font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                                    }
                                }
                            }
                            .padding(.top, 6)
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
            }

            // 2. Copyable Search Keywords (for 裤装)
            if category == .bottom {
                sectionCard {
                    HStack {
                        Text("搜索词（点按复制）").font(.subheadline.weight(.semibold))
                        Spacer()
                        if let copiedKeyword {
                            Text("已复制：\(copiedKeyword)")
                                .font(.caption2)
                                .foregroundStyle(MetaSelfStyle.mint)
                        }
                    }
                    keywordChips(guide.keywords.include, tint: MetaSelfStyle.mint)
                    DisclosureGroup("排除词（\(guide.keywords.exclude.count)）") {
                        keywordChips(guide.keywords.exclude, tint: MetaSelfStyle.hardwareRed)
                            .padding(.top, 6)
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.secondary)
                }
            }

            // 3. Recommended Brands
            sectionCard {
                HStack {
                    Text("直奔品牌（\(buyBrands.count)）").font(.headline)
                    Spacer()
                    Button("新增", systemImage: "plus") { addingBrand = true }
                        .font(.caption.weight(.semibold))
                }
                ForEach(buyBrands) { rule in
                    brandRuleRow(rule)
                }
            }

            // 4. Collapsible Avoid / Caution List (keeps visual weight calm!)
            if !avoidBrands.isEmpty {
                sectionCard {
                    DisclosureGroup {
                        VStack(spacing: 8) {
                            ForEach(avoidBrands) { rule in
                                brandRuleRow(rule)
                            }
                        }
                        .padding(.top, 8)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.shield")
                                .foregroundStyle(MetaSelfStyle.hardwareRed)
                            Text("避雷与慎选名单（\(avoidBrands.count) 条）")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.ink)
                        }
                    }
                }
            }
        }
    }

    private var allBrandsDirectoryView: some View {
        let norm: (String) -> String = { $0.lowercased().replacingOccurrences(of: "[\\s’'\\-]", with: "", options: .regularExpression) }
        let q = norm(brandQuery)
        let filtered = guide.brandRules.filter { r in
            (brandPriority == nil || r.priority == brandPriority)
                && (q.isEmpty || norm([r.brand, r.series, r.model, r.referenceSku, r.buyNotes, r.avoidNotes].joined(separator: " ")).contains(q))
        }

        return Group {
            sectionCard {
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(MetaSelfStyle.secondary)
                        TextField("搜品牌 / 系列 / 型号 / 货号", text: $brandQuery)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 40)
                    .background(MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 12))

                    Button { addingBrand = true } label: {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 40, height: 40)
                            .foregroundStyle(MetaSelfStyle.onAccent)
                            .background(MetaSelfStyle.accent, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterChip("全部", selected: brandPriority == nil) { brandPriority = nil }
                        ForEach(BrandPriority.allCases) { p in
                            filterChip(p.rawValue, selected: brandPriority == p) { brandPriority = p }
                        }
                    }
                }
            }

            // 8x6 Brand Capability Matrix (Collapsible)
            sectionCard {
                DisclosureGroup("八大品牌 × 六类单品能力矩阵") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text("品牌").font(.caption2.weight(.semibold)).frame(width: 96, alignment: .leading)
                                ForEach(WardrobeReferenceSeed.capabilityCuts, id: \.self) { cut in
                                    Text(cut).font(.caption2.weight(.semibold)).frame(width: 48)
                                }
                            }
                            .foregroundStyle(MetaSelfStyle.secondary)

                            ForEach(guide.capabilities) { row in
                                HStack(spacing: 8) {
                                    Text(row.brand).font(.caption.weight(.semibold)).frame(width: 96, alignment: .leading).lineLimit(1)
                                    ForEach(Array(row.values.enumerated()), id: \.offset) { _, val in
                                        let label = WardrobeReferenceSeed.capabilityRatings[min(max(val, 0), 3)]
                                        Text(label)
                                            .font(.caption2.weight(val == 3 ? .semibold : .regular))
                                            .foregroundStyle(val == 3 ? MetaSelfStyle.mint : val == 0 ? MetaSelfStyle.muted : MetaSelfStyle.secondary)
                                            .frame(width: 48, height: 24)
                                            .background(val == 3 ? MetaSelfStyle.mint.opacity(0.12) : MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 6))
                                    }
                                }
                            }
                        }
                        .padding(.top, 8)
                    }
                }
                .font(.subheadline.weight(.semibold))
            }

            // 5 Aesthetic Tiers (Collapsible)
            sectionCard {
                DisclosureGroup("五个审美梯队") {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(guide.tiers) { tier in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(tier.title).font(.subheadline.weight(.semibold))
                                Text(tier.brands.joined(separator: " · "))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(MetaSelfStyle.mint)
                                Text(tier.notes).font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                            }
                        }
                    }
                    .padding(.top, 8)
                }
                .font(.subheadline.weight(.semibold))
            }

            // Filtered Brand Rules
            sectionCard {
                Text("全部规则（\(filtered.count)）").font(.headline)
                ForEach(filtered) { rule in
                    brandRuleRow(rule)
                }
            }
        }
    }

    // MARK: - Tier 3: 我的档案 (Low-Frequency Maintenance & Rules)

    private var archiveTab: some View {
        let measuredCount = guide.measurements.filter { $0.measuredValue != nil }.count
        let constraints = guide.purchaseRules.filter { $0.severity == "个人约束" }
        let generalRules = guide.purchaseRules.filter { $0.severity != "个人约束" }

        return Group {
            // 1. Body Profile
            sectionCard {
                HStack {
                    Text("个人身材与增高垫").font(.headline)
                    Spacer()
                    Button("编辑") { editingProfile = true }
                        .font(.caption.weight(.semibold))
                }
                let p = guide.profile
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    statTile("净身高", "\(p.heightCm) cm")
                    statTile("体重", "\(p.weightKg) kg")
                    statTile("增高垫", "\(formatNum(p.liftCmMin))–\(formatNum(p.liftCmMax)) cm")
                }
                Text("\(p.ageRange) 岁 · \(p.bodyNote)")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            // 2. 12 Measurements Entry Row
            Button { showingMeasurementsSheet = true } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("12 项尺码与平铺宽实测").font(.headline).foregroundStyle(MetaSelfStyle.ink)
                        Text("已录入 \(measuredCount) / \(guide.measurements.count) 项 · 含微宽松初始参考与对照")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(16)
                .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
                }
            }
            .buttonStyle(MetaSelfHomePressStyle())

            // 3. Personal Notes CRUD
            sectionCard {
                HStack {
                    Text("个人笔记（\(store.notes.count)）").font(.headline)
                    Spacer()
                    Button("新增", systemImage: "plus") { addingNote = true }
                        .font(.caption.weight(.semibold))
                }
                if store.notes.isEmpty {
                    Text("记录实穿感受、踩雷经验或新发现的个人约束。")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                } else {
                    ForEach(store.notes) { note in
                        Button { editingNote = note } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(note.title).font(.subheadline.weight(.semibold)).foregroundStyle(MetaSelfStyle.ink)
                                    Text(note.topic.rawValue)
                                        .font(.caption2)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(MetaSelfStyle.background, in: Capsule())
                                    Text(note.kind.rawValue)
                                        .font(.caption2)
                                        .foregroundStyle(note.kind == .constraint ? MetaSelfStyle.amber : MetaSelfStyle.secondary)
                                }
                                Text(note.content)
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                                    .lineLimit(3)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(MetaSelfStyle.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 4. Personal Constraints & General Purchase Principles
            sectionCard {
                Text("个人红线与通用原则").font(.headline)
                ForEach(constraints) { rule in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(rule.title).font(.subheadline.weight(.semibold))
                            Text("个人约束")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.amber)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(MetaSelfStyle.amber.opacity(0.14), in: Capsule())
                        }
                        Text(rule.text).font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .padding(.vertical, 3)
                }
                DisclosureGroup("通用购买与搭配经验（\(generalRules.count) 条）") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(generalRules) { rule in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(rule.title) · \(rule.category)").font(.caption.weight(.semibold))
                                Text(rule.text).font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                            }
                        }
                    }
                    .padding(.top, 6)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(MetaSelfStyle.secondary)
            }

            // 5. Color Rules & Matrix Tuning
            sectionCard {
                Text("配色系统设置").font(.headline)
                let r = store.colorRules
                Text("三色 ≥ \(Int(r.countArea))% · 鲜艳饱和度 ≥ \(Int(r.saturation))%（明度 \(Int(r.lightMin))–\(Int(r.lightMax))%，面积 ≥ \(Int(r.vividArea))%）· 冲突 ≥ \(Int(r.conflictArea))%")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
                HStack(spacing: 10) {
                    Button("调整判定阈值") { editingColorRules = true }
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 10))
                    Button("编辑裤鞋速查表") { showingMatrixEditor = true }
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Helpers

    private func matchLevel(pantID: String, shoeID: String) -> Int {
        guide.compatibility.first { $0.pantsColorId == pantID && $0.shoeColorId == shoeID }?.level ?? 1
    }

    private func priorityTopColors(forPantName pantName: String) -> [(name: String, hex: String)] {
        guard let rowIdx = WardrobeColorHarmony.pantNames.firstIndex(of: pantName) else { return [] }
        let row = WardrobeColorHarmony.topMatrix[rowIdx]
        var result: [(String, String)] = []
        for (colIdx, val) in row.enumerated() where val == 2 {
            let name = WardrobeColorHarmony.topNames[colIdx]
            let hex = WardrobeColorHarmony.colorValue(name) ?? "#8d8b85"
            result.append((name, hex))
        }
        return result
    }

    private func brandRuleRow(_ rule: BrandRuleRecord) -> some View {
        Button { editingBrand = rule } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(rule.brand).font(.subheadline.weight(.semibold)).foregroundStyle(MetaSelfStyle.ink)
                    Text(rule.series).font(.caption).foregroundStyle(MetaSelfStyle.secondary).lineLimit(1)
                    Spacer()
                    Text(rule.priority.rawValue)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(priorityColor(rule.priority))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(priorityColor(rule.priority).opacity(0.14), in: Capsule())
                }
                if !rule.model.isEmpty {
                    Text("型号：\(rule.model)").font(.caption2).foregroundStyle(MetaSelfStyle.ink)
                }
                if !rule.buyNotes.isEmpty {
                    Text("选购：\(rule.buyNotes)").font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                }
                if !rule.avoidNotes.isEmpty {
                    Text("避雷：\(rule.avoidNotes)").font(.caption).foregroundStyle(MetaSelfStyle.hardwareRed.opacity(0.85))
                }
                if !rule.sizeHint.isEmpty || !rule.referenceSku.isEmpty {
                    Text([rule.sizeHint.isEmpty ? nil : "尺码 \(rule.sizeHint)", rule.referenceSku.isEmpty ? nil : "货号 \(rule.referenceSku)"].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption2.monospaced())
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(MetaSelfStyle.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private func keywordChips(_ items: [String], tint: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items, id: \.self) { word in
                    Button {
                        UIPasteboard.general.string = word
                        copiedKeyword = word
                    } label: {
                        Text(word)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(tint)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(tint.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func priorityColor(_ p: BrandPriority) -> Color {
        switch p {
        case .primary: MetaSelfStyle.mint
        case .supplement: MetaSelfStyle.info
        case .reference: MetaSelfStyle.violet
        case .caution: MetaSelfStyle.amber
        case .avoid: MetaSelfStyle.hardwareRed
        }
    }

    private func statTile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption2).foregroundStyle(MetaSelfStyle.secondary)
            Text(value).font(.subheadline.weight(.semibold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(MetaSelfStyle.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
    }

    private func filterChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundStyle(selected ? MetaSelfStyle.onAccent : MetaSelfStyle.ink)
                .background(selected ? MetaSelfStyle.accent : MetaSelfStyle.background, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func sectionCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
            }
    }

    private func formatNum(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v)
    }
}

// MARK: - Dedicated Sheets (12 Measurements, Matrix Editor, Profile, ColorRules, Note, BrandRule)

private struct MeasurementsArchiveSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: WardrobeStudioStore
    @State private var editing: FitMeasurementRecord?

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.guide.measurements) { m in
                    Button { editing = m } label: {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(m.metric).font(.subheadline.weight(.semibold)).foregroundStyle(MetaSelfStyle.ink)
                                    if let measured = m.measuredValue {
                                        Text("实测 \(String(format: "%.1f", measured)) \(m.unit)")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(MetaSelfStyle.mint)
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(MetaSelfStyle.mint.opacity(0.14), in: Capsule())
                                    }
                                }
                                Text(m.measurementMethod).font(.caption2).foregroundStyle(MetaSelfStyle.secondary)
                                if let initRange = m.initialRange, initRange.count == 2 {
                                    let comp = m.comparisonRange.map { " · 标准直筒对照 \(Int($0[0]))–\(Int($0[1]))" } ?? ""
                                    Text("微宽松参考 \(Int(initRange[0]))–\(Int(initRange[1])) cm\(comp)")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(MetaSelfStyle.amber)
                                }
                                if let pos = m.position, !pos.isEmpty {
                                    Text("量取位置：\(pos)").font(.caption2).foregroundStyle(MetaSelfStyle.secondary)
                                }
                                if let ref = m.referenceName, !ref.isEmpty {
                                    Text("参考款式：\(ref)").font(.caption2).foregroundStyle(MetaSelfStyle.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "pencil").font(.caption).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
                .metaselfRowSurface()
            }
            .metaselfSurface()
            .navigationTitle("12 项尺码实测")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .sheet(item: $editing) { m in MeasurementEditorSheet(record: m, store: store) }
        }
    }
}

private struct CompatibilityMatrixEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: WardrobeStudioStore

    private var pants: [ReferencePaletteColor] { store.guide.palette.filter { $0.category == .bottom } }
    private var shoes: [ReferencePaletteColor] { store.guide.palette.filter { $0.category == .shoes } }

    var body: some View {
        NavigationStack {
            ScrollView([.vertical, .horizontal]) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("点击任意格子切换「优（2）」或「慎（1）」，仅影响购物速查。")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .padding(.bottom, 4)

                    HStack(spacing: 8) {
                        Text("裤 \\ 鞋").font(.caption2.weight(.semibold)).frame(width: 60, alignment: .leading)
                        ForEach(shoes) { s in
                            Text(s.name.replacingOccurrences(of: "色", with: ""))
                                .font(.caption2.weight(.semibold))
                                .frame(width: 46)
                        }
                    }
                    .foregroundStyle(MetaSelfStyle.secondary)

                    ForEach(pants) { p in
                        HStack(spacing: 8) {
                            Text(p.name.replacingOccurrences(of: "色", with: ""))
                                .font(.caption.weight(.semibold))
                                .frame(width: 60, alignment: .leading)
                            ForEach(shoes) { s in
                                let level = store.guide.compatibility.first { $0.pantsColorId == p.id && $0.shoeColorId == s.id }?.level ?? 1
                                Button {
                                    store.toggleCompatibility(pantsColorId: p.id, shoeColorId: s.id)
                                } label: {
                                    Text(level == 2 ? "优" : "慎")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(level == 2 ? MetaSelfStyle.mint : MetaSelfStyle.secondary)
                                        .frame(width: 46, height: 34)
                                        .background(level == 2 ? MetaSelfStyle.mint.opacity(0.14) : MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 8))
                                        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(MetaSelfStyle.border, lineWidth: 1) }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .metaselfSurface()
            .navigationTitle("编辑裤鞋速查表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } } }
        }
    }
}

private struct ProfileEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var profile: BodyStyleProfile
    let store: WardrobeStudioStore

    var body: some View {
        NavigationStack {
            Form {
                Stepper("净身高：\(profile.heightCm) cm", value: $profile.heightCm, in: 140...220)
                Stepper("体重：\(profile.weightKg) kg", value: $profile.weightKg, in: 40...150)
                TextField("年龄范围", text: $profile.ageRange)
                TextField("体型备注", text: $profile.bodyNote)
                Stepper("增高垫下限：\(String(format: "%.1f", profile.liftCmMin)) cm", value: $profile.liftCmMin, in: 0...8, step: 0.5)
                Stepper("增高垫上限：\(String(format: "%.1f", profile.liftCmMax)) cm", value: $profile.liftCmMax, in: 0...8, step: 0.5)
            }
            .metaselfSurface()
            .navigationTitle("编辑个人参数")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { store.updateProfile(profile); dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct ColorRulesEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var rules: WardrobeColorRules
    let store: WardrobeStudioStore

    var body: some View {
        NavigationStack {
            Form {
                Stepper("计入色系最小面积：\(Int(rules.countArea))%", value: $rules.countArea, in: 5...30, step: 1)
                Stepper("高饱和度下限：\(Int(rules.saturation))%", value: $rules.saturation, in: 40...90, step: 5)
                Stepper("鲜艳明度下限：\(Int(rules.lightMin))%", value: $rules.lightMin, in: 5...45, step: 5)
                Stepper("鲜艳明度上限：\(Int(rules.lightMax))%", value: $rules.lightMax, in: 55...95, step: 5)
                Stepper("鲜艳色最小面积：\(Int(rules.vividArea))%", value: $rules.vividArea, in: 2...20, step: 1)
                Stepper("冲突双方最小面积：\(Int(rules.conflictArea))%", value: $rules.conflictArea, in: 5...30, step: 1)
                Button("恢复默认阈值") { rules = WardrobeColorRules() }
            }
            .metaselfSurface()
            .navigationTitle("配色规则阈值")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { store.saveColorRules(rules); dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct MeasurementEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let record: FitMeasurementRecord
    let store: WardrobeStudioStore
    @State private var valueText: String
    @State private var position: String
    @State private var refName: String

    init(record: FitMeasurementRecord, store: WardrobeStudioStore) {
        self.record = record
        self.store = store
        _valueText = State(initialValue: record.measuredValue.map { String(format: "%.1f", $0) } ?? "")
        _position = State(initialValue: record.position ?? "")
        _refName = State(initialValue: record.referenceName ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(record.metric) {
                    Text(record.measurementMethod).font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                    TextField("实测值 (\(record.unit))", text: $valueText).keyboardType(.decimalPad)
                    TextField("实际量取位置（可选）", text: $position)
                    TextField("参考裤子名称（可选）", text: $refName)
                }
            }
            .metaselfSurface()
            .navigationTitle("记录实测")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var next = record
                        next.measuredValue = Double(valueText.trimmingCharacters(in: .whitespaces))
                        next.position = position.trimmingCharacters(in: .whitespaces).isEmpty ? nil : position
                        next.referenceName = refName.trimmingCharacters(in: .whitespaces).isEmpty ? nil : refName
                        store.updateMeasurement(next)
                        dismiss()
                    }.fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct StyleNoteEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let note: WardrobeStyleNote?
    let store: WardrobeStudioStore
    @State private var topic: StyleNoteTopic
    @State private var kind: StyleNoteKind
    @State private var title: String
    @State private var content: String

    init(note: WardrobeStyleNote?, store: WardrobeStudioStore) {
        self.note = note
        self.store = store
        _topic = State(initialValue: note?.topic ?? .color)
        _kind = State(initialValue: note?.kind ?? .general)
        _title = State(initialValue: note?.title ?? "")
        _content = State(initialValue: note?.content ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("分类", selection: $topic) { ForEach(StyleNoteTopic.allCases) { Text($0.rawValue).tag($0) } }
                Picker("性质", selection: $kind) { ForEach(StyleNoteKind.allCases) { Text($0.rawValue).tag($0) } }
                TextField("标题", text: $title)
                TextField("内容", text: $content, axis: .vertical).lineLimit(4...10)
                if let note {
                    Button("删除这条笔记", role: .destructive) {
                        store.deleteNote(id: note.id)
                        dismiss()
                    }
                }
            }
            .metaselfSurface()
            .navigationTitle(note == nil ? "新增笔记" : "编辑笔记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var item = note ?? WardrobeStyleNote(topic: topic, kind: kind, title: title, content: content)
                        item.topic = topic; item.kind = kind; item.title = title; item.content = content
                        store.saveNote(item)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

private struct BrandRuleEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let rule: BrandRuleRecord?
    let store: WardrobeStudioStore
    @State private var brand: String
    @State private var category: StudioCategory
    @State private var priority: BrandPriority
    @State private var series: String
    @State private var model: String
    @State private var buyNotes: String
    @State private var avoidNotes: String
    @State private var sizeHint: String
    @State private var referenceSku: String

    init(rule: BrandRuleRecord?, store: WardrobeStudioStore) {
        self.rule = rule
        self.store = store
        _brand = State(initialValue: rule?.brand ?? "")
        _category = State(initialValue: rule?.category ?? .bottom)
        _priority = State(initialValue: rule?.priority ?? .primary)
        _series = State(initialValue: rule?.series ?? "")
        _model = State(initialValue: rule?.model ?? "")
        _buyNotes = State(initialValue: rule?.buyNotes ?? "")
        _avoidNotes = State(initialValue: rule?.avoidNotes ?? "")
        _sizeHint = State(initialValue: rule?.sizeHint ?? "")
        _referenceSku = State(initialValue: rule?.referenceSku ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("品牌名称", text: $brand)
                Picker("品类", selection: $category) { ForEach(StudioCategory.allCases) { Text($0.rawValue).tag($0) } }
                Picker("优先级", selection: $priority) { ForEach(BrandPriority.allCases) { Text($0.rawValue).tag($0) } }
                TextField("系列", text: $series)
                TextField("型号（可选）", text: $model)
                TextField("选购要点", text: $buyNotes, axis: .vertical)
                TextField("避雷要点", text: $avoidNotes, axis: .vertical)
                TextField("尺码建议", text: $sizeHint)
                TextField("参考货号", text: $referenceSku)
                if let rule {
                    Button("删除品牌规则", role: .destructive) {
                        store.deleteBrandRule(id: rule.id)
                        dismiss()
                    }
                }
            }
            .metaselfSurface()
            .navigationTitle(rule == nil ? "新增品牌规则" : "编辑品牌规则")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var item = rule ?? BrandRuleRecord(brand: brand, category: category, priority: priority, series: series)
                        item.brand = brand; item.category = category; item.priority = priority
                        item.series = series; item.model = model; item.buyNotes = buyNotes
                        item.avoidNotes = avoidNotes; item.sizeHint = sizeHint; item.referenceSku = referenceSku
                        store.saveBrandRule(item)
                        dismiss()
                    }
                    .disabled(brand.trimmingCharacters(in: .whitespaces).isEmpty)
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
