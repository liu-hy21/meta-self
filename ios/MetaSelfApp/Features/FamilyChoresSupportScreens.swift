import MetaSelfCore
import SwiftData
import SwiftUI
import UIKit

@MainActor
struct ChoresWorkspaceScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @State private var workspace: FamilyChoreWorkspace?
    @Environment(\.scenePhase) private var scenePhase
    @State private var working = false
    @State private var weekClock = Date.now
    @State private var problem: String?
    @State private var editor: ChoreEditorSelection?

    private let weekLength: TimeInterval = 7 * 24 * 60 * 60
    private var online: Bool { connectivity.isOnline && session.isNetworkAvailable }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                if !online || problem != nil {
                    TactileStatusBanner(
                        offlineText: !online ? (workspace == nil ? "离线 · 暂无本机家务" : "离线 · 家务可保存在本机") : nil,
                        errorText: problem,
                        canRetry: true,
                        busy: working,
                        onRetry: { Task { await load() } }
                    )
                }
                if let snapshot = workspace {
                    ChoresDashboard(
                        workspace: $workspace,
                        weekStart: weekStart(around: weekClock, endingAt: snapshot.weekEndsAt),
                        working: working, add: addChore, edit: editChore,
                        complete: { item, desired in Task { await setCompleted(item, desired: desired) } }
                    )
                    .metaselfReveal()
                } else if working || problem == nil {
                    ProgressView("正在载入家务")
                        .frame(maxWidth: .infinity, minHeight: 180)
                        .metaselfReveal()
                }
            }
            .metaselfAnimation(value: workspace != nil)
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .metaselfSurface()
        .navigationTitle("家务")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("新增家务", systemImage: "plus") { addChore(.daily) }
                    .labelStyle(.iconOnly)
                    .disabled(working || (!online && workspace == nil))
                    .accessibilityIdentifier("chores-add")
            }
        }
        .sheet(item: $editor) { selection in
            ChoreEditor(item: selection.item, defaultCadence: selection.cadence, onSave: save)
        }
        .task(id: session.dataRevision) { await load() }
        .task(id: workspace?.weekEndsAt) {
            guard let expires = workspace?.weekEndsAt else { return }
            while !Task.isCancelled {
                let now = Date.now
                weekClock = now
                let next = weekStart(around: now, endingAt: expires).addingTimeInterval(weekLength)
                do {
                    try await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow)))
                } catch {
                    return
                }
                if online { await load() }
            }
        }
        .refreshable { await session.synchronize(); await load() }
        .onChange(of: online) { _, online in
            if online { Task { await load() } }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { weekClock = .now }
        }
    }

    private func weekStart(around date: Date, endingAt deadline: Date) -> Date {
        let initialStart = deadline.addingTimeInterval(-weekLength)
        let elapsedWeeks = max(0, floor(date.timeIntervalSince(initialStart) / weekLength))
        return initialStart.addingTimeInterval(elapsedWeeks * weekLength)
    }

    private func addChore(_ cadence: FamilyChoreCadence) {
        editor = ChoreEditorSelection(item: nil, cadence: cadence)
    }

    private func editChore(_ item: FamilyChore) {
        editor = ChoreEditorSelection(item: item, cadence: item.cadence)
    }

    private func load() async {
        guard let active = session.active, let sessionID = session.sessionID, !working else { return }
        let scope = "family-chores:\(active.scope)"
        if workspace == nil {
            workspace = try? AppCache(context: modelContext).load(FamilyChoreWorkspace.self, scope: scope)
        }
        working = true
        problem = nil
        defer { working = false }
        do {
            let results = try await session.authorized { api, token in
                try await api.familyChores(accessToken: token)
            }
            guard sessionID == session.sessionID, !Task.isCancelled else { return }
            weekClock = .now
            store(results, scope: scope)
        } catch is CancellationError {
            return
        } catch {
            if sessionID == session.sessionID { problem = appErrorMessage(error) }
        }
    }

    private func store(_ value: FamilyChoreWorkspace, scope: String) {
        workspace = value
        do {
            try AppCache(context: modelContext).save(value, scope: scope)
        } catch {
            problem = "无法更新本机的家务缓存。"
        }
    }

    private func save(id: String?, cadence: FamilyChoreCadence, text: String) async throws {
        try await mutate { api, token in
            try await api.saveFamilyChore(id: id, cadence: cadence, text: text, accessToken: token)
        }
    }

    private func setCompleted(_ item: FamilyChore, desired: Bool) async {
        do {
            try await mutate { api, token in
                try await api.setFamilyChoreCompleted(id: item.id, completed: desired, accessToken: token)
            }
        } catch {
            problem = appErrorMessage(error)
        }
    }

    private func mutate(_ task: (APIClient, String) async throws -> FamilyChore) async throws {
        guard let active = session.active, let sessionID = session.sessionID, !working else {
            throw CancellationError()
        }
        working = true
        problem = nil
        defer { working = false }
        let item = try await session.authorized(task)
        guard sessionID == session.sessionID else { throw CancellationError() }

        if var current = workspace {
            if let index = current.items.firstIndex(where: { $0.id == item.id }) {
                current.items[index] = item
            } else {
                current.items.insert(item, at: 0)
            }
            weekClock = .now
            store(current, scope: "family-chores:\(active.scope)")
        } else {
            working = false
            await load()
        }
    }
}

