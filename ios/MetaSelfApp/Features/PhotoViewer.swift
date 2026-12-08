import ImageIO
import MetaSelfCore
import Photos
import PhotosUI
import SwiftUI
import UIKit

enum PhotoSource: Sendable {
    case bytes(Data)
    case file(URL, owner: (any Sendable)? = nil)
    case live(RelationLivePhotoFiles, owner: (any Sendable)? = nil)

    var isLive: Bool {
        if case .live = self { return true }
        return false
    }

    func thumbnail(maxPixels: Int) async -> CGImage? {
        await decode(maxPixels: maxPixels)?.image
    }

    fileprivate func decode(maxPixels: Int) async -> DecodedPhoto? {
        await Task.detached(priority: .userInitiated) {
            defer { withExtendedLifetime(self) {} }
            let source: CGImageSource?
            switch self {
            case let .bytes(data):
                source = CGImageSourceCreateWithData(data as CFData, nil)
            case let .file(url, _):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let file = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                return Self.decode(file, maxPixels: maxPixels)
            case let .live(files, _):
                guard let file = CGImageSourceCreateWithURL(files.still as CFURL, nil) else { return nil }
                return Self.decode(file, maxPixels: maxPixels)
            }
            guard let source else { return nil }
            return Self.decode(source, maxPixels: maxPixels)
        }.value
    }

    nonisolated private static func decode(_ source: CGImageSource, maxPixels: Int) -> DecodedPhoto? {
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return DecodedPhoto(image: image, format: CGImageSourceGetType(source) as String?)
    }

    fileprivate func saveToPhotos(format: String?, fallback: UIImage) async throws {
        defer { withExtendedLifetime(self) {} }
        if case let .live(files, _) = self {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, fileURL: files.still, options: nil)
                request.addResource(with: .pairedVideo, fileURL: files.video, options: nil)
            }
            return
        }
        do {
            switch self {
            case let .bytes(data):
                try await PHPhotoLibrary.shared().performChanges {
                    let options = PHAssetResourceCreationOptions()
                    options.uniformTypeIdentifier = format
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: options)
                }
            case let .file(url, _):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                try await PHPhotoLibrary.shared().performChanges {
                    let options = PHAssetResourceCreationOptions()
                    options.uniformTypeIdentifier = format
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: options)
                }
            case .live:
                break
            }
        } catch let error as PHPhotosError where error.code == .invalidResource {
            // Keep the original resource whenever Photos can import it.
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: fallback)
            }
        }
    }

    @MainActor
    fileprivate func loadLivePhoto() async -> PHLivePhoto? {
        guard case let .live(files, _) = self else { return nil }
        defer { withExtendedLifetime(self) {} }
        return await withCheckedContinuation { continuation in
            PHLivePhoto.request(withResourceFileURLs: [files.still, files.video], placeholderImage: nil,
                                targetSize: .zero, contentMode: .aspectFit) { photo, info in
                guard info[PHLivePhotoInfoIsDegradedKey] as? Bool != true else { return }
                continuation.resume(returning: photo)
            }
        }
    }
}

private struct DecodedPhoto: Sendable {
    let image: CGImage
    let format: String?
}

@MainActor
struct PhotoPager<Item: Identifiable, Page: View>: View {
    let photos: [Item]
    let title: (Item) -> String
    let page: (Item) -> Page
    @State private var selection: Item.ID

    init(photos: [Item], initial: Item, title: @escaping (Item) -> String, @ViewBuilder page: @escaping (Item) -> Page) {
        self.photos = photos
        self.title = title
        self.page = page
        _selection = State(initialValue: initial.id)
    }

