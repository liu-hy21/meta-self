import MetaSelfCore
import SwiftData
import SwiftUI

@MainActor
struct PlayPlacesScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @State private var places: PlayPlaces?
    @State private var message: String?
    @State private var loading = false
    @State private var revision = 0
    @State private var editor: PlayPlaceEditor?
    @State private var newTrip: String?
    @State private var showNewTrip = false

    var body: some View {
        List {
            if !connectivity.isOnline {
                Label(places == nil ? "离线 · 联网后可载入地点" : "离线 · 显示上次载入的地点", systemImage: "wifi.slash")
                    .foregroundStyle(.secondary)
            }
            if let message {
                Section {
                    Text(message).foregroundStyle(.secondary)
                    if connectivity.isOnline {
                        Button("重试") { Task { await load() } }.disabled(loading)
                    }
                }.metaselfRowSurface()
            }
            if let places {
                Section("旅行") {
                    if places.trips.isEmpty { Text("新增旅行，集中记录航班、酒店和每日行程。").foregroundStyle(.secondary) }
                    ForEach(places.trips) { trip in
                        NavigationLink {
                            tripDetail(trip)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(trip.title).font(.headline)
                                let context = [trip.traveler, trip.dateSpan].compactMap { $0 }.joined(separator: " · ")
                                if !context.isEmpty { Text(context).foregroundStyle(.secondary) }
                                Text(trip.costSummary).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityLabel(trip.title)
                        .accessibilityIdentifier("play-trip-" + trip.title)
                        .frame(minHeight: 32)
                    }
                    Button("新增旅行", systemImage: "plus") { newTrip = nil; editor = .trip }
                        .disabled(!connectivity.isOnline)
                }.metaselfRowSurface()
                Section("各个地点") {
                    if places.districts.isEmpty { Text("记录地点，收藏商圈与想体验的项目。").foregroundStyle(.secondary) }
                    ForEach(places.districts) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.district).font(.headline)
                            Text(item.project).foregroundStyle(.secondary)
                        }
                    }
                    Button("记录地点", systemImage: "plus") { newTrip = nil; editor = .district }
                        .disabled(!connectivity.isOnline)
                }.metaselfRowSurface()
            } else if loading || (message == nil && connectivity.isOnline) {
                ProgressView("正在载入地点")
            }
        }.metaselfSurface()
        .navigationTitle("去哪玩")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showNewTrip) {
            if let trip = places?.trips.first(where: { $0.id == newTrip }) {
                tripDetail(trip)
            }
        }
        .sheet(item: $editor, onDismiss: finishEditing) { item in
            PlayEditorScreen(title: item.title, fields: item.fields) { fields in
                if item == .trip {
                    let trip = try await session.authorized { api, token in
                        try await api.createPlayTrip(fields: fields, accessToken: token)
                    }
                    revision += 1
                    places?.trips.insert(trip, at: 0)
                    newTrip = trip.id
                } else {
                    let district = try await session.authorized { api, token in
                        try await api.createPlayDistrict(fields: fields, accessToken: token)
                    }
                    revision += 1
                    places?.districts.insert(district, at: 0)
                }
                cachePlaces()
            }
        }
        .task(id: session.dataRevision) { await load() }
        .refreshable { await load() }
        .onChange(of: connectivity.isOnline) { _, online in
            if online { Task { await load() } }
        }
    }

    private func finishEditing() {
        if newTrip != nil { showNewTrip = true }
    }

    private func cachePlaces() {
        guard let active = session.active, let places else { return }
        do {
            try AppCache(context: modelContext).save(places, scope: "play-places:\(active.scope)")
        } catch {
            message = "无法更新本机的地点缓存。"
        }
    }

    private func tripDetail(_ initial: PlayTrip) -> some View {
        let current = Binding(
            get: { places?.trips.first(where: { $0.id == initial.id }) ?? initial },
            set: { _ in }
        )
        return PlayTripScreen(trip: current) { kind, fields in
            let entry = try await session.authorized { api, token in
                try await api.createPlayTripEntry(
                    tripID: initial.id, fields: fields.merging(["kind": kind.rawValue]) { current, _ in current },
                    accessToken: token
                )
            }
            revision += 1
            if let index = places?.trips.firstIndex(where: { $0.id == initial.id }) {
                places?.trips[index].entries.append(entry)
                places?.trips[index].entries.sort { $0.displayOrder < $1.displayOrder }
            }
            cachePlaces()
            await load()
        }
    }

    private func load() async {
        guard let active = session.active, let sessionID = session.sessionID, !loading else { return }
        let cache = AppCache(context: modelContext)
        let scope = "play-places:\(active.scope)"
        if places == nil {
            places = try? cache.load(PlayPlaces.self, scope: scope)
        }

        loading = true
        let startedRevision = revision
        message = nil
        defer { loading = false }
        do {
            let fresh = try await session.authorized { api, token in
                try await api.playPlaces(accessToken: token)
            }
            try Task.checkCancellation()
            guard sessionID == session.sessionID, startedRevision == revision else { return }
            places = fresh
            do {
                try cache.save(fresh, scope: scope)
            } catch {
                message = "无法更新本机的地点缓存。"
            }
        } catch {
            guard !Task.isCancelled, sessionID == session.sessionID else { return }
            message = places == nil ? appErrorMessage(error) : "无法刷新，显示上次载入的地点。"
        }
    }
}

