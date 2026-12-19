import MetaSelfCore
import PhotosUI
import QuickLook
import SwiftUI
import UniformTypeIdentifiers
import SwiftData

@MainActor
struct WorkWorkspaceScreen: View {
    private enum Segment: String, CaseIterable {
        case assets = "工作资产", projects = "项目", speaking = "口语", profile = "档案", credentials = "证件"
    }

    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @State private var segment = Segment.assets
    @State private var workspace: WorkWorkspace?
    @State private var editor: WorkEditorKind?
    @State private var loading = false
    @State private var revision = 0
    @State private var error: String?

    private var online: Bool { connectivity.isOnline && session.isNetworkAvailable }

    var body: some View {
        VStack(spacing: 0) {
            TactileSlidingTabs(
                options: Segment.allCases,
                selection: segment,
                title: { $0.rawValue },
                dotColor: {
                    switch $0 {
                    case .speaking: MetaSelfStyle.info
                    case .projects: MetaSelfStyle.mint
                    case .profile: MetaSelfStyle.info
                    case .credentials: MetaSelfStyle.amber
                    case .assets: MetaSelfStyle.violet
                    }
                },
                containerIdentifier: "work-sections",
                compact: true
            ) { segment = $0 }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 10)

            if segment == .speaking {
                SpeakingMaterialsView()
            } else if segment == .projects {
                WorkProjectsTab()
            } else if segment == .assets {
                WorkAssetsScreen()
            } else {
                ScrollView {
                    LazyVStack(spacing: 16) {
                        if !online || error != nil {
                            WorkSectionCard {
                                if !online {
                                    Label("离线 · 显示已缓存的工作资料", systemImage: "wifi.slash")
                                        .font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                                }
                                if let error {
                                    Text(error).foregroundStyle(MetaSelfStyle.secondary)
                                    Button("重试") { Task { await load() } }.disabled(loading)
                                }
                            }
                        }
                        if let workspace {
                            Group {
                                if segment == .profile {
                                    profileSections(workspace.profile)
                                } else {
                                    credentialSection(workspace.credentials)
                                }
                            }
                            .metaselfReveal()
                        } else if loading || error == nil {
                            ProgressView("载入工作资料").frame(maxWidth: .infinity, minHeight: 160)
                                .metaselfReveal()
                        }
                    }
                    .metaselfAnimation(value: workspace != nil)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .padding(.bottom, 20)
                }
                .refreshable { await session.synchronize(); await load() }
            }
        }
        .metaselfSurface()
        .navigationTitle("工作")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: session.dataRevision) { await load() }
        .onChange(of: online) { _, online in if online { Task { await load() } } }
        .sheet(item: $editor) { kind in
            WorkEditor(kind: kind, profile: workspace?.profile, onSave: apply)
        }
    }

    @ViewBuilder
    private func profileSections(_ profile: WorkProfile?) -> some View {
        WorkSectionCard {
            profileHeader(.company, symbol: "building.2")
            if let company = profile?.companyName, !company.isEmpty {
                Text(company).font(.title2.weight(.semibold)).textSelection(.enabled)
            }
            let role = [profile?.department, profile?.role].compactMap { $0 }.filter { !$0.isEmpty }
            if !role.isEmpty {
                Text(role.joined(separator: " · ")).font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
            }
            if let joined = profile?.joinedOn, !joined.isEmpty {
                LabeledContent("入职时间", value: joined).font(.subheadline)
            }
            if profile?.companyName?.isEmpty != false && role.isEmpty && profile?.joinedOn?.isEmpty != false {
                Text("尚未填写公司档案").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
            }
        }

        ForEach([WorkEditorKind.stack, .study]) { kind in
            WorkSectionCard {
                profileHeader(kind, symbol: kind == .stack ? "laptopcomputer" : "graduationcap")
                let filled = kind.fields.compactMap { field -> (label: String, value: String)? in
                    guard let path = field.profilePath, let value = profile?[keyPath: path],
                          !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                    return (field.label, value)
                }
                if filled.isEmpty {
                    Text("尚未填写").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                }
                ForEach(filled, id: \.label) { field in
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        Text(field.label).font(.footnote.weight(.semibold)).foregroundStyle(MetaSelfStyle.accent)
                        Text(field.value).textSelection(.enabled).lineSpacing(4)
                    }
                }
            }
        }
    }

    private func profileHeader(_ kind: WorkEditorKind, symbol: String) -> some View {
        HStack(spacing: 12) {
            Label(kind.title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(MetaSelfStyle.accent)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            Button("编辑") { editor = kind }
                .font(.subheadline.weight(.medium))
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel("编辑" + kind.title)
        }
    }

    private func credentialSection(_ credentials: [WorkCredential]) -> some View {
        let photos = credentials.filter(\.isPhoto)
        let files = credentials.filter { !$0.isPhoto }
        return VStack(spacing: 16) {
            credentialSummary(count: credentials.count)
            if !photos.isEmpty { WorkCredentialGallery(photos: photos) }
            if !files.isEmpty { credentialFiles(files) }
        }
    }

    private func credentialSummary(count: Int) -> some View {
        WorkSectionCard {
            Label("证件夹", systemImage: "person.text.rectangle")
                .font(.headline).foregroundStyle(MetaSelfStyle.accent)
                .accessibilityAddTraits(.isHeader)
            Text("\(count) 份")
                .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                .monospacedDigit()
            Button {
                editor = .credential
            } label: {
                Label("添加证件", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(MetaSelfStyle.selection, in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(MetaSelfStyle.accent)
            .opacity(online ? 1 : 0.55)
            if count == 0 {
                Text("还没有证件").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
            }
        }
    }

    private func credentialFiles(_ files: [WorkCredential]) -> some View {
        WorkSectionCard {
            Text("文件").font(.headline).accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
                ForEach(files) { item in
                    Divider()
                    NavigationLink {
                        WorkCredentialScreen(item: item)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "doc.text").foregroundStyle(MetaSelfStyle.accent)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                                if item.name != item.originalName {
                                    Text(item.originalName)
                                        .font(.footnote).foregroundStyle(MetaSelfStyle.secondary).lineLimit(2)
                                }
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                                .foregroundStyle(MetaSelfStyle.secondary).accessibilityHidden(true)
                        }
                        .padding(.vertical, 12)
                        .frame(minHeight: 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("work-credential-file-" + item.id)
                }
            }
        }
    }

    private func load() async {
        guard let active = session.active, let id = session.sessionID, !loading else { return }
        let cache = AppCache(context: modelContext)
        let scope = "work-workspace:\(active.scope)"
        let loadRevision = revision
        if workspace == nil { workspace = try? cache.load(WorkWorkspace.self, scope: scope) }

        loading = true
        error = nil
        defer { loading = false }
        do {
            let fresh = try await session.authorized { api, token in try await api.workWorkspace(accessToken: token) }
            try Task.checkCancellation()
            guard id == session.sessionID, revision == loadRevision else { return }
            workspace = fresh
            try? cache.save(fresh, scope: scope)
        } catch {
            if !Task.isCancelled && id == session.sessionID {
                self.error = appErrorMessage(error)
            }
        }
    }

    private func apply(_ kind: WorkEditorKind, fields: [String: String], file: URL?, photoID: UUID) async throws {
        guard let active = session.active, let id = session.sessionID, workspace != nil else {
            throw CancellationError()
        }
        switch kind {
        case .company, .stack, .study:
            let profile = try await session.authorized { api, token in
                try await api.updateWorkProfile(fields: fields, accessToken: token)
            }
            guard id == session.sessionID else { throw CancellationError() }
            workspace?.profile = profile
        case .credential:
            guard let file else { throw WorkCredentialError.unsupportedFile }
            let item = try await session.authorized { api, token in
                try await api.uploadWorkCredential(name: fields["name", default: ""], file: file, photoID: photoID, accessToken: token)
            }
            guard id == session.sessionID else { throw CancellationError() }
            workspace?.credentials.removeAll { $0.id == item.id }
            workspace?.credentials.insert(item, at: 0)
        }
        revision += 1
        if let workspace {
            try? AppCache(context: modelContext).save(workspace, scope: "work-workspace:\(active.scope)")
        }
    }
}

private enum WorkEditorKind: String, Identifiable {
    case company, stack, study, credential
    var id: String { rawValue }

    var title: String {
        switch self {
        case .company: "公司"
        case .stack: "技术"
        case .study: "学习经历"
        case .credential: "添加证件"
        }
    }

    struct Field: Identifiable {
        let id: String
        let label: String
        let multiline: Bool
        let profilePath: KeyPath<WorkProfile, String?>?

        init(_ id: String, _ label: String, multiline: Bool = false, path: KeyPath<WorkProfile, String?>? = nil) {
            self.id = id
            self.label = label
            self.multiline = multiline
            self.profilePath = path
        }
    }

    var fields: [Field] {
        switch self {
        case .company:
            [.init("companyName", "公司", path: \.companyName), .init("department", "部门", path: \.department),
             .init("role", "角色", path: \.role), .init("joinedOn", "入职时间", path: \.joinedOn)]
        case .stack:
            [.init("proficient", "会", multiline: true, path: \.proficient),
             .init("learning", "在学", multiline: true, path: \.learning),
             .init("retired", "不用了", multiline: true, path: \.retired)]
        case .study:
            [.init("studyHistory", "过往", multiline: true, path: \.studyHistory)]
        case .credential:
            [.init("name", "名称")]
        }
    }
}

@MainActor
private struct WorkEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @State private var fields: [String: String]
    @State private var attachment: WorkCredentialAttachment?
    @State private var photoID = UUID()
    @State private var photoSelection: PhotosPickerItem?
    @State private var importing = false
    @State private var dirty = false
    @State private var confirmingDiscard = false
    @State private var saving = false
    @State private var error: String?
    let kind: WorkEditorKind
    let onSave: (WorkEditorKind, [String: String], URL?, UUID) async throws -> Void

    private var busy: Bool { saving || photoSelection != nil }

    init(kind: WorkEditorKind, profile: WorkProfile?, onSave: @escaping (WorkEditorKind, [String: String], URL?, UUID) async throws -> Void) {
        self.kind = kind
        self.onSave = onSave
        _fields = State(initialValue: Dictionary(uniqueKeysWithValues: kind.fields.map { field in
            let value = field.profilePath.flatMap { profile?[keyPath: $0] } ?? ""
            return (field.id, value)
        }))
    }

    var body: some View {
        NavigationStack {
            Form {
                ForEach(kind.fields) { field in
                    let value = Binding(
                        get: { fields[field.id, default: ""] },
                        set: { fields[field.id] = $0 }
                    )
                    if field.multiline {
                        TextField(field.label, text: value, axis: .vertical).lineLimit(2...8)
                    } else {
                        TextField(field.label, text: value)
                    }
                }
                if kind == .credential {
                    Section {
                        Button("从文件选择", systemImage: "folder") { importing = true }
                            .accessibilityIdentifier("work-credential-files")
                        PhotosPicker(selection: $photoSelection, matching: .images, preferredItemEncoding: .compatible) {
                            Label("从照片选择", systemImage: "photo")
                        }
                        .accessibilityIdentifier("work-credential-photos")
                        if let attachment {
                            if attachment.isPhoto {
                                NavigationLink {
                                    PhotoViewer(title: attachment.displayName) { .file(attachment.url) }
                                        .navigationTitle(attachment.displayName)
                                        .navigationBarTitleDisplayMode(.inline)
                                } label: {
                                    Label(attachment.displayName, systemImage: "photo")
                                }
                                .accessibilityIdentifier("work-credential-attachment")
                            } else {
                                Label(attachment.displayName, systemImage: "checkmark.circle")
                                    .foregroundStyle(MetaSelfStyle.secondary)
                                    .accessibilityIdentifier("work-credential-attachment")
                            }
                        }
                        if photoSelection != nil { ProgressView("正在准备照片") }
                    } header: {
                        Text("附件")
                    } footer: {
                        if attachment?.isPhoto == true {
                            Text("照片上传后保存在手机和服务器，无法从证件中移除。")
                        } else {
                            Text("支持 PDF、图片、办公文档、TXT 和 ZIP，单文件不超过 25 MB。")
                        }
                    }
                    .metaselfRowSurface()
                }
                if let error { Text(error).foregroundStyle(.secondary) }
                if saving { ProgressView("保存中") }
            }.metaselfSurface()
            .disabled(busy)
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if dirty { confirmingDiscard = true } else { dismiss() }
                    }.disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await save() } }
                        .disabled(busy || !valid)
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
                switch result {
                case .success(let url): attachment = .file(url); error = nil
                case .failure(let error as CocoaError) where error.code == .userCancelled: break
                case .failure(let error): self.error = appErrorMessage(error)
                }
            }
            .task(id: photoSelection) {
                if let photoSelection { await preparePhoto(photoSelection) }
            }
            .draftDismissProtection(dirty: dirty, busy: busy, confirming: $confirmingDiscard) { dismiss() }
            .onChange(of: fields) { _, _ in draftDidChange() }
            .onChange(of: attachment?.url) { _, _ in draftDidChange() }
        }
    }

    private func draftDidChange() {
        dirty = true
        photoID = UUID()
    }

    private var valid: Bool {
        let hasText = fields.values.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        switch kind {
        case .credential: return hasText && attachment != nil
        default: return true
        }
    }

    private func preparePhoto(_ selection: PhotosPickerItem) async {
        defer { if photoSelection == selection { photoSelection = nil } }
        error = nil
        do {
            guard let photo = try await selection.loadTransferable(type: ImportedPhotoFile.self) else {
                error = "无法读取所选照片，请重新选择。"
                return
            }
            try Task.checkCancellation()
            attachment = .photo(photo)
        } catch is CancellationError {
            return
        } catch let issue as WorkCredentialError {
            error = issue.localizedDescription
        } catch {
            self.error = "无法读取所选照片，请重新选择。"
        }
    }

    private func save() async {
        guard !busy else { return }
        saving = true
        error = nil
        defer { saving = false }
        do {
            try await onSave(kind, fields, attachment?.url, photoID)
            dismiss()
        } catch {
            self.error = appErrorMessage(error)
        }
    }
}

