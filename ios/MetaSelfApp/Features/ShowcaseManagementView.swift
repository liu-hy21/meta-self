import PhotosUI
import SwiftUI
import UIKit

struct ShowcaseManagementView: View {
    let store: ShowcaseStore

    @State private var selectedPlatform: ShowcasePlatform? = nil
    @State private var editingProfile: ShowcaseAccountProfile?
    @State private var editingPost: ShowcasePost?
    @State private var showingNewPost = false
    @State private var showingGridPreview = false
    @State private var showingCopyLibrary = false
    @State private var showingMusicLibrary = false

    private var filteredPosts: [ShowcasePost] {
        store.workspace.posts.filter { post in
            selectedPlatform == nil || post.platform == selectedPlatform
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ratioHealthCard
            platformFilterAndProfileCard
            postsSectionCard
            creativeToolboxCard
        }
        .sheet(isPresented: $showingGridPreview) {
            ShowcaseGridPreviewSheet(store: store, initialPlatform: selectedPlatform ?? .xiaohongshu)
        }
        .sheet(item: $editingProfile) { profile in
            ShowcaseProfileEditorSheet(store: store, profile: profile)
        }
        .sheet(isPresented: $showingNewPost) {
            ShowcasePostEditorSheet(store: store, existing: nil, defaultPlatform: selectedPlatform ?? .xiaohongshu)
        }
        .sheet(item: $editingPost) { post in
            ShowcasePostEditorSheet(store: store, existing: post, defaultPlatform: post.platform)
        }
        .sheet(isPresented: $showingCopyLibrary) {
            ShowcaseCopyLibrarySheet(store: store)
        }
        .sheet(isPresented: $showingMusicLibrary) {
            ShowcaseMusicLibrarySheet(store: store)
        }
    }

    // MARK: - 1. 85 / 15 Ratio Health Card

    private var ratioHealthCard: some View {
        let scenery = store.sceneryRatioPercent
        let portrait = store.portraitRatioPercent
        let healthy = store.isRatioHealthy

        return TactileCard(
            padding: 20,
            spacing: 14,
            ambientGlow: healthy ? MetaSelfStyle.violet : MetaSelfStyle.amber,
            isElevated: true
        ) {
            TactileSectionHeader(title: "85 / 15 配比健康度", symbol: "dial.medium", tint: healthy ? MetaSelfStyle.violet : MetaSelfStyle.amber) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(healthy ? MetaSelfStyle.mint : MetaSelfStyle.amber)
                        .frame(width: 6, height: 6)
                    Text(healthy ? "配比健康" : "建议补发空镜")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(healthy ? MetaSelfStyle.secondary : MetaSelfStyle.amber)
                }
                .accessibilityIdentifier("showcase-ratio-status")
            }

