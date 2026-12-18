import AVFoundation
import CoreTransferable
import CryptoKit
import Foundation
import Observation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Transferable Video Importer (Offline-First)

struct ImportedVideoFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let source = received.file
            let ext = source.pathExtension.isEmpty ? "mov" : source.pathExtension
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("HomeTwinVideo-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let dest = dir.appendingPathComponent("clip.\(ext)")
            try FileManager.default.copyItem(at: source, to: dest)
            return ImportedVideoFile(url: dest)
        }
    }
}

// MARK: - Local-First Residential Digital Twin Store

@MainActor
@Observable
final class HomeTwinStore {
    let scope: String
    var archive: HomeTwinArchive
    var lastError: String?

    @ObservationIgnored private let archiveURL: URL
    @ObservationIgnored private let mediaDirectory: URL
    @ObservationIgnored private var imageCache: [String: UIImage] = [:]

    private static var instances: [String: HomeTwinStore] = [:]

    static func shared(for scope: String) -> HomeTwinStore {
        if let existing = instances[scope] {
            return existing
        }
        let created = HomeTwinStore(scope: scope)
        instances[scope] = created
        return created
    }

    init(scope: String) {
        self.scope = scope
        let digest = SHA256.hash(data: Data(scope.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let baseRoot = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory
        let folder = baseRoot
            .appendingPathComponent("MetaSelfHomeTwin", isDirectory: true)
            .appendingPathComponent(digest, isDirectory: true)
        self.archiveURL = folder.appendingPathComponent("archive.json")
        self.mediaDirectory = folder.appendingPathComponent("media", isDirectory: true)

        try? FileManager.default.createDirectory(
            at: mediaDirectory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )

        if let data = try? Data(contentsOf: archiveURL), !data.isEmpty {
            if let decoded = try? Self.decoder.decode(HomeTwinArchive.self, from: data) {
                self.archive = decoded
            } else {
                // Never overwrite an existing local archive on decode failure (preserves offline data & avoids wiping server).
                self.archive = HomeTwinArchive.initialSeed()
            }
        } else {
            let seeded = HomeTwinArchive.initialSeed()
            self.archive = seeded
            persist()
        }
    }

    func reloadFromDisk() {
        guard let data = try? Data(contentsOf: archiveURL), !data.isEmpty,
              let decoded = try? Self.decoder.decode(HomeTwinArchive.self, from: data) else { return }
        self.archive = decoded
    }

    private static var encoder: JSONEncoder {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        return enc
    }

    private static var decoder: JSONDecoder {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            let withFrac = ISO8601DateFormatter()
            withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = withFrac.date(from: raw) { return d }
            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            if let d = plain.date(from: raw) { return d }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO8601 date: \(raw)")
        }
        return dec
    }

    func persist() {
        archive.updatedAt = Date()
        do {
            let data = try Self.encoder.encode(archive)
            try FileManager.default.createDirectory(
                at: archiveURL.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try data.write(to: archiveURL, options: [.atomic, .completeFileProtection])
            lastError = nil
        } catch {
            lastError = "本机档案保存失败：\(error.localizedDescription)"
        }
    }

    // MARK: - Media Storage (100% Offline-First)

    func mediaURL(for filename: String?) -> URL? {
        guard let filename, !filename.isEmpty else { return nil }
        let url = mediaDirectory.appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func loadImage(named filename: String?) -> UIImage? {
        guard let filename, !filename.isEmpty else { return nil }
        if let cached = imageCache[filename] {
            return cached
        }
        guard let url = mediaURL(for: filename),
              let image = UIImage(contentsOfFile: url.path) else {
            return nil
        }
        imageCache[filename] = image
        return image
    }

    @discardableResult
    func saveImageData(_ data: Data, preferredExtension: String = "jpg") throws -> String {
        let ext = preferredExtension.lowercased().isEmpty ? "jpg" : preferredExtension.lowercased()
        let filename = "\(UUID().uuidString).\(ext)"
        let target = mediaDirectory.appendingPathComponent(filename)
        let bytesToWrite: Data
        if let uiImage = UIImage(data: data), ext == "jpg",
           let compressed = uiImage.jpegData(compressionQuality: 0.86) {
            bytesToWrite = compressed
            imageCache[filename] = uiImage
        } else {
            bytesToWrite = data
            if let uiImage = UIImage(data: data) {
                imageCache[filename] = uiImage
            }
        }
        try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        try bytesToWrite.write(to: target, options: [.atomic, .completeFileProtection])
        return filename
    }

    @discardableResult
    func importMediaFile(from sourceURL: URL, fallbackExtension: String = "dat") throws -> (filename: String, ext: String) {
        let scoped = sourceURL.startAccessingSecurityScopedResource()
        defer { if scoped { sourceURL.stopAccessingSecurityScopedResource() } }

        let ext = sourceURL.pathExtension.isEmpty ? fallbackExtension : sourceURL.pathExtension.lowercased()
        let filename = "\(UUID().uuidString).\(ext)"
        let target = mediaDirectory.appendingPathComponent(filename)
        try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.removeItem(at: target)
        }
        try FileManager.default.copyItem(at: sourceURL, to: target)
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600, .protectionKey: FileProtectionType.complete],
            ofItemAtPath: target.path
        )
        return (filename, ext)
    }