private enum WorkCredentialAttachment {
    case file(URL)
    case photo(ImportedPhotoFile)

    var url: URL {
        switch self {
        case .file(let url): url
        case .photo(let photo): photo.url
        }
    }

    var displayName: String {
        isPhoto ? "已选照片" : url.lastPathComponent
    }

    var isPhoto: Bool {
        switch self {
        case .photo:
            return true
        case .file(let url):
            return UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true
        }
    }
}

@MainActor
private struct WorkCredentialScreen: View {
    @Environment(AppSession.self) private var session
    @State private var download: WorkCredentialDownload?
    @State private var preview: URL?
    @State private var loading = false
    @State private var error: String?
    let item: WorkCredential

    var body: some View {
        List {
            Section {
                LabeledContent("文件名", value: item.originalName)
                LabeledContent("大小", value: ByteCountFormatter.string(fromByteCount: Int64(item.sizeBytes), countStyle: .file))
                LabeledContent("上传日期") { Text(item.createdAt, format: .dateTime.year().month().day()) }
            }.metaselfRowSurface()
            Section {
                if let download {
                    if QLPreviewController.canPreview(download.url as NSURL) {
                        Button("预览文件", systemImage: "doc.text.magnifyingglass") { preview = download.url }
                    }
                    ShareLink(item: download.url) { Label("共享或另存", systemImage: "square.and.arrow.up") }
                } else {
                    Button("下载文件", systemImage: "arrow.down.circle") { Task { await loadFile() } }
                        .disabled(loading)
                }
                if loading { ProgressView("下载中") }
                if let error { Text(error).foregroundStyle(.secondary) }
            }.metaselfRowSurface()
        }.metaselfSurface()
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .quickLookPreview($preview)
        .onChange(of: session.sessionID) { _, _ in preview = nil; download = nil }
    }