            // Dual-color proportional bar
            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let sceneryW = w * CGFloat(scenery) / 100.0
                HStack(spacing: 2) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(MetaSelfStyle.mint)
                        .frame(width: max(8, sceneryW - 1))
                    if portrait > 0 {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(MetaSelfStyle.coral)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(height: 8)
            .background(MetaSelfStyle.surfaceRecessed, in: Capsule())
            .clipShape(Capsule())

            HStack {
                HStack(spacing: 12) {
                    HStack(spacing: 5) {
                        Circle().fill(MetaSelfStyle.mint).frame(width: 6, height: 6)
                        Text("空镜 \(scenery)%")
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    HStack(spacing: 5) {
                        Circle().fill(MetaSelfStyle.coral).frame(width: 6, height: 6)
                        Text("半脸出镜 \(portrait)%")
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
                Spacer()
                Text("累计引流私信 \(store.totalDMCount)")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    showingGridPreview = true
                } label: {
                    Label("主页网格预览", systemImage: "square.grid.3x3")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.ink)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .tactileRecessed(radius: 14)
                }
                .buttonStyle(MetaSelfHomePressStyle())
                .accessibilityIdentifier("showcase-grid-preview-btn")

                Button {
                    showingNewPost = true
                } label: {
                    Label("新建展示面", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MetaSelfStyle.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(MetaSelfStyle.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(MetaSelfHomePressStyle())
                .accessibilityIdentifier("showcase-new-post-btn")
            }
        }
    }

    // MARK: - 2. Three-Platform Account Packaging

    private var platformFilterAndProfileCard: some View {
        TactileCard(padding: 20, spacing: 14) {
            TactileSectionHeader(title: "三平台账号包装", symbol: "person.crop.rectangle.stack", tint: MetaSelfStyle.info) {
                EmptyView()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    platformChip(title: "全部平台", isSelected: selectedPlatform == nil) {
                        selectedPlatform = nil
                    }
                    ForEach(ShowcasePlatform.allCases) { p in
                        platformChip(title: p.title, isSelected: selectedPlatform == p) {
                            selectedPlatform = p
                        }
                        .accessibilityIdentifier("showcase-platform-\(p.rawValue)")
                    }
                }
            }

            let visibleProfiles = selectedPlatform.map { [store.profile(for: $0)] } ?? store.workspace.profiles
            VStack(spacing: 8) {
                ForEach(visibleProfiles) { profile in
                    Button {
                        editingProfile = profile
                    } label: {
                        HStack(spacing: 10) {
                            if let img = store.loadImage(named: profile.avatarFilename) {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 38, height: 38)
                                    .clipShape(Circle())
                            } else {
                                Circle()
                                    .fill(profile.platform.tint.opacity(0.16))
                                    .frame(width: 38, height: 38)
                                    .overlay {
                                        Text(String(profile.platform.title.prefix(1)))
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(profile.platform.tint)
                                    }
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(profile.platform.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(MetaSelfStyle.ink)
                                    Text(profile.nickname)
                                        .font(.caption)
                                        .foregroundStyle(MetaSelfStyle.secondary)
                                        .lineLimit(1)
                                }
                                Text(profile.bio.isEmpty ? profile.platform.positioning : profile.bio)
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            TactileChevronBadge()
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                }
            }
        }
    }

    // MARK: - 3. Content Stream & DM Tracking

    private var postsSectionCard: some View {
        TactileCard(padding: 20, spacing: 14) {
            TactileSectionHeader(title: "内容流与引流追踪", symbol: "square.stack.3d.up", tint: MetaSelfStyle.coral) {
                Text("\(filteredPosts.count) 条")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(MetaSelfStyle.secondary)
            }

            if filteredPosts.isEmpty {
                Text("当前平台暂无内容，点击上方「新建展示面」录入素材并完成发前护栏自检。")
                    .font(.footnote)
                    .foregroundStyle(MetaSelfStyle.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(filteredPosts.enumerated()), id: \.element.id) { index, post in
                        if index > 0 { TactileDashedDivider() }
                        postRow(post)
                    }
                }
            }
        }
    }

    private func postRow(_ post: ShowcasePost) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                editingPost = post
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    if let img = store.loadImage(named: post.photoFilename) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 56, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(post.contentType.tint.opacity(0.14))
                            .frame(width: 56, height: 56)
                            .overlay {
                                Image(systemName: post.contentType == .scenery ? "photo" : "person.crop.square")
                                    .foregroundStyle(post.contentType.tint)
                            }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            HStack(spacing: 4) {
                                Circle().fill(post.platform.tint).frame(width: 6, height: 6)
                                Text(post.platform.title)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(MetaSelfStyle.secondary)
                            }
                            Text("·")
                                .font(.caption2)
                                .foregroundStyle(MetaSelfStyle.muted)
                            Text(post.contentType.title)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(MetaSelfStyle.secondary)
                            if post.status == .draft {
                                Text("· 草稿")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(MetaSelfStyle.muted)
                            }
                            Spacer()
                        }

                        Text(post.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .lineLimit(1)

                        if !post.availabilityHook.isEmpty {
                            Text("钩子：\(post.availabilityHook)")
                                .font(.caption)
                                .foregroundStyle(MetaSelfStyle.secondary)
                                .lineLimit(1)
                        }
                    }
                }
            }
            .buttonStyle(.plain)

