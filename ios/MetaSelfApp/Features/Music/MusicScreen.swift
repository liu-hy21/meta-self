import MetaSelfCore
import SwiftUI

enum MusicStyle {
    static let background = Color(red: 0.096, green: 0.096, blue: 0.094)
    static let surface = Color(red: 0.146, green: 0.145, blue: 0.14)
    static let ink = Color(red: 0.92, green: 0.905, blue: 0.87)
    static let secondary = Color(red: 0.68, green: 0.667, blue: 0.635)
    static let control = Color(red: 0.80, green: 0.785, blue: 0.745)
}

struct MusicScreen: View {
    let player: MusicPlayer
    @State private var showingLibrary = false
    @State private var showingMode = false
    @State private var modeHintTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { geometry in
            let diameter = min(340, min(geometry.size.width - 66, max(155, geometry.size.height * 0.46)))
            ScrollView {
                VStack(spacing: 0) {
                    VinylStage(player: player, diameter: diameter)
                        .padding(.bottom, 12)
                    trackTitle
                        .padding(.bottom, 21)
                    MusicProgress(player: player)
                        .padding(.bottom, 16)
                    controls
                        .padding(.bottom, 31)
                    Button {
                        showingLibrary = true
                    } label: {
                        Label("曲库", systemImage: "chevron.up")
                            .labelStyle(MusicTrailingIconLabel())
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 24)
                            .frame(minHeight: 44)
                            .background(MusicStyle.surface, in: Capsule())
                    }
                    .accessibilityIdentifier("music-library")
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: 410)
                .padding(.horizontal, geometry.size.width < 355 ? 18 : 26)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(MusicStyle.ink)
        .background {
            GeometryReader { geometry in
                ZStack(alignment: .top) {
                    MusicStyle.background
                    Image("MusicNight")
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                        .clipped()
                        .accessibilityHidden(true)
                }
            }
            .ignoresSafeArea()
        }
        .tint(MusicStyle.control)
        .environment(\.colorScheme, .dark)
        .toolbar(.hidden, for: .navigationBar)
        .toolbarBackground(MusicStyle.background, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarColorScheme(.dark, for: .tabBar)
        .sheet(isPresented: $showingLibrary) {
            MusicLibrarySheet(player: player)
                .preferredColorScheme(.dark)
                .presentationDetents([.fraction(0.76), .large])
                .presentationDragIndicator(.visible)
        }
        .alert("播放失败", isPresented: Binding(
            get: { player.playbackError != nil },
            set: { if !$0 { player.playbackError = nil } }
        )) {
            Button("好") { player.playbackError = nil }
        } message: {
            Text(player.playbackError ?? "")
        }
    }

    private var trackTitle: some View {
        VStack(spacing: 5) {
            Text(player.currentTrack?.title ?? (player.library.tracks.isEmpty ? "还没有歌曲" : "准备播放"))
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            if let artist = player.currentTrack?.artist {
                Text(artist)
                    .font(.subheadline)
                    .foregroundStyle(MusicStyle.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            Button {
                player.cycleMode()
                modeHintTask?.cancel()
                showingMode = true
                modeHintTask = Task {
                    do { try await Task.sleep(for: .seconds(1.4)) }
                    catch { return }
                    showingMode = false
                }
            } label: {
                Image(systemName: player.mode.symbol)
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 44, height: 44)
                    .foregroundStyle(player.mode == .sequential ? MusicStyle.secondary : MusicStyle.ink)
                    .background {
                        if player.mode != .sequential { Circle().fill(MusicStyle.surface) }
                    }
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("播放模式")
            .accessibilityValue(player.mode.title)
            .accessibilityHint("轻点切换顺序、随机和单曲循环")
            .accessibilityIdentifier("music-playback-mode")
            .overlay(alignment: .bottom) {
                if showingMode {
                    Text(player.mode.title)
                        .font(.caption2)
                        .foregroundStyle(MusicStyle.secondary)
                        .fixedSize()
                        .offset(y: 19)
                        .accessibilityHidden(true)
                }
            }

            Spacer(minLength: 6)
            stepButton("上一首", symbol: "backward.end.fill", enabled: player.currentTrack != nil, action: player.previous)
            Spacer(minLength: 8)
            Button {
                player.togglePlayback()
            } label: {
                Image(systemName: player.tonearmIsEngaged ? "pause.fill" : "play.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .frame(width: 66, height: 66)
                    .foregroundStyle(MusicStyle.background)
                    .background(MusicStyle.control, in: Circle())
            }
            .accessibilityLabel(player.tonearmIsEngaged ? "暂停" : "播放")
            .accessibilityIdentifier("music-play-pause")
            .disabled(player.library.tracks.isEmpty)
            .opacity(player.library.tracks.isEmpty ? 0.5 : 1)
            Spacer(minLength: 8)
            stepButton("下一首", symbol: "forward.end.fill", enabled: player.hasNext, action: player.next)
            Spacer(minLength: 6)
            Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
        }
        .frame(maxWidth: 352)
        .buttonStyle(.plain)
    }

    private func stepButton(_ title: String, symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 48, height: 48)
                .background(MusicStyle.surface, in: Circle())
        }
        .accessibilityLabel(title)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.42)
    }
}

private struct MusicTrailingIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.title
            configuration.icon.font(.system(size: 10, weight: .semibold))
        }
    }
}

