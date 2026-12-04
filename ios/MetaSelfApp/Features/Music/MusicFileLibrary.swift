import AVFoundation
import CryptoKit
import ImageIO
import MetaSelfCore
import UIKit

actor MusicFileLibrary {
    private let directory: URL
    private var cached: MusicLibrary?

    init(scope: String) {
        let key = SHA256.hash(data: Data(scope.utf8)).map { String(format: "%02x", $0) }.joined()
        directory = URL.applicationSupportDirectory.appending(path: "MetaSelfMusic/\(key)", directoryHint: .isDirectory)
    }

    nonisolated func audioURL(for track: MetaSelfCore.MusicTrack) -> URL {
        directory.appending(path: track.fileName)
    }

    nonisolated func artworkURL(for track: MetaSelfCore.MusicTrack) -> URL {
        directory.appending(path: "\(track.id.uuidString).jpg")
    }

    func snapshot() throws -> MusicLibrary {
        if let cached { return cached }
        let stored: MusicLibrary
        do {
            stored = try JSONDecoder().decode(MusicLibrary.self, from: Data(contentsOf: indexURL))
        } catch CocoaError.fileReadNoSuchFile {
            stored = MusicLibrary()
        }
        cached = stored
        return stored
    }

    func importTrack(from source: URL) async throws -> MusicLibrary {
        _ = try snapshot()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = UUID()
        let file = MetaSelfCore.MusicTrack(id: id, title: "", artist: nil, duration: 0, fileExtension: source.pathExtension)
        let destination = audioURL(for: file)
        let artwork = artworkURL(for: file)
        do {
            try copyAudio(from: source, to: destination)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                                   ofItemAtPath: destination.path)
            let duration = try AVAudioPlayer(contentsOf: destination).duration
            guard duration.isFinite && duration > 0 else { throw ImportError.unplayable }

            let metadata = (try? await AVURLAsset(url: destination).load(.commonMetadata)) ?? []
            let fallback = source.deletingPathExtension().lastPathComponent
            let title = await text(in: metadata, field: .commonIdentifierTitle) ?? (fallback.isEmpty ? "未命名歌曲" : fallback)
            let artist = await text(in: metadata, field: .commonIdentifierArtist)
            if let cover = AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .commonIdentifierArtwork).first,
               let bytes = try? await cover.load(.dataValue), let jpeg = thumbnail(from: bytes) {
                try? jpeg.write(to: artwork, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
            try Task.checkCancellation()
            var library = try snapshot()
            library.add(.init(id: id, title: title, artist: artist, duration: duration, fileExtension: source.pathExtension))
            try save(library)
            return library
        } catch {
            try? FileManager.default.removeItem(at: destination)
            try? FileManager.default.removeItem(at: artwork)
            throw error
        }
    }

    func createPlaylist(named name: String, trackIDs: [UUID]) throws -> (MusicLibrary, MusicPlaylist) {
        var library = try snapshot()
        let playlist = try library.createPlaylist(named: name, trackIDs: trackIDs)
        try save(library)
        return (library, playlist)
    }

    private var indexURL: URL { directory.appending(path: "library.json") }

    private func save(_ library: MusicLibrary) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(library).write(to: indexURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        cached = library
    }

    private func copyAudio(from source: URL, to destination: URL) throws {
        let accessed = source.startAccessingSecurityScopedResource()
        defer { if accessed { source.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { readable in
            do { try FileManager.default.copyItem(at: readable, to: destination) }
            catch { copyError = error }
        }
        if let error = coordinationError { throw error }
        if let error = copyError { throw error }
    }

    private func text(in items: [AVMetadataItem], field: AVMetadataIdentifier) async -> String? {
        guard let item = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: field).first,
              let raw = try? await item.load(.stringValue) else { return nil }
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : clean
    }

    private func thumbnail(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 360,
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.87)
    }

    private enum ImportError: Error {
        case unplayable
    }
}