            if post.platform.supportsDMTracking {
                HStack {
                    Label("自然私信 \(post.dmCount)", systemImage: "bubble.left.and.bubble.right")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(MetaSelfStyle.secondary)
                    Spacer()
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        store.incrementDM(postID: post.id)
                    } label: {
                        Text("私信 +1")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .frame(minHeight: 30)
                            .tactileRecessed(radius: 12)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .accessibilityIdentifier("showcase-dm-plus-\(post.id)")
                }
            }
        }
        .padding(.vertical, 12)
    }

    // MARK: - 4. Creative Toolbox (Copy & BGM)

    private var creativeToolboxCard: some View {
        TactileCard(padding: 20, spacing: 14) {
            TactileSectionHeader(title: "创作素材库", symbol: "text.quote", tint: MetaSelfStyle.violet) {
                EmptyView()
            }
            HomeAdaptiveColumns(spacing: 12) {
                Button {
                    showingCopyLibrary = true
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            HomeGlowIcon(symbol: "doc.on.doc", tint: MetaSelfStyle.violet, size: 17)
                            Spacer()
                            Text("\(store.workspace.copies.count)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                        Text("文案库")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                        Text("钩子 · 单身信号")
                            .font(.caption2)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .tactileRecessed(radius: 16)
                }
                .buttonStyle(MetaSelfHomePressStyle())
                .accessibilityIdentifier("showcase-open-copies")
            } trailing: {
                Button {
                    showingMusicLibrary = true
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            HomeGlowIcon(symbol: "music.note", tint: MetaSelfStyle.info, size: 17)
                            Spacer()
                            Text("\(store.workspace.music.count)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(MetaSelfStyle.secondary)
                        }
                        Text("BGM 卡点库")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MetaSelfStyle.ink)
                        Text("氛围 · 切换节拍")
                            .font(.caption2)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .tactileRecessed(radius: 16)
                }
                .buttonStyle(MetaSelfHomePressStyle())
                .accessibilityIdentifier("showcase-open-music")
            }
        }
    }

    private func platformChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? MetaSelfStyle.onAccent : MetaSelfStyle.secondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(isSelected ? MetaSelfStyle.accent : MetaSelfStyle.surfaceRecessed, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Profile Editor Sheet

private struct ShowcaseProfileEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: ShowcaseStore
    @State private var draft: ShowcaseAccountProfile
    @State private var pickedAvatar: PhotosPickerItem?

    init(store: ShowcaseStore, profile: ShowcaseAccountProfile) {
        self.store = store
        _draft = State(initialValue: profile)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("平台定位") {
                    LabeledContent("平台", value: draft.platform.title)
                    Text(draft.platform.positioning)
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }.metaselfRowSurface()
                Section("头像与包装") {
                    if let img = store.loadImage(named: draft.avatarFilename) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 72, height: 72)
                            .clipShape(Circle())
                    }
                    PhotosPicker("更换头像（离线可用）", selection: $pickedAvatar, matching: .images)
                    TextField("昵称（干净简短、去网名感）", text: $draft.nickname)
                    TextField("个性签名 / 简介（克制留白）", text: $draft.bio, axis: .vertical).lineLimit(2...4)
                    TextField("调性备注", text: $draft.toneNotes, axis: .vertical).lineLimit(2...4)
                }.metaselfRowSurface()
            }
            .metaselfSurface()
            .navigationTitle("\(draft.platform.title)账号包装")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.saveProfile(draft)
                        dismiss()
                    }
                }
            }
            .onChange(of: pickedAvatar) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let file = try? store.saveImageData(data) {
                        draft.avatarFilename = file
                    }
                    pickedAvatar = nil
                }
            }
        }
    }
}

// MARK: - Post Editor Sheet with Pre-flight Guardrails

