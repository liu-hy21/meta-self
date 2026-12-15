import MetaSelfCore
import SwiftUI

enum MusicStyle {
    static let background = Color(red: 0.056, green: 0.068, blue: 0.09)
    static let surface = Color(red: 0.105, green: 0.132, blue: 0.175)
    static let ink = Color(red: 0.94, green: 0.96, blue: 0.98)
    static let secondary = Color(red: 0.66, green: 0.71, blue: 0.77)
    static let control = Color(red: 0.75, green: 0.86, blue: 0.94)
    static let outline = Color.white.opacity(0.15)

    static let glassSheen = LinearGradient(
        colors: [.white.opacity(0.12), .white.opacity(0.025), .black.opacity(0.16)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

struct MusicScreen: View {
    let player: MusicPlayer
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isVisible = false
    @State private var showingLibrary = false
    @State private var showingMode = false
    @State private var modeHintTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { geometry in
            let sideInset: CGFloat = geometry.size.width < 355 ? 16 : 22
            let contentWidth = max(1, min(410, geometry.size.width - 2 * sideInset))
            let availableDiameter = max(1, contentWidth - VinylStage.armClearance - 24)
            let preferredDiameter = geometry.size.height * (typeSize.isAccessibilitySize ? 0.33 : 0.43)
            let diameter = min(322, availableDiameter, max(148, preferredDiameter))
            ScrollView {
                VStack(spacing: 16) {
                    VinylStage(player: player, diameter: diameter, isLive: isLive)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background {
                            MusicStageSurface(isPlaying: player.isPlaying && isLive)
                        }
                    VStack(spacing: 14) {
                        trackTitle
                        MusicProgress(player: player, isLive: isLive)
                        controls
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 19)
                    .frame(maxWidth: .infinity)
                    .modifier(MusicGlassPanel())
                }
                .frame(width: contentWidth)
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(MusicStyle.ink)
        .background {
            LinearGradient(colors: [MusicStyle.surface, MusicStyle.background, MusicStyle.background],
                           startPoint: .top, endPoint: .bottomTrailing)
                .ignoresSafeArea()
        }
        .onAppear { isVisible = true }
        .onDisappear {
            isVisible = false
            modeHintTask?.cancel()
            showingMode = false
        }
        .tint(MusicStyle.control)
        .environment(\.colorScheme, .dark)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(MusicStyle.surface, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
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

    private var isLive: Bool { isVisible && scenePhase == .active && !showingLibrary }

    private var trackTitle: some View {
        VStack(spacing: 5) {
            Text(player.currentTrack?.title ?? (player.library.tracks.isEmpty ? "还没有歌曲" : "准备播放"))
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let artist = player.currentTrack?.artist {
                Text(artist)
                    .font(.subheadline)
                    .foregroundStyle(MusicStyle.secondary)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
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
                    .foregroundStyle(player.mode == .sequential ? MusicStyle.ink : MusicStyle.control)
                    .modifier(MusicAccessoryButtonStyle(isSelected: player.mode != .sequential))
            }
            .accessibilityLabel("播放模式")
            .accessibilityValue(player.mode.title)
            .accessibilityHint("轻点切换顺序、随机和单曲循环")
            .accessibilityIdentifier("music-playback-mode")

            Spacer(minLength: 2)
            stepButton("上一首", symbol: "backward.end.fill", enabled: player.currentTrack != nil, action: player.previous)
            Spacer(minLength: 4)
            Button {
                player.togglePlayback()
            } label: {
                Image(systemName: player.tonearmIsEngaged ? "pause.fill" : "play.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .frame(width: 66, height: 66)
                    .foregroundStyle(MusicStyle.background)
                    .background(
                        LinearGradient(colors: [MusicStyle.ink, MusicStyle.control],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: Circle()
                    )
                    .overlay { Circle().strokeBorder(.white.opacity(0.44), lineWidth: 1) }
                    .shadow(color: MusicStyle.control.opacity(0.15), radius: 9, y: 3)
            }
            .accessibilityLabel(player.tonearmIsEngaged ? "暂停" : "播放")
            .accessibilityIdentifier("music-play-pause")
            .disabled(player.library.tracks.isEmpty)
            .opacity(player.library.tracks.isEmpty ? 0.5 : 1)
            Spacer(minLength: 4)
            stepButton("下一首", symbol: "forward.end.fill", enabled: player.hasNext, action: player.next)
            Spacer(minLength: 2)
            Button {
                showingLibrary = true
            } label: {
                Label("曲库", systemImage: "music.note.list")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(MusicStyle.ink)
                    .modifier(MusicAccessoryButtonStyle())
            }
            .accessibilityIdentifier("music-library")
        }
        .frame(maxWidth: 352)
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            if showingMode {
                Text(player.mode.title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(MusicStyle.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(MusicStyle.surface, in: Capsule())
                    .overlay { Capsule().strokeBorder(MusicStyle.outline, lineWidth: 1) }
                    .offset(y: typeSize.isAccessibilitySize ? 38 : 20)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
    }

    private func stepButton(_ title: String, symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 48, height: 48)
                .background(.white.opacity(0.05), in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(title)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.42)
    }
}

private struct MusicAccessoryButtonStyle: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    var isSelected = false

    func body(content: Content) -> some View {
        let icon = content
            .font(.system(size: 17, weight: .medium))
            .frame(width: 44, height: 44)
            .contentShape(Circle())

        if #available(iOS 26.0, *), !reduceTransparency, contrast != .increased {
            icon.glassEffect(.regular.tint(isSelected ? MusicStyle.control.opacity(0.22) : nil).interactive(), in: .circle)
        } else {
            icon.background(MusicStyle.surface, in: Circle())
                .overlay {
                    Circle().strokeBorder(isSelected ? MusicStyle.control : MusicStyle.outline, lineWidth: 1)
                }
        }
    }
}

private struct MusicGlassPanel: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        content
            .background {
                if reduceTransparency || contrast == .increased {
                    shape.fill(MusicStyle.surface)
                } else {
                    shape.fill(.regularMaterial)
                        .overlay { shape.fill(MusicStyle.surface.opacity(0.74)) }
                        .overlay { shape.fill(MusicStyle.glassSheen) }
                }
            }
            .overlay {
                shape.strokeBorder(contrast == .increased ? MusicStyle.secondary : MusicStyle.outline, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

private struct MusicProgress: View {
    let player: MusicPlayer
    let isLive: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: !player.isPlaying || !isLive)) { _ in
            let duration = player.currentTrack?.duration ?? 0
            let elapsed = player.position
            VStack(spacing: 1) {
                if duration > 0 {
                    Slider(value: Binding(get: { min(elapsed, duration) }, set: player.seek), in: 0...duration)
                        .accessibilityLabel("播放进度")
                        .accessibilityValue("\(musicTime(elapsed)) / \(musicTime(duration))")
                } else {
                    Capsule()
                        .fill(MusicStyle.ink.opacity(0.11))
                        .frame(height: 4)
                        .frame(height: 33)
                        .accessibilityHidden(true)
                }
                HStack {
                    Text(musicTime(elapsed))
                    Spacer()
                    Text(duration > 0 ? musicTime(duration) : "—:—")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(MusicStyle.secondary)
                .accessibilityHidden(true)
            }
        }
    }
}

private struct MusicStageSurface: View {
    let isPlaying: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)
        ZStack {
            shape.fill(MusicStyle.surface)
            if !reduceTransparency {
                LinearGradient(
                    colors: [Color(red: 0.19, green: 0.26, blue: 0.34), MusicStyle.surface, MusicStyle.background],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                if isPlaying && !reduceMotion {
                    TimelineView(.animation(minimumInterval: 1.0 / 12)) { timeline in
                        particles(at: timeline.date)
                    }
                } else {
                    particles(at: nil)
                }
            }
        }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(contrast == .increased ? MusicStyle.secondary : MusicStyle.outline, lineWidth: 1)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private struct Grain {
        let x: Double
        let y: Double
        let size: Double
        let opacity: Double
        let phase: Double
    }

    // A fixed distribution keeps the grain from jumping when playback changes.
    private static let grains: [Grain] = (0..<440).map { index in
        func sample(_ factor: Double) -> Double {
            let fraction = sin(Double(index + 1) * factor) * 43_758.5453
            return fraction - floor(fraction)
        }

        let x = sample(12.9898)
        let offset = sample(35.029) - 0.5
        let channel = index.isMultiple(of: 4) ? 0.64 : 0.25
        let y = channel + x * 0.34 + sin(x * 5) * 0.09 + offset * 0.54
        let size = 0.52 + sample(78.233) * 1.34
        let opacity = 0.12 + sample(94.673) * 0.54
        return Grain(x: x, y: y, size: size, opacity: opacity, phase: sample(57.583) * 2 * .pi)
    }

    private func particles(at date: Date?) -> some View {
        Canvas { context, size in
            let time = date.map { $0.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 56) }
            for grain in Self.grains {
                let pulse = time.map { 1 + 0.28 * sin($0 * .pi / 4 + grain.phase) } ?? 1
                let bounds = CGRect(x: size.width * grain.x, y: size.height * grain.y,
                                    width: grain.size, height: grain.size)
                context.fill(Path(ellipseIn: bounds), with: .color(MusicStyle.control.opacity(grain.opacity * pulse)))
            }
        }
    }
}

private struct VinylStage: View {
    static let armClearance: CGFloat = 37

    let player: MusicPlayer
    let diameter: CGFloat
    let isLive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let stageWidth = diameter + Self.armClearance
        let stageHeight = diameter + 19
        let armLength = max(17, diameter * 0.57)
        ZStack(alignment: .topLeading) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !player.isPlaying || !isLive || reduceMotion)) { context in
                disc.rotationEffect(.degrees(reduceMotion ? 0 : player.rotation(at: context.date)))
            }
            .frame(width: diameter, height: diameter)
            .shadow(color: .black.opacity(0.65), radius: 13, y: 10)
            .position(x: stageWidth / 2, y: stageHeight * 0.54)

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
            } else {
                Circle()
                    .fill(
                        LinearGradient(colors: [MusicStyle.control.opacity(0.18), MusicStyle.surface, MusicStyle.background],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .overlay { Circle().strokeBorder(MusicStyle.outline, lineWidth: 1) }
                    .overlay {
                        Circle().strokeBorder(MusicStyle.control.opacity(0.25), lineWidth: 0.5)
                            .padding(diameter * 0.033)
                    }
                    .overlay { Circle().fill(.black.opacity(0.9)).frame(width: diameter * 0.031) }
                    .frame(width: diameter * 0.37, height: diameter * 0.37)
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