private struct ChoreEditorSelection: Identifiable {
    let id = UUID()
    let item: FamilyChore?
    let cadence: FamilyChoreCadence
}

private struct ChoreEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var cadence: FamilyChoreCadence
    @State private var text: String
    @State private var saving = false
    @State private var confirmingDiscard = false
    @State private var problem: String?
    let item: FamilyChore?
    let initialCadence: FamilyChoreCadence
    let onSave: (String?, FamilyChoreCadence, String) async throws -> Void

    init(item: FamilyChore?, defaultCadence: FamilyChoreCadence,
         onSave: @escaping (String?, FamilyChoreCadence, String) async throws -> Void) {
        self.item = item
        self.onSave = onSave
        initialCadence = item?.cadence ?? defaultCadence
        _cadence = State(initialValue: initialCadence)
        _text = State(initialValue: item?.text ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("频率", selection: $cadence) {
                    ForEach(FamilyChoreCadence.allCases) { Text($0.label).tag($0) }
                }
                .accessibilityIdentifier("family-chore-cadence")
                Section("家务内容（必填）") {
                    TextField("做什么", text: $text, axis: .vertical)
                        .lineLimit(3...7).accessibilityIdentifier("family-chore-text")
                }.metaselfRowSurface()
                if let problem { Text(problem).foregroundStyle(.secondary) }
            }
            .disabled(saving)
            .metaselfSurface()
            .navigationTitle(item == nil ? "新增家务" : "编辑家务")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { if isDirty { confirmingDiscard = true } else { dismiss() } }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await save() } }
                        .disabled(saving || trimmed.isEmpty || trimmed.utf8.count > 65535)
                }
            }
        }
        .interactiveDismissDisabled(saving || isDirty)
        .confirmationDialog("放弃未保存的修改？", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
    }

    private var isDirty: Bool {
        text != (item?.text ?? "") || cadence != initialCadence
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            try await onSave(item?.id, cadence, trimmed)
            dismiss()
        } catch {
            problem = appErrorMessage(error)
        }
    }
}

