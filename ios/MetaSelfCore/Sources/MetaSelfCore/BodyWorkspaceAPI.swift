import Foundation

public struct BodyWorkspaceSnapshot: Codable, Sendable {
    public let identity: BodyIdentity?
    public let diet: BodyDietDetails?
    public let measures: [BodyMeasurement]
    public let sleep: [BodySleepEntry]
    public let exams: [BodyExamReport]
    public let medical: [BodyMedicalVisit]
}

public struct BodyIdentity: Codable, Sendable {
    public let heightCm: Double?
    public let birthDate: String?
    public let gender: String?
    public let bloodType: String?

    public init(heightCm: Double?, birthDate: String?, gender: String?, bloodType: String?) {
        self.heightCm = heightCm
        self.birthDate = birthDate
        self.gender = gender
        self.bloodType = bloodType
    }
}

public struct BodyDietDetails: Codable, Sendable {
    public let proteinFoods: String?
    public let fatFoods: String?
    public let carbFoods: String?
    public let vitaminFoods: String?

    public init(proteinFoods: String?, fatFoods: String?, carbFoods: String?, vitaminFoods: String?) {
        self.proteinFoods = proteinFoods
        self.fatFoods = fatFoods
        self.carbFoods = carbFoods
        self.vitaminFoods = vitaminFoods
    }
}

public struct BodyMeasurement: Codable, Identifiable, Sendable {
    public let id: String
    public let logDate: String
    public let weightKg: Double?
    public let bodyFatPct: Double?
    public let chestCm: Double?
    public let waistCm: Double?
    public let thighCm: Double?
}

public struct BodySleepEntry: Codable, Identifiable, Sendable {
    public let id: String
    public let logDate: String
    public let sleepStart: String?
    public let wakeTime: String?
    public let durationHours: Double
}

public struct BodyExamReport: Codable, Identifiable, Sendable {
    public let id: String
    public let logDate: String
    public let images: [BodyExamImage]
}

public struct BodyExamImage: Codable, Identifiable, Sendable {
    public let id: String
    public let originalName: String
    public let mime: String
    public let sizeBytes: Int
}

public struct BodyMedicalVisit: Codable, Identifiable, Sendable {
    public let id: String
    public let visitedOn: String
    public let hospital: String?
    public let department: String?
    public let note: String?
}

public struct BodyWorkspaceChange: Encodable, Sendable {
    private enum Kind: String, Encodable {
        case identity, diet, measurement, sleep, medical
    }

    private let kind: Kind
    private var heightCm: Double?
    private var birthDate: String?
    private var gender: String?
    private var bloodType: String?
    private var proteinFoods: String?
    private var fatFoods: String?
    private var carbFoods: String?
    private var vitaminFoods: String?
    private var weightKg: Double?
    private var bodyFatPct: Double?
    private var chestCm: Double?
    private var waistCm: Double?
    private var thighCm: Double?
    private var sleepStart: String?
    private var wakeTime: String?
    private var hospital: String?
    private var department: String?
    private var note: String?

    private init(kind: Kind) { self.kind = kind }

    public static func identity(_ identity: BodyIdentity) -> Self {
        var change = Self(kind: .identity)
        change.heightCm = identity.heightCm
        change.birthDate = identity.birthDate
        change.gender = identity.gender
        change.bloodType = identity.bloodType
        return change
    }

    public static func diet(_ diet: BodyDietDetails) -> Self {
        var change = Self(kind: .diet)
        change.proteinFoods = diet.proteinFoods
        change.fatFoods = diet.fatFoods
        change.carbFoods = diet.carbFoods
        change.vitaminFoods = diet.vitaminFoods
        return change
    }

    public static func measurement(weightKg: Double?, bodyFatPct: Double?, chestCm: Double?, waistCm: Double?, thighCm: Double?) -> Self {
        var change = Self(kind: .measurement)
        change.weightKg = weightKg
        change.bodyFatPct = bodyFatPct
        change.chestCm = chestCm
        change.waistCm = waistCm
        change.thighCm = thighCm
        return change
    }

