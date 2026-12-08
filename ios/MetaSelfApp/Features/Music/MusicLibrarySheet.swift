import MetaSelfCore
import SwiftUI
import UniformTypeIdentifiers

struct MusicLibrarySheet: View {
    let player: MusicPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var section = SectionChoice.songs
    @State private var path: [UUID] = []
    @State private var filePicker = false
    @State private var makingPlaylist = false

    private enum SectionChoice: Hashable { case songs, playlists }

    private let audioTypes: [UTType] = [.audio] + ["mp3", "m4a", "aac", "wav", "flac", "aiff"].compactMap {
        UTType(filenameExtension: $0)
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                TactileSlidingTabs(
                    options: [SectionChoice.songs, SectionChoice.playlists],
                    selection: section,
                    title: { $0 == .songs ? "全部歌曲" : "歌单" },
                    dotColor: { _ in MetaSelfStyle.accent },
                    compact: true
                ) { section = $0 }
                .padding(.horizontal, HomeStyle.gutter)
                .padding(.vertical, 10)

                if player.importing {
                    ProgressView("正在导入音乐")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                } else if let message = player.importMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(MusicStyle.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                }

                if let message = player.libraryError {
                    ContentUnavailableView {
                        Label("曲库暂不可用", systemImage: "exclamationmark.circle")
                    } description: {
                        Text(message)
                    } actions: {
                        Button("重试") { Task { await player.loadLibrary() } }
                    }
                } else if section == .songs {
                    if player.library.tracks.isEmpty {
                        ContentUnavailableView {
                            Label("还没有歌曲", systemImage: "music.note")
                        } description: {
                            Text("从「文件」选择想听的音乐。")
                        } actions: {
                            Button("导入音乐") { filePicker = true }
                                .buttonStyle(.borderedProminent)
                                .disabled(player.importing)
                                .accessibilityIdentifier("music-import-empty")
                        }
                    } else {
                        trackList(player.library.tracks)
                    }
                } else {
                    playlists
                }
            }
            .background(MusicStyle.surface.ignoresSafeArea())
            .toolbarBackground(MusicStyle.surface, for: .navigationBar)
            .navigationTitle("曲库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } }
                if !player.library.tracks.isEmpty || section == .playlists {
                    ToolbarItem(placement: .primaryAction) {
                        Button("导入音乐") { filePicker = true }
                            .disabled(player.importing || player.libraryError != nil)
                            .accessibilityIdentifier("music-import")
                    }
                }
            }
            .navigationDestination(for: UUID.self) { id in
                if let playlist = player.library.playlists.first(where: { $0.id == id }) {
                    trackList(player.library.tracks(in: playlist))
                        .navigationTitle(playlist.name)
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
        .tint(MusicStyle.control)
        .foregroundStyle(MusicStyle.ink)
        .presentationBackground(MusicStyle.surface)
        .fileImporter(isPresented: $filePicker, allowedContentTypes: audioTypes, allowsMultipleSelection: true) { result in
            player.importFiles(result)
        }
        .sheet(isPresented: $makingPlaylist) {
            MusicPlaylistEditor(player: player) { playlist in
                makingPlaylist = false
                path.append(playlist.id)
            }
            .preferredColorScheme(.dark)
        }
    }

    private var playlists: some View {
        List {
            Button("新建歌单", systemImage: "plus") { makingPlaylist = true }
                .disabled(player.library.tracks.isEmpty || player.importing)
                .listRowBackground(MusicStyle.surface)
                .accessibilityIdentifier("music-new-playlist")
            if player.library.tracks.isEmpty {
                Text("先导入歌曲，再创建歌单。")
                    .font(.footnote)
                    .foregroundStyle(MusicStyle.secondary)
                    .listRowBackground(MusicStyle.surface)
            }
            ForEach(player.library.playlists) { playlist in
                NavigationLink(value: playlist.id) {
                    HStack(spacing: 12) {
                        MusicLibraryIcon(symbol: "music.note.list")
                        Text(playlist.name)
                        Spacer()
                        Text("\(playlist.trackIDs.count) 首")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(MusicStyle.secondary)
                    }
                    .frame(minHeight: 52)
                }
                .listRowBackground(MusicStyle.surface)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(MusicStyle.surface)
    }

    private func trackList(_ tracks: [MusicTrack]) -> some View {
        List(tracks) { track in
            let isCurrent = player.currentTrack?.id == track.id
            Button {
                player.select(track, from: tracks)
                dismiss()
            } label: {
                MusicTrackRow(track: track, symbol: isCurrent ? "waveform" : "music.note", highlighted: isCurrent,
                              playbackStatus: isCurrent ? (player.isPlaying ? "正在播放" : "当前曲目") : nil)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
            .listRowBackground(isCurrent ? MusicStyle.control.opacity(0.10) : MusicStyle.surface)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(MusicStyle.surface)
    }
}

private struct MusicPlaylistEditor: View {
    let player: MusicPlayer
    let onSave: (MusicPlaylist) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var selected: [UUID] = []
    @State private var saving = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            List {
                TextField("歌单名称", text: $name)
                    .padding(.vertical, 6)
                    .listRowBackground(MusicStyle.surface)
                    .accessibilityIdentifier("music-playlist-name")
                SwiftUI.Section("选择歌曲") {
                    ForEach(player.library.tracks) { track in
                        let included = selected.contains(track.id)
                        Button {
                            if included { selected.removeAll { $0 == track.id } }
                            else { selected.append(track.id) }
                        } label: {
                            MusicTrackRow(track: track, symbol: included ? "checkmark.circle.fill" : "circle")
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(included ? .isSelected : [])
                        .listRowBackground(MusicStyle.surface)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(MusicStyle.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { saveBar }
            .navigationTitle("新建歌单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() }.disabled(saving) } }
        }
        .foregroundStyle(MusicStyle.ink)
        .tint(MusicStyle.control)
        .interactiveDismissDisabled(saving)
    }

    private var saveBar: some View {
        VStack(spacing: 8) {
            if let problem {
                Text(problem).font(.footnote).foregroundStyle(MusicStyle.secondary)
            }
            Button {
                Task { await save() }
            } label: {
                Text(saving ? "正在保存" : "创建歌单 · 已选 \(selected.count) 首")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .disabled(saving || selected.isEmpty || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("music-playlist-create")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(MusicStyle.background)
    }

    private func save() async {
        guard !saving else { return }
        saving = true
        problem = nil
        defer { saving = false }
        do {
            let playlist = try await player.createPlaylist(named: name, trackIDs: selected)
            onSave(playlist)
        } catch is CancellationError {
        } catch {
            problem = "暂时无法保存歌单，请重试。"
        }
    }
}

private struct MusicTrackRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let track: MusicTrack
    let symbol: String
    var highlighted = false
    var playbackStatus: String?

    var body: some View {
        HStack(spacing: 12) {
            MusicLibraryIcon(symbol: symbol, highlighted: highlighted)
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.body.weight(highlighted ? .semibold : .regular))
                if let artist = track.artist {
                    Text(artist).font(.caption).foregroundStyle(MusicStyle.secondary)
                }
                if let playbackStatus {
                    Text(playbackStatus).font(.caption.weight(.medium)).foregroundStyle(MusicStyle.control)
                }
                if typeSize.isAccessibilitySize {
                    duration
                }
            }
            Spacer(minLength: 12)
            if !typeSize.isAccessibilitySize {
                duration
            }
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    private var duration: some View {
        Text(musicTime(track.duration))
            .font(.footnote.monospacedDigit())
            .foregroundStyle(MusicStyle.secondary)
            .fixedSize()
    }
}

private struct MusicLibraryIcon: View {
    let symbol: String
    var highlighted = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(highlighted ? MusicStyle.ink : MusicStyle.control)
            .frame(width: 36, height: 36)
            .background(MusicStyle.control.opacity(highlighted ? 0.19 : 0.09), in: shape)
            .overlay { shape.strokeBorder(MusicStyle.outline, lineWidth: 0.5) }
            .accessibilityHidden(true)
    }
}
