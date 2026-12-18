import CoreTransferable
import MetaSelfCore
import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct BodyWorkspaceScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @State private var snapshot: BodyWorkspaceSnapshot?
    @State private var loadedSession: UUID?
    @State private var errorMessage: String?
    @State private var loading = false
    @State private var editor: BodyEditorKind?
    @State private var uploadingExam = false
    @State private var activeTab = BodyTab.overview

    private enum BodyTab: String, CaseIterable {
        case overview, sleep, medical, archive

        var title: String {
            switch self {
            case .overview: "概览"
            case .sleep: "睡眠"
            case .medical: "医疗"
            case .archive: "档案"
            }
        }

        var accent: Color {
            switch self {
            case .overview: MetaSelfStyle.mint
            case .sleep: MetaSelfStyle.info
            case .medical: MetaSelfStyle.hardwareRed
            case .archive: MetaSelfStyle.amber
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TactileSlidingTabs(
                options: BodyTab.allCases,
                selection: activeTab,
                title: \.title,
                dotColor: \.accent,
                identifier: { "body-tab-\($0.rawValue)" },
                containerIdentifier: "body-workspace-tabs",
                compact: true
            ) { next in
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    activeTab = next
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 14) {
                    if !connectivity.isOnline || errorMessage != nil {
                        BodyDashboardCard {
                            if !connectivity.isOnline {
                                Label("离线 · 可查看已下载的记录", systemImage: "wifi.slash")
                            }
                            if let errorMessage {
                                Text(errorMessage).foregroundStyle(MetaSelfStyle.secondary)
                                if connectivity.isOnline {
                                    Button("重试") { Task { await load() } }
                                        .buttonStyle(.bordered)
                                        .disabled(loading)
                                }
                            }
                        }
                        .font(.subheadline)
                    }
                    if let snapshot {
                        switch activeTab {
                        case .overview:
                            weightOverview(measures: snapshot.measures)
                            BodyReadingCards(snapshot: snapshot)
                        case .sleep:
                            sleepSection(snapshot.sleep)
                        case .medical:
                            hospitalSection(snapshot.medical)
                            examSection(snapshot.exams)
                        case .archive:
                            identityCard(snapshot.identity)
                            dietCard(snapshot.diet)
                        }
                    } else if loading || (connectivity.isOnline && errorMessage == nil) {
                        ProgressView("正在载入身体档案")
                            .frame(maxWidth: .infinity, minHeight: 180)
                    } else {
                        weightOverview(measures: [])
                    }
                }
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.top, 6)
                .padding(.bottom, 32)
            }
        }
        .metaselfSurface()
        .navigationTitle("身体")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: session.dataRevision) { await load() }
        .onAppear {
            if loadedSession != nil { Task { await load() } }
        }
        .refreshable { await session.synchronize(); await load() }
        .onChange(of: connectivity.isOnline) { _, online in
            if online { Task { await load() } }
        }
        .sheet(item: $editor) { kind in
            BodyEditor(kind: kind, identity: snapshot?.identity, diet: snapshot?.diet) { change in
                try await session.authorized { api, token in
                    try await api.saveBodyWorkspace(change, accessToken: token)
                }
            }
        }
        .sheet(isPresented: $uploadingExam) {
            BodyExamEditor(timezone: session.active?.account.timezone) { day, files in
                let _: BodyExamReport = try await session.authorized { api, token in
                    try await api.uploadBodyExam(day: day, files: files, accessToken: token)
                }
            }
        }
        .onChange(of: editor) { _, selected in
            if selected == nil { Task { await load() } }
        }
        .onChange(of: uploadingExam) { _, presented in
            if !presented { Task { await load() } }
        }
    }

    private func weightOverview(measures: [BodyMeasurement]) -> some View {
        BodyWeightOverview(measures: measures) {
            BodyScreen(snapshot: $snapshot, refreshWorkspace: load)
        }
    }

    private func load() async {
        guard let active = session.active, let sessionID = session.sessionID, !loading else { return }
        let key = "body-workspace:\(active.scope)"
        if loadedSession != sessionID {
            snapshot = try? AppCache(context: modelContext).load(BodyWorkspaceSnapshot.self, scope: key)
            loadedSession = sessionID
        }
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            let result = try await session.authorized { api, token in
                try await api.bodyWorkspace(accessToken: token)
            }
            try Task.checkCancellation()
            guard sessionID == session.sessionID else { return }
            snapshot = result
            try? AppCache(context: modelContext).save(result, scope: key)
        } catch is CancellationError {
            return
        } catch {
            if sessionID == session.sessionID { errorMessage = appErrorMessage(error) }
        }
    }

    private func identitySection(_ identity: BodyIdentity?) -> some View {
        Section("基本信息") {
            if let identity {
                LabeledContent("身高", value: number(identity.heightCm, unit: " cm"))
                LabeledContent("生日", value: identity.birthDate ?? "未填")
                LabeledContent("年龄", value: age(identity.birthDate))
                LabeledContent("性别", value: identity.gender ?? "未填")
                LabeledContent("血型", value: identity.bloodType ?? "未填")
            } else {
                Text("暂无基本信息").foregroundStyle(.secondary)
            }
            editButton("修改基本信息", .identity)
        }.metaselfRowSurface()
    }

    private func archiveSection(_ snapshot: BodyWorkspaceSnapshot) -> some View {
        BodyDashboardCard(title: "健康档案", symbol: "folder", accent: MetaSelfStyle.amber) {
            NavigationLink {
                ScrollView {
                    VStack(spacing: HomeStyle.gap) {
                        identityCard(snapshot.identity)
                        dietCard(snapshot.diet)
                    }
                    .padding(.horizontal, HomeStyle.gutter)
                    .padding(.top, 10)
                    .padding(.bottom, 32)
                }
                .metaselfSurface()
                .navigationTitle("健康档案")
                .navigationBarTitleDisplayMode(.inline)
            } label: {
                bodyActionLabel("基本信息与饮食习惯", symbol: "person.text.rectangle", trailing: "chevron.right")
            }
            .buttonStyle(.plain)
        }
    }

    private func identityCard(_ identity: BodyIdentity?) -> some View {
        BodyDashboardCard(title: "基本信息", symbol: "person.text.rectangle", accent: MetaSelfStyle.amber) {
            if let identity {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    archiveMetricTile("身高", number(identity.heightCm, unit: " cm"), tint: MetaSelfStyle.amber)
                    archiveMetricTile("年龄", age(identity.birthDate), tint: MetaSelfStyle.amber)
                    archiveMetricTile("性别", identity.gender ?? "未填", tint: MetaSelfStyle.amber)
                    archiveMetricTile("血型", identity.bloodType ?? "未填", tint: MetaSelfStyle.amber)
                }
                archiveMetricTile("生日", identity.birthDate ?? "未填", tint: MetaSelfStyle.amber)
            } else {
                Text("暂无基本信息").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
            }
            Button { editor = .identity } label: {
                bodyActionLabel("修改基本信息", symbol: "pencil")
            }
            .buttonStyle(.plain)
        }
    }

    private func dietCard(_ diet: BodyDietDetails?) -> some View {
        BodyDashboardCard(title: "饮食习惯", symbol: "fork.knife", accent: MetaSelfStyle.mint) {
            VStack(spacing: 10) {
                archiveMetricTile("蛋白质", diet?.proteinFoods ?? "未填")
                archiveMetricTile("脂肪", diet?.fatFoods ?? "未填")
                archiveMetricTile("碳水", diet?.carbFoods ?? "未填")
                archiveMetricTile("维生素", diet?.vitaminFoods ?? "未填")
            }
            Button { editor = .diet } label: {
                bodyActionLabel("修改饮食习惯", symbol: "pencil")
            }
            .buttonStyle(.plain)
        }
    }

    private func archiveMetricTile(_ label: String, _ value: String, tint: Color = MetaSelfStyle.mint) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(MetaSelfStyle.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .bodySubSurface(tint: tint, radius: 12)
    }

    private func hospitalSection(_ visits: [BodyMedicalVisit]) -> some View {
        BodyDashboardCard(
            title: "医院",
            symbol: "cross.case",
            accent: MetaSelfStyle.hardwareRed,
            trailingBadge: visits.isEmpty ? nil : "\(visits.count) 次看病"
        ) {
            NavigationLink {
                BodyReimbursementsScreen()
            } label: {
                bodyActionLabel("报销 · 电子发票、病历、费用清单", symbol: "folder.badge.plus", trailing: "chevron.right")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("body-hospital-reimbursements")

            dashboardEditButton("记一条看病", .medical)

            BodyRecentRecords(records: visits, title: "看病记录", emptyMessage: "暂无看病记录") { item in
                let location = [item.hospital, item.department].compactMap { $0 }.joined(separator: " · ")
                let title = location.isEmpty ? "未填医院" : location
                NavigationLink {
                    ScrollView {
                        BodyDashboardCard(title: title, symbol: "cross.case", accent: MetaSelfStyle.hardwareRed, trailingBadge: item.visitedOn) {
                            if let note = item.note, !note.isEmpty {
                                Text(note)
                                    .font(.subheadline)
                                    .foregroundStyle(MetaSelfStyle.ink)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Text("无备注")
                                    .font(.subheadline)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                            }
                        }
                        .padding(HomeStyle.gutter)
                    }
                    .metaselfSurface()
                    .navigationTitle("看病记录")
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.visitedOn)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(MetaSelfStyle.secondary)
                            Text(title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.ink)
                                .lineLimit(2)
                            if let note = item.note, !note.isEmpty {
                                Text(note)
                                    .font(.footnote)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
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

    private func sleepSection(_ sleep: [BodySleepEntry]) -> some View {
        let recent = sleep.prefix(7)
        let average = recent.isEmpty ? nil : recent.map(\.durationHours).reduce(0, +) / Double(recent.count)
        let inRange = average.map { (7...9).contains(rounded($0)) } ?? false
        let badge = average.map { _ in inRange ? "在 7–9 h 区间" : "偏离 7–9 h" }
        return BodyDashboardCard(title: "睡眠", symbol: "moon.stars", accent: MetaSelfStyle.violet, trailingBadge: badge) {
            if let average {
                VStack(alignment: .leading, spacing: 5) {
                    BodyMetricValue(value: average, unit: "h", prominent: true)
                    Text("最近 \(recent.count) 次记录均值")
                        .font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                }
                BodyHistoryChart(
                    samples: sleep.prefix(14).reversed().map { BodyChartSample(day: $0.logDate, value: $0.durationHours) },
                    kind: .sleep
                )
            }
            dashboardEditButton("记一条睡眠", .sleep)
            BodyRecentRecords(records: sleep, title: "睡眠记录", emptyMessage: "暂无睡眠记录") { item in
                VStack(alignment: .leading, spacing: 5) {
                    LabeledContent(item.logDate, value: number(item.durationHours, unit: " h"))
                        .monospacedDigit()
                    if let start = item.sleepStart, let end = item.wakeTime {
                        Text("\(start) → \(end)").font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
                .font(.subheadline)
            }
        }
    }

    private func examSection(_ reports: [BodyExamReport]) -> some View {
        BodyDashboardCard(title: "体检报告", symbol: "doc.text", accent: MetaSelfStyle.info, trailingBadge: reports.isEmpty ? nil : "\(reports.count) 份") {
            Button { uploadingExam = true } label: {
                bodyActionLabel("上传报告", symbol: "arrow.up.document")
            }
            .buttonStyle(.plain)
            BodyRecentRecords(records: reports, title: "体检报告", emptyMessage: "暂无体检报告") { report in
                NavigationLink {
                    List(report.images) { image in
                        NavigationLink(image.originalName) { BodyExamImageScreen(images: report.images, initial: image) }
                            .metaselfRowSurface()
                    }
                    .metaselfSurface()
                    .navigationTitle(report.logDate)
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    HStack {
                        LabeledContent(report.logDate, value: "\(report.images.count) 张")
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                            .accessibilityHidden(true)
                    }
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
            }
        }
    }

    private func dietSection(_ diet: BodyDietDetails?) -> some View {
        Section("饮食习惯") {
            LabeledContent("蛋白质", value: diet?.proteinFoods ?? "未填")
            LabeledContent("脂肪", value: diet?.fatFoods ?? "未填")
            LabeledContent("碳水", value: diet?.carbFoods ?? "未填")
            LabeledContent("维生素", value: diet?.vitaminFoods ?? "未填")
            editButton("修改饮食习惯", .diet)
        }.metaselfRowSurface()
    }

    private func editButton(_ title: String, _ kind: BodyEditorKind) -> some View {
        Button(title) { editor = kind }
    }

    private func dashboardEditButton(_ title: String, _ kind: BodyEditorKind) -> some View {
        Button { editor = kind } label: {
            bodyActionLabel(title, symbol: "plus")
        }
        .buttonStyle(.plain)
        .opacity(connectivity.isOnline ? 1 : 0.5)
    }

    private func number(_ value: Double?, unit: String = "") -> String {
        bodyMetricText(value, unit: unit)
    }

    private func rounded(_ value: Double) -> Double { (value * 10).rounded() / 10 }

    private func age(_ day: String?) -> String {
        guard let day, let birth = try? Date(day + "T00:00:00Z", strategy: .iso8601) else { return "未填" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.dateComponents([.year], from: birth, to: .now).year?.formatted() ?? "—"
    }
}

enum BodyEditorKind: String, Identifiable {
    case identity = "修改基本信息"
    case diet = "修改饮食习惯"
    case measurement = "身体测量"
    case sleep = "记录睡眠"
    case medical = "看病记录"

    var id: String { rawValue }
}

@MainActor
struct BodyEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var fields: [String: String]
    @State private var birth: Date
    @State private var hasBirth: Bool
    @State private var sleepStart = Date()
    @State private var wakeTime = Date()
    @State private var message: String?
    @State private var dirty = false
    @State private var confirmingDiscard = false
    @State private var saving = false
    let kind: BodyEditorKind
    let saveChange: (BodyWorkspaceChange) async throws -> Void

    init(kind: BodyEditorKind, identity: BodyIdentity?, diet: BodyDietDetails?, save: @escaping (BodyWorkspaceChange) async throws -> Void) {
        self.kind = kind
        self.saveChange = save
        _fields = State(initialValue: [
            "height": identity?.heightCm.map { $0.formatted(.number.grouping(.never)) } ?? "",
            "gender": identity?.gender ?? "", "blood": identity?.bloodType ?? "",
            "protein": diet?.proteinFoods ?? "", "fat": diet?.fatFoods ?? "",
            "carb": diet?.carbFoods ?? "", "vitamin": diet?.vitaminFoods ?? "",
        ])
        _birth = State(initialValue: identity?.birthDate.flatMap { bodyDateFormatter("yyyy-MM-dd").date(from: $0) } ?? .now)
        _hasBirth = State(initialValue: identity?.birthDate != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                switch kind {
                case .identity:
                    field("身高（cm）", "height", keyboard: .decimalPad)
                    Toggle("填写生日", isOn: $hasBirth)
                    if hasBirth { DatePicker("生日", selection: $birth, displayedComponents: .date) }
                    field("性别", "gender")
                    field("血型", "blood")
                case .diet:
                    area("蛋白质", "protein")
                    area("脂肪", "fat")
                    area("碳水", "carb")
                    area("维生素", "vitamin")
                case .measurement:
                    field("体重（kg）", "weight", keyboard: .decimalPad)
                    field("体脂率（%）", "bodyFat", keyboard: .decimalPad)
                    field("胸围（cm）", "chest", keyboard: .decimalPad)
                    field("腰围（cm）", "waist", keyboard: .decimalPad)
                    field("腿围（cm）", "thigh", keyboard: .decimalPad)
                case .sleep:
                    DatePicker("入睡时间", selection: $sleepStart, displayedComponents: .hourAndMinute)
                    DatePicker("起床时间", selection: $wakeTime, displayedComponents: .hourAndMinute)
                case .medical:
                    field("医院", "hospital")
                    field("科室", "department")
                    area("症状、诊断、用药、医嘱", "note")
                }
                if let message { Text(message).foregroundStyle(.secondary) }
                if saving { ProgressView("正在保存") }
            }.metaselfSurface()
            .disabled(saving)
            .draftDismissProtection(dirty: dirty, busy: saving, confirming: $confirmingDiscard) { dismiss() }
            .onChange(of: fields) { _, _ in dirty = true }
            .onChange(of: birth) { _, _ in dirty = true }
            .onChange(of: hasBirth) { _, _ in dirty = true }
            .onChange(of: sleepStart) { _, _ in dirty = true }
            .onChange(of: wakeTime) { _, _ in dirty = true }
            .navigationTitle(kind.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") {
                        if dirty { confirmingDiscard = true } else { dismiss() }
                    }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) { Button("保存") { Task { await save() } }.disabled(saving) }
            }
        }
    }

    private func field(_ title: String, _ key: String, keyboard: UIKeyboardType = .default) -> some View {
        TextField(title, text: binding(key)).keyboardType(keyboard)
    }

    private func area(_ title: String, _ key: String) -> some View {
        TextField(title, text: binding(key), axis: .vertical).lineLimit(2...5)
    }

    private func binding(_ key: String) -> Binding<String> {
        Binding(get: { fields[key, default: ""] }, set: { fields[key] = $0 })
    }

    private func text(_ key: String) -> String {
        fields[key, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func number(_ key: String) throws -> Double? {
        let raw = text(key)
        if raw.isEmpty { return nil }
        let separator = Locale.current.decimalSeparator ?? "."
        guard let value = Double(raw.replacingOccurrences(of: separator, with: ".")), value.isFinite, value >= 0 else {
            throw ValidationError.invalidNumber
        }
        return value
    }

    private func change() throws -> BodyWorkspaceChange {
        switch kind {
        case .identity:
            return .identity(BodyIdentity(heightCm: try number("height"),
                birthDate: hasBirth ? bodyDateFormatter("yyyy-MM-dd").string(from: birth) : nil,
                gender: text("gender"), bloodType: text("blood")))
        case .diet:
            return .diet(BodyDietDetails(proteinFoods: text("protein"), fatFoods: text("fat"), carbFoods: text("carb"), vitaminFoods: text("vitamin")))
        case .measurement:
            return try .measurement(weightKg: number("weight"), bodyFatPct: number("bodyFat"),
                chestCm: number("chest"), waistCm: number("waist"), thighCm: number("thigh"))
        case .sleep:
            let formatter = bodyDateFormatter("HH:mm")
            return .sleep(start: formatter.string(from: sleepStart), end: formatter.string(from: wakeTime))
        case .medical:
            return .medical(hospital: text("hospital"), department: text("department"), note: text("note"))
        }
    }

    private func save() async {
        saving = true
        message = nil
        defer { saving = false }
        do {
            try await saveChange(try change())
            dismiss()
        } catch ValidationError.invalidNumber {
            message = "请检查测量数值。"
        } catch {
            message = appErrorMessage(error)
        }
    }

    private enum ValidationError: Error { case invalidNumber }
}

@MainActor
private struct BodyExamEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var files: [URL] = []
    @State private var showFiles = false
    @State private var photoSelection: [PhotosPickerItem] = []
    @State private var copiedPhotos: [URL] = []
    @State private var preparing = false
    @State private var message: String?
    @State private var dirty = false
    @State private var confirmingDiscard = false
    @State private var saving = false
    let upload: (String, [URL]) async throws -> Void

    init(timezone: String?, upload: @escaping (String, [URL]) async throws -> Void) {
        self.upload = upload
        let day = bodyDateFormatter("yyyy-MM-dd", timezone: timezone.flatMap(TimeZone.init(identifier:)) ?? .current).string(from: .now)
        _date = State(initialValue: bodyDateFormatter("yyyy-MM-dd").date(from: day) ?? .now)
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("体检日期", selection: $date, displayedComponents: .date)
                Button("从文件选择") { showFiles = true }.disabled(files.count >= 12)
                if files.count < 12 {
                    PhotosPicker(selection: $photoSelection, maxSelectionCount: 12 - files.count, matching: .images) {
                        Text("从相册选择")
                    }
                }
                ForEach(files, id: \.self) { file in
                    NavigationLink(file.lastPathComponent) {
                        PhotoViewer(title: file.lastPathComponent) { .file(file) }
                            .navigationTitle(file.lastPathComponent)
                            .navigationBarTitleDisplayMode(.inline)
                    }
                }
                .onDelete { files.remove(atOffsets: $0) }
                Text("最多 12 张图片，每张不超过 25 MB。").font(.footnote).foregroundStyle(.secondary)
                if let message { Text(message).foregroundStyle(.secondary) }
                if preparing { ProgressView("正在准备图片") }
                if saving { ProgressView("正在上传报告") }
            }.metaselfSurface()
            .disabled(saving || preparing)
            .navigationTitle("上传体检报告")
            .navigationBarTitleDisplayMode(.inline)
            .draftDismissProtection(dirty: dirty, busy: saving || preparing, confirming: $confirmingDiscard) { dismiss() }
            .onChange(of: date) { _, _ in dirty = true }
            .onChange(of: files) { _, _ in dirty = true }
            .onChange(of: photoSelection) { _, selection in
                if !selection.isEmpty { Task { await prepare(selection) } }
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let selection):
                    let added = selection.filter { !files.contains($0) }
                    guard files.count + added.count <= 12 else {
                        message = "最多可选择 12 张图片。"
                        return
                    }
                    files.append(contentsOf: added)
                    message = nil
                case .failure(let error):
                    message = appErrorMessage(error)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if dirty { confirmingDiscard = true } else { dismiss() }
                    }.disabled(saving || preparing)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("上传") { Task { await save() } }.disabled(saving || preparing || files.isEmpty)
                }
            }
        }
        .onDisappear {
            for url in copiedPhotos { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        }
    }

    private func prepare(_ selection: [PhotosPickerItem]) async {
        guard !preparing else { return }
        preparing = true
        defer {
            photoSelection = []
            preparing = false
        }
        message = nil
        for item in selection.prefix(12 - files.count) {
            do {
                guard let photo = try await item.loadTransferable(type: PickedExamImage.self) else {
                    throw BodyExamUploadError.invalidImage
                }
                copiedPhotos.append(photo.url)
                files.append(photo.url)
            } catch {
                message = "部分图片无法读取。可从文件选择原始图片。"
            }
        }
    }

    private func save() async {
        saving = true
        message = nil
        defer { saving = false }
        do {
            try await upload(bodyDateFormatter("yyyy-MM-dd").string(from: date), files)
            dismiss()
        } catch BodyExamUploadError.invalidImage {
            message = "请选择支持的图片格式，每张不超过 25 MB。"
        } catch {
            message = appErrorMessage(error)
        }
    }
}

private struct PickedExamImage: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let manager = FileManager.default
            let source = received.file
            let folder = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try manager.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            let resources = try? source.resourceValues(forKeys: [.contentTypeKey])
            let ext = source.pathExtension.isEmpty ? resources?.contentType?.preferredFilenameExtension : source.pathExtension
            let name = source.pathExtension.isEmpty
                ? ext.map { source.lastPathComponent + "." + $0 } ?? source.lastPathComponent
                : source.lastPathComponent
            let target = folder.appendingPathComponent(name)
            do {
                try manager.copyItem(at: source, to: target)
                return PickedExamImage(url: target)
            } catch {
                try? manager.removeItem(at: folder)
                throw error
            }
        }
    }
}

@MainActor
private struct BodyExamImageScreen: View {
    @Environment(AppSession.self) private var session
    let images: [BodyExamImage]
    let initial: BodyExamImage

    var body: some View {
        PhotoPager(photos: images, initial: initial, title: \.originalName) { image in
            PhotoViewer(title: image.originalName, imageIdentifier: "body-exam-full-photo") {
                let bytes = try await session.authorized { api, token in
                    try await api.bodyExamImage(id: image.id, accessToken: token)
                }
                return .bytes(bytes)
            }
        }
    }
}

private func bodyDateFormatter(_ format: String, timezone: TimeZone = .current) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = timezone
    formatter.dateFormat = format
    return formatter
}
