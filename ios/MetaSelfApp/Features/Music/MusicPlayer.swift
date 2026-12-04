import AVFoundation
import MediaPlayer
import MetaSelfCore
import Observation
import UIKit

@MainActor @Observable
final class MusicPlayer: NSObject, AVAudioPlayerDelegate {
    private enum Phase { case resting, loweringArm, playing }

    private(set) var library = MusicLibrary()
    private(set) var currentTrack: MetaSelfCore.MusicTrack?
    private(set) var artwork: UIImage?
    private(set) var mode: MusicPlaybackMode = .sequential
    private(set) var importing = false
    private(set) var importMessage: String?
    private(set) var libraryError: String?
    var playbackError: String?

    private var phase = Phase.resting
    private var queue: MusicQueue?
    private var pausedPosition: TimeInterval = 0
    private var rotationAtRest: Double = 0
    private var rotationStarted: Date?
    @ObservationIgnored private let files: MusicFileLibrary
    @ObservationIgnored private var audio: AVAudioPlayer?
    @ObservationIgnored private var cueTask: Task<Void, Never>?
    @ObservationIgnored private var importTask: Task<Void, Never>?
    @ObservationIgnored private var remoteTargets: [(MPRemoteCommand, Any)] = []
    @ObservationIgnored private var resumeAfterInterruption = false
    @ObservationIgnored private var audioSessionActive = false
    @ObservationIgnored private var closed = false
    private static var accountLibraries: [String: MusicFileLibrary] = [:]

    init(scope: String) {
        if let existing = Self.accountLibraries[scope] {
            files = existing
        } else {
            let library = MusicFileLibrary(scope: scope)
            Self.accountLibraries[scope] = library
            files = library
        }
        super.init()
    }

    var isPlaying: Bool { phase == .playing }
    var tonearmIsEngaged: Bool { phase != .resting }
    var hasNext: Bool { queue?.hasNext == true }
    var position: TimeInterval { isPlaying ? (audio?.currentTime ?? pausedPosition) : pausedPosition }

    func rotation(at date: Date) -> Double {
        let elapsed = rotationStarted.map { max(0, date.timeIntervalSince($0)) } ?? 0
        return (rotationAtRest + elapsed * 28).truncatingRemainder(dividingBy: 360)
    }

    func loadLibrary() async {
        do {
            let loaded = try await files.snapshot()
            guard !closed else { return }
            library = loaded
            libraryError = nil
        } catch {
            libraryError = "暂时无法读取曲库，请重试。"
        }
    }

    func importFiles(_ result: Result<[URL], Error>) {
        guard !closed, !importing else { return }
        guard case .success(let urls) = result else {
            importMessage = "无法打开所选文件，请从「文件」中重试。"
            return
        }
        guard !urls.isEmpty else { return }
        importing = true
        importMessage = nil
        importTask = Task { [weak self] in await self?.importTracks(urls) }
    }

    private func importTracks(_ urls: [URL]) async {
        defer { importing = false; importTask = nil }

        var imported = 0
        var failed: [String] = []
        for url in urls {
            guard !closed, !Task.isCancelled else { return }
            do {
                let updated = try await files.importTrack(from: url)
                guard !closed else { return }
                library = updated
                libraryError = nil
                imported += 1
            } catch is CancellationError {
                return
            } catch {
                failed.append(url.lastPathComponent)
            }
        }
        if failed.isEmpty {
            importMessage = "已导入 \(imported) 首歌曲"
        } else {
            let sample = failed.prefix(3).joined(separator: "、")
            let remaining = failed.count > 3 ? "等 \(failed.count) 个文件" : ""
            importMessage = "已导入 \(imported) 首。无法导入：\(sample)\(remaining)"
        }
    }

    func createPlaylist(named name: String, trackIDs: [UUID]) async throws -> MusicPlaylist {
        let (updated, playlist) = try await files.createPlaylist(named: name, trackIDs: trackIDs)
        guard !closed else { throw CancellationError() }
        library = updated
        return playlist
    }

    func select(_ track: MetaSelfCore.MusicTrack, from tracks: [MetaSelfCore.MusicTrack]) {
        guard !closed else { return }
        resumeAfterInterruption = false
        playbackError = nil
        queue = MusicQueue(trackIDs: tracks.map(\.id), startingAt: track.id, mode: mode)
        if currentTrack?.id == track.id, audio != nil {
            if phase == .resting { play() }
            else { refreshRemoteControls() }
        } else {
            let alreadyPlaying = isPlaying
            cueTask?.cancel()
            if prepare(track) {
                if alreadyPlaying { startAudio() }
                else { beginCue() }
            }
        }
    }

    func togglePlayback() {
        if tonearmIsEngaged { pause() }
        else { play() }
    }

    func cycleMode() {
        mode = mode.next
        queue?.changeMode(to: mode)
        refreshRemoteControls()
    }

    func seek(to seconds: TimeInterval) {
        guard let audio, seconds.isFinite else { return }
        let target = min(max(0, seconds), audio.duration)
        audio.currentTime = target
        pausedPosition = target
        publishNowPlaying()
    }

    func previous() {
        if let id = queue?.retreat() { move(to: id) }
        else { seek(to: 0) }
    }

    func next() {
        if let id = queue?.advance() { move(to: id) }
    }

    func interrupt() {
        let shouldResume = tonearmIsEngaged
        pause(deactivate: false)
        audioSessionActive = false
        resumeAfterInterruption = shouldResume
    }

    func endInterruption(shouldResume: Bool) {
        let resume = resumeAfterInterruption && shouldResume
        resumeAfterInterruption = false
        if resume { play() }
    }

    func pause() { pause(deactivate: true) }

