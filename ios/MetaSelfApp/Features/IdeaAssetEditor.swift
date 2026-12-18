import ImageIO
import MetaSelfCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct IdeaAssetEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selection: PhotosPickerItem?
    @State private var image: PreparedGalleryImage?
    @State private var text = ""
    @State private var preparing = false
    @State private var saving = false
    @State private var problem: String?
    @State private var confirmingDiscard = false

    let save: (String, Data?, IdeaAsset.Format?) async throws -> Void

    private var ready: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            text.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count <= IdeaAsset.maxTextLength
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("想法").font(.headline)
                        TextField("记下你想到的", text: $text, axis: .vertical)
                            .lineLimit(4...10)
                            .accessibilityIdentifier("idea-asset-text")
                        if text.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count > IdeaAsset.maxTextLength {
                            Text("最多 4000 字").font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MetaSelfStyle.surface, in: HomeStyle.card)
                    .overlay { HomeStyle.card.strokeBorder(MetaSelfStyle.border).allowsHitTesting(false) }

                    PhotosPicker(selection: $selection, matching: .images, preferredItemEncoding: .current) {
                        VStack(spacing: 10) {
                            if preparing {
                                ProgressView("正在读取图片")
                            } else if let image {
                                Image(decorative: image.preview, scale: 1)
                                    .resizable().scaledToFit()
                                    .frame(maxHeight: 228)
                                Label("更换图片", systemImage: "photo")
                                    .font(.subheadline.weight(.medium))
                            } else {
                                Label("添加一张图片（可选）", systemImage: "photo.badge.plus")
                                    .font(.subheadline.weight(.medium))
                            }
                        }
                        .foregroundStyle(MetaSelfStyle.accent)
                        .frame(maxWidth: .infinity)
                        .padding(16)
                        .background(MetaSelfStyle.highlight, in: HomeStyle.card)
                        .contentShape(HomeStyle.card)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .accessibilityIdentifier("idea-asset-picker")

                    if image != nil {
                        Button("移除图片", systemImage: "xmark.circle") {
                            selection = nil
                            image = nil
                            problem = nil
                        }
                        .font(.subheadline)
                    }

                    if let problem {
                        Label(problem, systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
                .padding(HomeStyle.gutter)
                .disabled(saving)
            }
            .scrollDismissesKeyboard(.interactively)
            .metaselfSurface()
            .navigationTitle("记录想法")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if image != nil || !text.isEmpty { confirmingDiscard = true }
                        else { dismiss() }
                    }
                    .disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() }
                    else {
                        Button("保存") { Task { await submit() } }
                            .disabled(!ready || preparing)
                            .accessibilityIdentifier("idea-asset-save")
                    }
                }
            }
            .confirmationDialog("放弃这条想法？", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("放弃", role: .destructive) { dismiss() }
                Button("继续编辑", role: .cancel) {}
            }
            .interactiveDismissDisabled(saving || image != nil || !text.isEmpty)
            .task(id: selection) { await prepareSelection() }
        }
    }

    private func prepareSelection() async {
        guard let selection else { return }
        preparing = true
        problem = nil
        defer {
            if !Task.isCancelled { preparing = false }
        }
        do {
            guard let file = try await selection.loadTransferable(type: ImportedPhotoFile.self) else {
                throw IdeaAssetError.invalidImage
            }
            let url = file.url
            let prepared = try await Task.detached(priority: .userInitiated) { try PreparedGalleryImage.read(url) }.value
            defer { withExtendedLifetime(file) {} }
            try Task.checkCancellation()
            image = prepared
        } catch {
            guard !Task.isCancelled else { return }
            problem = "无法读取这张图片，请重新选择。"
        }
    }

    private func submit() async {
        guard ready, !preparing, !saving else { return }
        saving = true
        problem = nil
        defer { saving = false }
        do {
            try await save(text, image?.bytes, image?.format)
            dismiss()
        } catch {
            problem = appErrorMessage(error)
        }
    }
}

struct PreparedGalleryImage: Sendable {
    let preview: CGImage
    let bytes: Data
    let format: GalleryImageFormat

    nonisolated static func read(_ url: URL) throws -> Self {
        let input = try Data(contentsOf: url, options: .mappedIfSafe)
        guard let source = CGImageSourceCreateWithData(input as CFData, nil),
              let preview = downsample(source, maxPixels: 800) else { throw IdeaAssetError.invalidImage }
        if input.count <= IdeaAsset.maxImageBytes, let identifier = CGImageSourceGetType(source) as String? {
            if identifier == UTType.png.identifier { return Self(preview: preview, bytes: input, format: .png) }
            if identifier == UTType.jpeg.identifier { return Self(preview: preview, bytes: input, format: .jpeg) }
        }
        for size in [4096, 3000, 2048] {
            guard let image = downsample(source, maxPixels: size) else { throw IdeaAssetError.invalidImage }
            let output = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
                throw IdeaAssetError.invalidImage
            }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.90] as CFDictionary)
            if CGImageDestinationFinalize(destination), output.length <= IdeaAsset.maxImageBytes {
                return Self(preview: preview, bytes: output as Data, format: .jpeg)
            }
        }
        throw IdeaAssetError.invalidImage
    }

    nonisolated private static func downsample(_ source: CGImageSource, maxPixels: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    }
}
