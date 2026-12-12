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
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var tab = Tab.items
    @State private var category: WardrobeCategory?
    @State private var seasonFilter: WardrobeSeason?
    @State private var items: [WardrobeItem] = []
    @State private var loading = true
    @State private var error: String?
    @State private var adding = false
    @State private var importCategory: WardrobeCategory = .top
    @State private var importSeason: WardrobeSeason = .current

    private enum Tab: String, CaseIterable {
        case items, guide
        var title: String { self == .items ? "全部衣物" : "搭配" }
    }

    private struct LoadKey: Equatable {
        let sessionID: UUID?
        let revision: Int
    }

    private var visibleItems: [WardrobeItem] {
        items.filter { item in
            let matchesCategory = category == nil || item.category == category
            let matchesSeason = seasonFilter == nil || item.effectiveSeason == seasonFilter
            return matchesCategory && matchesSeason
        }
    }

    private var wardrobePending: [OfflineOperation] {
        session.offlineStatus?.pending.filter { WardrobeItem.isUploadPath($0.path) } ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            TactileSlidingTabs(
                options: Tab.allCases, selection: tab, title: { $0.title },
                identifier: { "wardrobe-tab-" + $0.rawValue }
            ) { tab = $0 }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 10)
            if tab == .items {
                collection
            } else {
                OutfitGuideView(items: items) { quickCategory, quickSeason in
                    importCategory = quickCategory
                    importSeason = quickSeason
                    adding = true
                }
            }
        }
        .metaselfSurface()
        .navigationTitle("衣橱")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("添加衣物", systemImage: "plus") {
                    importCategory = category ?? .top
                    importSeason = seasonFilter ?? .current
                    adding = true
                }
                .labelStyle(.iconOnly)
                .accessibilityIdentifier("wardrobe-add")
            }
        }
        .sheet(isPresented: $adding) {
            WardrobeImportSheet(category: importCategory, season: importSeason) { selectedCategory, selectedSeason, name, photos in
                let saved = try await session.authorized { api, _ in
                    try await api.addWardrobeItems(category: selectedCategory, season: selectedSeason, name: name, photos: photos)
                }
                let ids = Set(saved.map(\.id))
                items = saved + items.filter { !ids.contains($0.id) }
                if category != nil { category = selectedCategory }
                if seasonFilter != nil { seasonFilter = selectedSeason }
                error = nil
            }
        }
        .task(id: LoadKey(sessionID: session.sessionID, revision: session.dataRevision)) { await load() }
    }

    private var collection: some View {
        let visible = visibleItems
        return ScrollView {
            VStack(alignment: .leading, spacing: HomeStyle.gap) {
                filterBar(count: visible.count)
                if let error {
                    TactileStatusBanner(errorText: error, canRetry: true, onRetry: { Task { await load() } })
                }
                if !wardrobePending.isEmpty {
                    Label(wardrobePending.contains { $0.problem != nil } ? "已保存在本机 · 同步待处理" : "已保存在本机 · 等待同步",
                          systemImage: "arrow.trianglehead.clockwise")
                        .font(.footnote)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
                if loading {
                    ProgressView("正在打开衣橱")
                        .frame(maxWidth: .infinity, minHeight: 130)
                } else if !visible.isEmpty {
                    let columns = Array(repeating: GridItem(.flexible(), spacing: HomeStyle.gap, alignment: .top),
                                        count: typeSize.isAccessibilitySize ? 1 : 2)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: HomeStyle.gap) {
                        ForEach(visible) { item in
                            itemLink(item, in: visible)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .refreshable {
            if session.isNetworkAvailable { await session.synchronize() }
            await load()
        }
    }

    private func filterBar(count: Int) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Menu {
                Picker("衣物分类", selection: $category) {
                    Text("全部分类").tag(nil as WardrobeCategory?)
                    ForEach(WardrobeCategory.allCases, id: \.self) { option in
                        Text(option.title).tag(Optional(option))
                    }
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: 6) {
                    Text(category?.title ?? "全部分类").font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(MetaSelfStyle.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .tactileRecessed(radius: 12)
            }
            .accessibilityLabel("筛选衣物，" + (category?.title ?? "全部分类"))
            .accessibilityIdentifier("wardrobe-filter")

            Menu {
                Picker("适用季节", selection: $seasonFilter) {
                    Text("全部季节").tag(nil as WardrobeSeason?)
                    ForEach(WardrobeSeason.allCases, id: \.self) { option in
                        Text(option.title).tag(Optional(option))
                    }
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: 6) {
                    Text(seasonFilter?.title ?? "全部季节").font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .foregroundStyle(MetaSelfStyle.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .tactileRecessed(radius: 12)
            }
            .accessibilityLabel("筛选季节，" + (seasonFilter?.title ?? "全部季节"))
            .accessibilityIdentifier("wardrobe-season-filter")

            Text("\(count) 件")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(MetaSelfStyle.secondary)
                .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .trailing)
        }
    }

    private var emptyCollection: some View {
        TactileCard(radius: HomeStyle.canvasRadius) {
            ContentUnavailableView {
                Label(emptyTitle, systemImage: "hanger")
            } actions: {
                Button("从相册添加") {
                    importCategory = category ?? .top
                    importSeason = seasonFilter ?? .current
                    adding = true
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var emptyTitle: String {
        switch (seasonFilter, category) {
        case let (season?, cat?): "还没有\(season.title)季\(cat.title)"
        case let (season?, nil): "还没有\(season.title)季衣物"
        case let (nil, cat?): "还没有\(cat.title)"
        case (nil, nil): "衣橱还是空的"
        }
    }

    private func itemLink(_ item: WardrobeItem, in visible: [WardrobeItem]) -> some View {
        NavigationLink {
            PhotoPager(photos: visible, initial: item, title: \.title) { photo in
                PhotoViewer(title: photo.title, imageIdentifier: "wardrobe-photo-viewer") {
                    let file = try await session.authorized { api, token in
                        try await api.wardrobeImageFile(photo, accessToken: token)
                    }
                    return .file(file)
                }
            }
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(PhotoViewer.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
        } label: {
            WardrobeTile(item: item)
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .contextMenu {
            Section("修改季节") {
                ForEach(WardrobeSeason.allCases, id: \.self) { season in
                    Button {
                        Task { await updateSeason(item, to: season) }
                    } label: {
                        if item.effectiveSeason == season {
                            Label(season.title, systemImage: "checkmark")
                        } else {
                            Text(season.title)
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("wardrobe-item-" + item.id)
    }

    private func updateSeason(_ item: WardrobeItem, to season: WardrobeSeason) async {
        guard item.effectiveSeason != season else { return }
        if let updated = try? await session.authorized({ api, _ in
            try await api.updateWardrobeItemSeason(id: item.id, season: season)
        }) {
            items = updated
        }
    }

    private func load() async {
        defer { if !Task.isCancelled { loading = false } }
        do {
            let loaded = try await session.authorized { api, token in try await api.wardrobeItems(accessToken: token) }
            try Task.checkCancellation()
            items = loaded
            error = nil
        } catch {
            if !Task.isCancelled { self.error = "暂时无法打开本机衣橱" }
        }
    }
}

struct WardrobeItemPhotoView: View {
    @Environment(AppSession.self) private var session
    @State private var photo: CGImage?
    let item: WardrobeItem
    var maxPixels: Int = 640

    var body: some View {
        Group {
            if let image = photo ?? WardrobeThumbnailCache.shared.image(for: item.id) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "photo")
                    .font(.title3)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }
        }
        .task(id: "\(item.id)-\(session.isNetworkAvailable)") {
            if let cached = WardrobeThumbnailCache.shared.image(for: item.id) {
                photo = cached
                return
            }
            guard let file = try? await session.authorized({ api, token in
                try await api.wardrobeImageFile(item, accessToken: token)
            }) else { return }
            if let image = await PhotoSource.file(file).thumbnail(maxPixels: maxPixels), !Task.isCancelled {
                WardrobeThumbnailCache.shared.store(image, for: item.id)
                photo = image
            }
        }
    }
}

private struct WardrobeTile: View {
    let item: WardrobeItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle()
                .fill(MetaSelfStyle.background)
                .aspectRatio(1.04, contentMode: .fit)
                .overlay {
                    WardrobeItemPhotoView(item: item)
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if item.name != nil {
                        Text(item.category.title)
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    Text(item.effectiveSeason.title)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(MetaSelfStyle.background, in: Capsule())
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tactileSurface(radius: HomeStyle.rowRadius)
    }
}
