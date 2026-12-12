import MetaSelfCore
import PhotosUI
import SwiftUI

struct WardrobeImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var category: WardrobeCategory
    @State var season: WardrobeSeason
    @State private var name = ""
    @State private var selection: [PhotosPickerItem] = []
    @State private var prepared: [PreparedGalleryImage] = []
    @State private var preparedSelection: [PhotosPickerItem] = []
    @State private var preparing = false
    @State private var saving = false
    @State private var problem: String?

    let save: (WardrobeCategory, WardrobeSeason, String?, [WardrobePhoto]) async throws -> Void

    private var ready: Bool {
        !preparing && !saving && !prepared.isEmpty && selection == preparedSelection &&
            (selection.count != 1 || name.utf16.count <= WardrobeItem.maxNameLength)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    categoryPicker
                    seasonPicker
                    photoPicker
                    if !prepared.isEmpty { previews }
                    if selection.count == 1 {
                        TextField("衣物名称（选填）", text: $name)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 48)
                            .tactileRecessed(radius: 14)
                            .accessibilityIdentifier("wardrobe-import-name")
                        if name.utf16.count > WardrobeItem.maxNameLength {
                            Text("名称最多 60 字").font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                        }
                    }
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(HomeStyle.gutter)
                .disabled(saving)
            }
            .scrollDismissesKeyboard(.interactively)
            .metaselfSurface()
            .navigationTitle("添加衣物")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await submit() } }
                        .disabled(!ready)
                        .accessibilityIdentifier("wardrobe-import-save")
                }
            }
            .interactiveDismissDisabled(saving)
            .task(id: selection) { await prepare(selection) }
        }
    }

    private var categoryPicker: some View {
        Menu {
            Picker("分类", selection: $category) {
                ForEach(WardrobeCategory.allCases, id: \.self) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack {
                Text("分类").font(.headline)
                Spacer()
                Text(category.title).font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(MetaSelfStyle.ink)
            .padding(HomeStyle.inset)
            .frame(minHeight: 48)
            .tactileSurface(radius: HomeStyle.rowRadius)
        }
        .accessibilityLabel("衣物分类，" + category.title)
        .accessibilityIdentifier("wardrobe-import-category")
    }

    private var seasonPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("季节").font(.headline)
                Spacer()
                Text(season.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MetaSelfStyle.secondary)
            }
            TactileSlidingTabs(
                options: WardrobeSeason.allCases,
                selection: season,
                title: { $0.title },
                identifier: { "wardrobe-import-season-" + $0.rawValue }
            ) { season = $0 }
        }
        .padding(HomeStyle.inset)
        .tactileSurface(radius: HomeStyle.rowRadius)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("适用季节，" + season.title)
        .accessibilityIdentifier("wardrobe-import-season")
    }

    private var photoPicker: some View {
        PhotosPicker(selection: $selection, maxSelectionCount: WardrobeItem.maxBatchCount,
                     matching: .images, preferredItemEncoding: .current) {
            VStack(spacing: 8) {
                if preparing || saving {
                    ProgressView(saving ? "正在保存衣物" : "正在读取照片")
                } else {
                    Label(selection.isEmpty ? "从相册选择" : "重新选择照片", systemImage: "photo.badge.plus")
                        .font(.headline)
                    Text(selection.isEmpty ? "一次最多选 12 张，归入同一分类与季节" : "已选择 \(selection.count) 张")
                        .font(.subheadline)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
            }
            .foregroundStyle(MetaSelfStyle.ink)
            .frame(maxWidth: .infinity, minHeight: selection.isEmpty ? 120 : 72)
            .padding(12)
            .tactileSurface(radius: HomeStyle.canvasRadius)
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityIdentifier("wardrobe-import-photos")
    }

    private var previews: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(prepared.indices, id: \.self) { index in
                    Image(decorative: prepared[index].preview, scale: 1)
                        .resizable().scaledToFit()
                        .frame(width: 74, height: 74)
                        .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 10))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .scrollIndicators(.hidden)
        .accessibilityHidden(true)
    }

    private func prepare(_ picked: [PhotosPickerItem]) async {
        preparing = !picked.isEmpty
        problem = nil
        prepared = []
        preparedSelection = []
        defer { if !Task.isCancelled { preparing = false } }
        do {
            var images = [PreparedGalleryImage]()
            for photo in picked {
                try Task.checkCancellation()
                guard let file = try await photo.loadTransferable(type: ImportedPhotoFile.self) else {
                    throw WardrobeError.invalidPhotos
                }
                let url = file.url
                defer { withExtendedLifetime(file) {} }
                images.append(try await Task.detached(priority: .userInitiated) {
                    try PreparedGalleryImage.read(url)
                }.value)
            }
            try Task.checkCancellation()
            prepared = images
            preparedSelection = picked
        } catch {
            if !Task.isCancelled { problem = "照片读取失败，请重新选择。若照片只在 iCloud，请先下载到手机。" }
        }
    }

    private func submit() async {
        guard ready else { return }
        saving = true
        problem = nil
        defer { saving = false }
        do {
            try await save(category, season, prepared.count == 1 ? name : nil,
                           prepared.map { WardrobePhoto(bytes: $0.bytes, format: $0.format) })
            dismiss()
        } catch {
            problem = appErrorMessage(error)
        }
    }
}
