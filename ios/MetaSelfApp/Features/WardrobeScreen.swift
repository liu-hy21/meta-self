import MetaSelfCore
import SwiftUI

@MainActor
final class WardrobeThumbnailCache {
    static let shared = WardrobeThumbnailCache()
    private var images: [String: CGImage] = [:]

    func image(for id: String) -> CGImage? { images[id] }

    func store(_ image: CGImage, for id: String) {
        if images.count > 160 { images.removeAll(keepingCapacity: true) }
        images[id] = image
    }
}

struct WardrobeScreen: View {
    @Environment(AppSession.self) private var session
    @State private var tab = Tab.closet
    @State private var items: [WardrobeItem] = []
    @State private var loading = true
    @State private var error: String?
    @State private var adding = false
    @State private var showingCatalog = false
    @State private var importCategory: WardrobeCategory = .top
    @State private var importSeason: WardrobeSeason = .current
    @State private var pendingImportStudioSeason: StudioSeason?

    private let store = WardrobeStudioStore.shared

    private enum Tab: String, CaseIterable {
        case closet, outfits, guide
        var title: String {
            switch self {
            case .closet: "我的衣橱"
            case .outfits: "我的搭配"
            case .guide: "穿搭经验"
            }
        }
    }

    private struct LoadKey: Equatable {
        let sessionID: UUID?
        let revision: Int
    }

    private var garments: [StudioGarment] {
        store.garments(from: items)
    }

    private var unassignedCount: Int {
        garments.filter { $0.effectiveSeasons.isEmpty }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            TactileSlidingTabs(
                options: Tab.allCases,
                selection: tab,
                title: { $0.title },
                identifier: { "wardrobe-tab-" + $0.rawValue }
            ) { tab = $0 }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 10)

            if let error, items.isEmpty && !loading {
                TactileStatusBanner(errorText: error, canRetry: true, onRetry: { Task { await load() } })
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }

            switch tab {
            case .closet:
                WardrobeFittingView(garments: garments, store: store) { quickCategory, quickSeason in
                    importCategory = quickCategory.toWardrobeCategory
                    importSeason = quickSeason.toWardrobeSeason
                    pendingImportStudioSeason = quickSeason
                    adding = true
                }
            case .outfits:
                WardrobeOutfitsView(garments: garments, store: store) { outfit in
                    var nextBook = store.book
                    nextBook.season = outfit.season
                    nextBook.history[outfit.season] = WardrobeFittingEngine.recreate(outfit: outfit)
                    store.updateBook(nextBook)
                    tab = .closet
                }
            case .guide:
                WardrobeStyleNotesView(store: store)
            }
        }
        .metaselfSurface()
        .navigationTitle("衣橱")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingCatalog = true
                } label: {
                    Image(systemName: unassignedCount > 0 ? "square.grid.2x2.fill" : "square.grid.2x2")
                        .foregroundStyle(unassignedCount > 0 ? MetaSelfStyle.amber : MetaSelfStyle.ink)
                }
                .accessibilityLabel("全部单品与待补季节")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("添加衣物", systemImage: "plus") {
                    importCategory = .top
                    importSeason = store.book.season.toWardrobeSeason
                    pendingImportStudioSeason = store.book.season
                    adding = true
                }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("wardrobe-add")
            }
        }
        .sheet(isPresented: $showingCatalog) {
            WardrobeCatalogSheet(garments: garments, store: store) {
                showingCatalog = false
                adding = true
            }
        }
        .sheet(isPresented: $adding) {
            WardrobeImportSheet(category: importCategory, season: importSeason) { selectedCategory, selectedSeason, name, photos in
                let saved = try await session.authorized { api, _ in
                    try await api.addWardrobeItems(category: selectedCategory, season: selectedSeason, name: name, photos: photos)
                }
                let exactSeasonText = pendingImportStudioSeason?.rawValue ?? StudioSeason.format(StudioSeason.from(selectedSeason))
                for item in saved {
                    var attrs = store.attributes(for: item.id)
                    attrs.seasonText = exactSeasonText
                    if selectedCategory == .outerwear {
                        attrs.categoryOverride = .top
                        attrs.subcategory = "外套"
                    }
                    store.saveAttributes(attrs, for: item.id)
                }
                let ids = Set(saved.map(\.id))
                items = saved + items.filter { !ids.contains($0.id) }
                pendingImportStudioSeason = nil
                error = nil
            }
        }
        .task(id: LoadKey(sessionID: session.sessionID, revision: session.dataRevision)) { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            items = try await session.authorized { api, token in
                try await api.wardrobeItems(accessToken: token)
            }
            error = nil
        } catch {
            if items.isEmpty { self.error = appErrorMessage(error) }
        }
    }
}

private struct WardrobeCatalogSheet: View {
    @Environment(\.dismiss) private var dismiss
    let garments: [StudioGarment]
    let store: WardrobeStudioStore
    let onAdd: () -> Void

    enum Filter: String, CaseIterable, Identifiable {
        case all = "全部"
        case unassigned = "待补季节"
        case top = "上装"
        case bottom = "裤装"
        case shoes = "鞋履"
        case wishlist = "待购买"
        var id: String { rawValue }
    }

    @State private var filter: Filter = .all
    @State private var editing: StudioGarment?

    private var filtered: [StudioGarment] {
        garments.filter { g in
            switch filter {
            case .all: true
            case .unassigned: g.effectiveSeasons.isEmpty
            case .top: g.category == .top
            case .bottom: g.category == .bottom
            case .shoes: g.category == .shoes
            case .wishlist: g.status == .wishlist
            }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Filter.allCases) { f in
                            let selected = filter == f
                            Button { filter = f } label: {
                                Text(f.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .foregroundStyle(selected ? MetaSelfStyle.onAccent : MetaSelfStyle.ink)
                                    .background(selected ? MetaSelfStyle.accent : MetaSelfStyle.surface, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(filtered) { g in
                            Button { editing = g } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    WardrobeMiniThumb(item: g.base)
                                        .aspectRatio(1, contentMode: .fit)
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    HStack(spacing: 5) {
                                        if let hex = g.swatchHex {
                                            Circle()
                                                .fill(WardrobeColorHarmony.swiftUIColor(hex: hex))
                                                .frame(width: 9, height: 9)
                                        }
                                        Text(g.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(MetaSelfStyle.ink)
                                            .lineLimit(1)
                                    }
                                    Text(g.effectiveSeasons.isEmpty ? "待补季节" : g.effectiveSeasons.map(\.rawValue).joined(separator: "·"))
                                        .font(.caption2)
                                        .foregroundStyle(g.effectiveSeasons.isEmpty ? MetaSelfStyle.amber : MetaSelfStyle.secondary)
                                }
                                .padding(10)
                                .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
            .metaselfSurface()
            .navigationTitle("全部单品（\(garments.count)）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("录入", systemImage: "plus") { onAdd() } }
            }
            .sheet(item: $editing) { item in
                WardrobeItemEditorSheet(garment: item, store: store)
            }
        }
    }
}
