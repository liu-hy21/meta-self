import MetaSelfCore
import SwiftUI

struct WardrobeFittingView: View {
    @Environment(AppSession.self) private var session
    let garments: [StudioGarment]
    let store: WardrobeStudioStore
    let onQuickAdd: (StudioCategory, StudioSeason) -> Void

    @State private var editingGarment: StudioGarment?
    @State private var showingSaveSheet = false
    @State private var outfitName = ""
    @State private var outfitDesc = ""
    @State private var saveToast: String?

    private var season: StudioSeason { store.book.season }

    private var currentFitting: WardrobeFittingEngine.FittingState {
        store.book.history[season] ?? WardrobeFittingEngine.FittingState()
    }

    private var resolved: WardrobeFittingEngine.ResolvedFitting {
        WardrobeFittingEngine.resolve(items: garments, season: season, source: currentFitting)
    }

    private var harmonyResult: Bool? {
        guard resolved.ready else { return nil }
        return WardrobeColorHarmony.evaluate(items: resolved.selectedItems, rules: store.colorRules)
    }

    var body: some View {
        let view = resolved
        return ScrollView {
            VStack(spacing: 14) {
                seasonBar(view: view)

                // 01 / TOPS
                topSection(view: view)

                // 02 / BOTTOMS
                garmentRowSection(
                    indexLabel: "02",
                    title: "裤装",
                    slot: .bottom,
                    list: view.lists[1],
                    chosen: view.chosen[.bottom],
                    rowState: view.state.row(.bottom),
                    subcategories: StudioCategory.bottom.subcategories,
                    view: view
                )

                // 03 / SHOES
                garmentRowSection(
                    indexLabel: "03",
                    title: "鞋履",
                    slot: .shoes,
                    list: view.lists[2],
                    chosen: view.chosen[.shoes],
                    rowState: view.state.row(.shoes),
                    subcategories: StudioCategory.shoes.subcategories,
                    view: view
                )

                // Bottom Palette + Harmony ✓/× + Save Outfit
                paletteAndSaveCard(view: view)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .sheet(item: $editingGarment) { item in
            WardrobeItemEditorSheet(garment: item, store: store)
        }
        .sheet(isPresented: $showingSaveSheet) {
            saveOutfitSheet(view: view)
        }
    }

    // MARK: - Season Selector (春 / 夏 / 秋 / 冬)

    private func seasonBar(view: WardrobeFittingEngine.ResolvedFitting) -> some View {
        HStack(spacing: 8) {
            ForEach(StudioSeason.allCases) { s in
                let selected = s == season
                Button {
                    let nextBook = WardrobeFittingEngine.switchSeason(book: store.book, view: view, to: s, items: garments)
                    store.updateBook(nextBook)
                } label: {
                    VStack(spacing: 4) {
                        Text(s.rawValue)
                            .font(.subheadline.weight(selected ? .bold : .medium))
                            .foregroundStyle(selected ? MetaSelfStyle.ink : MetaSelfStyle.secondary)
                        Capsule()
                            .fill(selected ? MetaSelfStyle.accent : .clear)
                            .frame(width: 22, height: 2.5)
                    }
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
        }
    }

    // MARK: - 01 Tops Section (with 1/2/3 layer switcher + thumbnails)

    private func topSection(view: WardrobeFittingEngine.ResolvedFitting) -> some View {
        let focusSlot = view.visibleSlots[0]
        let counts = WardrobeFittingEngine.counts(for: season)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("01")
                    .font(.caption2.monospaced().weight(.bold))
                    .foregroundStyle(MetaSelfStyle.secondary)
                Text("上装")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                HStack(spacing: 4) {
                    ForEach(counts, id: \.self) { c in
                        let selected = view.state.count == c
                        Button {
                            let next = WardrobeFittingEngine.changeCount(view: view, season: season, to: c)
                            commitFitting(next)
                        } label: {
                            Text(c == 1 ? "一件" : c == 2 ? "两件" : "三件")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .foregroundStyle(selected ? MetaSelfStyle.onAccent : MetaSelfStyle.secondary)
                                .background(selected ? MetaSelfStyle.accent : MetaSelfStyle.background, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Layer thumbnails when 2 or 3 layers
            if view.roles.count > 1 {
                HStack(spacing: 8) {
                    ForEach(view.roles) { layer in
                        let slot = WardrobeFittingEngine.Slot(rawValue: layer.rawValue)!
                        let active = view.state.focus == layer
                        let item = view.chosen[slot]
                        let locked = view.state.row(slot).locked
                        Button {
                            var next = view.state
                            next.focus = layer
                            commitFitting(next)
                        } label: {
                            HStack(spacing: 6) {
                                if let item {
                                    WardrobeMiniThumb(item: item.base)
                                        .frame(width: 28, height: 28)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                } else {
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(MetaSelfStyle.background)
                                        .frame(width: 28, height: 28)
                                        .overlay {
                                            Image(systemName: "plus")
                                                .font(.caption2)
                                                .foregroundStyle(MetaSelfStyle.secondary)
                                        }
                                }
                                VStack(alignment: .leading, spacing: 1) {
                                    HStack(spacing: 3) {
                                        Text(layer.rawValue)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(active ? MetaSelfStyle.ink : MetaSelfStyle.secondary)
                                        if locked {
                                            Image(systemName: "lock.fill")
                                                .font(.system(size: 8))
                                                .foregroundStyle(MetaSelfStyle.amber)
                                        }
                                    }
                                    Text(item?.name ?? "待选择")
                                        .font(.caption2)
                                        .foregroundStyle(MetaSelfStyle.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(active ? MetaSelfStyle.surfaceElevated : MetaSelfStyle.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(active ? MetaSelfStyle.accent : MetaSelfStyle.border, lineWidth: active ? 1.5 : 1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !view.issue.isEmpty {
                Label(view.issue, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.amber)
            }

            carouselBody(
                slot: focusSlot,
                list: view.lists[0],
                chosen: view.chosen[focusSlot],
                rowState: view.state.row(focusSlot),
                subcategories: view.topFilters,
                view: view
            )
        }
        .padding(14)
        .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
        }
    }

    // MARK: - 02 Bottom / 03 Shoes Section

    private func garmentRowSection(
        indexLabel: String,
        title: String,
        slot: WardrobeFittingEngine.Slot,
        list: [StudioGarment],
        chosen: StudioGarment?,
        rowState: WardrobeFittingEngine.RowState,
        subcategories: [String],
        view: WardrobeFittingEngine.ResolvedFitting
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(indexLabel)
                    .font(.caption2.monospaced().weight(.bold))
                    .foregroundStyle(MetaSelfStyle.secondary)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                lockAndFilterControls(slot: slot, rowState: rowState, subcategories: subcategories, view: view)
            }

            carouselBody(
                slot: slot,
                list: list,
                chosen: chosen,
                rowState: rowState,
                subcategories: [],
                view: view,
                showInlineControls: false
            )
        }
        .padding(14)
        .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
        }
    }

    private func lockAndFilterControls(
        slot: WardrobeFittingEngine.Slot,
        rowState: WardrobeFittingEngine.RowState,
        subcategories: [String],
        view: WardrobeFittingEngine.ResolvedFitting
    ) -> some View {
        HStack(spacing: 6) {
            if !subcategories.isEmpty {
                Menu {
                    Button("全部") { setFilter(slot: slot, filter: "全部", view: view) }
                    ForEach(subcategories, id: \.self) { sub in
                        Button(sub) { setFilter(slot: slot, filter: sub, view: view) }
                    }
                } label: {
                    Text(rowState.filter)
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .foregroundStyle(rowState.filter == "全部" ? MetaSelfStyle.secondary : MetaSelfStyle.onAccent)
                        .background(rowState.filter == "全部" ? MetaSelfStyle.background : MetaSelfStyle.accent, in: Capsule())
                }
            }
            Button {
                var next = view.state
                var row = next.row(slot)
                if !row.id.isEmpty {
                    row.locked.toggle()
                    next.setRow(slot, row)
                    commitFitting(next)
                }
            } label: {
                Image(systemName: rowState.locked ? "lock.fill" : "lock.open")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(rowState.locked ? MetaSelfStyle.amber : MetaSelfStyle.secondary)
                    .frame(width: 28, height: 28)
                    .background(MetaSelfStyle.background, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(rowState.id.isEmpty)
        }
    }

    private func carouselBody(
        slot: WardrobeFittingEngine.Slot,
        list: [StudioGarment],
        chosen: StudioGarment?,
        rowState: WardrobeFittingEngine.RowState,
        subcategories: [String],
        view: WardrobeFittingEngine.ResolvedFitting,
        showInlineControls: Bool = true
    ) -> some View {
        VStack(spacing: 8) {
            if showInlineControls {
                HStack {
                    Text(chosen?.name ?? (rowState.waiting ? "请选择一件\(slot.rawValue)" : "暂无当季\(slot.rawValue)"))
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .lineLimit(1)
                    Spacer()
                    lockAndFilterControls(slot: slot, rowState: rowState, subcategories: subcategories, view: view)
                }
            }

            if list.isEmpty {
                Button {
                    onQuickAdd(slot.category, season)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle")
                        Text("录入\(season.rawValue)季\(slot.rawValue)")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .frame(maxWidth: .infinity, minHeight: 112)
                    .background(MetaSelfStyle.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            } else {
                let currentIdx = chosen.flatMap { c in list.firstIndex(where: { $0.id == c.id }) } ?? 0
                HStack(spacing: 10) {
                    Button {
                        step(slot: slot, list: list, currentIdx: currentIdx, delta: -1, view: view)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(rowState.locked || list.count <= 1 ? MetaSelfStyle.muted : MetaSelfStyle.ink)
                            .frame(width: 34, height: 88)
                            .background(MetaSelfStyle.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .disabled(rowState.locked || list.count <= 1)

                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 10) {
                                ForEach(list) { item in
                                    let isSelected = item.id == chosen?.id
                                    Button {
                                        if isSelected {
                                            editingGarment = item
                                        } else if !rowState.locked {
                                            select(slot: slot, item: item, view: view)
                                        }
                                    } label: {
                                        VStack(spacing: 5) {
                                            WardrobeMiniThumb(item: item.base)
                                                .frame(width: isSelected ? 104 : 84, height: isSelected ? 104 : 84)
                                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                                .overlay {
                                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                        .strokeBorder(isSelected ? MetaSelfStyle.accent : MetaSelfStyle.border, lineWidth: isSelected ? 2 : 1)
                                                }
                                            HStack(spacing: 4) {
                                                if let hex = item.swatchHex {
                                                    Circle()
                                                        .fill(WardrobeColorHarmony.swiftUIColor(hex: hex))
                                                        .frame(width: 8, height: 8)
                                                }
                                                Text(item.name)
                                                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                                                    .foregroundStyle(isSelected ? MetaSelfStyle.ink : MetaSelfStyle.secondary)
                                                    .lineLimit(1)
                                            }
                                            .frame(width: isSelected ? 104 : 84)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .id(item.id)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .onChange(of: chosen?.id) { _, newID in
                            if let newID {
                                withAnimation(.snappy(duration: 0.25)) {
                                    proxy.scrollTo(newID, anchor: .center)
                                }
                            }
                        }
                    }

                    Button {
                        step(slot: slot, list: list, currentIdx: currentIdx, delta: 1, view: view)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(rowState.locked || list.count <= 1 ? MetaSelfStyle.muted : MetaSelfStyle.ink)
                            .frame(width: 34, height: 88)
                            .background(MetaSelfStyle.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .disabled(rowState.locked || list.count <= 1)
                }
            }
        }
    }

    // MARK: - Bottom Palette & Harmony ✓/× Card

    private func paletteAndSaveCard(view: WardrobeFittingEngine.ResolvedFitting) -> some View {
        let swatches: [(name: String, hex: String?)] = view.selectedItems.compactMap { item in
            guard let name = item.colorName else { return nil }
            return (name, item.swatchHex)
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("当前配色")
                    .font(.subheadline.weight(.semibold))
                if let harmony = harmonyResult {
                    Image(systemName: harmony ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(harmony ? MetaSelfStyle.mint : MetaSelfStyle.hardwareRed)
                        .accessibilityLabel(harmony ? "配色协调" : "配色不协调")
                }
                Spacer()
                Text("\(season.rawValue)季 · \(view.state.count)件上装")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            if swatches.isEmpty {
                Text("点击上方单品补充主色后，自动执行三色原则与配色矩阵判定。")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(swatches.enumerated()), id: \.offset) { _, swatch in
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(WardrobeColorHarmony.swiftUIColor(hex: swatch.hex))
                                    .frame(width: 16, height: 16)
                                    .overlay { Circle().strokeBorder(MetaSelfStyle.border, lineWidth: 1) }
                                Text(swatch.name)
                                    .font(.caption.weight(.medium))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(MetaSelfStyle.background, in: Capsule())
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    shuffleUnlocked(view: view)
                } label: {
                    Label("随机试搭", systemImage: "shuffle")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(MetaSelfStyle.ink)
                        .background(MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(MetaSelfHomePressStyle())

                Button {
                    outfitName = "\(season.rawValue)季\(view.state.count)件搭配"
                    outfitDesc = ""
                    showingSaveSheet = true
                } label: {
                    Label("收藏搭配", systemImage: "bookmark.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(MetaSelfStyle.onAccent)
                        .background(view.ready ? MetaSelfStyle.accent : MetaSelfStyle.muted, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(MetaSelfHomePressStyle())
                .disabled(!view.ready)
            }

            if let saveToast {
                Text(saveToast)
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.mint)
            }
        }
        .padding(16)
        .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(MetaSelfStyle.border, lineWidth: 1)
        }
    }

    private func saveOutfitSheet(view: WardrobeFittingEngine.ResolvedFitting) -> some View {
        NavigationStack {
            Form {
                Section("搭配信息") {
                    TextField("搭配名称", text: $outfitName)
                    TextField("说明（可选）", text: $outfitDesc, axis: .vertical)
                }.metaselfRowSurface()
                Section("包含单品") {
                    ForEach(view.selectedItems) { item in
                        LabeledContent(item.category.rawValue, value: item.name)
                    }
                }.metaselfRowSurface()
            }
            .metaselfSurface()
            .navigationTitle("收藏这套搭配")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { showingSaveSheet = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let tops = view.roles.compactMap { view.chosen[WardrobeFittingEngine.Slot(rawValue: $0.rawValue)!]?.id }
                        guard let bottom = view.chosen[.bottom]?.id, let shoes = view.chosen[.shoes]?.id, !tops.isEmpty else { return }
                        let record = WardrobeOutfitRecord(
                            name: outfitName.trimmingCharacters(in: .whitespaces).isEmpty ? "\(season.rawValue)季搭配" : outfitName,
                            season: season,
                            tops: tops,
                            bottom: bottom,
                            shoes: shoes,
                            description: outfitDesc.trimmingCharacters(in: .whitespaces)
                        )
                        store.saveOutfit(record)
                        showingSaveSheet = false
                        saveToast = "已收藏到「我的搭配」"
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Actions

    private func commitFitting(_ next: WardrobeFittingEngine.FittingState) {
        var nextBook = store.book
        nextBook.history[season] = next
        store.updateBook(nextBook)
    }

    private func select(slot: WardrobeFittingEngine.Slot, item: StudioGarment, view: WardrobeFittingEngine.ResolvedFitting) {
        var next = view.state
        var row = next.row(slot)
        row.id = item.id
        row.waiting = false
        next.setRow(slot, row)
        commitFitting(next)
    }

    private func step(slot: WardrobeFittingEngine.Slot, list: [StudioGarment], currentIdx: Int, delta: Int, view: WardrobeFittingEngine.ResolvedFitting) {
        guard !list.isEmpty else { return }
        let target = list[(currentIdx + delta + list.count) % list.count]
        select(slot: slot, item: target, view: view)
    }

    private func setFilter(slot: WardrobeFittingEngine.Slot, filter: String, view: WardrobeFittingEngine.ResolvedFitting) {
        var next = view.state
        var row = next.row(slot)
        row.filter = filter
        next.setRow(slot, row)
        commitFitting(next)
    }

    private func shuffleUnlocked(view: WardrobeFittingEngine.ResolvedFitting) {
        var next = view.state
        let slots: [WardrobeFittingEngine.Slot] = view.roles.map { WardrobeFittingEngine.Slot(rawValue: $0.rawValue)! } + [.bottom, .shoes]
        var used = Set<String>()
        for slot in slots where next.row(slot).locked {
            if !next.row(slot).id.isEmpty { used.insert(next.row(slot).id) }
        }
        for slot in slots where !next.row(slot).locked {
            let pool = WardrobeFittingEngine.options(from: garments, season: season, slot: slot)
                .filter { !used.contains($0.id) }
            if let pick = pool.randomElement() {
                var row = next.row(slot)
                row.id = pick.id
                row.waiting = false
                next.setRow(slot, row)
                used.insert(pick.id)
            }
        }
        commitFitting(next)
    }
}

struct WardrobeMiniThumb: View {
    @Environment(AppSession.self) private var session
    let item: WardrobeItem
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            MetaSelfStyle.background
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "tshirt")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.muted)
            }
        }
        .clipped()
        .task(id: item.id) {
            if let cached = WardrobeThumbnailCache.shared.image(for: item.id) {
                image = cached
                return
            }
            if let fileURL = try? await session.authorized({ try await $0.wardrobeImageFile(item, accessToken: $1) }),
               let data = try? Data(contentsOf: fileURL),
               let ui = UIImage(data: data),
               let cg = ui.cgImage {
                WardrobeThumbnailCache.shared.store(cg, for: item.id)
                image = cg
            }
        }
    }
}
