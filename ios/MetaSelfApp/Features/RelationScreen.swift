import AVFoundation
import ImageIO
import MetaSelfCore
import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct RelationScreen<Profile: View>: View {
    let person: RelationPersonRecord
    let showsProfile: Bool
    let profile: Profile

    @Environment(AppSession.self) private var session
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var tab: Tab = .album
    @State private var workspace = RelationPhotoWorkspace()
    @State private var loadedSession: UUID?
    @State private var pickerPresented = false
    @State private var selection: [PhotosPickerItem] = []
    @State private var cameraPresented = false
    @State private var review: PhotoSelection?
    @State private var preparing = false
    @State private var syncing = false
    @State private var uploadRequested = false
    @State private var problem: String?
    @State private var uploadProblem: String?
    @State private var deleting: AlbumPhoto?
    @State private var previewing: AlbumPreview?

    private enum Tab { case album, profile }

    private var showingAlbum: Bool { !showsProfile || tab == .album }

    private var pending: [RelationPhotoDraft] { workspace.queued ? workspace.drafts : [] }

    private var photos: [AlbumPhoto] {
        pending.map(AlbumPhoto.pending) + (workspace.snapshot?.photos ?? []).map(AlbumPhoto.saved)
    }

    private var hasLegacyDraft: Bool { !workspace.queued && !workspace.drafts.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if showsProfile { tabs }
                if showingAlbum { album } else { profile }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 24)
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .foregroundStyle(MetaSelfStyle.ink)
        .background(MetaSelfStyle.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showingAlbum { addBar }
        }
        .refreshable {
            if !showingAlbum { await session.synchronize() }
            await open()
        }
        .task(id: session.sessionID) { await open() }
        .onChange(of: showsProfile) { _, enabled in
            if !enabled { tab = .album }
        }
        .onChange(of: session.isNetworkAvailable) { _, online in
            if online { requestUpload() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && showingAlbum { Task { await open() } }
        }
        .photosPicker(isPresented: $pickerPresented, selection: $selection,
                      maxSelectionCount: 12, selectionBehavior: .ordered, matching: .images)
        .onChange(of: selection) { _, items in
            guard !items.isEmpty else { return }
            Task { await prepare(items.map { item in { try await item.loadTransferable(type: Data.self) } }) }
        }
        .fullScreenCover(isPresented: $cameraPresented) {
            RelationCamera { data in
                cameraPresented = false
                if let data { Task { await prepare([{ data }]) } }
            }
            .ignoresSafeArea()
        }
        .sheet(item: $review) { batch in
            RelationPhotoReview(batch: batch, save: queue, discard: discardReview)
        }
        .fullScreenCover(item: $previewing) { preview in
            RelationPhotoGallery(photos: preview.photos, initial: preview.initial)
        }
        .confirmationDialog("移除所选照片？", isPresented: Binding(
            get: { deleting != nil },
            set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible, presenting: deleting) { photo in
            Button("移除照片", role: .destructive) { Task { await remove(photo) } }
        }
    }

    private var tabs: some View {
        HStack(spacing: 8) {
            tabButton("照片墙", symbol: "photo.on.rectangle", selection: .album, identifier: "relation-album-tab")
            tabButton("档案", symbol: "person.text.rectangle", selection: .profile, identifier: "relation-profile-tab")
        }
        .padding(4)
        .background(MetaSelfStyle.selection, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .contain)
    }

    private func tabButton(_ title: String, symbol: String, selection: Tab, identifier: String) -> some View {
        Button {
            tab = selection
        } label: {
            Group {
                if typeSize.isAccessibilitySize {
                    Text(title)
                } else {
                    Label(title, systemImage: symbol)
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tab == selection ? MetaSelfStyle.ink : MetaSelfStyle.secondary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 4)
            .background {
                if tab == selection {
                    RoundedRectangle(cornerRadius: 14).fill(MetaSelfStyle.surface)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(tab == selection ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private var album: some View {
        let entries = photos
        return VStack(alignment: .leading, spacing: 16) {
            if workspace.snapshot != nil || !entries.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        photoCount(entries.count)
                        Spacer(minLength: 10)
                        syncStatus
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        photoCount(entries.count)
                        syncStatus
                    }
                }
            }
            if let issue = problem ?? uploadProblem {
                HStack(alignment: .center, spacing: 12) {
                    Label(issue, systemImage: "exclamationmark.circle")
                        .font(.subheadline)
                    Spacer(minLength: 0)
                    Button("重试") { Task { await open() } }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                        .disabled(syncing)
                }
                .padding(.horizontal, 14)
                .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 16))
            }
            if let first = entries.first {
                tile(first, featured: true)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2),
                          alignment: .center, spacing: 16) {
                    ForEach(entries.dropFirst()) { tile($0, featured: false) }
                }
            } else if workspace.snapshot == nil && (syncing || loadedSession == nil && problem == nil) {
                ProgressView("正在读取照片")
                    .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                ContentUnavailableView(
                    workspace.snapshot == nil ? "照片墙暂不可用" : "照片墙还是空的",
                    systemImage: "photo.on.rectangle.angled",
                    description: Text(workspace.snapshot == nil ? "联网后可载入已上传的照片。" : "从相册选择照片添加。")
                )
                .frame(minHeight: 230)
                .background(MetaSelfStyle.featuredSurface, in: RoundedRectangle(cornerRadius: 26))
            }
        }
    }

    private func photoCount(_ count: Int) -> some View {
        Text("\(count) 张照片")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(MetaSelfStyle.secondary)
    }

    @ViewBuilder
    private var syncStatus: some View {
        if !pending.isEmpty {
            Label(syncing ? "正在上传" : "\(pending.count) 张等待上传",
                  systemImage: syncing ? "arrow.up.circle" : "clock")
                .font(.footnote)
                .foregroundStyle(MetaSelfStyle.secondary)
        } else if !session.isNetworkAvailable {
            Label("离线查看", systemImage: "wifi.slash")
                .font(.footnote)
                .foregroundStyle(MetaSelfStyle.secondary)
        }
    }

    private func tile(_ photo: AlbumPhoto, featured: Bool) -> some View {
        Button {
            previewing = AlbumPreview(photos: photos, initial: photo)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                AlbumPhotoThumbnail(photo: photo)
                    .aspectRatio(featured ? 1.18 : 1.0, contentMode: .fit)
                    .overlay(alignment: .bottomTrailing) {
                        if featured {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.caption.weight(.semibold))
                                .padding(10)
                                .foregroundStyle(.white)
                                .background(.black.opacity(0.58), in: Circle())
                                .padding(12)
                                .accessibilityHidden(true)
                        }
                    }
                if featured || !photo.caption.isEmpty || photo.date == nil {
                    VStack(alignment: .leading, spacing: 4) {
                        if !photo.caption.isEmpty {
                            Text(photo.caption)
                                .font(featured ? .headline : .subheadline)
                                .lineLimit(2)
                        }
                        if photo.date == nil {
                            Label("等待上传", systemImage: "clock")
                                .font(.caption).foregroundStyle(MetaSelfStyle.secondary)
                        } else if featured, let date = photo.date {
                            Text(date, format: .dateTime.year().month().day())
                                .font(.footnote).foregroundStyle(MetaSelfStyle.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(featured ? 15 : 10)
                }
            }
            .background(MetaSelfStyle.surface)
            .clipShape(RoundedRectangle(cornerRadius: featured ? 26 : 17))
            .contentShape(RoundedRectangle(cornerRadius: featured ? 26 : 17))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(photo.caption.isEmpty ? "查看照片" : photo.caption)
        .accessibilityIdentifier(featured ? "relation-featured-photo" : "relation-photo-" + photo.id)
        .contextMenu {
            Button("移除照片", systemImage: "trash", role: .destructive) { deleting = photo }
                .disabled(syncing || (photo.date != nil && !session.isNetworkAvailable))
        }
    }

    private var addBar: some View {
        HStack(spacing: 12) {
            Button {
                if hasLegacyDraft {
                    review = PhotoSelection(drafts: workspace.drafts, fromLegacy: true)
                } else {
                    pickerPresented = true
                }
            } label: {
                HStack(spacing: 10) {
                    if preparing { ProgressView().tint(MetaSelfStyle.onAccent) }
                    else { Image(systemName: "plus") }
                    Text(preparing ? "正在读取照片…" : hasLegacyDraft ? "继续添加" : "添加照片")
                }
                .font(.headline)
                .multilineTextAlignment(.center)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(MetaSelfStyle.onAccent)
                .background(MetaSelfStyle.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(preparing || loadedSession == nil)
            .accessibilityIdentifier("relation-photo-add")
            if UIImagePickerController.isSourceTypeAvailable(.camera), !hasLegacyDraft {
                Button {
                    Task { await openCamera() }
                } label: {
                    Image(systemName: "camera")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(MetaSelfStyle.accent)
                        .frame(width: 52, height: 52)
                        .background(MetaSelfStyle.surface, in: Circle())
                        .overlay { Circle().strokeBorder(MetaSelfStyle.border) }
                }
                .buttonStyle(.plain)
                .disabled(preparing || loadedSession == nil)
                .accessibilityLabel("拍照")
            }
        }
        .frame(maxWidth: 500)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }

    private func open() async {
        guard let active = session.active, let identity = session.sessionID, !syncing else { return }
        let scope = cacheKey(active.scope)
        if loadedSession != identity {
            do {
                workspace = try AppCache(context: modelContext).load(RelationPhotoWorkspace.self, scope: scope) ?? RelationPhotoWorkspace()
                loadedSession = identity
            } catch {
                problem = "无法打开本机照片，请重试。"
                return
            }
        }
        syncing = true
        problem = nil
        defer {
            syncing = false
            if uploadRequested {
                uploadRequested = false
                Task { await open() }
            }
        }

        do {
            if workspace.snapshot == nil {
                let cached = try? await session.authorized { try await $0.relationPhotoWorkspace(person, token: $1) }
                if let cached, identity == session.sessionID {
                    var next = workspace
                    next.snapshot = cached
                    try save(next, scope: scope)
                }
            }
            guard session.isNetworkAvailable, identity == session.sessionID else { return }
            uploadProblem = nil
            // Read again after every pass so photos added during an upload are included.
            while !pending.isEmpty {
                let batch = Array(pending.reversed())
                for draft in batch {
                    do {
                        let uploaded = try await session.authorized { try await $0.uploadRelationPhoto(draft, accessToken: $1) }
                        try Task.checkCancellation()
                        guard identity == session.sessionID else { return }
                        var next = workspace
                        let existing = next.snapshot?.photos ?? []
                        next.snapshot = RelationPeopleAndPhotos(
                            people: [uploaded.person], photos: [uploaded] + existing.filter { $0.id != uploaded.id }
                        )
                        next.removeDraft(draft.clientOperationId)
                        try save(next, scope: scope)
                    } catch is CancellationError {
                        return
                    } catch {
                        guard identity == session.sessionID else { return }
                        uploadProblem = appErrorMessage(error)
                        if !session.isNetworkAvailable { break }
                    }
                }
                if uploadProblem != nil || !session.isNetworkAvailable { break }
            }

            let fresh = try await session.authorized { try await $0.relationPhotoWorkspace(person, token: $1, refresh: true) }
            try Task.checkCancellation()
            guard identity == session.sessionID else { return }
            var next = workspace
            next.snapshot = fresh
            try save(next, scope: scope)
        } catch is CancellationError {
            return
        } catch {
            if identity == session.sessionID { problem = appErrorMessage(error) }
        }
    }

    private func openCamera() async {
        let allowed: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: allowed = true
        case .notDetermined: allowed = await AVCaptureDevice.requestAccess(for: .video)
        default: allowed = false
        }
        if allowed { cameraPresented = true }
        else { problem = "请在系统设置允许 MetaSelf 使用相机。" }
    }

    private func prepare(_ loaders: [() async throws -> Data?]) async {
        guard let identity = session.sessionID, identity == loadedSession, !preparing else { return }
        preparing = true
        defer {
            selection = []
            preparing = false
        }
        var drafts: [RelationPhotoDraft] = []
        for load in loaders {
            if Task.isCancelled || identity != session.sessionID { return }
            do {
                if let original = try await load(),
                   let jpeg = await Task.detached(priority: .userInitiated, operation: {
                       Self.imageForUpload(original)
                   }).value {
                    drafts.append(RelationPhotoDraft(personId: person.id, jpeg: jpeg))
                }
            } catch is CancellationError {
                return
            } catch {
                continue
            }
        }
        guard identity == session.sessionID else { return }
        guard !drafts.isEmpty else {
            problem = "无法读取所选照片，请重新选择。"
            return
        }
        review = PhotoSelection(drafts: drafts, unreadable: loaders.count - drafts.count)
    }

    private func queue(_ batch: PhotoSelection, caption: String) throws {
        guard let active = session.active, let identity = session.sessionID, identity == loadedSession else {
            throw CancellationError()
        }
        var next = workspace
        let newlyQueued = batch.drafts.map {
            var draft = $0
            draft.caption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
            return draft
        }
        next.drafts = newlyQueued + pending
        next.queued = true
        try save(next, scope: cacheKey(active.scope))
        problem = nil
        requestUpload()
    }

    private func requestUpload() {
        guard session.isNetworkAvailable else { return }
        if syncing { uploadRequested = true }
        else { Task { await open() } }
    }

    private func discardReview(_ batch: PhotoSelection) throws {
        guard batch.fromLegacy else { return }
        guard let active = session.active, session.sessionID == loadedSession else { throw CancellationError() }
        var next = workspace
        next.removeDraft()
        try save(next, scope: cacheKey(active.scope))
    }

    private func remove(_ photo: AlbumPhoto) async {
        guard !syncing, let active = session.active, session.sessionID == loadedSession else { return }
        do {
            switch photo {
            case let .saved(photo):
                try await session.authorized { try await $0.deleteRelationPhoto(photo.id, token: $1) }
                await open()
            case let .pending(draft):
                var next = workspace
                next.removeDraft(draft.clientOperationId)
                try save(next, scope: cacheKey(active.scope))
                if pending.isEmpty { uploadProblem = nil }
            }
        } catch {
            problem = appErrorMessage(error)
        }
    }

    private func save(_ value: RelationPhotoWorkspace, scope: String) throws {
        try AppCache(context: modelContext).save(value, scope: scope)
        workspace = value
    }

    private func cacheKey(_ scope: String) -> String { "relation-person:\(scope):\(person.id)" }

    private nonisolated static func imageForUpload(_ data: Data) -> Data? {
        guard let image = downsample(data, to: 2_048) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}

private struct PhotoSelection: Identifiable {
    let id = UUID()
    var drafts: [RelationPhotoDraft]
    var unreadable = 0
    var fromLegacy = false
}

private struct RelationPhotoReview: View {
    @Environment(\.dismiss) private var dismiss
    @State var batch: PhotoSelection
    let save: (PhotoSelection, String) throws -> Void
    let discard: (PhotoSelection) throws -> Void
    @State private var caption = ""
    @State private var problem: String?
    @State private var confirming = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
                        ForEach(batch.drafts, id: \.clientOperationId) { draft in
                            NavigationLink {
                                PhotoViewer(title: "已选照片") { .bytes(draft.jpeg) }
                                    .navigationTitle("已选照片")
                                    .navigationBarTitleDisplayMode(.inline)
                            } label: {
                                AlbumPhotoThumbnail(photo: .pending(draft))
                                    .aspectRatio(1, contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("查看已选照片")
                                .overlay(alignment: .topTrailing) {
                                    if batch.drafts.count > 1 {
                                        Button {
                                            batch.drafts.removeAll { $0.clientOperationId == draft.clientOperationId }
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.title3)
                                                .symbolRenderingMode(.palette)
                                                .foregroundStyle(.white, .black.opacity(0.72))
                                                .frame(width: 44, height: 44)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("移除所选照片")
                                    }
                                }
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("照片说明（选填）").font(.subheadline.weight(.medium))
                        TextField(batch.drafts.count > 1 ? "为这一批照片添加说明" : "为这张照片添加说明", text: $caption, axis: .vertical)
                            .lineLimit(2...4)
                            .accessibilityIdentifier("relation-photo-caption")
                    }
                    .padding(16)
                    .background(MetaSelfStyle.surface, in: RoundedRectangle(cornerRadius: 18))
                    if caption.utf16.count > 160 {
                        Label("说明最多 160 字。", systemImage: "exclamationmark.circle")
                    }
                    if batch.unreadable > 0 {
                        Label("有 \(batch.unreadable) 张照片无法读取。", systemImage: "exclamationmark.circle")
                    }
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.circle")
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(MetaSelfStyle.background)
            .navigationTitle("添加照片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if batch.fromLegacy || !caption.isEmpty { confirming = true }
                        else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加 \(batch.drafts.count) 张") { perform { try save(batch, caption) } }
                        .fontWeight(.semibold)
                        .disabled(caption.utf16.count > 160)
                        .accessibilityIdentifier("relation-photo-confirm")
                }
            }
        }
        .task { caption = batch.drafts.first?.caption ?? "" }
        .draftDismissProtection(dirty: batch.fromLegacy || !caption.isEmpty, busy: false, confirming: $confirming) {
            perform { try discard(batch) }
        }
    }

    private func perform(_ operation: () throws -> Void) {
        do {
            try operation()
            dismiss()
        } catch {
            problem = "无法保存这次更改，请重试。"
        }
    }
}

private struct AlbumPreview: Identifiable {
    let photos: [AlbumPhoto]
    let initial: AlbumPhoto
    var id: String { initial.id }
}

private enum AlbumPhoto: Identifiable {
    case saved(RelationPhotoSummary)
    case pending(RelationPhotoDraft)

    var id: String {
        switch self {
        case let .saved(photo): photo.id
        case let .pending(draft): "pending-" + draft.clientOperationId.uuidString
        }
    }

    var caption: String {
        switch self {
        case let .saved(photo): photo.caption
        case let .pending(draft): draft.caption
        }
    }

    var date: Date? {
        if case let .saved(photo) = self { photo.createdAt } else { nil }
    }

    @MainActor
    func source(in session: AppSession) async throws -> PhotoSource {
        switch self {
        case let .pending(draft):
            return .bytes(draft.jpeg)
        case let .saved(photo):
            let bytes = try await session.authorized { try await $0.relationPhotoData(id: photo.id, accessToken: $1) }
            return .bytes(bytes)
        }
    }
}

private nonisolated func downsample(_ data: Data, to maxPixelSize: Int) -> CGImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    let settings = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        kCGImageSourceShouldCacheImmediately: true,
    ] as CFDictionary
    return CGImageSourceCreateThumbnailAtIndex(source, 0, settings)
}

private struct AlbumPhotoThumbnail: View {
    @Environment(AppSession.self) private var session
    let photo: AlbumPhoto
    @State private var image: CGImage?

    var body: some View {
        GeometryReader { geometry in
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
            } else {
                Rectangle()
                    .fill(MetaSelfStyle.highlight)
                    .overlay { Image(systemName: "photo").font(.title2).foregroundStyle(MetaSelfStyle.secondary) }
            }
        }
        .accessibilityHidden(true)
        .task(id: photo.id + String(session.isNetworkAvailable)) {
            guard image == nil, let source = try? await photo.source(in: session) else { return }
            let thumbnail = await source.thumbnail(maxPixels: 950)
            if !Task.isCancelled { image = thumbnail }
        }
    }
}

private struct RelationPhotoGallery: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    let photos: [AlbumPhoto]
    @State private var selected: String

    init(photos: [AlbumPhoto], initial: AlbumPhoto) {
        self.photos = photos
        _selected = State(initialValue: initial.id)
    }

    private var index: Int { photos.firstIndex(where: { $0.id == selected }) ?? 0 }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text("\(index + 1) / \(photos.count)")
                    .font(.subheadline.monospacedDigit())
                    .accessibilityLabel("第 \(index + 1) 张，共 \(photos.count) 张")
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭")
            }
            .padding(.horizontal, 20)

            TabView(selection: $selected) {
                ForEach(photos) { photo in
                    PhotoViewer(title: photo.caption.isEmpty ? "照片" : photo.caption,
                                imageIdentifier: "relation-photo-preview", caption: photo.caption, date: photo.date) {
                        try await photo.source(in: session)
                    }
                    .tag(photo.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .foregroundStyle(.white)
        .tint(.white)
        .background(PhotoViewer.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

private struct RelationCamera: UIViewControllerRepresentable {
    let finish: (Data?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finish: (Data?) -> Void

        init(finish: @escaping (Data?) -> Void) { self.finish = finish }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            finish((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
    }
}