    public static func sleep(start: String, end: String) -> Self {
        var change = Self(kind: .sleep)
        change.sleepStart = start
        change.wakeTime = end
        return change
    }

    public static func medical(hospital: String, department: String, note: String) -> Self {
        var change = Self(kind: .medical)
        change.hospital = hospital
        change.department = department
        change.note = note
        return change
    }
}

public enum BodyExamUploadError: Error, Sendable {
    case invalidImage
}

private struct PendingBodyExamUpload: Codable {
    let reportID: String
    let day: String
    let imageIDs: [String]
}

extension APIClient {
    public func bodyWorkspace(accessToken: String) async throws -> BodyWorkspaceSnapshot {
        let key = OfflineStore.key(["body", "workspace"], query: [URLQueryItem(name: "offline", value: "1")])
        if offlineOnly {
            if let bytes = await offlineStore?.read(key) { return try decode(bytes) }
            throw OfflineError.unavailable
        }
        do {
            let query = [URLQueryItem(name: "offline", value: "1")]
            return try await send(["body", "workspace"], accessToken: accessToken, query: query)
        } catch {
            if !networkOnly, let bytes = await offlineStore?.read(key) { return try decode(bytes) }
            throw error
        }
    }

    public func saveBodyWorkspace(_ change: BodyWorkspaceChange, accessToken: String) async throws {
        let _: Acknowledgement = try await send(
            ["body", "workspace"], method: "POST", body: JSONEncoder().encode(change), accessToken: accessToken
        )
    }

    public func uploadBodyExam(day: String, files: [URL], accessToken: String) async throws -> BodyExamReport {
        guard (1...12).contains(files.count), day.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else {
            throw BodyExamUploadError.invalidImage
        }
        if offlineOnly {
            return try await enqueueOfflineBodyExam(day: day, files: files)
        }
        do {
            return try await performBodyExamUpload(day: day, files: files, accessToken: accessToken)
        } catch is URLError {
            return try await enqueueOfflineBodyExam(day: day, files: files)
        }
    }

    func syncPendingBodyExamUpload(_ operation: OfflineOperation, token: String) async throws {
        guard !offlineOnly, let offlineStore else { throw OfflineError.unavailable }
        let pending = try JSONDecoder().decode(PendingBodyExamUpload.self, from: operation.body)
        var files: [URL] = []
        let candidateExts = ["jpg", "jpeg", "png", "webp", "gif", "heic", "heif", "image"]
        for id in pending.imageIDs {
            var found: URL?
            for ext in candidateExts {
                if let url = try await offlineStore.assetURL(key: "body-exam/" + id, ext: ext) {
                    if ext == "image" {
                        let renamed = url.deletingPathExtension().appendingPathExtension("jpg")
                        if (try? FileManager.default.copyItem(at: url, to: renamed)) != nil || FileManager.default.fileExists(atPath: renamed.path) {
                            found = renamed
                        } else {
                            found = url
                        }
                    } else {
                        found = url
                    }
                    break
                }
            }
            guard let url = found else { throw OfflineError.unavailable }
            files.append(url)
        }
        _ = try await performBodyExamUpload(day: pending.day, files: files, accessToken: token)
    }

    private func enqueueOfflineBodyExam(day: String, files: [URL]) async throws -> BodyExamReport {
        guard let offlineStore else { throw OfflineError.unavailable }
        let allowedExts: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "heic", "heif"]
        let reportID = "local-\(UUID().uuidString.lowercased())"
        var images: [BodyExamImage] = []
        var imageIDs: [String] = []
        for (index, file) in files.enumerated() {
            let scoped = file.startAccessingSecurityScopedResource()
            defer { if scoped { file.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: file, options: .mappedIfSafe)
            let imgID = "\(reportID)-\(index)"
            let rawExt = file.pathExtension.lowercased()
            let safeExt = allowedExts.contains(rawExt) ? rawExt : "jpg"
            try await offlineStore.saveAsset(data: data, key: "body-exam/" + imgID, ext: safeExt)
            imageIDs.append(imgID)
            let mime = safeExt == "png" ? "image/png" : "image/jpeg"
            images.append(BodyExamImage(id: imgID, originalName: file.lastPathComponent, mime: mime, sizeBytes: data.count))
        }
        let payload = try JSONEncoder().encode(PendingBodyExamUpload(reportID: reportID, day: day, imageIDs: imageIDs))
        try await offlineStore.enqueueBinaryUpload(
            id: reportID, path: "/body/exams/upload/\(reportID)", body: payload, createdAt: .now
        )
        return BodyExamReport(id: reportID, logDate: day, images: images)
    }