private struct ShowcasePostEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: ShowcaseStore
    let isNew: Bool
    @State private var draft: ShowcasePost
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var validationWarning: String?

    init(store: ShowcaseStore, existing: ShowcasePost?, defaultPlatform: ShowcasePlatform) {
        self.store = store
        self.isNew = existing == nil
        if let existing {
            _draft = State(initialValue: existing)
        } else {
            _draft = State(initialValue: ShowcasePost(
                id: "post-\(UUID().uuidString.prefix(8))",
                platform: defaultPlatform,
                contentType: .scenery,
                status: .draft,
                title: "",
                caption: "",
                singleSignal: "",
                availabilityHook: "",
                retouchNotes: "",
                isMaskedConfirmed: false,
                isRetouchedConfirmed: false,
                isNonCommercialConfirmed: false,
                dmCount: 0,
                photoFilename: nil,
                createdAt: Date(),
                publishedAt: nil
            ))
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("素材与归属") {
                    if let img = store.loadImage(named: draft.photoFilename) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    PhotosPicker("选择展示面照片（离线可用）", selection: $pickedPhoto, matching: .images)
                    Picker("发布平台", selection: $draft.platform) {
                        ForEach(ShowcasePlatform.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("内容类型", selection: $draft.contentType) {
                        ForEach(ShowcaseContentType.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("状态", selection: $draft.status) {
                        ForEach(ShowcasePostStatus.allCases) { Text($0.title).tag($0) }
                    }
                }.metaselfRowSurface()
                Section("文案与互动设计") {
                    TextField("标题 / 画面主题（必填）", text: $draft.title)
                    TextField("文案正文", text: $draft.caption, axis: .vertical).lineLimit(2...5)
                    TextField("隐性单身信号（如：独自看展 / 单人手冲）", text: $draft.singleSignal)
                    TextField("可得性互动钩子（留一个轻松私信切入点）", text: $draft.availabilityHook)
                    TextField("AI / 精修参数备注", text: $draft.retouchNotes)
                }.metaselfRowSurface()
                Section("发前护栏自检（发布必检）") {
                    if draft.contentType == .portrait {
                        Toggle("非全脸曝光（仅半脸 / 口罩 / 侧颜氛围）", isOn: $draft.isMaskedConfirmed)
                    }
                    Toggle("已完成 AI / 软件精修，色调与主页一致", isOn: $draft.isRetouchedConfirmed)
                    Toggle("去商业化 · 高价值且有可得性", isOn: $draft.isNonCommercialConfirmed)
                    if let validationWarning {
                        Text(validationWarning)
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.hardwareRed)
                    }
                }.metaselfRowSurface()
                if !isNew {
                    Section {
                        Button("删除此内容", role: .destructive) {
                            store.deletePost(id: draft.id)
                            dismiss()
                        }
                    }.metaselfRowSurface()
                }
            }
            .metaselfSurface()
            .navigationTitle(isNew ? "新建展示面内容" : "编辑展示面内容")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if draft.status == .published && !draft.passesPreflightChecklist {
                            validationWarning = "发布前必须勾选完成全部护栏自检项（可先存为草稿）。"
                            return
                        }
                        if draft.status == .published && draft.publishedAt == nil {
                            draft.publishedAt = Date()
                        }
                        store.savePost(draft)
                        dismiss()
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let file = try? store.saveImageData(data) {
                        draft.photoFilename = file
                    }
                    pickedPhoto = nil
                }
            }
        }
    }
}

// MARK: - Home Grid Visual Preview Sheet

private struct ShowcaseGridPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: ShowcaseStore
    @State var platform: ShowcasePlatform

    init(store: ShowcaseStore, initialPlatform: ShowcasePlatform) {
        self.store = store
        _platform = State(initialValue: initialPlatform)
    }

    private var posts: [ShowcasePost] {
        let matched = store.workspace.posts.filter { $0.platform == platform }
        return matched.isEmpty ? store.workspace.posts : matched
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    TactileSlidingTabs(
                        options: ShowcasePlatform.allCases,
                        selection: platform,
                        title: \.title,
                        dotColor: \.tint,
                        compact: true
                    ) { platform = $0 }

                    let profile = store.profile(for: platform)
                    TactileCard(padding: 14, spacing: 6) {
                        Text(profile.nickname)
                            .font(.headline)
                        Text(profile.bio.isEmpty ? profile.platform.positioning : profile.bio)
                            .font(.caption)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }

                    let columnCount = platform == .xiaohongshu ? 2 : 3
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: columnCount)
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(posts) { post in
                            VStack(alignment: .leading, spacing: 4) {
                                ZStack(alignment: .topTrailing) {
                                    if let img = store.loadImage(named: post.photoFilename) {
                                        Image(uiImage: img)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(height: platform == .xiaohongshu ? 168 : 112)
                                            .clipped()
                                    } else {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(post.contentType == .scenery
                                                  ? MetaSelfStyle.surfaceRecessed
                                                  : MetaSelfStyle.coral.opacity(0.24))
                                            .frame(height: platform == .xiaohongshu ? 168 : 112)
                                            .overlay {
                                                VStack(spacing: 4) {
                                                    Image(systemName: post.contentType == .scenery ? "photo" : "person.crop.square")
                                                        .font(.title3)
                                                    Text(post.title)
                                                        .font(.caption2)
                                                        .lineLimit(2)
                                                        .multilineTextAlignment(.center)
                                                        .padding(.horizontal, 6)
                                                }
                                                .foregroundStyle(MetaSelfStyle.ink)
                                            }
                                    }

                                    Text(post.contentType == .scenery ? "空镜" : "半脸")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.black.opacity(0.55), in: Capsule())
                                        .padding(6)
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                if platform == .xiaohongshu {
                                    Text(post.title)
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                }
                            }
                        }
                    }

                    Text("发布前检验整体色调连贯性与出镜密度，避免连续两条个人出镜。")
                        .font(.caption)
                        .foregroundStyle(MetaSelfStyle.muted)
                }
                .padding(HomeStyle.gutter)
            }
            .metaselfSurface()
            .navigationTitle("主页视觉网格预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
    }
}