    private func loadFile() async {
        guard !loading, let id = session.sessionID else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let result = try await session.authorized { api, token in
                try await api.downloadWorkCredential(item, accessToken: token)
            }
            try Task.checkCancellation()
            guard id == session.sessionID else { return }
            download = result
        } catch {
            if !Task.isCancelled && id == session.sessionID { self.error = appErrorMessage(error) }
        }
    }
}


struct WorkSectionCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(MetaSelfStyle.border, lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
    }
}

// MARK: - 工作 · 项目（默认 Tab）

struct WorkProject: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    // 基础信息
    var name: String = ""
    var period: String = ""
    var role: String = ""
    var isStarred: Bool = false
    // 业务信息
    var background: String = ""
    var coreFeatures: String = ""
    // 技术信息
    var techStack: String = ""
    var responsibilities: String = ""
    var technicalChallenges: String = ""
    // 经验沉淀
    var outcomes: String = ""
    var lessonsLearned: String = ""
    var updatedAt: Date = .now

    enum CodingKeys: String, CodingKey {
        case id, name, period, role, isStarred, background, coreFeatures, techStack, responsibilities, technicalChallenges, outcomes, lessonsLearned, updatedAt
    }

    init(
        id: UUID = UUID(),
        name: String = "",
        period: String = "",
        role: String = "",
        isStarred: Bool = false,
        background: String = "",
        coreFeatures: String = "",
        techStack: String = "",
        responsibilities: String = "",
        technicalChallenges: String = "",
        outcomes: String = "",
        lessonsLearned: String = "",
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.period = period
        self.role = role
        self.isStarred = isStarred
        self.background = background
        self.coreFeatures = coreFeatures
        self.techStack = techStack
        self.responsibilities = responsibilities
        self.technicalChallenges = technicalChallenges
        self.outcomes = outcomes
        self.lessonsLearned = lessonsLearned
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        period = try c.decodeIfPresent(String.self, forKey: .period) ?? ""
        role = try c.decodeIfPresent(String.self, forKey: .role) ?? ""
        isStarred = try c.decodeIfPresent(Bool.self, forKey: .isStarred) ?? false
        background = try c.decodeIfPresent(String.self, forKey: .background) ?? ""
        coreFeatures = try c.decodeIfPresent(String.self, forKey: .coreFeatures) ?? ""
        techStack = try c.decodeIfPresent(String.self, forKey: .techStack) ?? ""
        responsibilities = try c.decodeIfPresent(String.self, forKey: .responsibilities) ?? ""
        technicalChallenges = try c.decodeIfPresent(String.self, forKey: .technicalChallenges) ?? ""
        outcomes = try c.decodeIfPresent(String.self, forKey: .outcomes) ?? ""
        lessonsLearned = try c.decodeIfPresent(String.self, forKey: .lessonsLearned) ?? ""
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }
}

