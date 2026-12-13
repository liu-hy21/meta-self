import AVFoundation
import ImageIO
import MetaSelfCore
import Photos
import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct RelationScreen<Profile: View>: View {
    let person: RelationPersonRecord
    let showsProfile: Bool
    let profile: Profile
    let localWallName: String?

    @Environment(AppSession.self) private var session
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var photoTransition
    @State private var tab: Tab = .album
    @State private var workspace = RelationPhotoWorkspace()
    @State private var loadedSession: UUID?
    @State private var loadedScope: String?
    @State private var remotePerson: RelationPersonRecord?
    @State private var pickerPresented = false
    @State private var selection: [PHPickerResult] = []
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

    private var syncPerson: RelationPersonRecord? {
        remotePerson ?? ((localWallName == nil || !person.id.hasPrefix("local-wall-")) ? person : nil)
    }

    private var loadTaskID: String {
        [session.sessionID?.uuidString ?? "none", session.isNetworkAvailable ? "online" : "offline", localWallName ?? person.id]
            .joined(separator: "|")
    }

    init(person: RelationPersonRecord, showsProfile: Bool, profile: Profile, localWallName: String? = nil) {
        self.person = person
        self.showsProfile = showsProfile
        self.profile = profile
        self.localWallName = localWallName
    }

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
        .task(id: loadTaskID) {
            await open()
        }
        .onChange(of: showsProfile) { _, enabled in
            if !enabled { tab = .album }
        }
        .onChange(of: session.isNetworkAvailable) { _, online in
            if online { requestUpload() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && showingAlbum { Task { await open() } }
        }
        .sheet(isPresented: $pickerPresented, onDismiss: prepareSelection) {
            RelationPhotoPicker { items in
                selection = items
                pickerPresented = false
            }
        }
        .fullScreenCover(isPresented: $cameraPresented) {
            RelationCamera { data in
                cameraPresented = false
                if let data { Task { await prepare([{ .still(data) }]) } }
            }
            .ignoresSafeArea()
        }
        .sheet(item: $review) { batch in
            RelationPhotoReview(batch: batch, save: queue, discard: discardReview)
        }
        .fullScreenCover(item: $previewing) { preview in
            RelationPhotoGallery(photos: preview.photos, initial: preview.initial)
                .metaselfZoomDestination(id: preview.id, namespace: photoTransition, enabled: !reduceMotion)
        }
        .confirmationDialog("移除所选照片？", isPresented: Binding(
            get: { deleting != nil },
            set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible, presenting: deleting) { photo in
            Button("移除照片", role: .destructive) { Task { await remove(photo) } }
        }
    }

    private var tabs: some View {
        TactileSlidingTabs(
            options: [Tab.album, Tab.profile],
            selection: tab,
            title: { $0 == .album ? "照片墙" : "档案" },
            symbol: { $0 == .album ? "photo.on.rectangle" : "person.text.rectangle" },
            dotColor: { $0 == .album ? MetaSelfStyle.hardwareRed : MetaSelfStyle.violet },
            identifier: { $0 == .album ? "relation-album-tab" : "relation-profile-tab" }
        ) { tab = $0 }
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
                    .metaselfZoomSource(id: photo.id, namespace: photoTransition, enabled: !reduceMotion)
                    .overlay(alignment: .topLeading) {
                        if photo.isLive {
                            Label("实况", systemImage: "livephoto")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(.black.opacity(0.77), in: Capsule())
                                .padding(10)
                                .accessibilityHidden(true)
                        }
                    }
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
                                .font(.caption.weight(.medium))
                                .foregroundStyle(MetaSelfStyle.secondary)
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
        .accessibilityLabel(photo.caption.isEmpty ? "照片" : photo.caption)
        .accessibilityValue(photo.statusDescription)
        .accessibilityHint("打开全屏浏览")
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
        if loadedSession != identity || loadedScope != scope {
            do {
                let cache = AppCache(context: modelContext)
                if let saved = try cache.load(RelationPhotoWorkspace.self, scope: scope) {
                    workspace = saved
                } else if localWallName != nil, !person.id.hasPrefix("local-wall-") {
                    // Migrate the older person-scoped cache into the stable
                    // named-wall scope without dropping existing thumbnails or
                    // pending uploads.
                    let legacy = "relation-person:\(active.scope):\(person.id)"
                    workspace = try cache.load(RelationPhotoWorkspace.self, scope: legacy) ?? RelationPhotoWorkspace()
                    if workspace.snapshot != nil || !workspace.drafts.isEmpty {
                        try cache.save(workspace, scope: scope)
                    }
                } else {
                    workspace = RelationPhotoWorkspace()
                }
                loadedSession = identity
                loadedScope = scope
                remotePerson = nil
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
            // A named wall is always resolved against the server when online,
            // even if the directory itself came from an older cached response.
            // Offline, a known remote person can still serve cached metadata.
            var target = localWallName != nil && session.isNetworkAvailable ? remotePerson : syncPerson

            // Named walls may not exist remotely yet. Resolve them only after
            // the local workspace is loaded, so an offline open never blocks.
            if let wallName = localWallName, remotePerson == nil, session.isNetworkAvailable {
                do {
                    let resolved = try await session.authorized {
                        try await $0.openRelationPhotoWall(named: wallName, token: $1)
                    }
                    try Task.checkCancellation()
                    guard identity == session.sessionID else { return }
                    var rebound = workspace
                    rebound.assignDraftPerson(resolved.id)
                    try save(rebound, scope: scope)
                    remotePerson = resolved
                    target = resolved
                    uploadProblem = nil
                } catch is CancellationError {
                    return
                } catch {
                    // Keep the local wall usable. This message is deliberately
                    // non-blocking; the next online pass will retry resolution.
                    target = nil
                    uploadProblem = appErrorMessage(error)
                }
            }

            if workspace.snapshot == nil, let target {
                let cached = try? await session.authorized { try await $0.relationPhotoWorkspace(target, token: $1) }
                if let cached, identity == session.sessionID {
                    var next = workspace
                    next.snapshot = cached
                    try save(next, scope: scope)
                }
            }

            guard session.isNetworkAvailable, identity == session.sessionID, let target else { return }
            if remotePerson != nil || localWallName == nil { uploadProblem = nil }
            if workspace.drafts.contains(where: { $0.personId != target.id }) {
                var rebound = workspace
                rebound.assignDraftPerson(target.id)
                try save(rebound, scope: scope)
            }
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
                        if let format = draft.livePhoto {
                            await session.offlineStore?.removeRelationLivePhotoDraft(draft.clientOperationId, format: format)
                        }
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

            let fresh = try await session.authorized { try await $0.relationPhotoWorkspace(target, token: $1, refresh: true) }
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

    private func prepareSelection() {
        let items = selection
        selection = []
        guard !items.isEmpty else { return }
        Task { await prepare(items.map { item in { try await RelationPhotoImport.load(item.itemProvider) } }) }
    }

    private func prepare(_ loaders: [() async throws -> RelationPhotoImport]) async {
        guard let identity = session.sessionID, identity == loadedSession, !preparing else { return }
        preparing = true
        defer {
            preparing = false
        }
        var drafts: [RelationPhotoDraft] = []
        var liveImports: [UUID: ImportedLivePhoto] = [:]
        for load in loaders {
            if Task.isCancelled || identity != session.sessionID { return }
            do {
                let imported = try await load()
                let original = try imported.stillData()
                guard let jpeg = await Task.detached(priority: .userInitiated, operation: {
                    Self.imageForUpload(original)
                }).value else { continue }
                let draft = RelationPhotoDraft(personId: syncPerson?.id ?? person.id, jpeg: jpeg,
                                               livePhoto: imported.livePhoto?.files.format)
                drafts.append(draft)
                liveImports[draft.clientOperationId] = imported.livePhoto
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
        review = PhotoSelection(drafts: drafts, liveImports: liveImports, unreadable: loaders.count - drafts.count)
    }

    private func queue(_ batch: PhotoSelection, caption: String) async throws {
        guard let active = session.active, let identity = session.sessionID, identity == loadedSession else {
            throw CancellationError()
        }
        for draft in batch.drafts {
            if let imported = batch.liveImports[draft.clientOperationId] {
                guard let store = session.offlineStore else { throw OfflineError.unavailable }
                _ = try await store.saveRelationLivePhotoFiles(imported.files, id: draft.clientOperationId.uuidString)
                guard identity == session.sessionID else { throw CancellationError() }
            }
        }
        var next = workspace
        let newlyQueued = batch.drafts.map {
            var draft = $0
            draft.caption = caption.trimmingCharacters(in: .whitespacesAndNewlines)
            if let syncPerson { draft.personId = syncPerson.id }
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
                if let format = draft.livePhoto {
                    await session.offlineStore?.removeRelationLivePhotoDraft(draft.clientOperationId, format: format)
                }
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

    private func cacheKey(_ scope: String) -> String {
        if let localWallName {
            return "relation-wall:\(scope):\(RelationPersonRecord.photoWallPlaceholder(name: localWallName).id)"
        }
        return "relation-person:\(scope):\(person.id)"
    }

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
    var liveImports: [UUID: ImportedLivePhoto] = [:]
    var unreadable = 0
    var fromLegacy = false
}

private struct RelationPhotoReview: View {
    @Environment(\.dismiss) private var dismiss
    @State var batch: PhotoSelection
    let save: (PhotoSelection, String) async throws -> Void
    let discard: (PhotoSelection) throws -> Void
    @State private var caption = ""
    @State private var problem: String?
    @State private var confirming = false
    @State private var saving = false
    @State private var previewing: AlbumPreview?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
                        ForEach(batch.drafts, id: \.clientOperationId) { draft in
                            Button {
                                previewing = AlbumPreview(photos: batch.drafts.map(AlbumPhoto.pending), initial: .pending(draft))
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
                                            batch.liveImports.removeValue(forKey: draft.clientOperationId)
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
            .disabled(saving)
            .background(MetaSelfStyle.background)
            .navigationTitle("添加照片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        if batch.fromLegacy || !caption.isEmpty { confirming = true }
                        else { dismiss() }
                    }
                    .disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "正在保存" : "添加 \(batch.drafts.count) 张") { Task { await saveSelection() } }
                        .fontWeight(.semibold)
                        .disabled(saving || caption.utf16.count > 160)
                        .accessibilityIdentifier("relation-photo-confirm")
                }
            }
        }
        .fullScreenCover(item: $previewing) { preview in
            RelationPhotoGallery(photos: preview.photos, initial: preview.initial, liveImports: batch.liveImports)
        }
        .task { caption = batch.drafts.first?.caption ?? "" }
        .draftDismissProtection(dirty: batch.fromLegacy || !caption.isEmpty, busy: saving, confirming: $confirming) {
            perform { try discard(batch) }
        }
    }

    private func saveSelection() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            try await save(batch, caption)
            dismiss()
        } catch {
            problem = "无法保存这次更改，请重试。"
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

    var isLive: Bool {
        switch self {
        case let .pending(draft): draft.livePhoto != nil
        case let .saved(photo): photo.livePhoto != nil
        }
    }

    var statusDescription: String {
        [isLive ? "实况" : nil, date == nil ? "等待上传" : nil].compactMap { $0 }.joined(separator: "，")
    }

    @MainActor
    func source(in session: AppSession, includeLive: Bool = true, imported: ImportedLivePhoto? = nil) async throws -> PhotoSource {
        switch self {
        case let .pending(draft):
            if includeLive, let format = draft.livePhoto {
                if let imported { return .live(imported.files, owner: imported) }
                if let files = try? await session.offlineStore?.relationLivePhotoFiles(id: draft.clientOperationId.uuidString, format: format) {
                    return .live(files)
                }
            }
            return .bytes(draft.jpeg)
        case let .saved(photo):
            if includeLive, let format = photo.livePhoto,
               let files = try? await session.authorized({
                   try await $0.relationLivePhotoFiles(id: photo.id, format: format, accessToken: $1)
               }) {
                return .live(files)
            }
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
            guard image == nil, let source = try? await photo.source(in: session, includeLive: false) else { return }
            let thumbnail = await source.thumbnail(maxPixels: 950)
            if !Task.isCancelled { image = thumbnail }
        }
    }
}

private struct RelationPhotoGallery: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    let photos: [AlbumPhoto]
    let liveImports: [UUID: ImportedLivePhoto]
    @State private var selected: String

    init(photos: [AlbumPhoto], initial: AlbumPhoto, liveImports: [UUID: ImportedLivePhoto] = [:]) {
        self.photos = photos
        self.liveImports = liveImports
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
                                imageIdentifier: "relation-photo-preview", caption: photo.caption, date: photo.date,
                                expectsLive: photo.isLive) {
                        let imported: ImportedLivePhoto? = if case let .pending(draft) = photo {
                            liveImports[draft.clientOperationId]
                        } else { nil }
                        return try await photo.source(in: session, imported: imported)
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

private struct RelationPhotoPicker: UIViewControllerRepresentable {
    let finish: ([PHPickerResult]) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .any(of: [.images, .livePhotos])
        configuration.selectionLimit = 12
        configuration.selection = .ordered
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let finish: ([PHPickerResult]) -> Void

        init(finish: @escaping ([PHPickerResult]) -> Void) {
            self.finish = finish
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            finish(results)
        }
    }
}

private enum RelationPhotoImport {
    case still(Data)
    case live(ImportedLivePhoto)

    var livePhoto: ImportedLivePhoto? {
        if case let .live(photo) = self { return photo }
        return nil
    }

    func stillData() throws -> Data {
        switch self {
        case let .still(data): return data
        case let .live(photo): return try Data(contentsOf: photo.files.still, options: .mappedIfSafe)
        }
    }

    @MainActor
    static func load(_ provider: NSItemProvider) async throws -> Self {
        if provider.canLoadObject(ofClass: PHLivePhoto.self) || provider.hasItemConformingToTypeIdentifier(UTType.livePhoto.identifier) {
            let live: PHLivePhoto = try await withCheckedThrowingContinuation { continuation in
                let type: NSItemProviderReading.Type = PHLivePhoto.self
                provider.loadObject(ofClass: type) { object, error in
                    if let photo = object as? PHLivePhoto { continuation.resume(returning: photo) }
                    else { continuation.resume(throwing: error ?? APIError.invalidResponse) }
                }
            }
            return try await .live(ImportedLivePhoto.export(live))
        }
        guard let identifier = provider.registeredContentTypes.first(where: { $0.conforms(to: .image) })?.identifier else {
            throw APIError.invalidResponse
        }
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: identifier) { data, error in
                if let data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: error ?? APIError.invalidResponse) }
            }
        }
        return .still(data)
    }
}

private final class ImportedLivePhoto: Sendable {
    let files: RelationLivePhotoFiles
    private let directory: URL

    private init(directory: URL, format: RelationLivePhotoFormat) {
        self.directory = directory
        files = RelationLivePhotoFiles(format: format,
                                       still: directory.appendingPathComponent("original." + format.fileExtension),
                                       video: directory.appendingPathComponent("paired.mov"))
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    @MainActor
    static func export(_ photo: PHLivePhoto) async throws -> ImportedLivePhoto {
        let resources = PHAssetResource.assetResources(for: photo)
        let pair = [(PHAssetResourceType.photo, PHAssetResourceType.pairedVideo), (.fullSizePhoto, .fullSizePairedVideo)]
            .compactMap { types -> (PHAssetResource, PHAssetResource)? in
                guard let image = resources.first(where: { $0.type == types.0 }),
                      let video = resources.first(where: { $0.type == types.1 }) else { return nil }
                return (image, video)
            }
            .first
        guard let (image, video) = pair else { throw APIError.invalidResponse }

        let type = UTType(image.uniformTypeIdentifier)
        let format: RelationLivePhotoFormat
        if type?.conforms(to: .jpeg) == true { format = .jpeg }
        else if type?.conforms(to: .heic) == true || type?.conforms(to: .heif) == true { format = .heic }
        else { throw APIError.invalidResponse }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("metaself-live-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        let imported = ImportedLivePhoto(directory: directory, format: format)
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        let manager = PHAssetResourceManager.default()
        try await manager.writeData(for: image, toFile: imported.files.still, options: options)
        try await manager.writeData(for: video, toFile: imported.files.video, options: options)
        return imported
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