private struct MusicProgress: View {
    let player: MusicPlayer

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: !player.isPlaying)) { _ in
            let duration = player.currentTrack?.duration ?? 0
            let elapsed = player.position
            VStack(spacing: 1) {
                Slider(value: Binding(get: { min(elapsed, duration) }, set: player.seek), in: 0...(duration > 0 ? duration : 1))
                    .accessibilityLabel("播放进度")
                    .accessibilityValue("\(musicTime(elapsed)) / \(musicTime(duration))")
                    .disabled(duration == 0)
                HStack {
                    Text(musicTime(elapsed))
                    Spacer()
                    Text(musicTime(duration))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(MusicStyle.secondary)
                .accessibilityHidden(true)
            }
        }
    }
}

private struct VinylStage: View {
    let player: MusicPlayer
    let diameter: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let stageWidth = diameter + 37
        let stageHeight = diameter + 19
        let armLength = diameter * 0.57
        ZStack(alignment: .topLeading) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !player.isPlaying || reduceMotion)) { context in
                disc.rotationEffect(.degrees(reduceMotion ? 0 : player.rotation(at: context.date)))
            }
            .frame(width: diameter, height: diameter)
            .position(x: stageWidth * 0.47, y: stageHeight * 0.54)

            tonearm(length: armLength)
                .position(x: stageWidth * 0.92, y: stageHeight * 0.11 + armLength / 2)
        }
        .frame(width: stageWidth, height: stageHeight)
        .accessibilityHidden(true)
    }

    private var disc: some View {
        ZStack {
            Image("MusicVinyl").resizable().scaledToFit()
            if let artwork = player.artwork {
                Image(uiImage: artwork)
                    .resizable()
                    .scaledToFill()
                    .frame(width: diameter * 0.37, height: diameter * 0.37)
                    .clipShape(Circle())
                    .overlay { Circle().fill(MusicStyle.background).frame(width: diameter * 0.032) }
            }
        }
    }

    private func tonearm(length: CGFloat) -> some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                Capsule()
                    .fill(.linearGradient(colors: [MusicStyle.secondary, MusicStyle.control, MusicStyle.surface],
                                          startPoint: .leading, endPoint: .trailing))
                    .frame(width: 5, height: length - 17)
                RoundedRectangle(cornerRadius: 2)
                    .fill(MusicStyle.control.gradient)
                    .frame(width: 11, height: 13)
                Capsule().fill(MusicStyle.secondary).frame(width: 2, height: 4)
            }
            .rotationEffect(.degrees(player.tonearmIsEngaged ? 29 : -7), anchor: .top)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: player.tonearmIsEngaged)

            Circle()
                .fill(MusicStyle.surface.gradient)
                .overlay { Circle().strokeBorder(MusicStyle.secondary.opacity(0.4), lineWidth: 1) }
                .overlay { Circle().fill(MusicStyle.secondary.gradient).padding(7) }
                .frame(width: 24, height: 24)
                .offset(y: -12)
        }
        .frame(width: 30, height: length, alignment: .top)
        .shadow(color: .black.opacity(0.42), radius: 5, x: 2, y: 3)
    }
}

private extension MusicPlaybackMode {
    var title: String {
        switch self {
        case .sequential: "顺序播放"
        case .shuffle: "随机播放"
        case .repeatOne: "单曲循环"
        }
    }

    var symbol: String {
        switch self {
        case .sequential: "arrow.right"
        case .shuffle: "shuffle"
        case .repeatOne: "repeat.1"
        }
    }
}

func musicTime(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite, seconds >= 0, seconds < TimeInterval(Int.max) else { return "0:00" }
    let whole = Int(seconds)
    return "\(whole / 60):\(String(format: "%02d", whole % 60))"
}