@MainActor
private struct WorkProjectsTab: View {
    @Environment(AppSession.self) private var session
    @Environment(\.modelContext) private var modelContext
    @State private var projects: [WorkProject] = []
    @State private var loadedScope: String?
    @State private var creating = false
    @State private var error: String?

    private var cacheScope: String {
        "work-projects:\(session.active?.scope ?? "local")"
    }

    private var sortedProjects: [WorkProject] {
        projects.sorted { lhs, rhs in
            if lhs.isStarred != rhs.isStarred { return lhs.isStarred }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if let error {
                    TactileStatusBanner(errorText: error)
                }

                if projects.isEmpty {
                    TactileCard(
                        radius: HomeStyle.canvasRadius,
                        padding: 28,
                        spacing: 14,
                        ambientGlow: MetaSelfStyle.mint,
                        showDotGrid: true
                    ) {
                        VStack(spacing: 12) {
                            HomeGlowIcon(symbol: "folder.badge.gearshape", tint: MetaSelfStyle.mint, size: 24)
                            Text("还没有项目记录")
                                .font(.headline.weight(.medium))
                                .foregroundStyle(MetaSelfStyle.ink)
                            Button {
                                creating = true
                            } label: {
                                Label("新增项目", systemImage: "plus")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.ink)
                                    .padding(.horizontal, 18)
                                    .frame(minHeight: 44)
                                    .tactileSurface(
                                        MetaSelfStyle.surfaceElevated,
                                        radius: 22,
                                        ambientGlow: MetaSelfStyle.mint,
                                        glowRadius: 72,
                                        isElevated: true
                                    )
                            }
                            .buttonStyle(MetaSelfHomePressStyle())
                            .accessibilityIdentifier("work-project-add-empty")
                        }
                        .frame(maxWidth: .infinity, minHeight: 132)
                    }
                } else {
                    ForEach(sortedProjects) { project in
                        NavigationLink {
                            WorkProjectDetailScreen(
                                project: project,
                                onSave: { updated in save(updated) },
                                onDelete: { target in delete(target) }
                            )
                        } label: {
                            WorkProjectListRow(project: project)
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .accessibilityIdentifier("work-project-item-" + project.id.uuidString)
                    }
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 6)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("新增项目", systemImage: "plus") { creating = true }
                    .labelStyle(.iconOnly)
                    .accessibilityIdentifier("work-project-add")
            }
        }
        .sheet(isPresented: $creating) {
            WorkProjectEditor(project: nil, onSave: { save($0) }, onDelete: nil)
        }
        .task(id: cacheScope) { load() }
    }

    private func load() {
        let scope = cacheScope
        guard loadedScope != scope else { return }
        loadedScope = scope
        do {
            projects = try AppCache(context: modelContext).load([WorkProject].self, scope: scope) ?? []
            error = nil
        } catch {
            self.error = "无法读取本机项目记录。"
        }
    }

    private func save(_ item: WorkProject) {
        var next = item
        next.updatedAt = .now
        if let index = projects.firstIndex(where: { $0.id == next.id }) {
            projects[index] = next
        } else {
            projects.insert(next, at: 0)
        }
        persist()
    }

    private func delete(_ item: WorkProject) {
        projects.removeAll { $0.id == item.id }
        persist()
    }

    private func persist() {
        do {
            try AppCache(context: modelContext).save(projects, scope: cacheScope)
            error = nil
        } catch {
            self.error = "无法保存本机项目记录。"
        }
    }
}