    func removeMediaFile(named filename: String?) {
        guard let filename, !filename.isEmpty else { return }
        imageCache.removeValue(forKey: filename)
        let target = mediaDirectory.appendingPathComponent(filename)
        try? FileManager.default.removeItem(at: target)
    }

    // MARK: - Cross-Tab Unified Lookups (Single Source of Truth)

    func room(id: String?) -> HomeRoom? {
        guard let id else { return nil }
        return archive.rooms.first { $0.id == id }
    }

    func asset(id: String?) -> HomeAsset? {
        guard let id else { return nil }
        return archive.assets.first { $0.id == id }
    }

    func design(id: String?) -> HomeDesignExperience? {
        guard let id else { return nil }
        return archive.designPrinciples.first { $0.id == id }
    }

    func document(id: String?) -> HomeArchiveDocument? {
        guard let id else { return nil }
        return archive.documents.first { $0.id == id }
    }

    func assets(in roomID: String) -> [HomeAsset] {
        archive.assets.filter { $0.roomID == roomID }
    }

    func designs(forAsset asset: HomeAsset) -> [HomeDesignExperience] {
        archive.designPrinciples.filter {
            asset.linkedDesignIDs.contains($0.id) || $0.linkedAssetIDs.contains(asset.id)
        }
    }

    func designs(forRoom roomID: String) -> [HomeDesignExperience] {
        archive.designPrinciples.filter { $0.linkedRoomIDs.contains(roomID) }
    }

    func documents(forRoom roomID: String) -> [HomeArchiveDocument] {
        archive.documents.filter { $0.roomID == roomID }
    }

    func documents(forAsset assetID: String) -> [HomeArchiveDocument] {
        archive.documents.filter { $0.assetID == assetID }
    }

    func roomPhotoFilenames(for room: HomeRoom) -> [String] {
        var files = room.photoFilenames
        for doc in documents(forRoom: room.id) where doc.kind == .photo {
            if let file = doc.localFilename, !files.contains(file) {
                files.append(file)
            }
        }
        return files
    }

    // MARK: - Mutations

    func updateProfile(_ profile: HomeProfile) {
        archive.profile = profile
        persist()
    }

    func setCoverPhoto(_ data: Data) {
        do {
            let old = archive.profile.coverPhotoFilename
            let filename = try saveImageData(data)
            archive.profile.coverPhotoFilename = filename
            persist()
            if let old, old != filename { removeMediaFile(named: old) }
        } catch {
            lastError = "封面保存失败：\(error.localizedDescription)"
        }
    }

