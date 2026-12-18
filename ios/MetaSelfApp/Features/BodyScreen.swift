import MetaSelfCore
import SwiftData
import SwiftUI

@MainActor
struct BodyScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var workspace = WeightWorkspace()
    @State private var loadedSession: UUID?
    @State private var weightText = ""
    @FocusState private var weightFocused: Bool
    @State private var syncing = false
    @State private var message: String?

    @Binding var snapshot: BodyWorkspaceSnapshot?
    let refreshWorkspace: () async -> Void
    @State private var editor: BodyEditorKind?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 24) {
                if !connectivity.isOnline || message != nil {
                    TactileStatusBanner(
                        offlineText: !connectivity.isOnline ? "离线 · 显示上次载入的记录" : nil,
                        errorText: message,
                        canRetry: connectivity.isOnline,
                        busy: syncing,
                        onRetry: { Task { await open(); await refreshWorkspace() } }
                    )
                }
                if !workspace.pending.isEmpty {
                    BodyDashboardCard(title: "待同步", accent: MetaSelfStyle.amber) {
                        VStack(spacing: 10) {
                            ForEach(Array(workspace.pending.enumerated()), id: \.element.id) { index, draft in
                                if index > 0 { TactileDashedDivider() }
                                LabeledContent("体重", value: "\(draft.weightKg.formatted(.number)) kg")
                                    .font(.subheadline)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
                if let snapshot {
                    measurementSection(snapshot.measures)
                } else {
                    ContentUnavailableView(
                        "暂无身体档案",
                        systemImage: "ruler",
                        description: Text("联网后下拉刷新。")
                    )
                    .frame(maxWidth: .infinity, minHeight: 180)
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .background(MetaSelfStyle.background)
        .toolbarBackground(MetaSelfStyle.background, for: .navigationBar)
        .navigationTitle("身体测量")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await open(); await refreshWorkspace() }
        .task { await open() }
        .onChange(of: connectivity.isOnline) { _, online in
            if online { Task { await open(); await refreshWorkspace() } }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await open() } }
        }
        .sheet(item: $editor) { kind in
            BodyEditor(kind: kind, identity: nil, diet: nil) { change in
                try await session.authorized { api, token in
                    try await api.saveBodyWorkspace(change, accessToken: token)
                }
            }
        }
        .onChange(of: editor) { _, selected in
            if selected == nil { Task { await refreshWorkspace(); await open() } }
        }
    }

    private var reimbursementEntry: some View {
        NavigationLink {
            BodyReimbursementsScreen()
        } label: {
            BodyDashboardCard(title: "报销", symbol: "folder.badge.plus") {
                HStack {
                    Text("电子发票、病历、费用清单")
                        .font(.subheadline)
                        .foregroundStyle(MetaSelfStyle.secondary)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.accent)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityIdentifier("body-reimbursement-entry")
    }

    private var weightList: some View {
        List {
            Section("记录体重") {
                TextField("体重（kg）", text: $weightText)
                    .keyboardType(.decimalPad)
                    .focused($weightFocused)
                Button("保存体重") { saveWeight() }
                    .disabled(loadedSession == nil || weight == nil || syncing)
                if !connectivity.isOnline {
                    Label("离线 · 记录会保存在本机", systemImage: "wifi.slash")
                }
                if syncing { ProgressView("正在同步体重记录") }
                if let message {
                    Text(message).foregroundStyle(.secondary)
                    if connectivity.isOnline {
                        Button("重试") { Task { await open() } }.disabled(syncing)
                    }
                }
            }.metaselfRowSurface()

            if !workspace.pending.isEmpty {
                Section("待同步") {
                    ForEach(workspace.pending) { draft in
                        Text("\(draft.weightKg, format: .number) kg")
                    }
                }.metaselfRowSurface()
            }

            Section("近期体重") {
                let records = workspace.records.filter { $0.weightKg != nil }
                if records.isEmpty { Text("暂无体重记录").foregroundStyle(.secondary) }
                ForEach(records) { record in
                    if let weight = record.weightKg {
                        LabeledContent {
                            Text("\(weight, format: .number) kg")
                        } label: {
                            Text(record.logDate, style: .date).environment(\.timeZone, .gmt)
                        }
                    }
                }
            }.metaselfRowSurface()
        }.metaselfSurface()
        .refreshable { await open(); await refreshWorkspace() }
    }

    private func measurementSection(_ measures: [BodyMeasurement]) -> some View {
        BodyDashboardCard(title: "身体测量", symbol: "ruler") {
            dashboardEditButton("记一条身体测量", .measurement)
            BodyRecentRecords(records: measures, title: "测量记录", emptyMessage: "暂无测量记录") { item in
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.logDate).font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                    measurementValues(item).font(.subheadline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func measurementValues(_ item: BodyMeasurement) -> some View {
        let values: [(String, Double?, String)] = [
            ("体重", item.weightKg, " kg"), ("体脂", item.bodyFatPct, "%"),
            ("胸围", item.chestCm, " cm"), ("腰围", item.waistCm, " cm"), ("腿围", item.thighCm, " cm"),
        ]
        let labels = values.compactMap { title, value, unit in value.map { title + " " + bodyMetricText($0, unit: unit) } }
        return Text(labels.isEmpty ? "未填写数值" : labels.joined(separator: " · "))
    }

    private func visitSection(_ visits: [BodyMedicalVisit]) -> some View {
        BodyDashboardCard(title: "看病", symbol: "cross.case") {
            dashboardEditButton("记一条看病", .medical)
            BodyRecentRecords(records: visits, title: "看病记录", emptyMessage: "暂无看病记录") { item in
                let location = [item.hospital, item.department].compactMap { $0 }.joined(separator: " · ")
                let title = location.isEmpty ? "未填医院" : location
                NavigationLink {
                    List {
                        Section {
                            Text(item.visitedOn).foregroundStyle(MetaSelfStyle.secondary)
                            Text(title).font(.headline)
                            if let note = item.note {
                                Text(note).textSelection(.enabled)
                            }
                        }.metaselfRowSurface()
                    }
                    .metaselfSurface()
                    .navigationTitle("看病记录")
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.visitedOn).font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                            Text(title).font(.subheadline.weight(.semibold)).lineLimit(2)
                            if let note = item.note, !note.isEmpty {
                                Text(note).font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right")
                            .font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44, alignment: .topLeading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("body-visit-" + item.id)
            }
        }
    }

    private func dashboardEditButton(_ title: String, _ kind: BodyEditorKind) -> some View {
        Button { editor = kind } label: {
            bodyActionLabel(title, symbol: "plus")
        }
        .buttonStyle(MetaSelfHomePressStyle())
    }

    private var weight: Double? {
        let value = weightText.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
        guard let number = Double(value), number.isFinite, number > 0 else { return nil }
        return number
    }

    private func saveWeight() {
        guard let weight, !syncing, let active = session.active,
              let sessionID = session.sessionID, sessionID == loadedSession else { return }
        do {
            var next = workspace
            next.pending.append(WeightDraft(weightKg: weight))
            try save(next, scope: active.scope)
            weightText = ""
            weightFocused = false
            message = nil
            Task { await open() }
        } catch {
            message = "体重未能保存在本机，请重试。"
        }
    }

    private func open() async {
        guard let active = session.active, let sessionID = session.sessionID, !syncing else { return }
        let scope = active.scope
        if loadedSession != sessionID {
            do {
                workspace = try AppCache(context: modelContext).load(WeightWorkspace.self, scope: cacheKey(scope)) ?? WeightWorkspace()
                loadedSession = sessionID
            } catch {
                message = "无法打开本机体重记录，请重试。"
                return
            }
        }
        guard connectivity.isOnline else { return }

        syncing = true
        message = nil
        defer { syncing = false }
        do {
            while let pending = workspace.pending.first {
                let record = try await session.authorized { api, token in
                    try await api.recordWeight(pending, accessToken: token)
                }
                try Task.checkCancellation()
                guard sessionID == session.sessionID else { return }
                var next = workspace
                next.pending.removeFirst()
                next.records.removeAll { $0.id == record.id }
                next.records.insert(record, at: 0)
                try save(next, scope: scope)
            }
            let records = try await session.authorized { api, token in
                try await api.recentBodyMeasures(accessToken: token)
            }
            try Task.checkCancellation()
            guard sessionID == session.sessionID else { return }
            var next = workspace
            next.records = records
            try save(next, scope: scope)
        } catch is CancellationError {
            return
        } catch {
            if sessionID == session.sessionID { message = appErrorMessage(error) }
        }
    }

    private func save(_ next: WeightWorkspace, scope: String) throws {
        try AppCache(context: modelContext).save(next, scope: cacheKey(scope))
        workspace = next
    }

    private func cacheKey(_ scope: String) -> String { "body:\(scope)" }
}

private struct WeightWorkspace: Codable {
    var records: [BodyMeasure] = []
    var pending: [WeightDraft] = []
}
