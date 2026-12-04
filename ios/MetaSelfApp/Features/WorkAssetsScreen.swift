import MetaSelfCore
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct WorkAssetsScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @State private var assets: [WorkAsset]?
    @State private var loading = false
    @State private var problem: String?
    @State private var showingUpload = false
    @State private var query = ""
    @State private var kind: WorkAssetFamily?
    @State private var revision = 0

    private var online: Bool { connectivity.isOnline && session.isNetworkAvailable }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                if let problem {
                    WorkSectionCard {
                        Text(problem).font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
                        Button("重试") { Task { await load(refresh: true) } }
                            .disabled(loading || !online)
                    }
                }
                if let assets {
                    overview(assets)
                    if !assets.isEmpty { files(assets) }
                } else if loading || problem == nil {
                    ProgressView("正在载入工作资产").frame(maxWidth: .infinity, minHeight: 160)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .padding(.bottom, 20)
        }
        .metaselfSurface()
        .task(id: session.dataRevision) { await load() }
        .refreshable { await load(refresh: true) }
        .onChange(of: online) { _, value in
            if value { Task { await load(refresh: true) } }
        }
        .sheet(isPresented: $showingUpload) {
            WorkAssetsUploadSheet { item in
                var current = assets ?? []
                current.removeAll { $0.id == item.id }
                current.insert(item, at: 0)
                assets = current
                revision += 1
            }
        }
    }

    private func overview(_ assets: [WorkAsset]) -> some View {
        WorkSectionCard {
            Label("文件库", systemImage: "tray.full")
                .font(.headline)
                .foregroundStyle(MetaSelfStyle.accent)
                .accessibilityAddTraits(.isHeader)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(assets.count)")
                    .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                Text("个文件").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
            }
            .accessibilityElement(children: .combine)
            if !assets.isEmpty {
                Text(workAssetSize(assets.reduce(Int64(0)) { $0 + Int64($1.sizeBytes) }))
                    .font(.footnote)
                    .foregroundStyle(MetaSelfStyle.secondary)
            } else {
                Text("把项目文档、网页和压缩包收进这里。")
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }
            Button {
                showingUpload = true
            } label: {
                Label("上传文件", systemImage: "arrow.up.document")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(MetaSelfStyle.onAccent)
                    .background(MetaSelfStyle.accent, in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .disabled(!online)
            .opacity(online ? 1 : 0.55)
            .accessibilityIdentifier("work-assets-upload")
            if !online {
                Label("离线可打开已下载的文件", systemImage: "wifi.slash")
                    .font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
            }
        }
    }

    private func files(_ assets: [WorkAsset]) -> some View {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let options = Set(assets.map(WorkAssetFamily.init))
        let matches = assets.filter { item in
            (kind == nil || WorkAssetFamily(item) == kind)
                && (search.isEmpty || item.originalName.localizedStandardContains(search))
        }
        return WorkSectionCard {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .accessibilityHidden(true)
                TextField("搜索文件名", text: $query, prompt: Text("搜索文件名").foregroundStyle(MetaSelfStyle.secondary))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .font(.subheadline)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 12))
            Menu {
                Picker("文件格式", selection: $kind) {
                    Text("全部格式").tag(nil as WorkAssetFamily?)
                    ForEach(WorkAssetFamily.allCases.filter { options.contains($0) || $0 == kind }) { option in
                        Text(option.title).tag(Optional(option))
                    }
                }
            } label: {
                Label(kind?.title ?? "全部格式", systemImage: "line.3.horizontal.decrease")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(MetaSelfStyle.accent)
                    .frame(minHeight: 44)
            }
            if matches.isEmpty {
                Text("没有匹配的文件").font(.subheadline).foregroundStyle(MetaSelfStyle.secondary)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(matches) { item in
                        Divider()
                        NavigationLink {
                            WorkAssetDetail(item: item)
                        } label: {
                            assetRow(item)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("work-asset-" + item.id)
                    }
                }
            }
        }
    }

    private func assetRow(_ item: WorkAsset) -> some View {
        let family = WorkAssetFamily(item)
        return HStack(spacing: 12) {
            Image(systemName: family.symbol)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(MetaSelfStyle.accent)
                .frame(width: 42, height: 44)
                .background(MetaSelfStyle.selection, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.originalName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .foregroundStyle(MetaSelfStyle.ink)
                Text("\(item.fileExtension.isEmpty ? family.title : item.fileExtension.uppercased()) · \(workAssetSize(Int64(item.sizeBytes)))")
                    .font(.footnote)
                    .foregroundStyle(MetaSelfStyle.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.secondary).accessibilityHidden(true)
        }
        .padding(.vertical, 12)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }

    private func load(refresh: Bool = false) async {
        guard !loading, let sessionID = session.sessionID else { return }
        let loadRevision = revision
        loading = true
        problem = nil
        defer { loading = false }
        do {
            let incoming = try await session.authorized { api, token in
                try await api.workAssets(accessToken: token, refresh: refresh)
            }
            try Task.checkCancellation()
            guard session.sessionID == sessionID, revision == loadRevision else { return }
            assets = incoming
        } catch {
            if !Task.isCancelled && session.sessionID == sessionID {
                problem = appErrorMessage(error)
            }
        }
    }
}