    func setFloorPlanImage(_ data: Data, version: FloorPlanVersion) {
        do {
            let filename = try saveImageData(data, preferredExtension: "png")
            switch version {
            case .calibrated:
                let old = archive.floorPlan.calibratedImageFilename
                archive.floorPlan.calibratedImageFilename = filename
                archive.floorPlan.isCalibrated = true
                if let old, old != filename { removeMediaFile(named: old) }
            case .original:
                let old = archive.floorPlan.originalImageFilename
                archive.floorPlan.originalImageFilename = filename
                if let old, old != filename { removeMediaFile(named: old) }
                if let idx = archive.documents.firstIndex(where: { $0.id == "doc-floorplan-raw" }) {
                    archive.documents[idx].localFilename = filename
                    archive.documents[idx].fileExtension = "png"
                    archive.documents[idx].dataState = .verified
                }
            }
            persist()
        } catch {
            lastError = "户型图保存失败：\(error.localizedDescription)"
        }
    }

    func clearFloorPlanImage(version: FloorPlanVersion) {
        switch version {
        case .calibrated:
            removeMediaFile(named: archive.floorPlan.calibratedImageFilename)
            archive.floorPlan.calibratedImageFilename = nil
        case .original:
            removeMediaFile(named: archive.floorPlan.originalImageFilename)
            archive.floorPlan.originalImageFilename = nil
        }
        persist()
    }

    func toggleFloorPlanCalibrated() {
        archive.floorPlan.isCalibrated.toggle()
        persist()
    }

    func updateRoom(_ updated: HomeRoom) {
        if let idx = archive.rooms.firstIndex(where: { $0.id == updated.id }) {
            archive.rooms[idx] = updated
            persist()
        }
    }

    func addPhoto(toRoom roomID: String, data: Data) {
        guard let idx = archive.rooms.firstIndex(where: { $0.id == roomID }) else { return }
        do {
            let filename = try saveImageData(data)
            archive.rooms[idx].photoFilenames.insert(filename, at: 0)
            let roomName = archive.rooms[idx].name
            archive.documents.insert(
                HomeArchiveDocument(
                    id: "doc-photo-\(UUID().uuidString.prefix(8))",
                    title: "\(roomName)实景照片",
                    kind: .photo,
                    subtitle: "本机导入 · 关联\(roomName)",
                    note: "从房间档案添加的真实室内影像，用于空间对照。",
                    dataState: .verified,
                    roomID: roomID,
                    assetID: nil,
                    localFilename: filename,
                    fileExtension: "jpg",
                    createdAt: Date()
                ),
                at: 0
            )
            persist()
        } catch {
            lastError = "照片保存失败：\(error.localizedDescription)"
        }
    }

    func removePhoto(fromRoom roomID: String, filename: String) {
        guard let idx = archive.rooms.firstIndex(where: { $0.id == roomID }) else { return }
        archive.rooms[idx].photoFilenames.removeAll { $0 == filename }
        archive.documents.removeAll { $0.localFilename == filename }
        removeMediaFile(named: filename)
        persist()
    }

    func saveAsset(_ item: HomeAsset) {
        if let idx = archive.assets.firstIndex(where: { $0.id == item.id }) {
            archive.assets[idx] = item
        } else {
            archive.assets.insert(item, at: 0)
        }
        persist()
    }

    func deleteAsset(id: String) {
        if let existing = asset(id: id) {
            for photo in existing.photoFilenames {
                removeMediaFile(named: photo)
            }
        }
        archive.assets.removeAll { $0.id == id }
        persist()
    }

    func addPhoto(toAsset assetID: String, data: Data) {
        guard let idx = archive.assets.firstIndex(where: { $0.id == assetID }) else { return }
        do {
            let filename = try saveImageData(data)
            archive.assets[idx].photoFilenames.insert(filename, at: 0)
            persist()
        } catch {
            lastError = "资产照片保存失败：\(error.localizedDescription)"
        }
    }