private extension PlayTrip {
    var dateSpan: String? {
        let dates = entries.flatMap { [$0.happenedOn, $0.checkIn, $0.checkOut].compactMap { $0 } }.sorted()
        guard let first = dates.first, let last = dates.last else { return nil }
        return first == last ? first : first + " 至 " + last
    }

    var costSummary: String {
        let flights = entries.filter { $0.kind == "flight" }.reduce(0) { $0 + ($1.totalCents ?? 0) }
        let hotels = entries.filter { $0.kind == "hotel" }.reduce(0) { $0 + ($1.paidCents ?? 0) }
        return "机票 \(yuan(flights)) · 酒店 \(yuan(hotels)) · 合计 \(yuan(flights + hotels))"
    }

    private func yuan(_ cents: Int) -> String {
        (Decimal(cents) / 100).formatted(.number) + " 元"
    }
}

private extension PlayTripEntry {
    var displayDay: String? { kind == "hotel" ? checkIn : happenedOn }
    var displayOrder: String {
        (displayDay ?? "9999-12-31") + (kind == "hotel" ? "00:00" : departTime ?? "12:00") + id
    }
}

private struct PlayTripScreen: View {
    @Environment(Connectivity.self) private var connectivity
    @State private var editor: PlayPlaceEditor?
    @Binding var trip: PlayTrip
    let addEntry: (PlayPlaceEditor, [String: String]) async throws -> Void

    private var dayGroups: [(day: String, entries: [PlayTripEntry])] {
        var groups: [(day: String, entries: [PlayTripEntry])] = []
        for entry in trip.entries {
            let day = entry.displayDay ?? "未标日期"
            if let last = groups.indices.last, groups[last].day == day {
                groups[last].entries.append(entry)
            } else {
                groups.append((day, [entry]))
            }
        }
        return groups
    }

    var body: some View {
        List {
            Section {
                if let traveler = trip.traveler, !traveler.isEmpty {
                    LabeledContent("旅客", value: traveler)
                }
                if let span = trip.dateSpan { LabeledContent("日期", value: span) }
                if let note = trip.note, !note.isEmpty { Text(note) }
                Text(trip.costSummary).foregroundStyle(.secondary)
            }.metaselfRowSurface()
            if dayGroups.isEmpty {
                Section("行程") { Text("暂无行程").foregroundStyle(.secondary) }.metaselfRowSurface()
            } else {
                ForEach(Array(dayGroups.enumerated()), id: \.offset) { _, group in
                    Section(group.day) {
                        ForEach(group.entries) { PlayTripEntryRow(entry: $0) }
                    }.metaselfRowSurface()
                }
            }
        }.metaselfSurface()
        .navigationTitle(trip.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu("添加行程", systemImage: "plus") {
                    Button("航班", systemImage: "airplane") { editor = .flight }
                    Button("酒店", systemImage: "bed.double") { editor = .hotel }
                    Button("当天", systemImage: "calendar") { editor = .event }
                }
                .disabled(!connectivity.isOnline)
            }
        }
        .sheet(item: $editor) { item in
            PlayEditorScreen(title: item.title, fields: item.fields) { fields in
                try await addEntry(item, fields)
            }
        }
    }
}

private struct PlayTripEntryRow: View {
    let entry: PlayTripEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch entry.kind {
            case "flight":
                Text("航班").font(.headline)
                detail(joined([entry.origin, entry.destination], with: " → "))
                detail(joined([entry.flightNo, entry.cabin], with: " · "))
                detail(entry.happenedOn)
                detail(joined([entry.departTime, entry.arriveTime], with: "–"))
                detail(entry.terminal)
                detail(joined([
                    money(entry.fareCents, label: "票面"),
                    money(entry.taxCents, label: "税"),
                    money(entry.totalCents, label: "小计"),
                ], with: " · "))
                detail(entry.baggage)
                detail(entry.remark)
            case "hotel":
                Text(entry.hotelName ?? "酒店").font(.headline)
                detail(joined([entry.checkIn, entry.checkOut], with: "–"))
                detail(joined([entry.nights.map { "\($0) 晚" }, money(entry.paidCents, label: "实付")], with: " · "))
                detail(entry.includes)
            default:
                detail(entry.happenedOn)
                detail(entry.timeLabel)
                Text(entry.body ?? "行程")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func detail(_ value: String?) -> some View {
        if let value, !value.isEmpty {
            Text(value).foregroundStyle(.secondary)
        }
    }

    private func joined(_ values: [String?], with separator: String) -> String {
        values.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: separator)
    }

    private func money(_ cents: Int?, label: String) -> String? {
        cents.map { "\(label) \((Decimal($0) / 100).formatted(.currency(code: "CNY")))" }
    }
}