/// 项目列表行：严格仅展示「项目名称」与「项目周期」。
private struct WorkProjectListRow: View {
    let project: WorkProject

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    if project.isStarred {
                        Image(systemName: "star.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MetaSelfStyle.amber)
                            .accessibilityLabel("已星标")
                    } else {
                        Circle()
                            .fill(MetaSelfStyle.mint)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                    }
                    Text(project.name)
                        .font(.headline)
                        .foregroundStyle(MetaSelfStyle.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                let period = project.period.trimmingCharacters(in: .whitespacesAndNewlines)
                Text(period.isEmpty ? "未填写项目周期" : period)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TactileChevronBadge()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(minHeight: 62)
        .tactileSurface(
            MetaSelfStyle.surface,
            radius: HomeStyle.rowRadius,
            ambientGlow: project.isStarred ? MetaSelfStyle.amber : MetaSelfStyle.mint,
            glowCenter: .topLeading,
            glowRadius: 96
        )
    }
}

/// 项目详情页：展示全部 4 大信息模块、10 个字段。
@MainActor
private struct WorkProjectDetailScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var project: WorkProject
    @State private var editing = false
    let onSave: (WorkProject) -> Void
    let onDelete: (WorkProject) -> Void

    init(project: WorkProject, onSave: @escaping (WorkProject) -> Void, onDelete: @escaping (WorkProject) -> Void) {
        _project = State(initialValue: project)
        self.onSave = onSave
        self.onDelete = onDelete
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // 1. 基础信息
                TactileCard(
                    radius: HomeStyle.canvasRadius,
                    padding: 20,
                    spacing: 12,
                    ambientGlow: MetaSelfStyle.mint,
                    isElevated: true,
                    showDotGrid: true
                ) {
                    TactileSectionHeader(title: "基础信息", symbol: "folder.badge.gearshape", tint: MetaSelfStyle.mint) {
                        Button {
                            project.isStarred.toggle()
                            onSave(project)
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            Image(systemName: project.isStarred ? "star.fill" : "star")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(project.isStarred ? MetaSelfStyle.amber : MetaSelfStyle.secondary)
                                .frame(width: 36, height: 36)
                                .tactileRecessed(radius: 18)
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                        .accessibilityLabel(project.isStarred ? "取消星标" : "设为星标")
                        .accessibilityIdentifier("work-project-star")
                    }
                    fieldRow(label: "项目名称", value: project.name, emphasize: true)
                    TactileDashedDivider()
                    fieldRow(label: "项目周期", value: project.period, monospaced: true)
                    TactileDashedDivider()
                    fieldRow(label: "担任角色", value: project.role)
                    TactileDashedDivider()
                    HStack {
                        Text("是否星标")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(MetaSelfStyle.secondary)
                        Spacer()
                        Text(project.isStarred ? "已星标（置顶）" : "未星标")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(project.isStarred ? MetaSelfStyle.amber : MetaSelfStyle.muted)
                    }
                }

                // 2. 业务信息
                TactileCard(ambientGlow: MetaSelfStyle.info) {
                    TactileSectionHeader(title: "业务信息", symbol: "briefcase", tint: MetaSelfStyle.info) { EmptyView() }
                    fieldBlock(label: "项目背景", value: project.background)
                    TactileDashedDivider()
                    fieldBlock(label: "核心功能", value: project.coreFeatures)
                }

                // 3. 技术信息
                TactileCard(ambientGlow: MetaSelfStyle.violet) {
                    TactileSectionHeader(title: "技术信息", symbol: "cpu", tint: MetaSelfStyle.violet) { EmptyView() }
                    fieldBlock(label: "技术栈", value: project.techStack)
                    TactileDashedDivider()
                    fieldBlock(label: "个人职责", value: project.responsibilities)
                    TactileDashedDivider()
                    fieldBlock(label: "技术难点", value: project.technicalChallenges)
                }

                // 4. 经验沉淀
                TactileCard(ambientGlow: MetaSelfStyle.amber) {
                    TactileSectionHeader(title: "经验沉淀", symbol: "sparkles", tint: MetaSelfStyle.amber) { EmptyView() }
                    fieldBlock(label: "项目成果", value: project.outcomes)
                    TactileDashedDivider()
                    fieldBlock(label: "经验总结", value: project.lessonsLearned)
                }
            }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.top, 10)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .metaselfSurface()
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") { editing = true }
                    .accessibilityIdentifier("work-project-edit")
            }
        }
        .sheet(isPresented: $editing) {
            WorkProjectEditor(
                project: project,
                onSave: { updated in
                    project = updated
                    onSave(updated)
                },
                onDelete: { target in
                    onDelete(target)
                    dismiss()
                }
            )
        }
    }

    private func fieldRow(label: String, value: String, emphasize: Bool = false, monospaced: Bool = false) -> some View {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(MetaSelfStyle.secondary)
            Text(trimmed.isEmpty ? "未填写" : trimmed)
                .font(emphasize ? .title3.weight(.semibold) : .body)
                .foregroundStyle(trimmed.isEmpty ? MetaSelfStyle.muted : MetaSelfStyle.ink)
                .modifier(OptionalMonospacedDigitModifier(enabled: monospaced))
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func fieldBlock(label: String, value: String) -> some View {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.secondary)
            Text(trimmed.isEmpty ? "未填写" : trimmed)
                .font(.body)
                .foregroundStyle(trimmed.isEmpty ? MetaSelfStyle.muted : MetaSelfStyle.ink)
                .lineSpacing(4)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct OptionalMonospacedDigitModifier: ViewModifier {
    let enabled: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.monospacedDigit() } else { content }
    }
}

