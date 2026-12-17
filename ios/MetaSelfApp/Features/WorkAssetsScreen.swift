import MetaSelfCore
import PDFKit
import QuickLook
import SwiftUI
import UniformTypeIdentifiers
import Vision

@MainActor
struct WorkAssetsScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    private enum SectionTab: String, CaseIterable, Identifiable {
        case logs
        case files

        var id: String { rawValue }

        var title: String {
            switch self {
            case .logs: "日报"
            case .files: "文件库"
            }
        }

        var symbol: String {
            switch self {
            case .logs: "doc.text"
            case .files: "tray.full"
            }
        }
    }

    @State private var selectedTab: SectionTab = .logs
    @State private var assets: [WorkAsset]?
    @State private var loading = false
    @State private var problem: String?
    @State private var showingUpload = false
    @State private var query = ""
    @State private var kind: WorkAssetFamily?
    @State private var revision = 0

    private var online: Bool { connectivity.isOnline && session.isNetworkAvailable }
    private var logStore: WorkDailyLogStore {
        WorkDailyLogStore.shared(for: session.active?.scope ?? "default")
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                TactileSlidingTabs(
                    options: SectionTab.allCases,
                    selection: selectedTab,
                    title: \.title,
                    symbol: \.symbol,
                    dotColor: { $0 == .files ? MetaSelfStyle.info : MetaSelfStyle.mint },
                    identifier: { "work-assets-tab-\($0.rawValue)" }
                ) { selectedTab = $0 }

                if selectedTab == .files {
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
                } else {
                    WorkDailyLogSectionView(store: logStore)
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
            .accessibilityIdentifier("work-assets-upload")
            if !online {
                Label("离线可上传文件，联网后自动同步", systemImage: "wifi.slash")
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
                            WorkAssetDetail(item: item) { updated in
                                var current = self.assets ?? []
                                if let idx = current.firstIndex(where: { $0.id == updated.id }) {
                                    current[idx] = updated
                                    self.assets = current
                                    revision += 1
                                }
                            }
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
                HStack(spacing: 6) {
                    Text("\(item.fileExtension.isEmpty ? family.title : item.fileExtension.uppercased()) · \(workAssetSize(Int64(item.sizeBytes)))")
                        .font(.footnote)
                        .foregroundStyle(MetaSelfStyle.secondary)
                    WorkAssetParseBadge(isParsed: item.isParsed)
                }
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
                    Text("支持 Word、PDF、HTML、ZIP 等格式，每个文件最多 150 MB。")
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
                    Button(online ? "上传" : "离线保存") { Task { await upload() } }
                        .disabled(files.isEmpty || progress != nil)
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
        guard progress == nil, let sessionID = session.sessionID else { return }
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
    @Environment(Connectivity.self) private var connectivity
    @State private var currentItem: WorkAsset
    @State private var download: WorkAssetDownload?
    @State private var preview: URL?
    @State private var loading = false
    @State private var parsing = false
    @State private var markdown: String?
    @State private var parseError: String?
    @State private var problem: String?
    let onUpdated: (WorkAsset) -> Void

    init(item: WorkAsset, onUpdated: @escaping (WorkAsset) -> Void) {
        _currentItem = State(initialValue: item)
        self.onUpdated = onUpdated
    }

    private var online: Bool { connectivity.isOnline && session.isNetworkAvailable }

    private var markdownFilename: String {
        let base = (currentItem.originalName as NSString).deletingPathExtension
        return (base.isEmpty ? "document" : base) + ".md"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                WorkSectionCard {
                    HStack {
                        Label(WorkAssetFamily(currentItem).title, systemImage: WorkAssetFamily(currentItem).symbol)
                            .font(.subheadline.weight(.semibold)).foregroundStyle(MetaSelfStyle.accent)
                        Spacer()
                        WorkAssetParseBadge(isParsed: currentItem.isParsed)
                    }
                    Text(currentItem.originalName).font(.title2.weight(.semibold)).textSelection(.enabled)
                    LabeledContent("大小", value: workAssetSize(Int64(currentItem.sizeBytes)))
                    LabeledContent("上传日期") {
                        Text(currentItem.createdAt, format: .dateTime.year().month().day())
                    }
                    if let engine = currentItem.parserEngine {
                        LabeledContent("解析引擎", value: parserEngineLabel(engine))
                    }
                }

                // Markdown Parsing Card
                WorkSectionCard {
                    HStack {
                        Label("Markdown 解析", systemImage: "doc.plaintext")
                            .font(.headline)
                            .foregroundStyle(MetaSelfStyle.mint)
                        Spacer()
                        if currentItem.isParsed {
                            Text("原文件已保留")
                                .font(.caption)
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                    }

                    Button {
                        Task { await parseDocument() }
                    } label: {
                        HStack(spacing: 8) {
                            if parsing {
                                ProgressView().tint(MetaSelfStyle.onAccent)
                                Text("正在解析为 Markdown…")
                            } else {
                                Image(systemName: currentItem.isParsed ? "arrow.clockwise" : "sparkles")
                                Text(currentItem.isParsed ? "重新解析为 Markdown" : "解析为 Markdown")
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(MetaSelfStyle.onAccent)
                        .background(MetaSelfStyle.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(parsing)
                    .accessibilityIdentifier("work-asset-parse-button")

                    if let parseError {
                        Text(parseError)
                            .font(.footnote)
                            .foregroundStyle(MetaSelfStyle.hardwareRed)
                    }

                    if let markdown, !markdown.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(markdown)
                                .font(.footnote.monospaced())
                                .foregroundStyle(MetaSelfStyle.ink)
                                .lineLimit(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .tactileRecessed(radius: 12)

                            HStack(spacing: 12) {
                                NavigationLink {
                                    WorkAssetMarkdownViewer(title: markdownFilename, markdown: markdown)
                                } label: {
                                    Label("查看完整 .md", systemImage: "doc.text.magnifyingglass")
                                        .font(.subheadline.weight(.medium))
                                        .frame(minHeight: 40)
                                }

                                Spacer()

                                ShareLink(item: markdown, subject: Text(markdownFilename)) {
                                    Label("导出 .md", systemImage: "square.and.arrow.up")
                                        .font(.subheadline.weight(.medium))
                                        .frame(minHeight: 40)
                                }
                            }
                        }
                    }
                }

                // Original File Card
                WorkSectionCard {
                    Label("原文件", systemImage: "tray.full")
                        .font(.headline)
                        .foregroundStyle(MetaSelfStyle.ink)
                    if WorkAssetFamily(currentItem) == .image {
                        NavigationLink {
                            PhotoViewer(title: currentItem.originalName, imageIdentifier: "work-asset-full-photo") {
                                let attachment = try await downloadAttachment()
                                return .file(attachment.url, owner: attachment)
                            }
                            .navigationTitle(currentItem.originalName)
                            .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            Label("查看图片", systemImage: "photo").frame(minHeight: 44)
                        }
                    }
                    if let download {
                        if supportsPreview && QLPreviewController.canPreview(download.url as NSURL) {
                            Button("预览原文件", systemImage: "doc.text.magnifyingglass") { preview = download.url }
                                .frame(minHeight: 44)
                        }
                        ShareLink(item: download.url) {
                            Label("共享或另存原文件", systemImage: "square.and.arrow.up").frame(minHeight: 44)
                        }
                        Text("已存到本机，可离线打开")
                            .font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                    } else {
                        Button("下载原文件到手机", systemImage: "arrow.down.circle") { Task { await loadFile() } }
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
            guard let sessionID = session.sessionID else { return }
            if download == nil && !loading {
                let cached = try? await session.authorized { api, token in
                    try await api.disallowingNetwork(true).downloadWorkAsset(currentItem, accessToken: token)
                }
                if !Task.isCancelled, session.sessionID == sessionID, download == nil { download = cached }
            }
            if currentItem.isParsed && markdown == nil {
                if currentItem.isNativeMarkdown, let url = download?.url,
                   let text = try? String(contentsOf: url, encoding: .utf8) {
                    markdown = text
                } else {
                    let loaded = try? await session.authorized { api, token in
                        try await api.loadWorkAssetMarkdown(currentItem, accessToken: token)
                    }
                    if !Task.isCancelled, session.sessionID == sessionID { markdown = loaded }
                }
            }
        }
        .onChange(of: session.sessionID) { _, _ in preview = nil; download = nil }
    }

    private var supportsPreview: Bool {
        ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "md"].contains(currentItem.fileExtension)
    }

    private func parserEngineLabel(_ engine: String) -> String {
        switch engine {
        case "docling": "IBM Docling"
        case "markitdown": "Microsoft MarkItDown"
        case "mineru": "MinerU OCR"
        case "native-markdown": "原生 Markdown"
        case "apple-vision-ocr": "Apple Vision 神经 OCR"
        case "on-device-text": "本机文本解析"
        case "builtin-extractor": "内置文档解析器"
        default: engine
        }
    }

    private func downloadAttachment() async throws -> WorkAssetDownload {
        if let download { return download }
        guard let identity = session.sessionID else { throw CancellationError() }
        let result = try await session.authorized { api, token in
            try await api.downloadWorkAsset(currentItem, accessToken: token)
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

    private func parseDocument() async {
        guard !parsing, let sessionID = session.sessionID else { return }
        parsing = true
        parseError = nil
        defer { parsing = false }

        // 1. If online and synced with server, prefer SOTA server parser (Docling / MarkItDown / MinerU)
        if online && !currentItem.id.hasPrefix("local-") {
            do {
                let result = try await session.authorized { api, token in
                    try await api.parseWorkAssetOnServer(currentItem, accessToken: token)
                }
                guard session.sessionID == sessionID else { return }
                currentItem = result.asset
                markdown = result.markdown
                onUpdated(result.asset)
                return
            } catch {
                // Fall through to on-device parser if server is unreachable or unsupported
            }
        }

        // 2. On-device fallback (Markdown / Text / HTML / CSV / PDFKit + Apple Vision Neural OCR)
        do {
            let file = try await downloadAttachment()
            let (md, engine) = try await WorkAssetLocalParser.parse(url: file.url, originalName: currentItem.originalName)
            let updated = try await session.authorized { api, _ in
                try await api.saveLocalParsedWorkAsset(currentItem, markdown: md, engine: engine)
            }
            guard session.sessionID == sessionID else { return }
            currentItem = updated
            markdown = md
            onUpdated(updated)
        } catch {
            if session.sessionID == sessionID {
                parseError = error.localizedDescription
            }
        }
    }
}

private struct WorkAssetParseBadge: View {
    let isParsed: Bool

    var body: some View {
        Text(isParsed ? "已解析" : "未解析")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(isParsed ? MetaSelfStyle.mint : MetaSelfStyle.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(isParsed ? MetaSelfStyle.mint.opacity(0.14) : MetaSelfStyle.background, in: Capsule())
            .overlay {
                Capsule().strokeBorder(isParsed ? MetaSelfStyle.mint.opacity(0.35) : MetaSelfStyle.border, lineWidth: 0.6)
            }
    }
}

private struct WorkAssetMarkdownViewer: View {
    let title: String
    let markdown: String
    @State private var copied = false

    var body: some View {
        ScrollView {
            Text(markdown)
                .font(.subheadline.monospaced())
                .foregroundStyle(MetaSelfStyle.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
        }
        .metaselfSurface()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(copied ? "已复制" : "复制") {
                    UIPasteboard.general.string = markdown
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        copied = false
                    }
                }
                ShareLink(item: markdown, subject: Text(title)) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
    }
}

private enum WorkAssetLocalParser {
    enum ParseError: LocalizedError {
        case requiresServerParser(String)
        case unreadable

        var errorDescription: String? {
            switch self {
            case .requiresServerParser(let ext):
                "当前离线模式暂不支持本机解析 .\(ext) 文件，请连接服务端使用 Docling / MarkItDown 引擎解析。"
            case .unreadable:
                "无法读取该文件内容。"
            }
        }
    }

    static func parse(url: URL, originalName: String) async throws -> (String, String) {
        let ext = (originalName as NSString).pathExtension.lowercased()
        if ["md", "markdown", "mdx"].contains(ext) {
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { throw ParseError.unreadable }
            return (text, "native-markdown")
        }
        if ["txt", "log", "json", "yaml", "yml", "xml", "csv", "swift", "ts", "py", "sql"].contains(ext) {
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { throw ParseError.unreadable }
            return ("# \(originalName)\n\n\(text.trimmingCharacters(in: .whitespacesAndNewlines))\n", "on-device-text")
        }
        if ext == "html" || ext == "htm" {
            guard let raw = try? String(contentsOf: url, encoding: .utf8) else { throw ParseError.unreadable }
            let clean = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return ("# \(originalName)\n\n\(clean)\n", "on-device-text")
        }
        if ext == "pdf" {
            return try await parsePDF(url: url, title: originalName)
        }
        if ["png", "jpg", "jpeg", "heic", "webp"].contains(ext) {
            guard let data = try? Data(contentsOf: url), let image = UIImage(data: data), let cg = image.cgImage else {
                throw ParseError.unreadable
            }
            let text = try await recognizeText(in: cg)
            return ("# \(originalName)\n\n\(text)\n", "apple-vision-ocr")
        }
        throw ParseError.requiresServerParser(ext.isEmpty ? "file" : ext)
    }

    private static func parsePDF(url: URL, title: String) async throws -> (String, String) {
        guard let doc = PDFDocument(url: url) else { throw ParseError.unreadable }
        var sections = ["# \(title)", ""]
        var usedOCR = false
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            var text = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty {
                let bounds = page.bounds(for: .mediaBox)
                let scale: CGFloat = 2.0
                let renderer = UIGraphicsImageRenderer(size: CGSize(width: bounds.width * scale, height: bounds.height * scale))
                let img = renderer.image { ctx in
                    UIColor.white.setFill()
                    ctx.fill(CGRect(origin: .zero, size: CGSize(width: bounds.width * scale, height: bounds.height * scale)))
                    ctx.cgContext.scaleBy(x: scale, y: scale)
                    ctx.cgContext.translateBy(x: 0, y: bounds.height)
                    ctx.cgContext.scaleBy(x: 1, y: -1)
                    page.draw(with: .mediaBox, to: ctx.cgContext)
                }
                if let cg = img.cgImage {
                    text = (try? await recognizeText(in: cg)) ?? ""
                    if !text.isEmpty { usedOCR = true }
                }
            }
            sections.append("## 第 \(i + 1) 页")
            sections.append("")
            sections.append(text.isEmpty ? "_(本页无识别文本)_" : text)
            sections.append("")
        }
        return (sections.joined(separator: "\n"), usedOCR ? "apple-vision-ocr" : "on-device-text")
    }

    private static func recognizeText(in cgImage: CGImage) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { req, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                continuation.resume(returning: lines.joined(separator: "\n"))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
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