    func saveColorSwatch(_ swatch: HomeColorSwatch) {
        if let idx = archive.colorPalette.firstIndex(where: { $0.id == swatch.id }) {
            archive.colorPalette[idx] = swatch
        } else {
            archive.colorPalette.append(swatch)
        }
        persist()
    }

    func deleteColorSwatch(id: String) {
        archive.colorPalette.removeAll { $0.id == id }
        persist()
    }

    func saveDesign(_ item: HomeDesignExperience) {
        if let idx = archive.designPrinciples.firstIndex(where: { $0.id == item.id }) {
            archive.designPrinciples[idx] = item
        } else {
            archive.designPrinciples.insert(item, at: 0)
        }
        persist()
    }

    func deleteDesign(id: String) {
        if let existing = design(id: id) {
            for photo in existing.photoFilenames {
                removeMediaFile(named: photo)
            }
        }
        archive.designPrinciples.removeAll { $0.id == id }
        persist()
    }

    func addPhoto(toDesign designID: String, data: Data) {
        guard let idx = archive.designPrinciples.firstIndex(where: { $0.id == designID }) else { return }
        do {
            let filename = try saveImageData(data)
            archive.designPrinciples[idx].photoFilenames.insert(filename, at: 0)
            persist()
        } catch {
            lastError = "案例照片保存失败：\(error.localizedDescription)"
        }
    }

    func saveLivingReview(_ review: HomeLivingReview) {
        if let idx = archive.livingReviews.firstIndex(where: { $0.id == review.id }) {
            archive.livingReviews[idx] = review
        } else {
            archive.livingReviews.insert(review, at: 0)
        }
        persist()
    }

    func deleteLivingReview(id: String) {
        archive.livingReviews.removeAll { $0.id == id }
        persist()
    }

    func saveDocument(_ doc: HomeArchiveDocument) {
        if let idx = archive.documents.firstIndex(where: { $0.id == doc.id }) {
            archive.documents[idx] = doc
        } else {
            archive.documents.insert(doc, at: 0)
        }
        persist()
    }

    func attachMedia(toDocument docID: String, filename: String, ext: String, dataState: DataVerificationState = .verified) {
        guard let idx = archive.documents.firstIndex(where: { $0.id == docID }) else { return }
        let old = archive.documents[idx].localFilename
        archive.documents[idx].localFilename = filename
        archive.documents[idx].fileExtension = ext
        archive.documents[idx].dataState = dataState
        if docID == "doc-floorplan-raw" {
            archive.floorPlan.originalImageFilename = filename
        }
        persist()
        if let old, old != filename { removeMediaFile(named: old) }
    }

    func deleteDocument(id: String) {
        if let existing = document(id: id) {
            removeMediaFile(named: existing.localFilename)
        }
        archive.documents.removeAll { $0.id == id }
        persist()
    }

    func toggleChecklist(id: String) {
        guard let idx = archive.checklist.firstIndex(where: { $0.id == id }) else { return }
        archive.checklist[idx].isCompleted.toggle()
        persist()
    }

    func addChecklistItem(title: String, priority: ChecklistPriority) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        archive.checklist.append(
            HomeChecklistItem(
                id: "chk-\(UUID().uuidString.prefix(8))",
                priority: priority,
                title: trimmed,
                isCompleted: false
            )
        )
        persist()
    }

    func deleteChecklistItem(id: String) {
        archive.checklist.removeAll { $0.id == id }
        persist()
    }

    var completedChecklistCount: Int {
        archive.checklist.filter(\.isCompleted).count
    }

    var checklistProgress: Double {
        guard !archive.checklist.isEmpty else { return 0 }
        return Double(completedChecklistCount) / Double(archive.checklist.count)
    }
}
