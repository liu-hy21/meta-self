import Foundation

public enum ReimbursementKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case invoice = "INVOICE"
    case medicalRecord = "MEDICAL_RECORD"
    case expenseList = "EXPENSE_LIST"

    public var id: Self { self }
}

public struct BodyReimbursement: Codable, Identifiable, Sendable {
    public static let imageLimit = 12
    public static let byteLimit = 75 * 1024 * 1024
    public let id: String
    public let day: String
    public let createdAt: Date
    public let images: [ReimbursementImage]
}

public struct ReimbursementImage: Codable, Identifiable, Sendable {
    public let id: String
    public let kind: ReimbursementKind
    public let mime: String
    public let sizeBytes: Int
    public let sha256: String

    fileprivate static func archiveKey(_ imageID: String, digest: String) -> String {
        "body-reimbursement/\(imageID)/\(digest)"
    }

    fileprivate var fileExtension: String? {
        switch mime {
        case "image/jpeg": "jpg"
        case "image/png": "png"
        case "image/heic": "heic"
        case "image/heif": "heif"
        case "image/webp": "webp"
        case "image/gif": "gif"
        default: nil
        }
    }
}

public enum ReimbursementUploadError: LocalizedError {
    case invalidDate, invalidImages

    public var errorDescription: String? {
        switch self {
        case .invalidDate: "请选择有效的报销日期。"
        case .invalidImages: "请至少选择一张照片，每笔最多 12 张，每张不超过 25 MB，合计不超过 75 MB。"
        }
    }
}

extension APIClient {
    public func bodyReimbursements(accessToken: String) async throws -> [BodyReimbursement] {
        try await send(["body", "reimbursements"], accessToken: accessToken)
    }

    public func uploadReimbursement(
        id: UUID, day: String, attachments: [ReimbursementKind: [URL]], accessToken: String
    ) async throws -> BodyReimbursement {
        guard !offlineOnly, let offlineStore else { throw OfflineError.unavailable }
        guard day.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else {
            throw ReimbursementUploadError.invalidDate
        }
        let recordID = id.uuidString.lowercased()
        let photos = ReimbursementKind.allCases.flatMap { kind in
            (attachments[kind] ?? []).map { (kind, $0) }
        }
        guard (1...BodyReimbursement.imageLimit).contains(photos.count) else {
            throw ReimbursementUploadError.invalidImages
        }

        var staged: [(String, URL)] = []
        var expected: [ReimbursementImage] = []
        var total = 0
        for (index, (kind, source)) in photos.enumerated() {
            try Task.checkCancellation()
            let size = try source.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            let suffix = source.pathExtension.lowercased()
            let ext = suffix == "jpeg" ? "jpg" : suffix
            guard size.isRegularFile == true, let bytes = size.fileSize,
                  (1...WorkCredential.maxAttachmentBytes).contains(bytes),
                  ["png", "jpg", "webp", "gif", "heic", "heif"].contains(ext) else {
                throw ReimbursementUploadError.invalidImages
            }
            total += bytes
            guard total <= BodyReimbursement.byteLimit else { throw ReimbursementUploadError.invalidImages }
            let digest = OfflineStore.digest(try Data(contentsOf: source, options: .mappedIfSafe))
            let imageID = "\(recordID)-\(index)"
            let key = ReimbursementImage.archiveKey(imageID, digest: digest)
            let archived: URL
            if let saved = try await offlineStore.assetURL(key: key, ext: ext, expectedSize: bytes) {
                archived = saved
            } else {
                archived = try await offlineStore.saveAsset(source: source, key: key, ext: ext)
            }
            staged.append((kind.rawValue, archived))
            let mime = ext == "jpg" ? "image/jpeg" : "image/\(ext)"
            expected.append(ReimbursementImage(id: imageID, kind: kind, mime: mime, sizeBytes: bytes, sha256: digest))
        }

        let boundary = UUID().uuidString
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(boundary, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let body = folder.appendingPathComponent("materials")
        try writeBodyImageUpload(fields: [("id", recordID), ("day", day)], attachments: staged, boundary: boundary, to: body)
        let request = try makeRequest(
            ["body", "reimbursements"], method: "POST",
            contentType: "multipart/form-data; boundary=\(boundary)", accessToken: accessToken
        )
        let (data, response) = try await session.upload(for: request, fromFile: body)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw responseError(status: http.statusCode, bytes: data)
        }
        let record: BodyReimbursement = try decode(data)
        guard record.id == recordID, record.day == day, record.images.count == expected.count,
              zip(record.images, expected).allSatisfy({ saved, local in
                  saved.id == local.id && saved.kind == local.kind && saved.mime == local.mime &&
                      saved.sizeBytes == local.sizeBytes && saved.sha256 == local.sha256
              }) else { throw APIError.invalidResponse }
        try await offlineStore.rememberReimbursement(record)
        await offlineStore.noteRemoteMutation()
        return record
    }

    public func reimbursementImage(_ image: ReimbursementImage, accessToken: String) async throws -> URL {
        let key = ReimbursementImage.archiveKey(image.id, digest: image.sha256)
        guard let offlineStore else { throw OfflineError.unavailable }
        guard let ext = image.fileExtension else { throw APIError.invalidResponse }
        if let saved = try await offlineStore.assetURL(key: key, ext: ext, expectedSize: image.sizeBytes) {
            return saved
        }
        if offlineOnly { throw OfflineError.unavailable }
        let request = try makeRequest(["body", "reimbursements", "images", image.id], accept: "image/*", accessToken: accessToken)
        let (file, response) = try await session.download(for: request)
        defer { try? FileManager.default.removeItem(at: file) }
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw responseError(status: http.statusCode, bytes: (try? Data(contentsOf: file)) ?? Data())
        }
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard http.mimeType == image.mime, size == image.sizeBytes,
              OfflineStore.digest(try Data(contentsOf: file, options: .mappedIfSafe)) == image.sha256 else {
            throw APIError.invalidResponse
        }
        return try await offlineStore.saveAsset(source: file, key: key, ext: ext)
    }
}
