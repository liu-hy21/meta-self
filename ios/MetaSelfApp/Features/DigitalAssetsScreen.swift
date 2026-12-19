import MetaSelfCore
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct DigitalAssetsScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @State private var assets: [DigitalAsset]?
    @State private var loading = false
    @State private var problem: String?
    @State private var showingUpload = false
    @State private var query = ""
    @State private var kind: DigitalAssetFamily?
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
                    ProgressView("正在载入数字资产").frame(maxWidth: .infinity, minHeight: 160)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .padding(.bottom, 20)
        }
        .metaselfSurface()
        .navigationTitle("数字资产")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: session.dataRevision) { await load() }
        .refreshable { await load(refresh: true) }
        .onChange(of: online) { _, value in
            if value { Task { await load(refresh: true) } }
        }
        .sheet(isPresented: $showingUpload) {
            DigitalAssetsUploadSheet { item in
                var current = assets ?? []
                current.removeAll { $0.id == item.id }
                current.insert(item, at: 0)
                assets = current
                revision += 1
                if online {
                    Task { await session.synchronize() }
                }
            }
        }
    }

    private func overview(_ assets: [DigitalAsset]) -> some View {
        WorkSectionCard {
            Label("数字资产库", systemImage: "cube.transparent")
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
                Text(digitalAssetSize(assets.reduce(Int64(0)) { $0 + Int64($1.sizeBytes) }))
                    .font(.footnote)
                    .foregroundStyle(MetaSelfStyle.secondary)
            } else {
                Text("收纳 3D 模型（STL / STEP / 3MF / OBJ / USDZ）、HTML 网页及各类大文件，单文件支持最高 500 MB。")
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
            .buttonStyle(MetaSelfHomePressStyle())
            .accessibilityIdentifier("digital-assets-upload")
            if !online {
                Label("离线可上传文件，联网后自动分片同步", systemImage: "wifi.slash")
                    .font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
            }
        }
    }

    private func files(_ assets: [DigitalAsset]) -> some View {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let options = Set(assets.map(DigitalAssetFamily.init))
        let matches = assets.filter { item in
            (kind == nil || DigitalAssetFamily(item) == kind)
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

            if options.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterChip("全部", selected: kind == nil) { kind = nil }
                        ForEach(DigitalAssetFamily.allCases.filter { options.contains($0) }) { family in
                            filterChip(family.title, selected: kind == family) { kind = family }
                        }
                    }
                }
            }

            if matches.isEmpty {
                Text("没有匹配的文件")
                    .font(.subheadline)
                    .foregroundStyle(MetaSelfStyle.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(matches) { item in
                        NavigationLink {
                            DigitalAssetDetailScreen(asset: item) { deletedID in
                                assets.first(where: { $0.id == deletedID }).map { _ in
                                    self.assets?.removeAll { $0.id == deletedID }
                                }
                            }
                        } label: {
                            assetRow(item)
                        }
                        .buttonStyle(MetaSelfHomePressStyle())
                    }
                }
            }
        }
    }

    private func filterChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(selected ? MetaSelfStyle.onAccent : MetaSelfStyle.ink)
                .background(selected ? MetaSelfStyle.accent : MetaSelfStyle.background, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func assetRow(_ item: DigitalAsset) -> some View {
        let family = DigitalAssetFamily(item)
        let ext = item.fileExtension.isEmpty ? "FILE" : item.fileExtension.uppercased()
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(family.accent.opacity(0.14))
                    .frame(width: 42, height: 42)
                Image(systemName: family.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(family.accent)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(item.originalName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.ink)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text(ext)
                        .font(.caption2.monospaced().weight(.semibold))
                        .foregroundStyle(family.accent)
                    Text(digitalAssetSize(Int64(item.sizeBytes)))
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                    if item.id.hasPrefix("local-") {
                        Text("待同步")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(MetaSelfStyle.amber)
                    }
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .background(MetaSelfStyle.background.opacity(0.72), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func load(refresh: Bool = false) async {
        loading = true
        problem = nil
        defer { loading = false }
        do {
            assets = try await session.authorized { try await $0.digitalAssets(accessToken: $1, refresh: refresh) }
        } catch {
            if assets == nil { assets = [] }
        }
    }
}

private struct DigitalAssetsUploadSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    @State private var showingPicker = false
    @State private var uploading = false
    @State private var problem: String?

    let onUploaded: (DigitalAsset) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(MetaSelfStyle.mint.opacity(0.14))
                            .frame(width: 64, height: 64)
                        Image(systemName: "cube.transparent")
                            .font(.title.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.mint)
                    }
                    Text("上传数字资产")
                        .font(.title3.weight(.semibold))
                    Text("支持 STL、STEP、3MF、OBJ、USDZ、GLB、HTML、压缩包等任意格式，单文件最大 500 MB。超过 16 MB 自动分片上传。")
                        .font(.subheadline)
                        .foregroundStyle(MetaSelfStyle.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)

                if uploading {
                    ProgressView("正在保存到本机…")
                        .padding(.vertical, 12)
                } else {
                    Button {
                        showingPicker = true
                    } label: {
                        Label("从「文件」选择", systemImage: "folder")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .foregroundStyle(MetaSelfStyle.onAccent)
                            .background(MetaSelfStyle.accent, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                }

                if let problem {
                    Text(problem)
                        .font(.footnote)
                        .foregroundStyle(MetaSelfStyle.hardwareRed)
                        .multilineTextAlignment(.center)
                }

                Spacer()
            }
            .padding(24)
            .background(MetaSelfStyle.background)
            .navigationTitle("上传文件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                        .disabled(uploading)
                }
            }
            .fileImporter(isPresented: $showingPicker, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
                switch result {
                case let .success(urls):
                    if let url = urls.first {
                        Task { await handlePicked(url) }
                    }
                case let .failure(error):
                    problem = error.localizedDescription
                }
            }
        }
    }

    private func handlePicked(_ url: URL) async {
        uploading = true
        problem = nil
        defer { uploading = false }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let item = try await session.authorized {
                try await $0.uploadDigitalAsset(fileURL: url, originalName: url.lastPathComponent, accessToken: $1)
            }
            onUploaded(item)
            dismiss()
        } catch {
            problem = appErrorMessage(error)
        }
    }
}