    private func performBodyExamUpload(day: String, files: [URL], accessToken: String) async throws -> BodyExamReport {
        let boundary = UUID().uuidString
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(boundary, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let body = folder.appendingPathComponent("report")
        try writeBodyExamUpload(day: day, files: files, boundary: boundary, to: body)
        let request = try makeRequest(
            ["body", "exams"], method: "POST",
            contentType: "multipart/form-data; boundary=\(boundary)", accessToken: accessToken
        )
        let (data, response) = try await session.upload(for: request, fromFile: body)
        guard let response = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else {
            throw responseError(status: response.statusCode, bytes: data)
        }
        return try JSONDecoder().decode(ExamEnvelope.self, from: data).data
    }

    public func bodyExamImage(id: String, accessToken: String) async throws -> Data {
        let key = "body-exam/" + id
        if let saved = try await offlineStore?.assetURL(key: key, ext: "image") { return try Data(contentsOf: saved) }
        if offlineOnly { throw OfflineError.unavailable }
        let request = try makeRequest(["body", "exam-images", id], accept: "image/*", accessToken: accessToken)
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else {
            throw responseError(status: response.statusCode, bytes: data)
        }
        guard response.mimeType?.hasPrefix("image/") == true else { throw APIError.invalidResponse }
        try await offlineStore?.saveAsset(data: data, key: key, ext: "image")
        return data
    }
}

private struct Acknowledgement: Decodable { let ok: Bool }
private struct ExamEnvelope: Decodable { let data: BodyExamReport }

private func writeBodyExamUpload(day: String, files: [URL], boundary: String, to body: URL) throws {
    guard (1...12).contains(files.count), day.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else {
        throw BodyExamUploadError.invalidImage
    }
    try writeBodyImageUpload(fields: [("logDate", day)], attachments: files.map { ("images", $0) },
                             boundary: boundary, to: body)
}

func writeBodyImageUpload(
    fields: [(String, String)], attachments: [(String, URL)], boundary: String, to body: URL
) throws {
    #if os(iOS)
    try Data().write(to: body, options: .completeFileProtection)
    #else
    try Data().write(to: body)
    #endif
    let output = try FileHandle(forWritingTo: body)
    defer { try? output.close() }

    func write(_ value: String) throws {
        try output.write(contentsOf: Data(value.utf8))
    }
    for (name, value) in fields {
        try write("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
    }

    let supported = ["png", "jpg", "jpeg", "webp", "gif", "heic", "heif"]
    for (field, file) in attachments {
        let accessed = file.startAccessingSecurityScopedResource()
        defer { if accessed { file.stopAccessingSecurityScopedResource() } }
        let ext = file.pathExtension.lowercased()
        guard supported.contains(ext) else { throw BodyExamUploadError.invalidImage }
        let safeName = file.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: #"["\\\r\n]"#, with: "_", options: .regularExpression)
        let filename = String(safeName.prefix(200)) + "." + ext
        try write("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field)\"; filename=\"\(filename)\"\r\n")
        try write("Content-Type: application/octet-stream\r\n\r\n")

        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }
        var size = 0
        while let part = try input.read(upToCount: 1024 * 1024), !part.isEmpty {
            try Task.checkCancellation()
            size += part.count
            guard size <= 25 * 1024 * 1024 else { throw BodyExamUploadError.invalidImage }
            try output.write(contentsOf: part)
        }
        guard size > 0 else { throw BodyExamUploadError.invalidImage }
        try write("\r\n")
    }
    try write("--\(boundary)--\r\n")
}
