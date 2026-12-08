import AVKit
import MetaSelfCore
import SwiftUI
import UniformTypeIdentifiers
import WebKit

@MainActor
struct PlayVideoScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(Connectivity.self) private var connectivity
    @State private var playlist: PlayVideoPage?
    @State private var selection: PlayVideo?
    @State private var editor: Editor?
    @State private var busy = false
    @State private var message: String?

    private enum Editor: Identifiable {
        case upload
        case edit(PlayVideo)

        var id: String {
            switch self {
            case .upload: "upload"
            case .edit(let video): video.id
            }
        }
    }

    var body: some View {
        List {
            if let selection {
                Section {
                    PlayVideoPlayer(video: selection)
                        .id(selection.id)
                }.metaselfRowSurface()
                .listRowInsets(EdgeInsets())
            }

            Section("片单") {
                if busy && playlist == nil { ProgressView("正在加载视频") }
                if let message {
                    Text(message).foregroundStyle(.secondary)
                    Button("重试") { Task { await reload() } }.disabled(busy)
                }
                if playlist?.videos.isEmpty == true {
                    Text("还没有视频").foregroundStyle(.secondary)
                    Button("上传视频", systemImage: "square.and.arrow.up") { editor = .upload }
                        .disabled(busy || !connectivity.isOnline)
                }
                ForEach(playlist?.videos ?? []) { video in
                    HStack(spacing: 12) {
                        Button {
                            selection = video
                        } label: {
                            HStack(spacing: 10) {
                                Text(video.category.rawValue)
                                    .font(.footnote.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .foregroundStyle(tint(video.category))
                                    .background(tint(video.category).opacity(0.12), in: Capsule())
                                Text(video.title)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if selection?.id == video.id {
                                    Image(systemName: "play.circle.fill")
                                        .accessibilityLabel("当前选中")
                                }
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            editor = .edit(video)
                        } label: {
                            Image(systemName: "pencil")
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("编辑\(video.title)")
                        .disabled(busy || !connectivity.isOnline)
                    }
                }
                if let playlist, playlist.totalPages > 1 {
                    HStack {
                        Button("上一页") { Task { await reload(page: playlist.page - 1) } }
                            .buttonStyle(.borderless)
                            .disabled(busy || playlist.page == 1)
                        Spacer()
                        Text("第 \(playlist.page) / \(playlist.totalPages) 页")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("下一页") { Task { await reload(page: playlist.page + 1) } }
                            .buttonStyle(.borderless)
                            .disabled(busy || playlist.page == playlist.totalPages)
                    }
                }
            }.metaselfRowSurface()
        }.metaselfSurface()
        .navigationTitle("视频")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("上传视频", systemImage: "square.and.arrow.up") { editor = .upload }
                .disabled(busy || !connectivity.isOnline)
        }
        .task(id: session.dataRevision) { await reload() }
        .refreshable { await session.synchronize(); await reload() }
        .sheet(item: $editor) { item in
            switch item {
            case .upload:
                PlayVideoEditor(video: nil) { file, title, category in
                    guard let file else { throw PlayVideoFileError.size }
                    let saved = try await session.authorized { api, token in
                        try await api.uploadPlayVideo(file: file, title: title, category: category, accessToken: token)
                    }
                    selection = saved
                    await reload(page: 1)
                }
            case .edit(let video):
                PlayVideoEditor(video: video) { _, title, category in
                    let saved = try await session.authorized { api, token in
                        try await api.updatePlayVideo(id: video.id, title: title, category: category, accessToken: token)
                    }
                    selection = saved
                    await reload()
                }
            }
        }
    }

    private func reload(page: Int? = nil) async {
        guard !busy else { return }
        let page = page ?? playlist?.page ?? 1
        let selectedID = selection?.id
        let sessionID = session.sessionID
        busy = true
        message = nil
        defer { busy = false }
        do {
            let fresh = try await session.authorized { api, token in
                try await api.playVideos(page: page, selectedID: selectedID, accessToken: token)
            }
            try Task.checkCancellation()
            guard sessionID == session.sessionID else { return }
            playlist = fresh
            if selectedID == selection?.id { selection = fresh.selected }
        } catch {
            if !Task.isCancelled { message = appErrorMessage(error) }
        }
    }

    private func tint(_ category: PlayVideoCategory) -> Color {
        switch category {
        case .practice: MetaSelfStyle.adaptive(0x355E8B, 0x9CC6F2)
        case .steady: MetaSelfStyle.adaptive(0x70518A, 0xD3B4EA)
        case .ideas: MetaSelfStyle.adaptive(0x955323, 0xF3BD8C)
        }
    }
}

private struct PlayVideoEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Connectivity.self) private var connectivity
    @State private var title: String
    @State private var category: PlayVideoCategory
    @State private var file: URL?
    @State private var confirming = false
    @State private var importing = false
    @State private var saving = false
    @State private var problem: String?
    private let video: PlayVideo?
    private let save: (URL?, String, PlayVideoCategory) async throws -> Void

    init(video: PlayVideo?, save: @escaping (URL?, String, PlayVideoCategory) async throws -> Void) {
        self.video = video
        self.save = save
        _title = State(initialValue: video?.title ?? "")
        _category = State(initialValue: video?.category ?? .ideas)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField(video == nil ? "标题（可使用文件名）" : "标题", text: $title)
                Picker("视频分类", selection: $category) {
                    ForEach(PlayVideoCategory.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                if video == nil {
                    Button(file?.lastPathComponent ?? "选择视频文件") { importing = true }
                    Text("MP4、WebM、MOV，单个文件最多 500 MB。").foregroundStyle(.secondary)
                }
                if saving { ProgressView(video == nil ? "正在上传视频" : "正在保存") }
                if let problem { Text(problem).foregroundStyle(.red) }
            }.metaselfSurface()
            .disabled(saving)
            .navigationTitle(video == nil ? "上传视频" : "编辑视频")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if changed { confirming = true } else { dismiss() }
                    }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(video == nil ? "上传" : "保存") { Task { await submit() } }
                        .disabled(saving || !connectivity.isOnline || !isValid)
                }
            }
        }
        .interactiveDismissDisabled(saving || changed)
        .confirmationDialog("放弃未保存的修改？", isPresented: $confirming, titleVisibility: .visible) {
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: allowedTypes) { result in
            switch result {
            case .success(let url):
                file = url
                problem = nil
            case .failure(let error):
                problem = appErrorMessage(error)
            }
        }
    }

    private var changed: Bool {
        title != (video?.title ?? "") || category != (video?.category ?? .ideas) || file != nil
    }

    private var allowedTypes: [UTType] {
        [.mpeg4Movie, .quickTimeMovie] + [UTType(filenameExtension: "webm")].compactMap { $0 }
    }

    private var isValid: Bool {
        let length = title.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count
        return length <= 80 && (video == nil ? file != nil : length > 0)
    }

    private func submit() async {
        guard isValid, !saving else { return }
        saving = true
        problem = nil
        defer { saving = false }
        do {
            try await save(file, title.trimmingCharacters(in: .whitespacesAndNewlines), category)
            dismiss()
        } catch {
            problem = (error as? PlayVideoFileError)?.errorDescription ?? appErrorMessage(error)
        }
    }
}