    var body: some View {
        let index = photos.firstIndex { $0.id == selection } ?? 0
        VStack(spacing: 0) {
            if photos.count > 1 {
                Text("\(index + 1) / \(photos.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.vertical, 8)
                    .accessibilityLabel("第 \(index + 1) 张，共 \(photos.count) 张")
            }
            TabView(selection: $selection) {
                ForEach(photos) { photo in
                    page(photo).tag(photo.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .background(PhotoViewer.background.ignoresSafeArea())
        .navigationTitle(photos.indices.contains(index) ? title(photos[index]) : "照片")
        .navigationBarTitleDisplayMode(.inline)
    }
}

@MainActor
struct PhotoViewer: View {
    static let background = Color(white: 0.07)

    let title: String
    var imageIdentifier = "photo-viewer-image"
    var caption = ""
    var date: Date? = nil
    var expectsLive = false
    var captionIsNote = false
    let load: () async throws -> PhotoSource

    @Environment(AppSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var photo: LoadedPhoto?
    @State private var problem: String?
    @State private var attempt = 0
    @State private var saving = false
    @State private var saved = false
    @State private var saveProblem: String?
    @State private var playbackRequest = 0

    private struct LoadedPhoto {
        let source: PhotoSource
        let image: UIImage
        let format: String?
        let live: PHLivePhoto?
    }

    private struct LoadKey: Equatable {
        let session: UUID?
        let online: Bool
        let attempt: Int
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let photo {
                    PhotoZoomView(image: photo.image, livePhoto: photo.live, title: title, identifier: imageIdentifier,
                                  playbackRequest: playbackRequest,
                                  allowAnimation: !reduceMotion, canSave: canSave(photo), save: startSave)
                        .overlay(alignment: .topLeading) {
                            if photo.live != nil {
                                Button {
                                    playbackRequest += 1
                                } label: {
                                    Label("实况", systemImage: "livephoto")
                                        .font(.footnote.weight(.semibold))
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: 44)
                                        .background(.black.opacity(0.62), in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("长按实况标记可保存到相册")
                                .accessibilityIdentifier("photo-viewer-live")
                                .contextMenu { saveMenu(photo) }
                                .accessibilityAction(named: Text("保存到相册")) { startSave() }
                                .padding(12)
                            } else if expectsLive || photo.source.isLive {
                                Label("实况暂不可用", systemImage: "livephoto.slash")
                                    .font(.footnote)
                                    .padding(12)
                            }
                        }
                } else if let problem {
                    ContentUnavailableView {
                        Label("无法打开照片", systemImage: "photo")
                    } description: {
                        Text(problem)
                    } actions: {
                        Button("重试") { attempt += 1 }
                            .buttonStyle(.bordered)
                    }
                } else {
                    ProgressView("正在打开照片")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                if saving || saved {
                    Label(saved ? "已保存到相册" : "正在保存", systemImage: saved ? "checkmark" : "clock")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.72), in: Capsule())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(saved ? "已保存到相册" : "正在保存")
                        .accessibilityIdentifier("photo-viewer-save-status")
                        .padding(.bottom, 12)
                        .allowsHitTesting(false)
                }
            }

            if (photo != nil || captionIsNote) && (!caption.isEmpty || date != nil) {
                VStack(spacing: 4) {
                    if !caption.isEmpty {
                        ViewThatFits(in: .vertical) {
                            Text(caption).fixedSize(horizontal: false, vertical: true)
                            ScrollView { Text(caption).frame(maxWidth: .infinity, alignment: captionIsNote ? .leading : .center) }
                                .frame(height: 104)
                        }
                        .multilineTextAlignment(captionIsNote ? .leading : .center)
                        .frame(maxWidth: .infinity, alignment: captionIsNote ? .leading : .center)
                        .frame(maxHeight: 104)
                    }
                    if let date {
                        Text(date, format: .dateTime.year().month().day())
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.72))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(captionIsNote ? Color(white: 0.13) : .clear)
            }
        }
        .background(Self.background.ignoresSafeArea())
        .foregroundStyle(.white)
        .tint(.white)
        .environment(\.colorScheme, .dark)
        .task(id: LoadKey(session: session.sessionID, online: session.isNetworkAvailable, attempt: attempt)) {
            if photo == nil || (expectsLive && photo?.source.isLive == false && session.isNetworkAvailable) { await openPhoto() }
        }
        .onChange(of: session.sessionID) { _, _ in
            photo = nil
            saved = false
        }
        .alert("无法保存照片", isPresented: Binding(
            get: { saveProblem != nil },
            set: { if !$0 { saveProblem = nil } }
        )) {
            Button("好", role: .cancel) { saveProblem = nil }
        } message: {
            Text(saveProblem ?? "")
        }
    }

    private func openPhoto() async {
        problem = nil
        do {
            let source = try await load()
            guard let decoded = await source.decode(maxPixels: 4_096) else { throw APIError.invalidResponse }
            try Task.checkCancellation()
            let live = await source.loadLivePhoto()
            try Task.checkCancellation()
            photo = LoadedPhoto(source: source, image: UIImage(cgImage: decoded.image), format: decoded.format, live: live)
        } catch {
            if !Task.isCancelled { problem = appErrorMessage(error) }
        }
    }

    private func startSave() {
        Task { await savePhoto() }
    }

    private func canSave(_ photo: LoadedPhoto) -> Bool {
        !saving && !saved && (!(expectsLive || photo.source.isLive) || photo.live != nil)
    }

    @ViewBuilder
    private func saveMenu(_ photo: LoadedPhoto) -> some View {
        if canSave(photo) {
            Button("保存到相册", systemImage: "square.and.arrow.down", action: startSave)
        }
    }

    private func savePhoto() async {
        guard let photo, canSave(photo), let identity = session.sessionID else { return }
        saving = true
        defer { saving = false }
        let access = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard session.sessionID == identity else { return }
        guard access == .authorized || access == .limited else {
            saveProblem = "请在系统设置中允许 MetaSelf 添加照片。"
            return
        }
        do {
            try await photo.source.saveToPhotos(format: photo.format, fallback: photo.image)
            if session.sessionID == identity { saved = true }
        } catch {
            if session.sessionID == identity { saveProblem = "照片未保存，请重试。" }
        }
    }
}

private struct PhotoZoomView: UIViewRepresentable {
    let image: UIImage
    let livePhoto: PHLivePhoto?
    let title: String
    let identifier: String
    let playbackRequest: Int
    let allowAnimation: Bool
    let canSave: Bool
    let save: () -> Void

    func makeUIView(context: Context) -> ZoomingPhotoScrollView { ZoomingPhotoScrollView() }

    func updateUIView(_ view: ZoomingPhotoScrollView, context: Context) {
        view.updateImage(image, title: title, identifier: identifier)
        view.allowAnimation = allowAnimation
        view.save = canSave ? save : nil
        view.updateLivePhoto(livePhoto, playbackRequest: playbackRequest)
    }
}

// UIScrollView keeps the pinch centered on the fingers and supplies native pan momentum.
private final class ZoomingPhotoScrollView: UIScrollView, UIScrollViewDelegate, UIContextMenuInteractionDelegate {
    private let artwork = UIImageView()
    private let liveView = PHLivePhotoView()
    private lazy var saveMenuInteraction = UIContextMenuInteraction(delegate: self)
    private var lastPlaybackRequest = 0
    private var lastViewport: CGSize = .zero
    var allowAnimation = true
    var save: (() -> Void)?

    init() {
        super.init(frame: .zero)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 4
        contentInsetAdjustmentBehavior = .never
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        panGestureRecognizer.isEnabled = false
        artwork.contentMode = .scaleAspectFit
        artwork.isUserInteractionEnabled = true
        artwork.isAccessibilityElement = true
        artwork.accessibilityTraits = .image
        artwork.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "放大") { [weak self] _ in self?.adjustZoom(factor: 2); return true },
            UIAccessibilityCustomAction(name: "缩小") { [weak self] _ in self?.adjustZoom(factor: 0.5); return true },
            UIAccessibilityCustomAction(name: "保存到相册") { [weak self] _ in
                guard let save = self?.save else { return false }
                save()
                return true
            },
        ]
        artwork.addInteraction(saveMenuInteraction)
        liveView.contentMode = .scaleAspectFit
        liveView.isUserInteractionEnabled = true
        liveView.isAccessibilityElement = false
        liveView.isHidden = true
        liveView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        artwork.addSubview(liveView)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        doubleTap.numberOfTapsRequired = 2
        artwork.addGestureRecognizer(doubleTap)
        addSubview(artwork)
    }

    required init?(coder: NSCoder) { nil }

    func updateImage(_ image: UIImage, title: String, identifier: String) {
        artwork.accessibilityLabel = title
        artwork.accessibilityIdentifier = identifier
        if artwork.image !== image {
            artwork.image = image
            lastViewport = .zero
            setNeedsLayout()
        }
    }

    func updateLivePhoto(_ photo: PHLivePhoto?, playbackRequest: Int) {
        if liveView.livePhoto !== photo {
            liveView.stopPlayback()
            liveView.livePhoto = photo
            liveView.isHidden = photo == nil
            liveView.frame = artwork.bounds
            if photo != nil {
                artwork.removeInteraction(saveMenuInteraction)
            } else if !artwork.interactions.contains(where: { $0 === saveMenuInteraction }) {
                artwork.addInteraction(saveMenuInteraction)
            }
        }
        if playbackRequest != lastPlaybackRequest {
            lastPlaybackRequest = playbackRequest
            if photo != nil { liveView.startPlayback(with: .full) }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let image = artwork.image, bounds.width > 0, bounds.height > 0, bounds.size != lastViewport else { return }
        lastViewport = bounds.size
        let fit = min(bounds.width / image.size.width, bounds.height / image.size.height)
        setZoomScale(minimumZoomScale, animated: false)
        artwork.frame = CGRect(origin: .zero, size: CGSize(width: image.size.width * fit, height: image.size.height * fit))
        contentSize = artwork.frame.size
        centerPhoto()
        contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top)
        updateZoomAccessibility()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { artwork }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerPhoto()
        // At fit size, give horizontal swipes back to the enclosing photo gallery.
        let canPan = zoomScale > minimumZoomScale + 0.01
        if panGestureRecognizer.isEnabled != canPan { panGestureRecognizer.isEnabled = canPan }
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        updateZoomAccessibility()
    }

    private func centerPhoto() {
        let x = max(0, (bounds.width - contentSize.width) / 2)
        let y = max(0, (bounds.height - contentSize.height) / 2)
        let inset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
        if contentInset != inset { contentInset = inset }
    }

    private func updateZoomAccessibility() {
        artwork.accessibilityValue = Int((zoomScale * 100).rounded()).formatted() + "%"
    }

    @objc private func toggleZoom(_ recognizer: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: allowAnimation)
        } else {
            magnify(to: 2, at: recognizer.location(in: artwork))
        }
        if !allowAnimation { updateZoomAccessibility() }
    }

    private func adjustZoom(factor: CGFloat) {
        let center = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: artwork)
        magnify(to: min(maximumZoomScale, max(minimumZoomScale, zoomScale * factor)), at: center)
        if !allowAnimation { updateZoomAccessibility() }
    }

    private func magnify(to scale: CGFloat, at point: CGPoint) {
        let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
        let origin = CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2)
        zoom(to: CGRect(origin: origin, size: size), animated: allowAnimation)
    }

    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard save != nil else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            UIMenu(children: [
                UIAction(title: "保存到相册", image: UIImage(systemName: "square.and.arrow.down")) { [weak self] _ in
                    self?.save?()
                },
            ])
        }
    }
}
