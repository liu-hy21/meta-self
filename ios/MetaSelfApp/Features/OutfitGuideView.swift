import MetaSelfCore
import SwiftUI

struct SavedOutfit: Codable, Identifiable, Equatable {
    let id: String
    let season: WardrobeSeason
    let itemIDs: [String: String] // WardrobeCategory.rawValue -> WardrobeItem.id
    let createdAt: Date
}

enum SavedOutfitStore {
    private static let key = "metaself.wardrobe.saved_outfits.v1"

    static func load() -> [SavedOutfit] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([SavedOutfit].self, from: data) else {
            return []
        }
        return decoded
    }

    static func save(_ outfits: [SavedOutfit]) {
        if let data = try? JSONEncoder().encode(outfits) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

struct OutfitGuideView: View {
    let items: [WardrobeItem]
    let onQuickAdd: (WardrobeCategory, WardrobeSeason) -> Void

    @State private var season: WardrobeSeason = .current
    @State private var selectedIndex: [WardrobeCategory: Int] = [:]
    @State private var lockedSlots: Set<WardrobeCategory> = []
    @State private var activeExtras: [WardrobeCategory] = []
    @State private var savedOutfits: [SavedOutfit] = SavedOutfitStore.load()
    @State private var showingSavedSheet = false
    @State private var toastMessage: String?

    private static let coreSlots: [WardrobeCategory] = [.top, .trousers, .shoes]
    private static let extraSlots: [WardrobeCategory] = [.outerwear, .hat, .accessories]

    private var visibleSlots: [WardrobeCategory] {
        Self.coreSlots + Self.extraSlots.filter { activeExtras.contains($0) }
    }

    private func slotItems(for category: WardrobeCategory) -> [WardrobeItem] {
        items.filter { $0.effectiveSeason == season && $0.category == category }
    }

    private func currentItem(for category: WardrobeCategory) -> WardrobeItem? {
        let list = slotItems(for: category)
        guard !list.isEmpty else { return nil }
        let idx = clampedIndex(for: category, count: list.count)
        return list[idx]
    }

    private func clampedIndex(for category: WardrobeCategory, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let raw = selectedIndex[category] ?? 0
        return ((raw % count) + count) % count
    }

    private var hasAnySelectedItem: Bool {
        visibleSlots.contains { currentItem(for: $0) != nil }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                TactileSlidingTabs(
                    options: WardrobeSeason.allCases,
                    selection: season,
                    title: { $0.title },
                    identifier: { "outfit-season-" + $0.rawValue }
                ) { next in
                    guard next != season else { return }
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                        season = next
                        selectedIndex = [:]
                    }
                }
                .accessibilityLabel("季节")

                // Three-column swipeable outfit stage
                VStack(spacing: 0) {
                    ForEach(Array(visibleSlots.enumerated()), id: \.element) { offset, slot in
                        if offset > 0 {
                            Rectangle()
                                .fill(MetaSelfStyle.border)
                                .frame(height: 0.75)
                                .padding(.horizontal, 14)
                        }
                        let list = slotItems(for: slot)
                        let idx = clampedIndex(for: slot, count: list.count)
                        OutfitCarouselRow(
                            slot: slot,
                            season: season,
                            items: list,
                            currentIndex: idx,
                            isLocked: lockedSlots.contains(slot),
                            stageHeight: stageHeight(for: slot),
                            onSelectIndex: { newIndex in
                                selectedIndex[slot] = newIndex
                            },
                            onToggleLock: {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                    if lockedSlots.contains(slot) {
                                        lockedSlots.remove(slot)
                                    } else {
                                        lockedSlots.insert(slot)
                                    }
                                }
                            },
                            onQuickAdd: { onQuickAdd(slot, season) }
                        )
                    }
                }
                .padding(.vertical, 6)
                .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.canvasRadius)

                extraSlotBar

                actionBar

                if let toastMessage {
                    Text(toastMessage)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .tactileRecessed(radius: 999)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 4)
            .padding(.bottom, 36)
        }
        .sheet(isPresented: $showingSavedSheet) {
            SavedOutfitsSheet(
                outfits: savedOutfits,
                allItems: items,
                onApply: { outfit in
                    applyOutfit(outfit)
                    showingSavedSheet = false
                },
                onDelete: { id in
                    savedOutfits.removeAll { $0.id == id }
                    SavedOutfitStore.save(savedOutfits)
                }
            )
        }
    }

    private func stageHeight(for slot: WardrobeCategory) -> CGFloat {
        switch slot {
        case .top, .trousers, .outerwear: 148
        case .shoes: 112
        case .hat, .accessories, .other: 108
        }
    }

    private var extraSlotBar: some View {
        HStack(spacing: 8) {
            ForEach(Self.extraSlots, id: \.self) { extra in
                let active = activeExtras.contains(extra)
                let count = slotItems(for: extra).count
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                        if active {
                            activeExtras.removeAll { $0 == extra }
                            lockedSlots.remove(extra)
                        } else {
                            activeExtras.append(extra)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: active ? "checkmark" : extraSymbol(for: extra))
                            .font(.caption.weight(.semibold))
                        Text(extra.title)
                            .font(.subheadline.weight(.medium))
                        if count > 0 {
                            Text("\(count)")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                    }
                    .foregroundStyle(active ? MetaSelfStyle.ink : MetaSelfStyle.secondary)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(
                        active ? MetaSelfStyle.selection : MetaSelfStyle.background,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(active ? MetaSelfStyle.accent.opacity(0.45) : MetaSelfStyle.border, lineWidth: 0.8)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("outfit-extra-" + extra.rawValue)
            }
        }
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            Button {
                saveCurrentOutfit()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                    Text("保存穿搭")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(hasAnySelectedItem ? MetaSelfStyle.background : MetaSelfStyle.secondary)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    hasAnySelectedItem ? MetaSelfStyle.accent : MetaSelfStyle.background,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
            }
            .buttonStyle(.plain)
            .disabled(!hasAnySelectedItem)
            .accessibilityIdentifier("outfit-save")

            Button {
                shuffleUnlocked()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "shuffle")
                        .font(.subheadline.weight(.semibold))
                    Text("随机")
                        .font(.subheadline.weight(.medium))
                }
                .foregroundStyle(MetaSelfStyle.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .tactileSurface(MetaSelfStyle.surface, radius: 14)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("outfit-shuffle")

            Button {
                showingSavedSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "bookmark")
                        .font(.subheadline.weight(.semibold))
                    Text("\(savedOutfits.count)")
                        .font(.subheadline.monospacedDigit().weight(.medium))
                }
                .foregroundStyle(MetaSelfStyle.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .tactileSurface(MetaSelfStyle.surface, radius: 14)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("已保存穿搭，共 \(savedOutfits.count) 套")
            .accessibilityIdentifier("outfit-saved-list")
        }
    }

    private func extraSymbol(for category: WardrobeCategory) -> String {
        switch category {
        case .outerwear: "plus"
        case .hat: "crown"
        case .accessories: "sparkles"
        default: "plus"
        }
    }

    private func shuffleUnlocked() {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.8)) {
            for slot in visibleSlots where !lockedSlots.contains(slot) {
                let list = slotItems(for: slot)
                guard list.count > 1 else { continue }
                let current = clampedIndex(for: slot, count: list.count)
                var next = Int.random(in: 0..<list.count)
                if next == current { next = (current + 1) % list.count }
                selectedIndex[slot] = next
            }
        }
    }

    private func saveCurrentOutfit() {
        var map: [String: String] = [:]
        for slot in visibleSlots {
            if let item = currentItem(for: slot) {
                map[slot.rawValue] = item.id
            }
        }
        guard !map.isEmpty else { return }
        let outfit = SavedOutfit(
            id: UUID().uuidString.lowercased(),
            season: season,
            itemIDs: map,
            createdAt: .now
        )
        savedOutfits.insert(outfit, at: 0)
        SavedOutfitStore.save(savedOutfits)
        showToast("已保存\(season.title)季穿搭")
    }

    private func applyOutfit(_ outfit: SavedOutfit) {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
            season = outfit.season
            var nextIndices: [WardrobeCategory: Int] = [:]
            var nextExtras: [WardrobeCategory] = []
            for (rawCat, itemID) in outfit.itemIDs {
                guard let cat = WardrobeCategory(rawValue: rawCat) else { continue }
                if Self.extraSlots.contains(cat) && !nextExtras.contains(cat) {
                    nextExtras.append(cat)
                }
                let list = items.filter { $0.effectiveSeason == outfit.season && $0.category == cat }
                if let idx = list.firstIndex(where: { $0.id == itemID }) {
                    nextIndices[cat] = idx
                }
            }
            activeExtras = nextExtras
            selectedIndex = nextIndices
            lockedSlots = []
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeInOut(duration: 0.2)) { toastMessage = text }
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.25)) {
                    if toastMessage == text { toastMessage = nil }
                }
            }
        }
    }
}

