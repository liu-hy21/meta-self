import MetaSelfCore
import SwiftUI

@MainActor
struct WorkCredentialGallery: View {
    @Environment(\.dynamicTypeSize) private var dynamicType
    let photos: [WorkCredential]

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
                            count: dynamicType.isAccessibilitySize ? 1 : 2)
        WorkSectionCard {
            Text("照片").font(.headline).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                ForEach(photos) { photo in
                    NavigationLink {
                        CredentialPhotoPager(photos: photos, initial: photo)
                    } label: {
                        CredentialPhotoTile(photo: photo)
                    }
                    .buttonStyle(MetaSelfHomePressStyle())
                    .accessibilityLabel(photo.name)
                    .accessibilityIdentifier("work-credential-photo-" + photo.id)
                }
            }
        }
    }
}

@MainActor
private struct CredentialPhotoTile: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var preview: CGImage?
    @State private var loading = true
    let photo: WorkCredential

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 14)
                .fill(MetaSelfStyle.background)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .overlay {
                    if let preview {
                        Image(decorative: preview, scale: 1)
                            .resizable()
                            .scaledToFit()
                            .padding(5)
                    } else if loading {
                        ProgressView()
                    } else {
                        Image(systemName: "photo")
                            .font(.title2)
                            .foregroundStyle(MetaSelfStyle.secondary)
                    }
                }
                .accessibilityHidden(true)
            Text(photo.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(MetaSelfStyle.ink)
                .lineLimit(dynamicType.isAccessibilitySize ? nil : 2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(.rect)
        .task(id: session.isNetworkAvailable) {
            guard preview == nil else { return }
            loading = true
            defer { loading = false }
            guard let download = try? await session.authorized({ api, token in
                try await api.downloadWorkCredential(photo, accessToken: token)
            }) else { return }
            let image = await PhotoSource.file(download.url, owner: download).thumbnail(maxPixels: 420)
            if !Task.isCancelled { preview = image }
        }
    }
}

@MainActor
private struct CredentialPhotoPager: View {
    @Environment(AppSession.self) private var session
    @State private var selected: WorkCredential.ID
    let photos: [WorkCredential]

    init(photos: [WorkCredential], initial: WorkCredential) {
        self.photos = photos
        _selected = State(initialValue: initial.id)
    }

    private var index: Int? { photos.firstIndex { $0.id == selected } }

    var body: some View {
        VStack(spacing: 0) {
            if let index, photos.count > 1 {
                Text("\(index + 1) / \(photos.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.vertical, 6)
                    .accessibilityLabel("第 \(index + 1) 张，共 \(photos.count) 张")
            }

            TabView(selection: $selected) {
                ForEach(photos) { photo in
                    PhotoViewer(title: photo.name, imageIdentifier: "work-credential-photo-preview") {
                        let download = try await session.authorized { api, token in
                            try await api.downloadWorkCredential(photo, accessToken: token)
                        }
                        return .file(download.url, owner: download)
                    }
                    .tag(photo.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .background(PhotoViewer.background.ignoresSafeArea())
        .navigationTitle(index.map { photos[$0].name } ?? "照片")
        .navigationBarTitleDisplayMode(.inline)
    }
}
