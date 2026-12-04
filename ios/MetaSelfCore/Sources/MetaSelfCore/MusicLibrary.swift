import Foundation

public struct MusicTrack: Codable, Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let artist: String?
    public let duration: TimeInterval
    public let fileExtension: String

    public init(id: UUID, title: String, artist: String?, duration: TimeInterval, fileExtension: String) {
        self.id = id
        self.title = title
        self.artist = artist
        self.duration = duration
        self.fileExtension = fileExtension
    }

    public var fileName: String {
        let suffix = fileExtension.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return suffix.isEmpty ? id.uuidString : "\(id.uuidString).\(suffix)"
    }
}

public struct MusicPlaylist: Codable, Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let trackIDs: [UUID]
}

public struct MusicLibrary: Codable, Sendable {
    public private(set) var tracks: [MusicTrack] = []
    public private(set) var playlists: [MusicPlaylist] = []

    public init() {}

    public mutating func add(_ track: MusicTrack) {
        tracks.append(track)
    }

    public func tracks(in playlist: MusicPlaylist) -> [MusicTrack] {
        let index = Dictionary(tracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return playlist.trackIDs.compactMap { index[$0] }
    }

    @discardableResult
    public mutating func createPlaylist(named input: String, trackIDs: [UUID]) throws -> MusicPlaylist {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw PlaylistError.emptyName }
        let available = Set(tracks.map(\.id))
        var included = Set<UUID>()
        let selection = trackIDs.filter { available.contains($0) && included.insert($0).inserted }
        guard !selection.isEmpty else { throw PlaylistError.noTracks }
        let playlist = MusicPlaylist(id: UUID(), name: name, trackIDs: selection)
        playlists.append(playlist)
        return playlist
    }

    public enum PlaylistError: Error {
        case emptyName
        case noTracks
    }
}

public enum MusicPlaybackMode: Sendable {
    case sequential, shuffle, repeatOne

    public var next: Self {
        switch self {
        case .sequential: .shuffle
        case .shuffle: .repeatOne
        case .repeatOne: .sequential
        }
    }
}

public struct MusicQueue: Sendable {
    private let tracks: [UUID]
    private var order: [UUID]
    private var index: Int
    public private(set) var mode: MusicPlaybackMode

    public init(trackIDs: [UUID], startingAt id: UUID, mode: MusicPlaybackMode) {
        var seen = Set<UUID>()
        let tracks = trackIDs.filter { seen.insert($0).inserted }
        self.tracks = tracks
        self.mode = mode
        self.order = mode == .shuffle ? Self.shuffled(tracks, startingAt: id) : tracks
        self.index = order.firstIndex(of: id) ?? 0
    }

    public var current: UUID? { order.isEmpty ? nil : order[index] }
    public var hasNext: Bool { index + 1 < order.count }
    public var hasPrevious: Bool { index > 0 }

    public mutating func changeMode(to next: MusicPlaybackMode) {
        guard mode != next else { return }
        if let current, mode == .shuffle || next == .shuffle {
            order = next == .shuffle ? Self.shuffled(tracks, startingAt: current) : tracks
            index = order.firstIndex(of: current) ?? 0
        }
        mode = next
    }

    public mutating func advance(afterFinishing: Bool = false) -> UUID? {
        if afterFinishing && mode == .repeatOne { return current }
        guard hasNext else { return nil }
        index += 1
        return current
    }

    public mutating func retreat() -> UUID? {
        guard hasPrevious else { return nil }
        index -= 1
        return current
    }

    private static func shuffled(_ tracks: [UUID], startingAt current: UUID) -> [UUID] {
        tracks.contains(current) ? [current] + tracks.filter { $0 != current }.shuffled() : tracks.shuffled()
    }
}