private struct OutfitCarouselRow: View {
    let slot: WardrobeCategory
    let season: WardrobeSeason
    let items: [WardrobeItem]
    let currentIndex: Int
    let isLocked: Bool
    let stageHeight: CGFloat
    let onSelectIndex: (Int) -> Void
    let onToggleLock: () -> Void
    let onQuickAdd: () -> Void

    @State private var dragOffset: CGFloat = 0

    private var slotDisplayTitle: String {
        switch slot {
        case .top: "上装"
        case .trousers: "下装"
        case .shoes: "鞋履"
        default: slot.title
        }
    }

    private var canStep: Bool { items.count >= 2 && !isLocked }

    private func wrappedIndex(_ delta: Int) -> Int {
        guard !items.isEmpty else { return 0 }
        return ((currentIndex + delta) % items.count + items.count) % items.count
    }

    var body: some View {
        VStack(spacing: 4) {
            // Header: title + counter on left, lock toggle on right
            HStack(spacing: 8) {
                Text(slotDisplayTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                Text(items.isEmpty ? "0/0" : "\(currentIndex + 1)/\(items.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(MetaSelfStyle.secondary)
                if !items.isEmpty, let name = items[currentIndex].name {
                    Text("· \(name)")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button(action: onToggleLock) {
                    Image(systemName: isLocked ? "lock.fill" : "lock.open")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isLocked ? MetaSelfStyle.amber : MetaSelfStyle.secondary)
                        .frame(width: 30, height: 30)
                        .background(
                            isLocked ? MetaSelfStyle.amber.opacity(0.14) : MetaSelfStyle.background,
                            in: Circle()
                        )
                        .overlay {
                            Circle()
                                .strokeBorder(isLocked ? MetaSelfStyle.amber.opacity(0.45) : MetaSelfStyle.border, lineWidth: 0.7)
                        }
                }
                .buttonStyle(.plain)
                .disabled(items.isEmpty)
                .opacity(items.isEmpty ? 0.35 : 1)
                .accessibilityLabel(isLocked ? "解锁\(slotDisplayTitle)" : "锁定\(slotDisplayTitle)")
                .accessibilityIdentifier("outfit-lock-" + slot.rawValue)
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)

            // 3-Column Peek Stage
            if items.isEmpty {
                emptyStage
            } else {
                carouselStage
            }
        }
        .padding(.bottom, 10)
    }

    private var emptyStage: some View {
        HStack(spacing: 12) {
            Image(systemName: "hanger")
                .font(.title3)
                .foregroundStyle(MetaSelfStyle.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("暂无\(season.title)季\(slotDisplayTitle)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.ink)
                Text("添加衣物后即可左右滑动搭配")
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }
            Spacer()
            Button("去添加", action: onQuickAdd)
                .font(.caption.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .tactileRecessed(radius: 10)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .frame(height: max(stageHeight - 28, 76))
        .background(MetaSelfStyle.background.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(MetaSelfStyle.border, style: StrokeStyle(lineWidth: 0.9, dash: [4, 4]))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    private var carouselStage: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let centerWidth = min(width * 0.48, stageHeight * 1.12)
            let sideWidth = centerWidth * 0.72
            let strideX = centerWidth * 0.86
            let progress = max(-1, min(1, dragOffset / max(strideX, 1)))

            ZStack {
                if items.count >= 2 {
                    let prevItem = items[wrappedIndex(-1)]
                    let nextItem = items[wrappedIndex(1)]

                    // Left peek item
                    slotCard(item: prevItem, width: sideWidth, height: stageHeight * 0.78)
                        .scaleEffect(0.88 + max(0, progress) * 0.14)
                        .opacity(0.42 + max(0, progress) * 0.58)
                        .offset(x: -strideX + dragOffset * 0.78)
                        .onTapGesture {
                            guard canStep else { return }
                            step(by: -1)
                        }

                    // Right peek item
                    slotCard(item: nextItem, width: sideWidth, height: stageHeight * 0.78)
                        .scaleEffect(0.88 + max(0, -progress) * 0.14)
                        .opacity(0.42 + max(0, -progress) * 0.58)
                        .offset(x: strideX + dragOffset * 0.78)
                        .onTapGesture {
                            guard canStep else { return }
                            step(by: 1)
                        }
                }

                // Center active item
                slotCard(item: items[currentIndex], width: centerWidth, height: stageHeight - 6, isCenter: true)
                    .scaleEffect(1.0 - abs(progress) * 0.12)
                    .opacity(1.0 - abs(progress) * 0.32)
                    .offset(x: dragOffset)
                    .zIndex(2)

                // Left & Right Chevron Buttons flanking the center item
                if items.count >= 2 {
                    HStack {
                        chevronButton(systemImage: "chevron.left", delta: -1)
                        Spacer()
                        chevronButton(systemImage: "chevron.right", delta: 1)
                    }
                    .padding(.horizontal, max(12, (width - centerWidth) / 2 - 36))
                    .zIndex(3)
                }
            }
            .frame(width: width, height: stageHeight)
            .clipped()
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 16)
                    .onChanged { value in
                        guard canStep else { return }
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        dragOffset = max(-strideX, min(strideX, value.translation.width))
                    }
                    .onEnded { value in
                        guard canStep else {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { dragOffset = 0 }
                            return
                        }
                        let dx = value.translation.width
                        let predicted = value.predictedEndTranslation.width
                        if dx < -36 || predicted < -72 {
                            step(by: 1)
                        } else if dx > 36 || predicted > 72 {
                            step(by: -1)
                        } else {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
                                dragOffset = 0
                            }
                        }
                    }
            )
        }
        .frame(height: stageHeight)
    }

    private func slotCard(item: WardrobeItem, width: CGFloat, height: CGFloat, isCenter: Bool = false) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isCenter ? MetaSelfStyle.background.opacity(0.68) : MetaSelfStyle.background.opacity(0.35))
            WardrobeItemPhotoView(item: item, maxPixels: isCenter ? 720 : 420)
                .padding(6)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            if isCenter {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isLocked ? MetaSelfStyle.amber.opacity(0.55) : MetaSelfStyle.border, lineWidth: isLocked ? 1.2 : 0.75)
            }
        }
    }

    private func chevronButton(systemImage: String, delta: Int) -> some View {
        Button {
            guard canStep else { return }
            step(by: delta)
        } label: {
            Image(systemName: systemImage)
                .font(.caption.weight(.bold))
                .foregroundStyle(canStep ? MetaSelfStyle.ink : MetaSelfStyle.secondary.opacity(0.35))
                .frame(width: 28, height: 28)
                .background(MetaSelfStyle.surface.opacity(0.92), in: Circle())
                .overlay {
                    Circle().strokeBorder(MetaSelfStyle.border, lineWidth: 0.7)
                }
        }
        .buttonStyle(.plain)
        .disabled(!canStep)
    }

    private func step(by delta: Int) {
        let next = wrappedIndex(delta)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            dragOffset = 0
            onSelectIndex(next)
        }
    }
}