@MainActor
struct SupportWorkspaceScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @State private var entries: [FamilySupportEntry]?
    @State private var working = false
    @State private var problem: String?
    @State private var editor: SupportEditorSelection?
    @State private var selectedDeviceID: String?
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var online: Bool { connectivity.isOnline && session.isNetworkAvailable }
    private var searchTerm: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let entries {
                    overview(entries)
                    if !online || problem != nil { connectionStatus }
                    if entries.isEmpty {
                        ContentUnavailableView("还没有设备", systemImage: "headphones")
                    } else {
                        searchField
                        directory(entries)
                    }
                } else if problem != nil {
                    connectionStatus
                } else {
                    ProgressView("正在载入客服信息")
                        .frame(maxWidth: .infinity, minHeight: 180)
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .metaselfSurface()
        .navigationTitle("客服")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("新增设备", systemImage: "plus") {
                    editor = SupportEditorSelection(item: nil)
                }
                .labelStyle(.iconOnly)
                .disabled(working || entries == nil)
                .accessibilityIdentifier("support-add")
            }
        }
        .sheet(item: $editor) { selection in
            SupportEditor(item: selection.item, onSave: save)
        }
        .navigationDestination(item: $selectedDeviceID) { id in
            if let item = entries?.first(where: { $0.id == id }) {
                SupportDeviceDetail(
                    item: item,
                    canEdit: !working,
                    edit: { editor = SupportEditorSelection(item: $0) }
                )
            } else {
                ContentUnavailableView("找不到设备", systemImage: "headphones")
                    .metaselfSurface()
            }
        }
        .task(id: session.dataRevision) { await load() }
        .refreshable { await session.synchronize(); await load() }
        .onChange(of: online) { _, online in
            if online { Task { await load() } }
        }
    }

    private func overview(_ entries: [FamilySupportEntry]) -> some View {
        let filled = entries.filter { $0.supportContact != nil }.count
        let fraction = entries.isEmpty ? 0 : Double(filled) / Double(entries.count)
        return TactileCard(
            radius: HomeStyle.canvasRadius,
            padding: 20,
            spacing: 14,
            ambientGlow: MetaSelfStyle.info,
            glowRadius: 155,
            isElevated: true,
            showDotGrid: true
        ) {
            TactileSectionHeader(title: "设备档案", symbol: "headphones", tint: MetaSelfStyle.info) { EmptyView() }
            Text("\(entries.count) 台设备")
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .foregroundStyle(MetaSelfStyle.ink)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
            if !entries.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("已填写联系方式")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(MetaSelfStyle.secondary)
                        Spacer()
                        Text("\(filled)/\(entries.count)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.info)
                            .monospacedDigit()
                    }
                    TactileProgressTrack(fraction: fraction, tint: MetaSelfStyle.info, height: 6)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("已填写联系方式 \(filled)/\(entries.count)")
                .accessibilityValue(Text("\(filled) 台，共 \(entries.count) 台"))
            }
        }
    }

    private var connectionStatus: some View {
        TactileStatusBanner(
            offlineText: !online ? (entries == nil ? "暂时离线" : "离线 · 显示本机设备档案") : nil,
            errorText: problem,
            canRetry: true,
            busy: working,
            onRetry: { Task { await load() } }
        )
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MetaSelfStyle.secondary)
                .accessibilityHidden(true)
            TextField(
                "搜索设备或联系方式", text: $query,
                prompt: Text("搜索设备或联系方式").foregroundStyle(MetaSelfStyle.secondary)
            )
            .foregroundStyle(MetaSelfStyle.ink)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .submitLabel(.search)
            .focused($searchFocused)
            .onSubmit { searchFocused = false }
            .accessibilityIdentifier("support-search")
            if !query.isEmpty {
                Button("清空搜索", systemImage: "xmark.circle.fill") { query = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .font(.body)
        .frame(minHeight: 48)
        .padding(.horizontal, 14)
        .tactileRecessed(radius: 16)
    }

    @ViewBuilder
    private func directory(_ entries: [FamilySupportEntry]) -> some View {
        let matches = searchTerm.isEmpty ? entries : entries.filter { item in
            item.device.localizedStandardContains(searchTerm)
                || item.supportContact?.localizedStandardContains(searchTerm) == true
        }
        if matches.isEmpty {
            ContentUnavailableView("没有匹配的设备", systemImage: "magnifyingglass")
        } else {
            deviceGroup("已填写联系方式", entries: matches.filter { $0.supportContact != nil })
            deviceGroup("待补充", entries: matches.filter { $0.supportContact == nil })
        }
    }

    @ViewBuilder
    private func deviceGroup(_ title: String, entries: [FamilySupportEntry]) -> some View {
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.leading, 4)
                LazyVStack(spacing: 0) {
                    ForEach(entries) { item in
                        if item.id != entries.first?.id {
                            TactileDashedDivider()
                                .padding(.horizontal, 15)
                        }
                        Button {
                            searchFocused = false
                            selectedDeviceID = item.id
                        } label: {
                            SupportDeviceRow(item: item)
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .accessibilityIdentifier("support-device-" + item.id)
                    }
                }
                .tactileSurface(MetaSelfStyle.surface, radius: HomeStyle.radius)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func load() async {
        guard let active = session.active, let sessionID = session.sessionID, !working else { return }
        let scope = "family-support:\(active.scope)"
        if entries == nil {
            entries = try? AppCache(context: modelContext).load([FamilySupportEntry].self, scope: scope)
        }
        working = true
        problem = nil
        defer { working = false }
        do {
            let results = try await session.authorized { api, token in
                try await api.familySupport(accessToken: token)
            }
            guard sessionID == session.sessionID, !Task.isCancelled else { return }
            store(results, scope: scope)
        } catch is CancellationError {
            return
        } catch {
            if sessionID == session.sessionID { problem = appErrorMessage(error) }
        }
    }

    private func store(_ value: [FamilySupportEntry], scope: String) {
        entries = value
        do {
            try AppCache(context: modelContext).save(value, scope: scope)
        } catch {
            problem = "无法更新本机的客服缓存。"
        }
    }

    private func save(id: String?, device: String, contact: String) async throws {
        guard let active = session.active, let sessionID = session.sessionID, !working else {
            throw CancellationError()
        }
        working = true
        problem = nil
        defer { working = false }
        let saved = try await session.authorized { api, token in
            try await api.saveFamilySupport(id: id, device: device, contact: contact, accessToken: token)
        }
        guard sessionID == session.sessionID else { throw CancellationError() }
        var current = entries ?? []
        if let index = current.firstIndex(where: { $0.id == saved.id }) {
            current[index] = saved
        } else {
            current.append(saved)
        }
        store(current, scope: "family-support:\(active.scope)")
    }
}

private extension FamilySupportEntry {
    var supportContact: String? {
        guard let contact, !contact.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return contact
    }
}

private struct SupportDeviceRow: View {
    let item: FamilySupportEntry

    var body: some View {
        let contact = item.supportContact
        let tint = contact == nil ? MetaSelfStyle.amber : MetaSelfStyle.mint
        HStack(spacing: 12) {
            HomeGlowIcon(symbol: contact == nil ? "plus" : "phone", tint: tint, size: 17)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.device)
                    .font(.headline.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.ink)
                if let preview = contact?.split(whereSeparator: \.isNewline).first {
                    Text(String(preview))
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            TactileChevronBadge()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }
}

private struct SupportDeviceDetail: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let item: FamilySupportEntry
    let canEdit: Bool
    let edit: (FamilySupportEntry) -> Void
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TactileCard(
                    radius: HomeStyle.canvasRadius,
                    padding: 20,
                    spacing: 12,
                    ambientGlow: MetaSelfStyle.info,
                    isElevated: true,
                    showDotGrid: true
                ) {
                    HomeGlowIcon(symbol: "headphones", tint: MetaSelfStyle.info, size: 22)
                    Text(item.device)
                        .font(.title.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .accessibilityAddTraits(.isHeader)
                }

                TactileCard(ambientGlow: item.supportContact == nil ? MetaSelfStyle.amber : MetaSelfStyle.mint) {
                    TactileSectionHeader(
                        title: "联系方式",
                        symbol: item.supportContact == nil ? "plus.circle" : "phone",
                        tint: item.supportContact == nil ? MetaSelfStyle.amber : MetaSelfStyle.mint
                    ) { EmptyView() }

                    if let contact = item.supportContact {
                        Text(contact)
                            .font(.body)
                            .foregroundStyle(MetaSelfStyle.ink)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .tactileRecessed(radius: 14)
                            .accessibilityIdentifier("support-contact-text")

                        Button {
                            UIPasteboard.general.string = contact
                            copied = true
                        } label: {
                            Label {
                                Text(copied ? "已复制" : dynamicTypeSize.isAccessibilitySize ? "复制" : "复制联系方式")
                            } icon: {
                                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            }
                            .font(.headline.weight(.medium))
                            .foregroundStyle(copied ? MetaSelfStyle.mint : MetaSelfStyle.ink)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .tactileSurface(MetaSelfStyle.surfaceElevated, radius: 24, isElevated: true)
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .accessibilityLabel(copied ? "已复制" : "复制联系方式")
                        .accessibilityIdentifier("support-copy")
                    } else {
                        Text("尚未填写联系方式")
                            .font(.body)
                            .foregroundStyle(MetaSelfStyle.secondary)
                        Button {
                            edit(item)
                        } label: {
                            Label("补充联系方式", systemImage: "plus")
                                .font(.headline.weight(.medium))
                                .foregroundStyle(MetaSelfStyle.ink)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .tactileSurface(MetaSelfStyle.surfaceElevated, radius: 24, isElevated: true)
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .disabled(!canEdit)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 14)
        }
        .scrollIndicators(.hidden)
        .metaselfSurface()
        .navigationTitle("设备详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") { edit(item) }
                    .disabled(!canEdit)
                    .accessibilityIdentifier("support-edit")
            }
        }
        .onChange(of: item.contact) { copied = false }
    }
}

private struct SupportEditorSelection: Identifiable {
    let id = UUID()
    let item: FamilySupportEntry?
}

private struct SupportEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var device: String
    @State private var contact: String
    @State private var saving = false
    @State private var confirmingDiscard = false
    @State private var problem: String?
    let item: FamilySupportEntry?
    let onSave: (String?, String, String) async throws -> Void

    init(item: FamilySupportEntry?, onSave: @escaping (String?, String, String) async throws -> Void) {
        self.item = item
        self.onSave = onSave
        _device = State(initialValue: item?.device ?? "")
        _contact = State(initialValue: item?.contact ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("设备（必填）") { TextField("输入设备名称", text: $device).accessibilityLabel("设备") }.metaselfRowSurface()
                Section("联系方式与售后备注") {
                    TextField("输入电话、网址或售后备注", text: $contact, axis: .vertical)
                        .lineLimit(2...6).accessibilityIdentifier("family-support-contact")
                }.metaselfRowSurface()
                if let problem { Text(problem).foregroundStyle(.secondary) }
            }
            .disabled(saving)
            .metaselfSurface()
            .navigationTitle(item == nil ? "新增设备" : "编辑设备")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { if isDirty { confirmingDiscard = true } else { dismiss() } }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await save() } }
                        .disabled(saving || trimmed.isEmpty || trimmed.utf16.count > 191 || contact.utf8.count > 65535)
                }
            }
        }
        .interactiveDismissDisabled(saving || isDirty)
        .confirmationDialog("放弃未保存的修改？", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
    }

    private var isDirty: Bool {
        device != (item?.device ?? "") || contact != (item?.contact ?? "")
    }

    private var trimmed: String { device.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            try await onSave(item?.id, trimmed, contact)
            dismiss()
        } catch {
            problem = appErrorMessage(error)
        }
    }
}
