import MetaSelfCore
import SwiftUI

@MainActor
struct PlaySavedPlacesScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dynamicTypeSize) private var dynamicType
    @FocusState private var searching: Bool
    enum TopTab: String, CaseIterable, Identifiable {
        case dining
        case outing
        case events

        var id: String { rawValue }

        var title: String {
            switch self {
            case .dining: "好吃的店"
            case .outing: "好玩的地方"
            case .events: "活动"
            }
        }

        var symbol: String {
            switch self {
            case .dining: "fork.knife"
            case .outing: "mappin.and.ellipse"
            case .events: "calendar"
            }
        }

        var accent: Color {
            switch self {
            case .dining: MetaSelfStyle.amber
            case .outing: MetaSelfStyle.mint
            case .events: MetaSelfStyle.coral
            }
        }
    }

    @State private var topTab: TopTab
    @State private var category: PlayPlaceCategory

    init(initialTopTab: TopTab = .dining) {
        _topTab = State(initialValue: initialTopTab)
        _category = State(initialValue: initialTopTab == .outing ? .outing : .dining)
    }
    @State private var eventsRefreshRevision = 0
    @State private var outingRange = PlayOutingRange.nearby
    @State private var collections: [PlayPlaceCategory: [PlaySavedPlace]] = [:]
    @State private var loadErrors: [PlayPlaceCategory: String] = [:]
    @State private var search = ""
    @State private var adding: PlayPlaceCategory?
    @State private var revision = 0

    private struct LoadKey: Equatable {
        let category: PlayPlaceCategory
        let dataRevision: Int
    }

    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var visible: [PlaySavedPlace] {
        let records = collections[category] ?? []
        let matched = query.isEmpty ? records : records.filter { record in
            [record.name, record.recommendation, record.location].compactMap { $0 }
                .contains { $0.localizedStandardContains(query) }
        }
        guard category == .outing else { return matched }
        let classified = matched.filter { $0.travelRange == outingRange }
        if outingRange == .away { return classified }
        return classified + matched.filter { $0.travelRange == nil }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                categoryPicker
                if topTab == .events {
                    PlayEventsView(refreshRevision: eventsRefreshRevision)
                } else {
                    if category == .outing { outingRangePicker }
                    collectionActions
                    if let error = loadErrors[category] {
                        TactileStatusBanner(
                            errorText: error,
                            canRetry: true,
                            onRetry: { Task { await load(category) } }
                        )
                    }
                    collection
                        .metaselfAnimation(value: collections[category] == nil)                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .metaselfSurface()
        .navigationTitle("好吃加好玩")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $adding) { group in
            PlaySavedPlaceEditor(category: group, place: nil, initialRange: group == .outing ? outingRange : nil) { draft in
                _ = try await save(group, draft: draft, id: nil)
                if let range = draft.travelRange { outingRange = range }
                search = ""
            }
        }
        .task(id: LoadKey(category: category, dataRevision: session.dataRevision)) { await load(category) }
        .refreshable {
            await session.synchronize()
            if topTab == .events {
                eventsRefreshRevision += 1
            } else {
                await load(category)
            }
        }
    }

    private var outingRangePicker: some View {
        TactileSlidingTabs(
            options: PlayOutingRange.allCases,
            selection: outingRange,
            title: { $0.title },
            dotColor: { $0 == .nearby ? MetaSelfStyle.mint : MetaSelfStyle.violet },
            containerIdentifier: "play-outing-range-filter",
            compact: true
        ) { next in
            outingRange = next
            searching = false
        }
    }

    /// Recessed hardware sliding pill tab switcher replacing the legacy image-cover tabs.
    private var categoryPicker: some View {
        TactileSlidingTabs(
            options: TopTab.allCases,
            selection: topTab,
            title: \.title,
            symbol: \.symbol,
            dotColor: \.accent,
            identifier: { tab in
                switch tab {
                case .dining: "play-place-category-dining"
                case .outing: "play-place-category-outing"
                case .events: "play-place-category-events"
                }
            }
        ) { next in
            searching = false
            search = ""
            topTab = next
            switch next {
            case .dining: category = .dining
            case .outing: category = .outing
            case .events: break
            }
        }
    }

    private var collectionActions: some View {
        let layout = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .accessibilityHidden(true)
                TextField(
                    "搜索收藏", text: $search,
                    prompt: Text("搜索收藏").foregroundStyle(MetaSelfStyle.secondary)
                )
                .foregroundStyle(MetaSelfStyle.ink)
                .focused($searching)
                .submitLabel(.search)
                .accessibilityIdentifier("play-place-search")
                if !search.isEmpty {
                    Button("清空搜索", systemImage: "xmark.circle.fill") { search = "" }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .buttonStyle(.plain)
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, search.isEmpty ? 14 : 2)
            .frame(minHeight: 46)
            .tactileRecessed(radius: 16)

            Button {
                searching = false
                adding = category
            } label: {
                Label(category.addTitle, systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 46)
                    .tactileSurface(
                        MetaSelfStyle.surfaceElevated,
                        radius: 16,
                        ambientGlow: category.accentColor,
                        glowRadius: 72,
                        isElevated: true
                    )
            }
            .buttonStyle(MetaSelfHomePressStyle())
            .accessibilityIdentifier("play-place-add")
        }
    }

    @ViewBuilder private var collection: some View {
        let places = visible
        if !places.isEmpty {
            let firstUnclassifiedID = category == .outing ? places.first { $0.travelRange == nil }?.id : nil
            LazyVStack(spacing: 10) {
                ForEach(places) { place in
                    if place.id == firstUnclassifiedID {
                        Text("待分类")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 4)
                            .padding(.leading, 4)
                            .accessibilityAddTraits(.isHeader)
                    }
                    placeLink(place, in: category)
                }
            }
            .metaselfReveal()
        } else if !query.isEmpty {
            ContentUnavailableView.search(text: query)
                .metaselfReveal()
        } else if collections[category] == nil && loadErrors[category] == nil {
            ProgressView("正在载入收藏")
                .frame(maxWidth: .infinity, minHeight: 170)
                .metaselfReveal()
        } else {
            TactileCard(
                radius: HomeStyle.canvasRadius,
                padding: 28,
                spacing: 10,
                ambientGlow: category.accentColor,
                showDotGrid: true
            ) {
                VStack(spacing: 10) {
                    HomeGlowIcon(
                        symbol: category == .dining ? "fork.knife" : "mappin.and.ellipse",
                        tint: category.accentColor,
                        size: 22
                    )
                    Text(category == .outing ? outingRange.emptyTitle : category.emptyTitle)
                        .font(.headline.weight(.medium))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, minHeight: 112)
            }
        }
    }

    private func placeLink(_ place: PlaySavedPlace, in group: PlayPlaceCategory) -> some View {
        NavigationLink {
            PlaySavedPlaceDetail(category: group, place: place) { draft in
                let saved = try await save(group, draft: draft, id: place.id)
                if let range = saved.travelRange, range != place.travelRange { outingRange = range }
                return saved
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(group.accentColor)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(place.name)
                            .font(.headline)
                            .foregroundStyle(MetaSelfStyle.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let recommendation = place.recommendation {
                        Text(recommendation)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(group.accentColor)
                            .lineLimit(2)
                    }
                    if let location = place.location {
                        Label(location, systemImage: "mappin")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                TactileChevronBadge()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(minHeight: 60)
            .tactileSurface(
                MetaSelfStyle.surface,
                radius: HomeStyle.rowRadius,
                ambientGlow: group.accentColor,
                glowCenter: .topLeading,
                glowRadius: 96
            )
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityIdentifier("play-place-item-" + place.id)
    }

    private func load(_ group: PlayPlaceCategory) async {
        let started = revision
        do {
            let records = try await session.authorized { api, token in
                try await api.playSavedPlaces(group, accessToken: token)
            }
            guard !Task.isCancelled, started == revision else { return }
            collections[group] = records
            loadErrors[group] = nil
        } catch {
            guard !Task.isCancelled, started == revision else { return }
            switch error {
            case APIError.httpStatus(404), APIError.server(404, _, _, _), APIError.server(500, _, _, _):
                loadErrors[group] = "暂时无法从服务器读取，可以先收藏到本机。"
            default:
                loadErrors[group] = appErrorMessage(error)
            }
        }
    }

    private func save(_ group: PlayPlaceCategory, draft: PlaySavedPlaceDraft, id: String?) async throws -> PlaySavedPlace {
        let saved = try await session.authorized { api, token in
            try await api.savePlayPlace(group, id: id, draft: draft, accessToken: token)
        }
        revision += 1
        var records = collections[group] ?? []
        if let index = records.firstIndex(where: { $0.id == saved.id }) {
            records[index] = saved
        } else {
            records.insert(saved, at: 0)
        }
        collections[group] = records
        loadErrors[group] = nil
        return saved
    }
}

private struct PlaySavedPlaceDetail: View {
    let category: PlayPlaceCategory
    @State private var place: PlaySavedPlace
    @State private var editing = false
    private let save: (PlaySavedPlaceDraft) async throws -> PlaySavedPlace

    init(category: PlayPlaceCategory, place: PlaySavedPlace, save: @escaping (PlaySavedPlaceDraft) async throws -> PlaySavedPlace) {
        self.category = category
        _place = State(initialValue: place)
        self.save = save
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TactileCard(
                    radius: HomeStyle.canvasRadius,
                    padding: 20,
                    spacing: 12,
                    ambientGlow: category.accentColor,
                    isElevated: true,
                    showDotGrid: true
                ) {
                    HomeGlowIcon(
                        symbol: category == .dining ? "fork.knife" : "mappin.and.ellipse",
                        tint: category.accentColor,
                        size: 20
                    )
                    Text(place.name)
                        .font(.title.bold())
                        .foregroundStyle(MetaSelfStyle.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("play-place-detail-name")
                    if category == .outing {
                        Text(place.travelRange?.title ?? "待分类")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(category.accentColor)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .tactileRecessed(radius: 10)
                            .accessibilityIdentifier("play-outing-detail-range")
                    }
                }

                if let recommendation = place.recommendation {
                    detailCard(category.recommendationTitle, symbol: "sparkles", text: recommendation)
                }
                if let location = place.location {
                    detailCard("地址", symbol: "mappin.and.ellipse", text: location, mapURL: mapURL(location))
                }
                if let note = place.note {
                    detailCard("到访笔记", symbol: "text.alignleft", text: note)
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .metaselfSurface()
        .navigationTitle(category.detailTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") { editing = true }
                    .accessibilityIdentifier("play-place-edit")
            }
        }
        .sheet(isPresented: $editing) {
            PlaySavedPlaceEditor(category: category, place: place) { draft in
                place = try await save(draft)
            }
        }
    }

    private func mapURL(_ location: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "maps.apple.com"
        components.path = "/"
        components.queryItems = [URLQueryItem(name: "q", value: location)]
        return components.url
    }

    private func detailCard(_ title: String, symbol: String, text: String, mapURL: URL? = nil) -> some View {
        TactileCard(ambientGlow: category.accentColor) {
            TactileSectionHeader(title: title, symbol: symbol, tint: category.accentColor) { EmptyView() }
            Text(text)
                .font(.body)
                .foregroundStyle(MetaSelfStyle.ink)
                .lineSpacing(5)
                .textSelection(.enabled)
            if let mapURL {
                Link(destination: mapURL) {
                    Label("在地图中查看", systemImage: "arrow.up.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .tactileSurface(MetaSelfStyle.surfaceElevated, radius: 23, isElevated: true)
                }
                .accessibilityIdentifier("play-place-open-map")
            }
        }
    }
}

extension PlayPlaceCategory {
    var collectionTitle: String { self == .dining ? "好吃的店" : "好玩的地方" }
    var addTitle: String { self == .dining ? "新增店铺" : "新增地点" }
    var detailTitle: String { self == .dining ? "店铺详情" : "地点详情" }
    var editTitle: String { self == .dining ? "编辑店铺" : "编辑地点" }
    var emptyTitle: String { self == .dining ? "还没有收藏的店铺" : "还没有收藏的地点" }
    var recommendationTitle: String { self == .dining ? "推荐菜" : "推荐玩法" }
    var nameTitle: String { self == .dining ? "店名" : "地点名称" }
    var accentColor: Color { self == .dining ? MetaSelfStyle.amber : MetaSelfStyle.mint }
}

extension PlayOutingRange {
    var title: String { self == .nearby ? "重庆周边" : "出远门" }
    var emptyTitle: String { self == .nearby ? "还没有收藏重庆周边的地点" : "还没有收藏出远门的地点" }
}