private struct SavedOutfitsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let outfits: [SavedOutfit]
    let allItems: [WardrobeItem]
    let onApply: (SavedOutfit) -> Void
    let onDelete: (String) -> Void

    private var itemsByID: [String: WardrobeItem] {
        Dictionary(uniqueKeysWithValues: allItems.map { ($0.id, $0) })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if outfits.isEmpty {
                    TactileCard(radius: HomeStyle.canvasRadius) {
                        ContentUnavailableView("还没有保存的穿搭", systemImage: "bookmark",
                                               description: Text("在搭配页滑动组合满意的穿搭后，点击「保存穿搭」即可收藏。"))
                            .frame(maxWidth: .infinity)
                    }
                    .padding(HomeStyle.gutter)
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(outfits) { outfit in
                            outfitCard(outfit)
                        }
                    }
                    .padding(HomeStyle.gutter)
                }
            }
            .metaselfSurface()
            .navigationTitle("已保存穿搭")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func outfitCard(_ outfit: SavedOutfit) -> some View {
        let orderedCategories: [WardrobeCategory] = [.outerwear, .top, .trousers, .shoes, .hat, .accessories]
        let pieces = orderedCategories.compactMap { cat -> WardrobeItem? in
            guard let id = outfit.itemIDs[cat.rawValue] else { return nil }
            return itemsByID[id]
        }

        return TactileCard(radius: HomeStyle.canvasRadius, padding: 14, spacing: 10) {
            HStack {
                Text("\(outfit.season.title)季穿搭")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                Spacer()
                Text(outfit.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(pieces) { piece in
                        VStack(spacing: 4) {
                            WardrobeItemPhotoView(item: piece, maxPixels: 320)
                                .frame(width: 64, height: 64)
                                .background(MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 10))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            Text(piece.category.title)
                                .font(.caption2)
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)

            HStack(spacing: 10) {
                Button("套用到搭配页") {
                    onApply(outfit)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .tactileRecessed(radius: 10)

                Spacer()

                Button(role: .destructive) {
                    onDelete(outfit.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.hardwareRed)
                        .frame(width: 32, height: 32)
                        .tactileRecessed(radius: 10)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