// MARK: - Copy Library Sheet

private struct ShowcaseCopyLibrarySheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: ShowcaseStore
    @State private var category: ShowcaseCopyCategory? = nil
    @State private var newText = ""
    @State private var newCat: ShowcaseCopyCategory = .hook
    @State private var copiedID: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    TactileCard(padding: 14, spacing: 8) {
                        Picker("分类", selection: $newCat) {
                            ForEach(ShowcaseCopyCategory.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        TextField("输入新文案 / 钩子 / 单身信号", text: $newText, axis: .vertical)
                            .padding(10)
                            .tactileRecessed(radius: 12)
                        Button("加入文案库") {
                            let clean = newText.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            store.saveCopy(ShowcaseCopyItem(
                                id: "copy-\(UUID().uuidString.prefix(8))",
                                category: newCat,
                                platformNote: "通用",
                                text: clean,
                                usageCount: 0
                            ))
                            newText = ""
                        }
                        .font(.footnote.weight(.semibold))
                        .disabled(newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    ForEach(store.workspace.copies.filter { category == nil || $0.category == category }) { item in
                        TactileCard(padding: 14, spacing: 8) {
                            HStack {
                                Text(item.category.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.violet)
                                Spacer()
                                Text("已复用 \(item.usageCount) 次")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(MetaSelfStyle.secondary)
                            }
                            Text(item.text).font(.subheadline)
                            HStack {
                                Button {
                                    UIPasteboard.general.string = item.text
                                    store.incrementCopyUsage(id: item.id)
                                    copiedID = item.id
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                } label: {
                                    Label(copiedID == item.id ? "已复制" : "一键复制", systemImage: "doc.on.doc")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(MetaSelfStyle.ink)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .tactileRecessed(radius: 12)
                                }
                                .buttonStyle(.plain)
                                Spacer()
                                Button("删除", role: .destructive) {
                                    store.deleteCopy(id: item.id)
                                }
                                .font(.caption)
                            }
                        }
                    }
                }
                .padding(HomeStyle.gutter)
            }
            .metaselfSurface()
            .navigationTitle("文案库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
    }
}

// MARK: - BGM Library Sheet

private struct ShowcaseMusicLibrarySheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: ShowcaseStore
    @State private var title = ""
    @State private var mood = "城市松弛"
    @State private var beatNote = ""
    @State private var platform: ShowcasePlatform = .douyin

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    TactileCard(padding: 14, spacing: 8) {
                        TextField("曲名", text: $title)
                            .padding(10)
                            .tactileRecessed(radius: 12)
                        HStack {
                            TextField("氛围标签", text: $mood)
                                .padding(10)
                                .tactileRecessed(radius: 12)
                            Picker("平台", selection: $platform) {
                                Text("抖音").tag(ShowcasePlatform.douyin)
                                Text("小红书").tag(ShowcasePlatform.xiaohongshu)
                            }
                        }
                        TextField("高潮卡点备注（如 0:36 副歌切空镜）", text: $beatNote)
                            .padding(10)
                            .tactileRecessed(radius: 12)
                        Button("加入 BGM 库") {
                            let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            store.saveMusic(ShowcaseMusicItem(
                                id: "music-\(UUID().uuidString.prefix(8))",
                                title: clean,
                                artist: mood,
                                platform: platform,
                                moodTag: mood,
                                beatDropNote: beatNote,
                                usageCount: 0
                            ))
                            title = ""
                            beatNote = ""
                        }
                        .font(.footnote.weight(.semibold))
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    ForEach(store.workspace.music) { item in
                        TactileCard(padding: 14, spacing: 6) {
                            HStack {
                                Text(item.title).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(item.moodTag)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(MetaSelfStyle.info)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(MetaSelfStyle.info.opacity(0.14), in: Capsule())
                            }
                            if !item.beatDropNote.isEmpty {
                                Text(item.beatDropNote)
                                    .font(.caption)
                                    .foregroundStyle(MetaSelfStyle.secondary)
                            }
                            HStack {
                                Button("使用 +1（已用 \(item.usageCount) 次）") {
                                    store.incrementMusicUsage(id: item.id)
                                }
                                .font(.caption.weight(.medium))
                                Spacer()
                                Button("删除", role: .destructive) {
                                    store.deleteMusic(id: item.id)
                                }
                                .font(.caption)
                            }
                        }
                    }
                }
                .padding(HomeStyle.gutter)
            }
            .metaselfSurface()
            .navigationTitle("BGM 卡点库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
    }
}