@MainActor
private struct WorkAssetsUploadSheet: View {
    struct Candidate: Identifiable {
        let id = UUID()
        let url: URL
        var problem: String?
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @State private var files: [Candidate] = []
    @State private var importing = false
    @State private var progress: String?
    @State private var problem: String?
    let uploaded: (WorkAsset) -> Void

    private var online: Bool { connectivity.isOnline && session.isNetworkAvailable }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button("从「文件」选择", systemImage: "folder") { importing = true }
                        .disabled(progress != nil)
                        .accessibilityIdentifier("work-assets-picker")
                    Text("支持 Word、PDF、HTML、ZIP 等格式，每个文件最多 50 MB。")
                        .font(.footnote)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }.metaselfRowSurface()
                if !files.isEmpty {
                    Section("待上传") {
                        ForEach(files) { candidate in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(candidate.url.lastPathComponent)
                                if let problem = candidate.problem {
                                    Text(problem).font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                                }
                            }
                        }
                        .onDelete { offsets in
                            if progress == nil { files.remove(atOffsets: offsets) }
                        }
                    }.metaselfRowSurface()
                }
                if let progress { ProgressView(progress) }
                if let problem { Text(problem).foregroundStyle(MetaSelfStyle.secondary) }
            }
            .metaselfSurface()
            .navigationTitle("上传工作资产")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.disabled(progress != nil)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("上传") { Task { await upload() } }
                        .disabled(files.isEmpty || progress != nil || !online)
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    problem = nil
                    for url in urls where !files.contains(where: { $0.url == url }) {
                        files.append(Candidate(url: url))
                    }
                case .failure(let error):
                    problem = appErrorMessage(error)
                }
            }
            .interactiveDismissDisabled(progress != nil)
        }
    }

    private func upload() async {
        guard progress == nil, online, let sessionID = session.sessionID else { return }
        let pending = files
        defer { progress = nil }
        for (index, file) in pending.enumerated() {
            guard session.sessionID == sessionID, !Task.isCancelled else { return }
            progress = "正在上传 \(index + 1) / \(pending.count)"
            do {
                let result = try await session.authorized { api, token in
                    try await api.uploadWorkAsset(file: file.url, operationID: file.id, accessToken: token)
                }
                guard session.sessionID == sessionID else { return }
                uploaded(result)
                files.removeAll { $0.id == file.id }
            } catch {
                if let index = files.firstIndex(where: { $0.id == file.id }) {
                    files[index].problem = appErrorMessage(error)
                }
            }
        }
        if files.isEmpty { dismiss() }
    }
}