@MainActor
private struct WorkProjectEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: WorkProject
    @State private var confirmingDiscard = false
    @State private var confirmingDelete = false

    private let initial: WorkProject
    private let isNew: Bool
    private let onSave: (WorkProject) -> Void
    private let onDelete: ((WorkProject) -> Void)?

    init(project: WorkProject?, onSave: @escaping (WorkProject) -> Void, onDelete: ((WorkProject) -> Void)?) {
        let base = project ?? WorkProject()
        self.initial = base
        self._draft = State(initialValue: base)
        self.isNew = project == nil
        self.onSave = onSave
        self.onDelete = onDelete
    }

    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isDirty: Bool { draft != initial }

    var body: some View {
        NavigationStack {
            Form {
                Section("基础信息") {
                    TextField("项目名称（必填）", text: $draft.name)
                        .accessibilityIdentifier("work-project-name")
                    TextField("项目周期（如 2025.03 – 2026.01）", text: $draft.period)
                        .accessibilityIdentifier("work-project-period")
                    TextField("担任角色（全栈开发、后端开发、技术负责人等）", text: $draft.role)
                    Toggle(isOn: $draft.isStarred) {
                        Label("是否星标", systemImage: draft.isStarred ? "star.fill" : "star")
                            .foregroundStyle(draft.isStarred ? MetaSelfStyle.amber : MetaSelfStyle.ink)
                    }
                    .tint(MetaSelfStyle.amber)
                    .accessibilityIdentifier("work-project-starred-toggle")
                }.metaselfRowSurface()

                Section("业务信息") {
                    TextField("项目背景（为什么做这个项目，解决什么业务问题）", text: $draft.background, axis: .vertical)
                        .lineLimit(3...8)
                    TextField("核心功能（项目包含的主要功能模块）", text: $draft.coreFeatures, axis: .vertical)
                        .lineLimit(3...8)
                }.metaselfRowSurface()

                Section("技术信息") {
                    TextField("技术栈（编程语言、框架、中间件、数据库等）", text: $draft.techStack, axis: .vertical)
                        .lineLimit(2...6)
                    TextField("个人职责（自己负责的工作内容）", text: $draft.responsibilities, axis: .vertical)
                        .lineLimit(3...8)
                    TextField("技术难点（遇到的技术问题及解决方案）", text: $draft.technicalChallenges, axis: .vertical)
                        .lineLimit(3...10)
                }.metaselfRowSurface()

                Section("经验沉淀") {
                    TextField("项目成果（业务价值、性能提升、交付成果）", text: $draft.outcomes, axis: .vertical)
                        .lineLimit(3...8)
                    TextField("经验总结（技术积累、经验教训与反思）", text: $draft.lessonsLearned, axis: .vertical)
                        .lineLimit(3...8)
                }.metaselfRowSurface()

                if !isNew, onDelete != nil {
                    Section {
                        Button("删除项目", role: .destructive) { confirmingDelete = true }
                    }.metaselfRowSurface()
                }
            }
            .metaselfSurface()
            .navigationTitle(isNew ? "新增项目" : "编辑项目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if isDirty { confirmingDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var saved = draft
                        saved.name = trimmedName
                        onSave(saved)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(trimmedName.isEmpty)
                    .accessibilityIdentifier("work-project-save")
                }
            }
            .draftDismissProtection(dirty: isDirty, busy: false, confirming: $confirmingDiscard) { dismiss() }
            .confirmationDialog("删除这条项目记录？", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    onDelete?(initial)
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
        }
    }
}
