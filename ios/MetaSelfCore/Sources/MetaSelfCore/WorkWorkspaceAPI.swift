import Foundation

public struct WorkWorkspace: Codable, Sendable {
    public var profile: WorkProfile?
    public var logs: [WorkLog]
    public var credentials: [WorkCredential]
}

public struct WorkProfile: Codable, Sendable {
    public var companyName: String?
    public var department: String?
    public var role: String?
    public var joinedOn: String?
    public var proficient: String?
    public var learning: String?
    public var retired: String?
    public var studyHistory: String?

    public init() {}
}

public struct WorkLog: Codable, Identifiable, Sendable {
    public let id: String
    public let writtenOn: Date
    public let occasion: String?
    public let outcome: String?
    public let nextChange: String?
}

public struct WorkCredential: Codable, Identifiable, Sendable {
    public static let maxAttachmentBytes = 25 * 1024 * 1024

    public let id: String
    public let name: String
    public let originalName: String
    public let mime: String
    public let sizeBytes: Int
    public let createdAt: Date

    public var isPhoto: Bool { mime.lowercased().hasPrefix("image/") }
    fileprivate var fileExtension: String {
        let ext = (originalName as NSString).pathExtension
        return isPhoto ? ext.lowercased() : ext
    }
    fileprivate var archiveKey: String { Self.archiveKey(id: id, size: sizeBytes) }

    fileprivate static func archiveKey(id: String, size: Int) -> String {
        "work-credential/\(id)/\(size)"
    }
}

public enum WorkCredentialError: LocalizedError {
    case invalidName, unsupportedFile, invalidSize, invalidDownload, localArchiveFailed

    public var errorDescription: String? {
        switch self {
        case .invalidName: "证件名称需为 1–120 字符。"
        case .unsupportedFile: "支持 PDF、图片、Word、Excel、PPT、TXT 和 ZIP。"
        case .invalidSize: "请选择不超过 25 MB 的非空文件。"
        case .invalidDownload: "下载的文件与证件记录不一致。"
        case .localArchiveFailed: "无法将照片保存到手机，请检查存储空间后重试。"
        }
    }
}

public final class WorkCredentialDownload: Sendable {
    public let url: URL
    private let persistent: Bool

    fileprivate init(url: URL, persistent: Bool = false) { self.url = url; self.persistent = persistent }

    deinit { if !persistent { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) } }
}

private struct PendingWorkCredentialUpload: Codable {
    let id: String
    let name: String
    let originalName: String
    let mime: String
    let sizeBytes: Int
    let fileExtension: String
    let isPhoto: Bool
}

extension APIClient {
    public func workWorkspace(accessToken: String) async throws -> WorkWorkspace {
        try await send(["work", "workspace"], accessToken: accessToken)
    }

    public func updateWorkProfile(fields: [String: String], accessToken: String) async throws -> WorkProfile {
        try await send(
            ["work", "profile"], method: "PATCH", body: JSONEncoder().encode(fields), accessToken: accessToken
        )
    }

    public func addWorkLog(fields: [String: String], accessToken: String) async throws -> WorkLog {
        try await send(
            ["work", "logs"], method: "POST", body: JSONEncoder().encode(fields), accessToken: accessToken
        )
    }