@MainActor
private struct WorkAssetDetail: View {
    @Environment(AppSession.self) private var session
    @State private var download: WorkAssetDownload?
    @State private var preview: URL?
    @State private var loading = false
    @State private var problem: String?
    let item: WorkAsset

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                WorkSectionCard {
                    Label(WorkAssetFamily(item).title, systemImage: WorkAssetFamily(item).symbol)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(MetaSelfStyle.accent)
                    Text(item.originalName).font(.title2.weight(.semibold)).textSelection(.enabled)
                    LabeledContent("大小", value: workAssetSize(Int64(item.sizeBytes)))
                    LabeledContent("上传日期") {
                        Text(item.createdAt, format: .dateTime.year().month().day())
                    }
                }
                WorkSectionCard {
                    if WorkAssetFamily(item) == .image {
                        NavigationLink {
                            PhotoViewer(title: item.originalName, imageIdentifier: "work-asset-full-photo") {
                                let attachment = try await downloadAttachment()
                                return .file(attachment.url, owner: attachment)
                            }
                            .navigationTitle(item.originalName)
                            .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            Label("查看图片", systemImage: "photo").frame(minHeight: 44)
                        }
                    }
                    if let download {
                        if supportsPreview && QLPreviewController.canPreview(download.url as NSURL) {
                            Button("预览文件", systemImage: "doc.text.magnifyingglass") { preview = download.url }
                                .frame(minHeight: 44)
                        }
                        ShareLink(item: download.url) {
                            Label("共享或另存", systemImage: "square.and.arrow.up").frame(minHeight: 44)
                        }
                        Text("已存到本机，可离线打开")
                            .font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                    } else {
                        Button("下载到手机", systemImage: "arrow.down.circle") { Task { await loadFile() } }
                            .frame(minHeight: 44).disabled(loading)
                    }
                    if loading { ProgressView("下载中") }
                    if let problem { Text(problem).font(.subheadline).foregroundStyle(MetaSelfStyle.secondary) }
                }
            }
            .padding(20)
        }
        .metaselfSurface()
        .navigationTitle("文件详情")
        .navigationBarTitleDisplayMode(.inline)
        .quickLookPreview($preview)
        .task {
            guard download == nil, !loading, let sessionID = session.sessionID else { return }
            let cached = try? await session.authorized { api, token in
                try await api.disallowingNetwork(true).downloadWorkAsset(item, accessToken: token)
            }
            if !Task.isCancelled, session.sessionID == sessionID, download == nil { download = cached }
        }
        .onChange(of: session.sessionID) { _, _ in preview = nil; download = nil }
    }

    private var supportsPreview: Bool {
        ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "md"].contains(item.fileExtension)
    }

    private func downloadAttachment() async throws -> WorkAssetDownload {
        if let download { return download }
        guard let identity = session.sessionID else { throw CancellationError() }
        let result = try await session.authorized { api, token in
            try await api.downloadWorkAsset(item, accessToken: token)
        }
        try Task.checkCancellation()
        guard session.sessionID == identity else { throw CancellationError() }
        download = result
        return result
    }

    private func loadFile() async {
        guard !loading, let sessionID = session.sessionID else { return }
        loading = true
        problem = nil
        defer { loading = false }
        do {
            _ = try await downloadAttachment()
        } catch {
            if !Task.isCancelled && session.sessionID == sessionID { problem = appErrorMessage(error) }
        }
    }
}

private enum WorkAssetFamily: String, CaseIterable, Identifiable {
    case pdf, word, web, archive, sheet, presentation, image, other

    var id: Self { self }

    init(_ item: WorkAsset) {
        switch item.fileExtension {
        case "pdf": self = .pdf
        case "doc", "docx", "odt", "rtf": self = .word
        case "htm", "html": self = .web
        case "zip", "7z", "rar", "gz", "tar": self = .archive
        case "csv", "xls", "xlsx", "ods": self = .sheet
        case "ppt", "pptx", "odp": self = .presentation
        default:
            self = UTType(filenameExtension: item.fileExtension)?.conforms(to: .image) == true ? .image : .other
        }
    }

    var title: String {
        switch self {
        case .pdf: "PDF"
        case .word: "Word 文档"
        case .web: "网页"
        case .archive: "压缩包"
        case .sheet: "表格"
        case .presentation: "演示文稿"
        case .image: "图片"
        case .other: "其他文件"
        }
    }

    var symbol: String {
        switch self {
        case .pdf, .word: "doc.text"
        case .web: "chevron.left.forwardslash.chevron.right"
        case .archive: "archivebox"
        case .sheet: "tablecells"
        case .presentation: "rectangle.on.rectangle"
        case .image: "photo"
        case .other: "doc"
        }
    }
}

private func workAssetSize(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
