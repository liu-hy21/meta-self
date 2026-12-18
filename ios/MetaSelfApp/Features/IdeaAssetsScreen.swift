import MetaSelfCore
import SwiftUI

struct IdeaAssetsScreen: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var galleryTransition
    @State private var ideas: [IdeaAsset] = []
    @State private var editing = false
    @State private var loading = true
    @State private var problem: String?

    private struct LoadKey: Equatable {
        let session: UUID?
        let online: Bool
        let revision: Int
    }

    var body: some View {
        ScrollView {
            VStack(spacing: HomeStyle.gap) {
                if let problem {
                    Button {
                        Task { await load(refresh: true) }
                    } label: {
                        Label(problem + " · 重试", systemImage: "arrow.clockwise")
                            .font(.footnote)
                            .foregroundStyle(MetaSelfStyle.secondary)
                            .frame(minHeight: 44)
                    }
                    .disabled(loading)
                }
                if let newest = ideas.first {
                    ideaLink(newest, featured: true)
                    let columns = Array(repeating: GridItem(.flexible(), spacing: HomeStyle.gap, alignment: .top),
                                        count: typeSize.isAccessibilitySize ? 1 : 2)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: HomeStyle.gap) {
                        ForEach(ideas.dropFirst()) { idea in
                            ideaLink(idea, featured: false)
                        }
                    }
                } else if loading {
                    ProgressView("正在载入想法").padding(.top, 54)
                } else {
                    ContentUnavailableView {
                        Label("还没有想法", systemImage: "photo.on.rectangle")
                    } actions: {
                        Button("记录想法") { editing = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(.top, 28)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, HomeStyle.gutter)
            .padding(.vertical, 14)
        }
        .metaselfSurface()
        .navigationTitle("想法资产")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("记录想法", systemImage: "plus") { editing = true }
                    .labelStyle(.iconOnly)
                    .accessibilityIdentifier("idea-asset-add")
            }
        }
        .sheet(isPresented: $editing) {
            IdeaAssetEditor { text, image, format in
                let idea = try await session.authorized { api, _ in
                    try await api.addIdea(text: text, image: image, format: format)
                }
                // The automatic sync may have already refreshed the list.
                if !ideas.contains(where: { $0.id == idea.id }) { ideas.insert(idea, at: 0) }
            }
        }
        .task(id: LoadKey(session: session.sessionID, online: session.isNetworkAvailable, revision: session.dataRevision)) {
            await load(refresh: session.isNetworkAvailable)
        }
        .refreshable { await load(refresh: true) }
    }

    private func ideaLink(_ idea: IdeaAsset, featured: Bool) -> some View {
        NavigationLink {
            if idea.hasImage {
                PhotoPager(photos: ideas.filter(\.hasImage), initial: idea, title: { _ in "想法" }) { item in
                    PhotoViewer(title: "想法图片", imageIdentifier: "idea-photo-viewer", caption: item.text, captionIsNote: true) {
                        let file = try await session.authorized { api, token in
                            try await api.ideaImageFile(item, accessToken: token)
                        }
                        return .file(file)
                    }
                }
                .toolbarColorScheme(.dark, for: .navigationBar)
                .toolbarBackground(PhotoViewer.background, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbar(.hidden, for: .tabBar)
                .metaselfZoomDestination(id: idea.id, namespace: galleryTransition, enabled: !reduceMotion)
            } else {
                ScrollView {
                    Text(idea.text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(HomeStyle.gutter)
                }
                .metaselfSurface()
                .navigationTitle("想法")
                .navigationBarTitleDisplayMode(.inline)
            }
        } label: {
            IdeaAssetCard(idea: idea, featured: featured)
                .id(idea.id)
                .metaselfZoomSource(id: idea.id, namespace: galleryTransition, enabled: !reduceMotion)
        }
        .buttonStyle(MetaSelfHomePressStyle())
        .accessibilityLabel(idea.text)
        .accessibilityHint("查看完整想法")
        .accessibilityIdentifier("idea-asset-card-" + idea.id)
    }

    private func load(refresh: Bool) async {
        let identity = session.sessionID
        loading = true
        problem = nil
        defer { if identity == session.sessionID, !Task.isCancelled { loading = false } }
        do {
            let local = try await session.authorized { api, token in try await api.ideaAssets(accessToken: token) }
            try Task.checkCancellation()
            guard identity == session.sessionID else { return }
            ideas = local
            guard refresh, session.isNetworkAvailable else { return }
            let synced = try await session.authorized { api, token in
                try await api.ideaAssets(accessToken: token, refresh: true)
            }
            try Task.checkCancellation()
            guard identity == session.sessionID else { return }
            ideas = synced
        } catch {
            guard identity == session.sessionID, !Task.isCancelled else { return }
            problem = ideas.isEmpty ? "暂时无法同步想法" : "同步未完成，正在显示本机内容"
        }
    }
}

private struct IdeaAssetCard: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var preview: CGImage?
    @State private var loading = true
    let idea: IdeaAsset
    let featured: Bool

    private var ratio: CGFloat {
        guard let preview, preview.height > 0 else { return 1.5 }
        return CGFloat(preview.width) / CGFloat(preview.height)
    }

    var body: some View {
        Group {
            if !idea.hasImage {
                caption
            } else if featured, ratio < 0.82, !typeSize.isAccessibilitySize {
                HStack(alignment: .center, spacing: 0) {
                    artwork(aspect: max(ratio, 0.58))
                        .frame(width: 140)
                    caption
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    artwork(aspect: min(max(ratio, featured ? 1.18 : 0.68), 2.25))
                    caption
                }
            }
        }
        .background(MetaSelfStyle.surface, in: HomeStyle.card)
        .clipShape(HomeStyle.card)
        .overlay { HomeStyle.card.strokeBorder(MetaSelfStyle.border).allowsHitTesting(false) }
        .contentShape(HomeStyle.card)
        .task(id: session.isNetworkAvailable) {
            guard idea.hasImage, preview == nil else { return }
            loading = true
            defer { if !Task.isCancelled { loading = false } }
            guard let file = try? await session.authorized({ api, token in
                try await api.ideaImageFile(idea, accessToken: token)
            }) else { return }
            let image = await PhotoSource.file(file).thumbnail(maxPixels: featured ? 1200 : 680)
            if !Task.isCancelled { preview = image }
        }
    }

    private var caption: some View {
        Text(idea.text)
            .font(featured ? .body.weight(.medium) : .subheadline.weight(.medium))
            .lineSpacing(featured ? 3 : 1)
            .foregroundStyle(MetaSelfStyle.ink)
            .lineLimit(typeSize.isAccessibilitySize ? nil : (featured ? 6 : 3))
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(featured ? 16 : 12)
    }

    private func artwork(aspect: CGFloat) -> some View {
        Rectangle()
            .fill(MetaSelfStyle.background)
            .aspectRatio(aspect, contentMode: .fit)
            .overlay {
                if let preview {
                    Image(decorative: preview, scale: 1)
                        .resizable().scaledToFit()
                } else if loading {
                    ProgressView()
                } else {
                    Image(systemName: "photo")
                        .font(.title2)
                        .foregroundStyle(MetaSelfStyle.secondary)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}
