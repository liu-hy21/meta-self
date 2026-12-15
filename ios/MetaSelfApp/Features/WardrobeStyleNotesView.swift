import SwiftUI
import UIKit

struct WardrobeStyleNotesView: View {
    let store: WardrobeStudioStore

    enum SubTab: String, CaseIterable, Identifiable {
        case overview = "总览"
        case bottom = "裤装"
        case shoes = "鞋履"
        case top = "上装"
        case brands = "品牌"
        var id: String { rawValue }
    }

    @State private var subTab: SubTab = .overview
    @State private var selectedPaletteID: String?
    @State private var brandCategory: StudioCategory?
    @State private var brandPriority: BrandPriority?
    @State private var brandQuery = ""
    @State private var copiedKeyword: String?

    @State private var editingProfile = false
    @State private var editingColorRules = false
    @State private var editingMeasurement: FitMeasurementRecord?
    @State private var editingNote: WardrobeStyleNote?
    @State private var addingNote = false
    @State private var editingBrand: BrandRuleRecord?
    @State private var addingBrand = false

    private var guide: WardrobeStyleGuide { store.guide }

    var body: some View {
        VStack(spacing: 0) {
            TactileSlidingTabs(
                options: SubTab.allCases,
                selection: subTab,
                title: { $0.rawValue },
                identifier: { "wardrobe-guide-" + $0.rawValue }
            ) { subTab = $0 }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch subTab {
                    case .overview: overviewTab
                    case .bottom: bottomTab
                    case .shoes: shoesTab
                    case .top: topTab
                    case .brands: brandsTab
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 28)
            }
        }
        .sheet(isPresented: $editingProfile) { ProfileEditorSheet(profile: guide.profile, store: store) }
        .sheet(isPresented: $editingColorRules) { ColorRulesEditorSheet(rules: store.colorRules, store: store) }
        .sheet(item: $editingMeasurement) { m in MeasurementEditorSheet(record: m, store: store) }
        .sheet(isPresented: $addingNote) { StyleNoteEditorSheet(note: nil, store: store) }
        .sheet(item: $editingNote) { n in StyleNoteEditorSheet(note: n, store: store) }
        .sheet(isPresented: $addingBrand) { BrandRuleEditorSheet(rule: nil, store: store) }
        .sheet(item: $editingBrand) { r in BrandRuleEditorSheet(rule: r, store: store) }
    }

    // MARK: - 1. 总览 Tab

    private var overviewTab: some View {
        Group {
            // Body profile card
            sectionCard {
                HStack {
                    Text("个人参数").font(.headline)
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

            // Bidirectional 8x6 Pant <-> Shoe Color Matcher
            colorMatcherCard(filterCategory: nil)

            // Purchase Principles
            sectionCard {
                Text("购买原则与个人约束").font(.headline)
                ForEach(guide.purchaseRules) { rule in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(rule.title).font(.subheadline.weight(.semibold))
                            Text(rule.severity)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(rule.severity == "个人约束" ? MetaSelfStyle.amber : MetaSelfStyle.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(MetaSelfStyle.background, in: Capsule())
                            Text(rule.category)
                                .font(.caption2)
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                        Text(rule.text)
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            // Color Rules Thresholds
            sectionCard {
                HStack {
                    Text("本地配色判定规则 v1.0").font(.headline)
                    Spacer()
                    Button("调整阈值") { editingColorRules = true }
                        .font(.caption.weight(.semibold))
                }
                let r = store.colorRules
                Text("三色原则 ≥ \(Int(r.countArea))% · 鲜艳色饱和度 ≥ \(Int(r.saturation))%（明度 \(Int(r.lightMin))–\(Int(r.lightMax))%，面积 ≥ \(Int(r.vividArea))%）· 冲突面积 ≥ \(Int(r.conflictArea))%")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            // Personal Style Notes CRUD
            sectionCard {
                HStack {
                    Text("个人笔记（\(store.notes.count)）").font(.headline)
                    Spacer()
                    Button("新增", systemImage: "plus") { addingNote = true }
                        .font(.caption.weight(.semibold))
                }
                if store.notes.isEmpty {
                    Text("记录自己的实穿反馈、避雷经验或个人约束。")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                } else {
                    ForEach(store.notes) { note in
                        Button {
                            editingNote = note
                        } label: {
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
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - 2. 裤装 Tab

    private var bottomTab: some View {
        Group {
            // 4 Silhouette Fits
            sectionCard {
                Text("裤装版型标准").font(.headline)
                ForEach(guide.fits.filter { $0.category == .bottom }) { fit in
                    fitRow(fit)
                }
            }

            // 12 Measurements (initial vs comparison vs user measured)
            sectionCard {
                Text("平铺宽与 12 项实测指标").font(.headline)
                Text("点击任意指标可录入自己的实测数值、量取位置与参考款式。")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
                ForEach(guide.measurements) { m in
                    Button { editingMeasurement = m } label: {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(m.metric).font(.subheadline.weight(.semibold)).foregroundStyle(MetaSelfStyle.ink)
                                    if let measured = m.measuredValue {
                                        Text("实测 \(formatNum(measured)) \(m.unit)")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(MetaSelfStyle.mint)
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(MetaSelfStyle.mint.opacity(0.14), in: Capsule())
                                    }
                                }
                                Text(m.measurementMethod)
                                    .font(.caption2)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                                if let initRange = m.initialRange, initRange.count == 2 {
                                    let comp = m.comparisonRange.map { " · 对照 \(formatNum($0[0]))–\(formatNum($0[1]))" } ?? ""
                                    Text("微宽松参考 \(formatNum(initRange[0]))–\(formatNum(initRange[1])) cm\(comp)")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(MetaSelfStyle.amber)
                                }
                            }
                            Spacer()
                            Image(systemName: "pencil")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
            }

            // Search Keywords (tap to copy)
            sectionCard {
                HStack {
                    Text("购物搜索词（点击复制）").font(.headline)
                    Spacer()
                    if let copiedKeyword {
                        Text("已复制：\(copiedKeyword)")
                            .font(.caption2)
                            .foregroundStyle(MetaSelfStyle.mint)
                    }
                }
                Text("推荐关键词").font(.caption.weight(.semibold)).foregroundStyle(MetaSelfStyle.secondary)
                FlowChipsView(items: guide.keywords.include, tint: MetaSelfStyle.mint) { word in
                    UIPasteboard.general.string = word
                    copiedKeyword = word
                }
                Text("排除关键词").font(.caption.weight(.semibold)).foregroundStyle(MetaSelfStyle.secondary).padding(.top, 4)
                FlowChipsView(items: guide.keywords.exclude, tint: MetaSelfStyle.hardwareRed) { word in
                    UIPasteboard.general.string = word
                    copiedKeyword = word
                }
            }

            colorMatcherCard(filterCategory: .bottom)
            brandListSection(rules: guide.brandRules.filter { $0.category == .bottom }, title: "裤装品牌规则")
        }
    }

    // MARK: - 3. 鞋履 Tab

    private var shoesTab: some View {
        Group {
            sectionCard {
                Text("鞋履版型与增高垫原则").font(.headline)
                ForEach(guide.fits.filter { $0.category == .shoes }) { fitRow($0) }
                ForEach(guide.purchaseRules.filter { $0.category == "鞋履" }) { rule in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(rule.title).font(.subheadline.weight(.semibold))
                        Text(rule.text).font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .padding(.top, 4)
                }
            }

            colorMatcherCard(filterCategory: .shoes)
            brandListSection(rules: guide.brandRules.filter { $0.category == .shoes }, title: "鞋履品牌与型号")
        }
    }

    // MARK: - 4. 上装 Tab

    private var topTab: some View {
        Group {
            sectionCard {
                Text("上装版型与核心要点").font(.headline)
                ForEach(guide.fits.filter { $0.category == .top }) { fitRow($0) }
                ForEach(guide.purchaseRules.filter { $0.category == "上装" }) { rule in
                    HStack(alignment: .top, spacing: 8) {
                        Text(rule.title)
                            .font(.caption.weight(.semibold))
                            .frame(width: 44, alignment: .leading)
                        Text(rule.text)
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }

            sectionCard {
                Text("六套风格与复用公式").font(.headline)
                ForEach(guide.styles) { style in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(style.name).font(.subheadline.weight(.semibold))
                            Text(style.priority)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(style.priority == "主力" ? MetaSelfStyle.mint : MetaSelfStyle.secondary)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(MetaSelfStyle.background, in: Capsule())
                            Spacer()
                            Text(style.description).font(.caption2).foregroundStyle(MetaSelfStyle.secondary)
                        }
                        Text(style.outfitFormula)
                            .font(.caption.monospaced())
                            .foregroundStyle(MetaSelfStyle.ink)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MetaSelfStyle.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
                }
            }

            brandListSection(rules: guide.brandRules.filter { $0.category == .top }, title: "上装品牌规则")
        }
    }

    // MARK: - 5. 品牌 Tab

    private var brandsTab: some View {
        let norm: (String) -> String = { $0.lowercased().replacingOccurrences(of: "[\\s’'\\-]", with: "", options: .regularExpression) }
        let q = norm(brandQuery)
        let filtered = guide.brandRules.filter { r in
            (brandCategory == nil || r.category == brandCategory)
                && (brandPriority == nil || r.priority == brandPriority)
                && (q.isEmpty || norm([r.brand, r.series, r.model, r.referenceSku, r.buyNotes, r.avoidNotes].joined(separator: " ")).contains(q))
        }

        return Group {
            sectionCard {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(MetaSelfStyle.secondary)
                        TextField("搜索品牌 / 系列 / 型号 / 货号", text: $brandQuery)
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
                        chip("全部品类", selected: brandCategory == nil) { brandCategory = nil }
                        ForEach(StudioCategory.allCases) { c in
                            chip(c.rawValue, selected: brandCategory == c) { brandCategory = c }
                        }
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        chip("全部优先级", selected: brandPriority == nil) { brandPriority = nil }
                        ForEach(BrandPriority.allCases) { p in
                            chip(p.rawValue, selected: brandPriority == p) { brandPriority = p }
                        }
                    }
                }
            }

            brandListSection(rules: filtered, title: "品牌规则（\(filtered.count)）")

            // 8x6 Brand Capability Matrix
            sectionCard {
                Text("八大品牌 × 六类单品能力矩阵").font(.headline)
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
                }
            }

            // 5 Aesthetic Tiers
            sectionCard {
                Text("五个审美梯队").font(.headline)
                ForEach(guide.tiers) { tier in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tier.title).font(.subheadline.weight(.semibold))
                        Text(tier.brands.joined(separator: " · "))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(MetaSelfStyle.mint)
                        Text(tier.notes)
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    // MARK: - Shared Interactive Components

    private func colorMatcherCard(filterCategory: StudioCategory?) -> some View {
        let pants = guide.palette.filter { $0.category == .bottom }
        let shoes = guide.palette.filter { $0.category == .shoes }
        let selectedColor = guide.palette.first { $0.id == selectedPaletteID }

        return sectionCard {
            HStack {
                Text("裤鞋配色速查 · \(guide.matrixVersion)").font(.headline)
                Spacer()
                if selectedColor != nil {
                    Button("重置") { selectedPaletteID = nil }
                        .font(.caption)
                }
            }
            Text("点任意裤色或鞋色，查看优先匹配（2）与需结合上装（1）的组合。")
                .font(.caption)
                .foregroundStyle(MetaSelfStyle.secondary)

            if filterCategory != .shoes {
                Text("八种裤装标准色").font(.caption.weight(.semibold)).foregroundStyle(MetaSelfStyle.secondary)
                paletteGrid(colors: pants, selected: selectedColor)
            }
            if filterCategory != .bottom {
                Text("六种鞋履主色").font(.caption.weight(.semibold)).foregroundStyle(MetaSelfStyle.secondary)
                paletteGrid(colors: shoes, selected: selectedColor)
            }

            if let sel = selectedColor {
                let opposites = guide.palette.filter { $0.category != sel.category }
                let priorityMatches = opposites.filter { matchLevel(sel, $0) == 2 }
                let conditionalMatches = opposites.filter { matchLevel(sel, $0) == 1 }
                VStack(alignment: .leading, spacing: 6) {
                    Divider().overlay(MetaSelfStyle.border)
                    Text("「\(sel.name)」推荐搭配：")
                        .font(.caption.weight(.semibold))
                    if !priorityMatches.isEmpty {
                        Text("优先：\(priorityMatches.map(\.name).joined(separator: "、"))")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.mint)
                    }
                    if !conditionalMatches.isEmpty {
                        Text("需结合上装：\(conditionalMatches.map(\.name).joined(separator: "、"))")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
            }
        }
    }

    private func paletteGrid(colors: [ReferencePaletteColor], selected: ReferencePaletteColor?) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            ForEach(colors) { c in
                let isSelected = selected?.id == c.id
                let level: Int? = selected.flatMap { $0.category == c.category ? nil : matchLevel($0, c) }
                Button {
                    selectedPaletteID = isSelected ? nil : c.id
                } label: {
                    VStack(spacing: 4) {
                        ZStack(alignment: .topTrailing) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(WardrobeColorHarmony.swiftUIColor(hex: c.hex))
                                .frame(height: 34)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(isSelected ? MetaSelfStyle.accent : MetaSelfStyle.border, lineWidth: isSelected ? 2 : 1)
                                }
                            if let level {
                                Text(level == 2 ? "优" : "慎")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(level == 2 ? MetaSelfStyle.mint : MetaSelfStyle.amber, in: Capsule())
                                    .padding(3)
                            }
                        }
                        Text(c.name).font(.caption2.weight(isSelected ? .bold : .medium)).lineLimit(1)
                        Text(c.priority).font(.system(size: 9)).foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .opacity(selected != nil && !isSelected && level == 1 ? 0.55 : 1)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func matchLevel(_ a: ReferencePaletteColor, _ b: ReferencePaletteColor) -> Int {
        let (p, s) = a.category == .bottom ? (a.id, b.id) : (b.id, a.id)
        return guide.compatibility.first { $0.pantsColorId == p && $0.shoeColorId == s }?.level ?? 1
    }

    private func brandListSection(rules: [BrandRuleRecord], title: String) -> some View {
        sectionCard {
            Text(title).font(.headline)
            if rules.isEmpty {
                Text("没有匹配的品牌规则").font(.caption).foregroundStyle(MetaSelfStyle.secondary)
            } else {
                ForEach(rules) { rule in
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
            }
        }
    }

    private func fitRow(_ fit: FitGuideRule) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(fit.fitName).font(.subheadline.weight(.semibold))
                Text(fit.status)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(fit.status == "首选" ? MetaSelfStyle.mint : fit.status == "排除" ? MetaSelfStyle.hardwareRed : MetaSelfStyle.amber)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(MetaSelfStyle.background, in: Capsule())
            }
            Text(fit.criteria).font(.caption).foregroundStyle(MetaSelfStyle.secondary)
            if let ex = fit.exclusions, !ex.isEmpty {
                Text("排除：\(ex)").font(.caption).foregroundStyle(MetaSelfStyle.hardwareRed.opacity(0.85))
            }
        }
        .padding(.vertical, 4)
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

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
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

private struct FlowChipsView: View {
    let items: [String]
    let tint: Color
    let onTap: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items, id: \.self) { item in
                    Button { onTap(item) } label: {
                        Text(item)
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
}

// MARK: - Sub-Editors (Profile, ColorRules, Measurement, Note, BrandRule)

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
