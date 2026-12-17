import ImageIO
import MetaSelfCore
import SwiftUI

struct TodayScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var twoLineHeight: CGFloat = 46
    @AppStorage("metaself.offlineMode") private var offline = false
    @State private var forecast: TodayForecast
    private let scope: String
    @State private var selectedTab: TodayEngineTab = .algorithm
    @State private var remotePulses: [TodayPulseCard] = []
    @State private var loadingPulses = false
    @State private var dismissedPulseIDs: Set<String> = TodayDismissStore.load()
    @State private var refreshToken = 0
    @State private var showingLocation = false
    @State private var suggestions: [TodayOutfit] = []
    @State private var choice: TodayChoice?
    @State private var page = 0
    @State private var emptyMessage: String?
    @State private var failed = false
    @State private var retry = 0

    init(scope: String) {
        self.scope = scope
        _forecast = State(initialValue: TodayForecast(scope: scope))
    }

    private var online: Bool { !offline && session.isNetworkAvailable }
    private var visible: Bool { session.isCardVisible(.wardrobe) }
    private var activePulses: [TodayPulseCard] {
        remotePulses.filter { pulse in
            guard !dismissedPulseIDs.contains(pulse.id) else { return false }
            let target = pulse.targetCard.flatMap(PrivacyCard.init(rawValue:)) ?? .work
            return session.isCardVisible(target)
        }
    }

    private struct LoadKey: Equatable {
        let day: TodayDay
        let weather: TodayWeather?
        let revision: Int
        let retry: Int
        let visible: Bool
    }

    private struct PulseLoadKey: Equatable {
        let revision: Int
        let refreshToken: Int
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 12) {
                    header
                    engineTabPicker
                    if selectedTab == .algorithm {
                        if visible {
                            if suggestions.indices.contains(page) {
                                result(height: geometry.size.height)
                            } else if let emptyMessage {
                                empty(emptyMessage)
                            } else {
                                ProgressView("正在搭配")
                                    .frame(minHeight: 180)
                            }
                        }
                        TodayAlgorithmSection(scope: scope, refreshToken: refreshToken)
                    } else {
                        TodayDotsSection(
                            scope: scope,
                            pulses: activePulses,
                            loading: loadingPulses,
                            onRefresh: { refreshToken += 1 },
                            onFeedback: { id, status in
                                handlePulseFeedback(id: id, status: status)
                            }
                        )
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                if visible { forecast.refresh(online: online, explicit: true) }
                refreshToken += 1
                await loadPulses()
            }
        }
        .foregroundStyle(MetaSelfStyle.ink)
        .background(MetaSelfStyle.background)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingLocation) {
            TodayPlaceSheet(online: online, hasPlace: forecast.place != nil, clear: forecast.useSeasonOnly) { place in
                if let place { forecast.select(place, online: online) }
                else { forecast.refresh(online: online, explicit: true) }
            }
            .presentationDetents([.medium, .large])
        }
        .task(id: visible && online) {
            guard visible else {
                showingLocation = false
                forecast.stop()
                return
            }
            forecast.refresh(online: online)
        }
        .onChange(of: phase) { _, phase in
            if phase == .active && visible { forecast.refresh(online: online) }
            if phase == .background { forecast.stop() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            dismissedPulseIDs = TodayDismissStore.load()
            refreshToken += 1
            if visible && phase == .active { forecast.refresh(online: online) }
        }
        .onAppear {
            dismissedPulseIDs = TodayDismissStore.load()
        }
        .onDisappear { forecast.stop() }
        .task(id: LoadKey(day: forecast.day, weather: forecast.value?.weather, revision: session.dataRevision,
                          retry: retry, visible: visible)) {
            guard visible else { suggestions = []; choice = nil; return }
            await load()
        }
        .task(id: PulseLoadKey(revision: session.dataRevision, refreshToken: refreshToken)) {
            await loadPulses()
        }
    }

    private var engineTabPicker: some View {
        let pulseCount = min(3, activePulses.count)
        return TactileSlidingTabs(
            options: TodayEngineTab.allCases,
            selection: selectedTab,
            title: { tab in
                if tab == .dots && pulseCount > 0 {
                    return "\(tab.title) · \(pulseCount)"
                }
                return tab.title
            },
            symbol: { $0.symbol },
            dotColor: { $0.dotColor },
            identifier: { "today-tab-\($0.rawValue)" },
            containerIdentifier: "today-engine-tabs",
            compact: true,
            onSelect: { selectedTab = $0 }
        )
        .padding(.horizontal, HomeStyle.gutter)
    }

    private func loadPulses() async {
        loadingPulses = true
        defer { loadingPulses = false }
        let fetched = (try? await session.authorized { api, token in
            try await api.todayPulses(accessToken: token)
        }) ?? []
        guard !Task.isCancelled else { return }
        remotePulses = fetched
    }

    private func handlePulseFeedback(id: String, status: String) {
        dismissedPulseIDs.insert(id)
        TodayDismissStore.save(dismissedPulseIDs)
        remotePulses.removeAll { $0.id == id }
        Task {
            _ = try? await session.authorized { api, token in
                try await api.sendTodayPulseFeedback(id: id, status: status, accessToken: token)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Date.now, format: .dateTime.month().day().weekday(.wide))
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .environment(\.timeZone, forecast.day.zone)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Button { showingLocation = true } label: {
                HStack(spacing: 6) {
                    if let value = forecast.value {
                        Image(systemName: value.weather.rain ? "cloud.rain" : "thermometer.medium")
                        let range = "体感 \(value.weather.low)\u{2060}–\u{2060}\(value.weather.high)°"
                        let cache = forecast.status.isEmpty ? "" : " · 缓存"
                        ViewThatFits(in: .horizontal) {
                            Text("\(value.location) · \(range)\(cache)").fixedSize()
                            VStack(alignment: .leading, spacing: 4) {
                                Text(value.location + cache)
                                Text(range)
                            }
                            .multilineTextAlignment(.leading)
                        }
                    } else {
                        Image(systemName: "location")
                        Text(forecast.status.isEmpty ? "设置天气" : forecast.status)
                    }
                    Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                }
                .font(.subheadline)
                .foregroundStyle(MetaSelfStyle.secondary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("today-weather")
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func result(height: CGFloat) -> some View {
        let current = suggestions[page]
        let confirmed = current.ids == choice?.ids
        let rowHeight = max(104, twoLineHeight)
        let accessibleHeight = CGFloat(current.items.count) * (rowHeight + 10) - 10
        let canvas = typeSize.isAccessibilitySize ? accessibleHeight : min(540, max(330, height - 286))
        TabView(selection: $page) {
            ForEach(suggestions.indices, id: \.self) { index in
                TodayArrangement(outfit: suggestions[index], height: canvas, rowHeight: rowHeight)
                    .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(height: canvas)
        .accessibilityIdentifier("today-outfits")
        if suggestions.count > 1 {
            HStack(spacing: 7) {
                ForEach(suggestions.indices, id: \.self) { index in
                    Circle().fill(index == page ? MetaSelfStyle.ink : MetaSelfStyle.muted)
                        .frame(width: 6, height: 6)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("第 \(page + 1) 套，共 \(suggestions.count) 套")
            .accessibilityAdjustableAction { direction in
                page = min(suggestions.count - 1, max(0, page + (direction == .increment ? 1 : -1)))
            }
        }
        let advice = hint(current, confirmed: confirmed)
        if !advice.isEmpty {
            Text(advice).font(.subheadline).multilineTextAlignment(.center)
                .foregroundStyle(MetaSelfStyle.secondary)
                .padding(.horizontal)
        }
        Button {
            let record = TodayChoice(day: forecast.day.key, ids: current.ids, weather: forecast.value?.weather)
            forecast.storage.confirm(record)
            choice = record
        } label: {
            HStack {
                if confirmed { Image(systemName: "checkmark") }
                Text(confirmed ? "已选这套" : "今天穿这套")
            }
            .font(.headline)
            .foregroundStyle(confirmed ? MetaSelfStyle.ink : MetaSelfStyle.onAccent)
            .padding(.horizontal, 32)
            .frame(minWidth: 204, minHeight: 52)
            .background(confirmed ? MetaSelfStyle.surfaceRecessed : MetaSelfStyle.accent, in: Capsule())
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .disabled(confirmed)
        .accessibilityIdentifier("today-confirm")
        if forecast.value != nil {
            Link("天气 · Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
                .font(.caption2).foregroundStyle(MetaSelfStyle.secondary)
        }
    }

    private func hint(_ outfit: TodayOutfit, confirmed: Bool) -> String {
        guard let weather = forecast.value?.weather else {
            return forecast.status == "设置天气" ? "按季节搭配，未参考实时天气。" : ""
        }
        let count = outfit.items.count - 2
        if confirmed, !weather.layers.contains(count) {
            return count < (weather.layers.first ?? 1) ? "体感偏冷，记得加衣。" : "天气转暖，可以少穿一层。"
        }
        return weather.hint(layers: count)
    }

    private func empty(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "hanger").font(.largeTitle)
            Text(message).font(.body).multilineTextAlignment(.center)
            if failed {
                Button("重试") { retry += 1 }
            } else {
                NavigationLink("打开衣橱") { WardrobeScreen().toolbar(.visible, for: .navigationBar) }
                    .accessibilityIdentifier("today-wardrobe")
            }
        }
        .padding(.horizontal, 32)
    }

    private func load() async {
        do {
            let items = try await session.authorized { try await $0.wardrobeItems(accessToken: $1) }
            try Task.checkCancellation()
            let store = WardrobeStudioStore.shared
            let garments = store.garments(from: items)
            let guide = store.guide, colors = store.colorRules, saved = store.outfits
            let day = forecast.day, weather = forecast.value?.weather
            let history = forecast.storage.history
            let worker = Task.detached(priority: .userInitiated) {
                TodayEngine.recommend(garments: garments, guide: guide, colors: colors, saved: saved,
                                      history: history, day: day.key, season: day.season, weather: weather)
            }
            var results = await withTaskCancellationHandler {
                await worker.value
            } onCancel: { worker.cancel() }
            try Task.checkCancellation()
            let selected = history.first { $0.day == day.key }
            if let selected {
                let retained = selected.ids.compactMap { id in garments.first { $0.id == id } }
                if retained.count == selected.ids.count, (3...5).contains(retained.count),
                   retained.allSatisfy({ TodayEngine.eligible($0, guide: guide) }),
                   WardrobeColorHarmony.evaluate(items: retained, rules: colors) != false {
                    results.removeAll { Set($0.ids) == Set(selected.ids) }
                    results.insert(TodayOutfit(items: retained), at: 0)
                }
            }
            let owned = garments.filter { $0.status == .owned }
            let missing = StudioCategory.allCases.filter { category in
                !owned.contains { $0.category == category && !$0.effectiveSeasons.isEmpty }
            }
            if owned.isEmpty { emptyMessage = "先在衣橱添加上装、裤装和鞋履。" }
            else if !missing.isEmpty { emptyMessage = "还缺" + missing.map(\.rawValue).joined(separator: "、") + "，请补充单品或季节。" }
            else { emptyMessage = "暂时配不齐合适的一套，请检查季节和穿法。" }
            failed = false
            choice = selected
            let prior = suggestions.indices.contains(page) ? suggestions[page].ids : nil
            suggestions = Array(results.prefix(2))
            page = suggestions.firstIndex { $0.ids == (selected?.ids ?? prior) } ?? 0
        } catch {
            guard !Task.isCancelled else { return }
            failed = true
            emptyMessage = "暂时无法读取衣橱。"
        }
    }
}

private struct TodayArrangement: View {
    let outfit: TodayOutfit
    let height: CGFloat
    let rowHeight: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let tops = Array(outfit.items.dropLast(2))
        let pants = outfit.items[tops.count]
        let shoes = outfit.items[tops.count + 1]
        VStack(spacing: 10) {
            if typeSize.isAccessibilitySize {
                ForEach(outfit.items) { item in
                    HStack(spacing: 16) {
                        TodayPhoto(item: item).frame(width: 94, height: 104)
                        Text(item.name).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: rowHeight)
                }
            } else {
                HStack(spacing: 10) {
                    ForEach(tops) { item in
                        piece(item, size: height * 0.37)
                    }
                }
                piece(pants, size: height * 0.36)
                piece(shoes, size: height * 0.27 - 20)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: 480)
    }

    private func piece(_ item: StudioGarment, size: CGFloat) -> some View {
        VStack(spacing: 4) {
            TodayPhoto(item: item)
            Text(item.name).font(.footnote.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: size)
    }
}

private struct TodayPhoto: View {
    let item: StudioGarment
    @Environment(AppSession.self) private var session
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Image(systemName: item.category == .shoes ? "shoe" : "hanger")
                    .font(.largeTitle).foregroundStyle(MetaSelfStyle.muted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
        .task(id: item.id) {
            image = nil
            guard let url = try? await session.authorized({ try await $0.wardrobeImageFile(item.base, accessToken: $1) })
            else { return }
            let thumbnail = await Self.thumbnail(url)
            if !Task.isCancelled { image = thumbnail }
        }
    }

    nonisolated private static func thumbnail(_ url: URL) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 720
        ] as CFDictionary)
    }
}

private struct TodayPlaceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let online: Bool
    let hasPlace: Bool
    let clear: () -> Void
    let onSelect: (TodayPlace?) -> Void
    @State private var city = ""
    @State private var query = ""
    @State private var results: [TodayForecastAPI.City] = []
    @State private var message = ""

    var body: some View {
        NavigationStack {
            List {
                if online {
                    Section {
                        Button("使用当前位置", systemImage: "location") { choose(.nearby) }
                        if hasPlace { Button("刷新天气", systemImage: "arrow.clockwise") { choose(nil) } }
                    } footer: {
                        Text("只在使用时获取大致位置。天气查询向 Open-Meteo 发送约 0.1° 精度的坐标。")
                    }
                    Section("手动选择城市") {
                        HStack {
                            TextField("输入城市名", text: $city)
                                .submitLabel(.search).onSubmit { search() }
                            Button("搜索") { search() }.buttonStyle(.borderless)
                        }
                        if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
                        ForEach(results) { place in
                            Button {
                                choose(.city(name: place.name, latitude: place.latitude,
                                             longitude: place.longitude, zone: place.timezone))
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(place.name)
                                    Text([place.admin1, place.country].compactMap { $0 }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } else {
                    Text("当前离线，联网后可设置位置和更新天气。")
                }
                if hasPlace {
                    Button("清除位置，仅按季节搭配") {
                        clear()
                        dismiss()
                    }
                }
                Link("天气与城市数据 · Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
                    .font(.footnote)
            }
            .navigationTitle("当地天气")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .task(id: query) {
                guard online, !query.isEmpty else { return }
                message = "正在查找"
                results = []
                do {
                    let cities = try await TodayForecastAPI.cities(query)
                    guard !Task.isCancelled else { return }
                    results = cities
                    message = cities.isEmpty ? "未找到城市，请换个名称。" : ""
                } catch {
                    guard !Task.isCancelled else { return }
                    query = ""
                    message = "查询失败，请重试。"
                }
            }
        }
    }

    private func search() { query = city.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func choose(_ place: TodayPlace?) {
        onSelect(place)
        dismiss()
    }
}