private struct DigitalAssetDetailScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    @State private var downloaded = false
    @State private var busy = false
    @State private var problem: String?
    @State private var activeDownload: DigitalAssetDownload?
    @State private var previewURL: URL?
    @State private var markdownPreview = false
    @State private var shareURL: URL?
    @State private var confirmingDelete = false

    let asset: DigitalAsset
    let onDeleted: (String) -> Void

    var body: some View {
        let family = DigitalAssetFamily(asset)
        ScrollView {
            VStack(spacing: 16) {
                WorkSectionCard {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(family.accent.opacity(0.14))
                                .frame(width: 52, height: 52)
                            Image(systemName: family.symbol)
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(family.accent)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(asset.originalName)
                                .font(.headline)
                                .textSelection(.enabled)
                            Text("\(family.title) · \(digitalAssetSize(Int64(asset.sizeBytes)))")
                                .font(.subheadline)
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                    }

                    Divider().overlay(MetaSelfStyle.border)

                    LabeledContent("上传时间", value: asset.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.subheadline)
                    LabeledContent("本机缓存", value: downloaded ? "已保存" : "未下载")
                        .font(.subheadline)
                    LabeledContent("SHA-256", value: String(asset.sha256.prefix(12)))
                        .font(.subheadline.monospaced())
                }

                WorkSectionCard {
                    Button {
                        Task { await openPreview() }
                    } label: {
                        HStack {
                            Label("预览文件", systemImage: "eye")
                            Spacer()
                            if busy { ProgressView().controlSize(.small) }
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .padding(.horizontal, 14)
                        .foregroundStyle(MetaSelfStyle.onAccent)
                        .background(MetaSelfStyle.accent, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .disabled(busy)

                    Button {
                        Task { await openShare() }
                    } label: {
                        Label("导出 / 用其他应用打开", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(MetaSelfStyle.ink)
                            .background(MetaSelfStyle.background, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .disabled(busy)

                    Button(role: .destructive) {
                        confirmingDelete = true
                    } label: {
                        Label("删除文件", systemImage: "trash")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(MetaSelfStyle.hardwareRed)
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)

                    if let problem {
                        Text(problem)
                            .font(.footnote)
                            .foregroundStyle(MetaSelfStyle.hardwareRed)
                    }
                }
            }
            .padding(20)
        }
        .metaselfSurface()
        .navigationTitle("文件详情")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            downloaded = (try? await session.authorized { client, _ in
                await client.hasDownloadedDigitalAsset(asset)
            }) ?? false
        }
        .quickLookPreview($previewURL)
        .sheet(isPresented: $markdownPreview) {
            if let activeDownload {
                NavigationStack {
                    DigitalMarkdownPreview(url: activeDownload.url)
                        .navigationTitle(asset.originalName)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("完成") { markdownPreview = false }
                            }
                        }
                }
            }
        }
        .sheet(isPresented: Binding(get: { shareURL != nil }, set: { if !$0 { shareURL = nil } })) {
            if let shareURL {
                DigitalAssetShareSheet(items: [shareURL])
                    .presentationDetents([.medium, .large])
            }
        }
        .confirmationDialog("删除这个数字资产？", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("确认删除", role: .destructive) { Task { await deleteAsset() } }
            Button("取消", role: .cancel) {}
        }
    }

    private func ensureDownload() async -> DigitalAssetDownload? {
        if let activeDownload { return activeDownload }
        busy = true
        problem = nil
        defer { busy = false }
        do {
            let dl = try await session.authorized { try await $0.downloadDigitalAsset(asset, accessToken: $1) }
            activeDownload = dl
            downloaded = true
            return dl
        } catch {
            problem = appErrorMessage(error)
            return nil
        }
    }

    private func openPreview() async {
        if let dl = await ensureDownload() {
            if ["md", "markdown", "mdown", "mkd"].contains(dl.url.pathExtension.lowercased()) {
                markdownPreview = true
            } else if QLPreviewController.canPreview(dl.url as NSURL) {
                previewURL = dl.url
            } else {
                problem = "系统无法预览此文件，请使用导出功能打开。"
            }
        }
    }

    private func openShare() async {
        if let dl = await ensureDownload() {
            shareURL = dl.url
        }
    }

    private func deleteAsset() async {
        busy = true
        problem = nil
        defer { busy = false }
        do {
            try await session.authorized { try await $0.deleteDigitalAsset(asset, accessToken: $1) }
            await session.refreshOfflineStatus()
            onDeleted(asset.id)
            dismiss()
        } catch {
            problem = appErrorMessage(error)
        }
    }
}

private struct DigitalAssetShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private enum DigitalAssetFamily: String, CaseIterable, Identifiable {
    case model3D, web, archive, document, media, other

    var id: String { rawValue }

    init(_ asset: DigitalAsset) {
        switch asset.fileExtension {
        case "stl", "obj", "usdz", "glb", "gltf", "fbx", "3mf", "step", "stp", "iges", "igs", "blend", "ply", "dae", "gcode", "scad", "f3d":
            self = .model3D
        case "html", "htm", "xhtml", "svg":
            self = .web
        case "zip", "tar", "gz", "tgz", "7z", "rar":
            self = .archive
        case "pdf", "md", "markdown", "txt", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "csv", "json":
            self = .document
        case "png", "jpg", "jpeg", "heic", "webp", "gif", "mp4", "mov", "mp3", "wav":
            self = .media
        default:
            self = .other
        }
    }

    var title: String {
        switch self {
        case .model3D: "3D 模型"
        case .web: "网页"
        case .archive: "压缩包"
        case .document: "文档"
        case .media: "媒体"
        case .other: "其他"
        }
    }

    var symbol: String {
        switch self {
        case .model3D: "cube.transparent"
        case .web: "globe"
        case .archive: "doc.zipper"
        case .document: "doc.text"
        case .media: "photo"
        case .other: "doc"
        }
    }

    var accent: Color {
        switch self {
        case .model3D: MetaSelfStyle.mint
        case .web: MetaSelfStyle.info
        case .archive: MetaSelfStyle.amber
        case .document: MetaSelfStyle.violet
        case .media: MetaSelfStyle.coral
        case .other: MetaSelfStyle.secondary
        }
    }
}

private func digitalAssetSize(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

private struct DigitalMarkdownPreview: View {
    let url: URL
    @State private var content: AttributedString?
    @State private var failure: String?

    var body: some View {
        ScrollView {
            if let content {
                Text(content)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            } else if let failure {
                Text(failure).padding()
            } else {
                ProgressView().padding()
            }
        }
        .metaselfSurface()
        .task {
            do {
                let source = try String(contentsOf: url, encoding: .utf8)
                content = (try? AttributedString(markdown: source, options: .init(interpretedSyntax: .full))) ?? AttributedString(source)
            } catch {
                failure = "无法读取 Markdown 文件。"
            }
        }
    }
}
