import MetaSelfCore
import PhotosUI
import QuickLook
import SwiftUI
import UniformTypeIdentifiers
import SwiftData

@MainActor
struct WorkWorkspaceScreen: View {
    private enum Segment: String, CaseIterable {
        case profile = "档案", credentials = "证件", assets = "工作资产"
    }

    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @Environment(\.modelContext) private var modelContext
    @State private var segment = Segment.profile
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
                    case .profile: MetaSelfStyle.info
                    case .credentials: MetaSelfStyle.amber
                    case .assets: MetaSelfStyle.violet
                    }
                },
                containerIdentifier: "work-sections"
            ) { segment = $0 }
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 10)

            if segment == .assets {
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
                            if segment == .profile {
                                profileSections(workspace.profile)
                            } else {
                                credentialSection(workspace.credentials)
                            }
                        } else if loading || error == nil {
                            ProgressView("载入工作资料").frame(maxWidth: .infinity, minHeight: 160)
                        }
                    }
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
            .disabled(!online)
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
                        .disabled(busy || !valid || (kind == .credential && (!connectivity.isOnline || !session.isNetworkAvailable)))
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
