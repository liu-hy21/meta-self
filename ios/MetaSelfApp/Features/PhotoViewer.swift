import ImageIO
import MetaSelfCore
import Photos
import SwiftUI
import UIKit

enum PhotoSource: Sendable {
    case bytes(Data)
    case file(URL, owner: (any Sendable)? = nil)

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
            }
        } catch let error as PHPhotosError where error.code == .invalidResource {
            // Keep the original resource whenever Photos can import it.
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: fallback)
            }
        }
    }
}

private struct DecodedPhoto: Sendable {
    let image: CGImage
    let format: String?
}

@MainActor
struct PhotoViewer: View {
    static let background = Color(white: 0.07)

    let title: String
    var imageIdentifier = "photo-viewer-image"
    var saveIdentifier = "photo-viewer-save"
    var caption = ""
    var date: Date? = nil
    let load: () async throws -> PhotoSource

    @Environment(AppSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var photo: LoadedPhoto?
    @State private var problem: String?
    @State private var attempt = 0
    @State private var saving = false
    @State private var saved = false
    @State private var saveProblem: String?

    private struct LoadedPhoto {
        let source: PhotoSource
        let image: UIImage
        let format: String?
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
                    PhotoZoomView(image: photo.image, title: title, identifier: imageIdentifier,
                                  allowAnimation: !reduceMotion, canSave: !saving && !saved, save: startSave)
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

            if photo != nil {
                VStack(spacing: 4) {
                    if !caption.isEmpty {
                        ViewThatFits(in: .vertical) {
                            Text(caption).fixedSize(horizontal: false, vertical: true)
                            ScrollView { Text(caption).frame(maxWidth: .infinity) }
                                .frame(height: 104)
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxHeight: 104)
                    }
                    if let date {
                        Text(date, format: .dateTime.year().month().day())
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    Button(action: startSave) {
                        Label(saved ? "已保存到相册" : saving ? "正在保存" : "保存到相册",
                              systemImage: saved ? "checkmark" : "square.and.arrow.down")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(.white.opacity(0.10), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(saving || saved)
                    .accessibilityIdentifier(saveIdentifier)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        }
        .background(Self.background.ignoresSafeArea())
        .foregroundStyle(.white)
        .tint(.white)
        .environment(\.colorScheme, .dark)
        .task(id: LoadKey(session: session.sessionID, online: session.isNetworkAvailable, attempt: attempt)) {
            if photo == nil { await openPhoto() }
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
            photo = LoadedPhoto(source: source, image: UIImage(cgImage: decoded.image), format: decoded.format)
        } catch {
            if !Task.isCancelled { problem = appErrorMessage(error) }
        }
    }

    private func startSave() {
        Task { await savePhoto() }
    }

    private func savePhoto() async {
        guard let photo, !saving, !saved, let identity = session.sessionID else { return }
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
    let title: String
    let identifier: String
    let allowAnimation: Bool
    let canSave: Bool
    let save: () -> Void

    func makeUIView(context: Context) -> ZoomingPhotoScrollView { ZoomingPhotoScrollView() }

    func updateUIView(_ view: ZoomingPhotoScrollView, context: Context) {
        view.updateImage(image, title: title, identifier: identifier)
        view.allowAnimation = allowAnimation
        view.save = canSave ? save : nil
    }
}

// UIScrollView keeps the pinch centered on the fingers and supplies native pan momentum.
private final class ZoomingPhotoScrollView: UIScrollView, UIScrollViewDelegate, UIContextMenuInteractionDelegate {
    private let artwork = UIImageView()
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
        artwork.addInteraction(UIContextMenuInteraction(delegate: self))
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