    func close() {
        closed = true
        importTask?.cancel()
        cueTask?.cancel()
        audio?.stop()
        audio = nil
        setPhase(.resting)
        if !remoteTargets.isEmpty { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil }
        for (command, target) in remoteTargets { command.removeTarget(target) }
        remoteTargets.removeAll()
        deactivateAudioSession()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let identity = ObjectIdentifier(player)
        Task { @MainActor [weak self] in self?.finishedAudio(identity: identity, successfully: flag) }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let identity = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            if let self, let audio = self.audio, ObjectIdentifier(audio) == identity {
                self.failPlayback()
            }
        }
    }

    private func finishedAudio(identity: ObjectIdentifier, successfully flag: Bool) {
        guard let audio, ObjectIdentifier(audio) == identity, isPlaying else { return }
        guard flag else { failPlayback(); return }
        if mode == .repeatOne {
            audio.currentTime = 0
            startAudio()
            return
        }

        var skippedUnreadableTrack = false
        while let id = queue?.advance(afterFinishing: true) {
            if let track = library.tracks.first(where: { $0.id == id }), prepare(track, reportError: false) {
                startAudio()
                return
            }
            skippedUnreadableTrack = true
        }
        if skippedUnreadableTrack { failPlayback() }
        else {
            seek(to: 0)
            pause()
        }
    }

    private func play() {
        guard !closed, !tonearmIsEngaged else { return }
        playbackError = nil
        guard let currentTrack else {
            if let first = library.tracks.first { select(first, from: library.tracks) }
            return
        }
        if audio == nil && !prepare(currentTrack) { return }
        beginCue()
    }

    private func move(to id: UUID) {
        guard let track = library.tracks.first(where: { $0.id == id }) else { return }
        let keepPlaying = isPlaying
        let keepCueing = phase == .loweringArm
        cueTask?.cancel()
        guard prepare(track) else { return }
        if keepPlaying { startAudio() }
        else if keepCueing { beginCue() }
        else { publishNowPlaying() }
    }

    private func prepare(_ track: MetaSelfCore.MusicTrack, reportError: Bool = true) -> Bool {
        audio?.stop()
        audio = nil
        currentTrack = track
        artwork = UIImage(contentsOfFile: files.artworkURL(for: track).path)
        pausedPosition = 0
        do {
            let prepared = try AVAudioPlayer(contentsOf: files.audioURL(for: track))
            prepared.delegate = self
            audio = prepared
            return true
        } catch {
            if reportError { failPlayback() }
            return false
        }
    }

    private func beginCue() {
        cueTask?.cancel()
        setPhase(.loweringArm)
        refreshRemoteControls()
        cueTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(300)) }
            catch { return }
            guard !Task.isCancelled, let self, self.phase == .loweringArm, !self.closed else { return }
            self.cueTask = nil
            self.startAudio()
        }
    }

    private func startAudio() {
        guard let audio else { failPlayback(); return }
        do {
            if !audioSessionActive {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback, mode: .default)
                try session.setActive(true)
                audioSessionActive = true
            }
            if audio.currentTime >= audio.duration { audio.currentTime = 0 }
            guard audio.play() else { failPlayback(); return }
            setPhase(.playing)
            registerRemoteControls()
            publishNowPlaying()
        } catch {
            failPlayback()
        }
    }

    private func pause(deactivate: Bool) {
        resumeAfterInterruption = false
        cueTask?.cancel()
        cueTask = nil
        pausedPosition = audio?.currentTime ?? 0
        audio?.pause()
        setPhase(.resting)
        publishNowPlaying()
        if deactivate { deactivateAudioSession() }
    }

    private func setPhase(_ next: Phase) {
        let date = Date()
        if isPlaying && next != .playing {
            rotationAtRest = rotation(at: date)
            rotationStarted = nil
        } else if !isPlaying && next == .playing {
            rotationStarted = date
        }
        phase = next
    }

    private func failPlayback() {
        pause()
        playbackError = "这首歌暂时无法播放，可以从曲库选择其他歌曲。"
    }

    private func deactivateAudioSession() {
        guard audioSessionActive else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        audioSessionActive = false
    }

    private func publishNowPlaying() {
        guard !remoteTargets.isEmpty, let track = currentTrack else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyPlaybackDuration: track.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        info[MPMediaItemPropertyArtist] = track.artist
        if let artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: artwork.size) { _ in artwork }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        refreshRemoteControls()
    }

    private func refreshRemoteControls() {
        guard !remoteTargets.isEmpty else { return }
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.isEnabled = !tonearmIsEngaged
        commands.pauseCommand.isEnabled = tonearmIsEngaged
        commands.nextTrackCommand.isEnabled = hasNext
        commands.previousTrackCommand.isEnabled = currentTrack != nil
    }

    private func registerRemoteControls() {
        guard remoteTargets.isEmpty else { return }
        let commands = MPRemoteCommandCenter.shared()
        register(commands.playCommand) { $0.play() }
        register(commands.pauseCommand) { $0.pause() }
        register(commands.togglePlayPauseCommand) { $0.togglePlayback() }
        register(commands.nextTrackCommand) { $0.next() }
        register(commands.previousTrackCommand) { $0.previous() }
        let seek = commands.changePlaybackPositionCommand
        let target = seek.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor [weak self] in self?.seek(to: position) }
            return .success
        }
        remoteTargets.append((seek, target))
    }

    private func register(_ command: MPRemoteCommand, action: @escaping @MainActor (MusicPlayer) -> Void) {
        command.isEnabled = true
        let target = command.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                if let self, !self.closed { action(self) }
            }
            return .success
        }
        remoteTargets.append((command, target))
    }
}