private struct PlayVideoPlayer: View {
    @Environment(AppSession.self) private var session
    let video: PlayVideo
    @State private var download: PlayVideoDownload?
    @State private var problem: String?
    @State private var retry = 0

    var body: some View {
        VStack(spacing: 8) {
            Text(video.title).font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let download {
                if download.url.pathExtension == "webm" {
                    LocalWebMPlayer(download: download)
                        .frame(height: 240)
                } else {
                    LocalNativeVideoPlayer(download: download)
                        .frame(height: 240)
                }
            } else if let problem {
                Text(problem).foregroundStyle(.secondary)
                Button("重新加载视频") { retry += 1 }.buttonStyle(.borderless)
            } else {
                ProgressView("正在加载视频").frame(maxWidth: .infinity, minHeight: 92)
            }
        }
        .padding()
        .task(id: retry) {
            guard download == nil else { return }
            problem = nil
            do {
                let local = try await session.authorized { api, token in
                    try await api.downloadPlayVideo(video, accessToken: token)
                }
                try Task.checkCancellation()
                download = local
            } catch OfflineError.unavailable {
                problem = "此视频尚未下载。联网播放一次后，即可在本机离线播放。"
            } catch {
                if !Task.isCancelled { problem = appErrorMessage(error) }
            }
        }
    }
}

private struct LocalNativeVideoPlayer: View {
    let download: PlayVideoDownload
    @State private var player: AVPlayer
    @State private var status: AVPlayerItem.Status = .unknown

    init(download: PlayVideoDownload) {
        self.download = download
        _player = State(initialValue: AVPlayer(url: download.url))
    }

    var body: some View {
        if let item = player.currentItem {
            Group {
                if status == .failed {
                    ContentUnavailableView("无法播放此视频", systemImage: "exclamationmark.circle")
                } else {
                    VideoPlayer(player: player)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("视频播放器")
                        .accessibilityValue(status == .readyToPlay ? "可播放" : "正在载入")
                        .accessibilityIdentifier("play-video-player")
                        .onDisappear { player.pause() }
                }
            }
            .onReceive(item.publisher(for: \.status)) { status in
                self.status = status
            }
        }
    }
}

@MainActor
private struct LocalWebMPlayer: UIViewRepresentable {
    let download: PlayVideoDownload

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let directory = download.url.deletingLastPathComponent()
        let page = directory.appendingPathComponent("player.html")
        let html = """
            <!doctype html><html lang="zh"><meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <style>body{margin:0;background:#000;color:#fff}video{display:block;width:100vw;height:100vh}</style>
            <video aria-label="视频播放器" controls playsinline src="video.webm"></video>
            <script>document.querySelector('video').addEventListener('error',function(){this.replaceWith('无法播放此视频')})</script>
            </html>
            """
        do {
            try html.write(to: page, atomically: true, encoding: .utf8)
            webView.loadFileURL(page, allowingReadAccessTo: directory)
        } catch {
            webView.loadHTMLString("<p>无法打开本地视频。</p>", baseURL: nil)
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