    public func uploadWorkCredential(
        name: String, file: URL, photoID: UUID = UUID(), accessToken: String
    ) async throws -> WorkCredential {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...120).contains(name.utf16.count) else { throw WorkCredentialError.invalidName }

        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }
        let originalName = file.lastPathComponent
        let ext = file.pathExtension.lowercased()
        guard let mime = Self.credentialTypes[ext] else {
            throw WorkCredentialError.unsupportedFile
        }
        let values = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true, let size = values.fileSize,
              (1...WorkCredential.maxAttachmentBytes).contains(size) else {
            throw WorkCredentialError.invalidSize
        }
        let isPhoto = mime.hasPrefix("image/")
        let bytes = try Data(contentsOf: file, options: isPhoto ? [] : .mappedIfSafe)
        guard (1...WorkCredential.maxAttachmentBytes).contains(bytes.count) else { throw WorkCredentialError.invalidSize }

        let requestedID = photoID.uuidString.lowercased()
        if let offlineStore {
            let key = WorkCredential.archiveKey(id: requestedID, size: bytes.count)
            do {
                try await offlineStore.archiveCredentialPhoto(data: bytes, key: key, ext: ext)
            } catch {
                if isPhoto || offlineOnly { throw WorkCredentialError.localArchiveFailed }
            }
        } else if isPhoto || offlineOnly {
            throw WorkCredentialError.localArchiveFailed
        }

        if offlineOnly {
            return try await enqueueOfflineWorkCredential(
                id: requestedID, name: name, originalName: originalName,
                mime: mime, sizeBytes: bytes.count, ext: ext, isPhoto: isPhoto
            )
        }

        do {
            return try await performWorkCredentialUpload(
                id: requestedID, name: name, originalName: originalName,
                mime: mime, bytes: bytes, isPhoto: isPhoto, accessToken: accessToken
            )
        } catch is URLError {
            return try await enqueueOfflineWorkCredential(
                id: requestedID, name: name, originalName: originalName,
                mime: mime, sizeBytes: bytes.count, ext: ext, isPhoto: isPhoto
            )
        }
    }

    func syncPendingWorkCredentialUpload(_ operation: OfflineOperation, token: String) async throws {
        guard !offlineOnly, let offlineStore else { throw OfflineError.unavailable }
        let pending = try JSONDecoder().decode(PendingWorkCredentialUpload.self, from: operation.body)
        let key = WorkCredential.archiveKey(id: pending.id, size: pending.sizeBytes)
        guard let url = try await offlineStore.assetURL(key: key, ext: pending.fileExtension, expectedSize: pending.sizeBytes) else {
            throw OfflineError.unavailable
        }
        let bytes = try Data(contentsOf: url, options: .mappedIfSafe)
        _ = try await performWorkCredentialUpload(
            id: pending.id, name: pending.name, originalName: pending.originalName,
            mime: pending.mime, bytes: bytes, isPhoto: pending.isPhoto, accessToken: token
        )
    }

    private func enqueueOfflineWorkCredential(
        id: String, name: String, originalName: String, mime: String, sizeBytes: Int, ext: String, isPhoto: Bool
    ) async throws -> WorkCredential {
        guard let offlineStore else { throw OfflineError.unavailable }
        let local = WorkCredential(
            id: id, name: name, originalName: originalName, mime: mime, sizeBytes: sizeBytes, createdAt: .now
        )
        try? await offlineStore.rememberCredentialPhoto(local)
        let payload = try JSONEncoder().encode(
            PendingWorkCredentialUpload(
                id: id, name: name, originalName: originalName,
                mime: mime, sizeBytes: sizeBytes, fileExtension: ext, isPhoto: isPhoto
            )
        )
        try await offlineStore.enqueueBinaryUpload(
            id: id, path: "/work/credentials/upload/\(id)", body: payload, createdAt: local.createdAt
        )
        return local
    }

    private func performWorkCredentialUpload(
        id requestedID: String, name: String, originalName: String, mime: String, bytes: Data, isPhoto: Bool, accessToken: String
    ) async throws -> WorkCredential {
        let boundary = "MetaSelf-" + UUID().uuidString
        let filename = originalName.replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: "\"", with: "_")
            .replacingOccurrences(of: "\r", with: "_")
            .replacingOccurrences(of: "\n", with: "_")
        var body = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"name\"\r\n\r\n\(name)\r\n".utf8)
        if isPhoto {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"photoId\"\r\n\r\n\(requestedID)\r\n".utf8))
        }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8))
        body.append(bytes)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        let saved: WorkCredential = try await send(
            ["work", "credentials"], method: "POST", body: body,
            contentType: "multipart/form-data; boundary=\(boundary)", accessToken: accessToken
        )
        if isPhoto {
            guard saved.id == requestedID, saved.sizeBytes == bytes.count, saved.mime == mime else {
                throw APIError.invalidResponse
            }
            do {
                try await offlineStore?.rememberCredentialPhoto(saved)
            } catch {
                throw WorkCredentialError.localArchiveFailed
            }
        }
        return saved
    }

    public func downloadWorkCredential(_ item: WorkCredential, accessToken: String) async throws -> WorkCredentialDownload {
        if let saved = try await offlineStore?.assetURL(key: item.archiveKey, ext: item.fileExtension, expectedSize: item.sizeBytes) {
            return WorkCredentialDownload(url: saved, persistent: true)
        }
        if offlineOnly { throw OfflineError.unavailable }
        let request = try makeRequest(
            ["work", "credentials", item.id], accept: item.mime, accessToken: accessToken
        )
        let (source, response) = try await session.download(for: request)
        defer { try? FileManager.default.removeItem(at: source) }
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw responseError(status: http.statusCode, bytes: (try? Data(contentsOf: source)) ?? Data())
        }
        let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard http.mimeType?.lowercased() == item.mime.lowercased(), size == item.sizeBytes,
              (1...WorkCredential.maxAttachmentBytes).contains(item.sizeBytes) else {
            throw WorkCredentialError.invalidDownload
        }

        let controls = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/\\:"))
        let safeName = item.originalName.components(separatedBy: controls).joined(separator: "_")
        let baseName = (safeName as NSString).deletingPathExtension
        let suffix = (safeName as NSString).pathExtension
        var shortName = ""
        var length = 0
        for character in baseName {
            length += String(character).utf8.count
            if length > 200 { break }
            shortName.append(character)
        }
        if ["", ".", ".."].contains(shortName) { shortName = "证件" }
        let filename = suffix.utf8.count > 40 || suffix.isEmpty ? shortName : shortName + "." + suffix
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        var attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        #if os(iOS)
        attributes[.protectionKey] = FileProtectionType.complete
        #endif
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: attributes)
        let destination = directory.appendingPathComponent(filename)
        do {
            try FileManager.default.moveItem(at: source, to: destination)
            var fileAttributes: [FileAttributeKey: Any] = [.posixPermissions: 0o600]
            #if os(iOS)
            fileAttributes[.protectionKey] = FileProtectionType.complete
            #endif
            try FileManager.default.setAttributes(fileAttributes, ofItemAtPath: destination.path)
            if let offlineStore {
                let saved = try await offlineStore.saveAsset(source: destination, key: item.archiveKey, ext: item.fileExtension)
                try? FileManager.default.removeItem(at: directory)
                return WorkCredentialDownload(url: saved, persistent: true)
            }
            return WorkCredentialDownload(url: destination)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    private static var credentialTypes: [String: String] {
        [
            "pdf": "application/pdf", "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg",
            "webp": "image/webp", "gif": "image/gif", "heic": "image/heic", "heif": "image/heif",
            "doc": "application/msword",
            "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
            "xls": "application/vnd.ms-excel",
            "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
            "ppt": "application/vnd.ms-powerpoint",
            "pptx": "application/vnd.openxmlformats-officedocument.presentationml.presentation",
            "txt": "text/plain", "zip": "application/zip",
        ]
    }
}

public struct SpeakingMaterial: Codable, Identifiable, Sendable {
    public let id: String
    public let level: String
    public let text: String
    public let replaces: String?
    public let createdAt: Date
}

extension APIClient {
    public func speakingMaterials(accessToken: String) async throws -> [SpeakingMaterial] {
        let path = ["work", "speaking"]
        let rows: [SpeakingMaterial] = try await send(path, accessToken: accessToken)
        if let data = await offlineStore?.read("/work/speaking") {
            return try decode(data)
        }
        return rows
    }

    public func saveSpeakingMaterial(level: String, text: String, replaces: String?, accessToken: String) async throws -> SpeakingMaterial {
        var input = ["id": UUID().uuidString.lowercased(), "level": level, "text": text]
        input["replaces"] = replaces
        let row: SpeakingMaterial = try await send(["work","speaking"], method: "POST",
            body: JSONEncoder().encode(input), accessToken: accessToken)
        if let offlineStore {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try await offlineStore.save(encoder.encode(["data": [row]]), key: "/work/speaking")
        }
        return row
    }
}
