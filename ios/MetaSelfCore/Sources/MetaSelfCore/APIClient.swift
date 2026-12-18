import Foundation

public enum APIError: Error, Equatable, Sendable {
    case invalidServerURL
    case invalidResponse
    case httpStatus(Int)
    case server(status: Int, code: String, message: String, requestID: String?)
}

public struct APIClient: Sendable {
    private let baseURL: URL
    let session: URLSession
    var offlineStore: OfflineStore?
    var networkOnly = false
    var offlineOnly = false

    public func disallowingNetwork(_ value: Bool) -> Self {
        var copy = self; copy.offlineOnly = value; return copy
    }

    public func usingOfflineStore(_ store: OfflineStore, networkOnly: Bool = false) -> Self {
        var copy = self
        copy.offlineStore = store
        copy.networkOnly = networkOnly
        return copy
    }

    public init(baseURL: URL) throws {
        guard let components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased(), !host.isEmpty,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil else {
            throw APIError.invalidServerURL
        }

        let loopback = ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host)
        var allowsHTTP = loopback
        #if DEBUG
        // Physical-device development connects to the Mac over a private LAN.
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        let octets = parts.compactMap { Int($0) }
        if parts.count == 4 && octets.count == 4 && octets.allSatisfy({ (0...255).contains($0) }) {
            allowsHTTP = allowsHTTP || octets[0] == 10 ||
                (octets[0] == 192 && octets[1] == 168) ||
                (octets[0] == 172 && (16...31).contains(octets[1]))
        }
        #endif
        let scheme = components.scheme?.lowercased()
        guard scheme == "https" || (scheme == "http" && allowsHTTP) else {
            throw APIError.invalidServerURL
        }

        self.baseURL = baseURL.appendingPathComponent("api").appendingPathComponent("v1")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 120
        session = URLSession(configuration: configuration, delegate: RejectRedirects(), delegateQueue: nil)
    }

    public func login(email: String, password: String) async throws -> MobileCredentials {
        let body = try JSONEncoder().encode(LoginInput(email: email, password: password))
        return try await send(["auth", "login"], method: "POST", body: body)
    }

    public func refresh(refreshToken: String) async throws -> MobileCredentials {
        let body = try JSONEncoder().encode(RefreshInput(refreshToken: refreshToken))
        return try await send(["auth", "refresh"], method: "POST", body: body)
    }

    public func logout(refreshToken: String) async throws {
        let body = try JSONEncoder().encode(RefreshInput(refreshToken: refreshToken))
        let _: LogoutResult = try await send(["auth", "logout"], method: "POST", body: body)
    }

    public func currentUser(accessToken: String) async throws -> AccountProfile {
        try await send(["me"], accessToken: accessToken)
    }

    public func dashboard(accessToken: String) async throws -> Dashboard {
        try await send(["dashboard"], accessToken: accessToken)
    }

    public func annualPlan(accessToken: String) async throws -> AnnualPlan {
        try await send(["annual-plan", "2027"], accessToken: accessToken)
    }

    public func saveAnnualPlan(content: [AnnualPlan.Section], version: Int, accessToken: String) async throws -> AnnualPlan {
        let body = try JSONEncoder().encode(PlanUpdate(content: content, version: version))
        return try await send(["annual-plan", "2027"], method: "PUT", body: body, accessToken: accessToken)
    }

    public func familyWorld(accessToken: String) async throws -> FamilyWorld {
        try await send(["family", "lazy-world"], accessToken: accessToken)
    }

    public func addShoppingItem(name: String, accessToken: String) async throws -> FamilyShoppingItem {
        let body = try JSONEncoder().encode(ShoppingInput(name: name))
        return try await send(["family", "shopping-items"], method: "POST", body: body, accessToken: accessToken)
    }

    public func setShoppingItem(id: String, completed: Bool, accessToken: String) async throws -> FamilyShoppingItem {
        let body = try JSONEncoder().encode(ShoppingCompletion(completed: completed))
        return try await send(["family", "shopping-items", id], method: "PATCH", body: body, accessToken: accessToken)
    }

    public func playPlaces(accessToken: String) async throws -> PlayPlaces {
        try await send(["play", "places"], accessToken: accessToken)
    }

    public func recentBodyMeasures(accessToken: String) async throws -> [BodyMeasure] {
        try await send(["body", "recent"], accessToken: accessToken)
    }

    public func recordWeight(_ draft: WeightDraft, accessToken: String) async throws -> BodyMeasure {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let body = try encoder.encode(draft)
        return try await send(["body", "records"], method: "POST", body: body, accessToken: accessToken)
    }

    public func recentRelationPhotos(accessToken: String) async throws -> RelationPeopleAndPhotos {
        try await send(["relation", "recent"], accessToken: accessToken)
    }

    private struct PendingRelationPhotoUpload: Codable {
        let localID: String
        let personId: String
        let caption: String
        let clientOperationId: UUID
        let livePhoto: RelationLivePhotoFormat?
    }

    public func uploadRelationPhoto(_ draft: RelationPhotoDraft, accessToken: String) async throws -> RelationPhotoSummary {
        if offlineOnly {
            return try await enqueueOfflineRelationPhoto(draft)
        }
        do {
            return try await performRelationPhotoUpload(draft, accessToken: accessToken)
        } catch is URLError {
            return try await enqueueOfflineRelationPhoto(draft)
        }
    }

    func syncPendingRelationPhotoUpload(_ operation: OfflineOperation, token: String) async throws {
        guard !offlineOnly, let offlineStore else { throw OfflineError.unavailable }
        let pending = try JSONDecoder().decode(PendingRelationPhotoUpload.self, from: operation.body)
        guard let url = try await offlineStore.assetURL(key: "relation-photo/" + pending.localID, ext: "image") else {
            throw OfflineError.unavailable
        }
        let jpeg = try Data(contentsOf: url, options: .mappedIfSafe)
        let draft = RelationPhotoDraft(
            personId: pending.personId, jpeg: jpeg, caption: pending.caption, livePhoto: pending.livePhoto
        )
        _ = try await performRelationPhotoUpload(draft, accessToken: token)
    }

    private func enqueueOfflineRelationPhoto(_ draft: RelationPhotoDraft) async throws -> RelationPhotoSummary {
        guard let offlineStore else { throw OfflineError.unavailable }
        let localID = "local-\(draft.clientOperationId.uuidString.lowercased())"
        try await offlineStore.saveAsset(data: draft.jpeg, key: "relation-photo/" + localID, ext: "image")
        let payload = try JSONEncoder().encode(
            PendingRelationPhotoUpload(
                localID: localID, personId: draft.personId, caption: draft.caption,
                clientOperationId: draft.clientOperationId, livePhoto: draft.livePhoto
            )
        )
        try await offlineStore.enqueueBinaryUpload(
            id: draft.clientOperationId.uuidString.lowercased(),
            path: "/relation/photos/upload/\(draft.clientOperationId.uuidString.lowercased())",
            body: payload,
            createdAt: .now
        )
        return RelationPhotoSummary(
            id: localID,
            caption: draft.caption,
            createdAt: .now,
            person: RelationPersonSummary(id: draft.personId, name: ""),
            livePhoto: draft.livePhoto
        )
    }

    private func performRelationPhotoUpload(_ draft: RelationPhotoDraft, accessToken: String) async throws -> RelationPhotoSummary {
        let boundary = UUID().uuidString
        var liveFiles: RelationLivePhotoFiles?
        if let format = draft.livePhoto {
            liveFiles = try? await offlineStore?.relationLivePhotoFiles(id: draft.clientOperationId.uuidString, format: format)
        }
        var body = Data()
        for (name, value) in [("clientOperationId", draft.clientOperationId.uuidString), ("caption", draft.caption)] {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        func attach(_ data: Data, field: String, file: String, mime: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field)\"; filename=\"\(file)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8))
            body.append(data)
            body.append(Data("\r\n".utf8))
        }
        attach(draft.jpeg, field: "file", file: "photo.jpg", mime: "image/jpeg")
        if let liveFiles {
            attach(try Data(contentsOf: liveFiles.still, options: .mappedIfSafe), field: "liveStill",
                   file: "original." + liveFiles.format.fileExtension, mime: liveFiles.format.mimeType)
            attach(try Data(contentsOf: liveFiles.video, options: .mappedIfSafe), field: "liveVideo",
                   file: "paired.mov", mime: "video/quicktime")
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        let path = ["relation", "people", draft.personId, "photos"] + (liveFiles == nil ? [] : ["live"])
        let uploaded: RelationPhotoSummary = try await send(
            path,
            method: "POST", body: body, contentType: "multipart/form-data; boundary=\(boundary)", accessToken: accessToken
        )
        if let liveFiles {
            guard let serverFormat = uploaded.livePhoto else { throw APIError.invalidResponse }
            let normalizedFiles = RelationLivePhotoFiles(format: serverFormat, still: liveFiles.still, video: liveFiles.video)
            _ = try await offlineStore?.saveRelationLivePhotoFiles(normalizedFiles, id: uploaded.id)
        }
        try await offlineStore?.saveAsset(data: draft.jpeg, key: "relation-photo/" + uploaded.id, ext: "image")
        return uploaded
    }

    public func relationPhotoData(id: String, accessToken: String) async throws -> Data {
        let key = "relation-photo/" + id
        if let saved = try await offlineStore?.assetURL(key: key, ext: "image") { return try Data(contentsOf: saved) }
        if offlineOnly { throw OfflineError.unavailable }
        let (data, response) = try await perform(["relation", "photo", id], accept: "image/*", accessToken: accessToken)
        guard response.mimeType?.hasPrefix("image/") == true else { throw APIError.invalidResponse }
        try await offlineStore?.saveAsset(data: data, key: key, ext: "image")
        return data
    }

    public func relationLivePhotoFiles(id: String, format: RelationLivePhotoFormat, accessToken: String) async throws -> RelationLivePhotoFiles {
        guard let offlineStore else { throw OfflineError.unavailable }
        if let files = try await offlineStore.relationLivePhotoFiles(id: id, format: format) { return files }
        guard !offlineOnly else { throw OfflineError.unavailable }
        let path = ["relation", "photo", id]
        for (part, ext, mime) in [("still", format.fileExtension, format.mimeType), ("video", "mov", "video/quicktime")] {
            let key = "relation-live/\(id)/\(part)"
            if try await offlineStore.assetURL(key: key, ext: ext) != nil { continue }
            let (data, response) = try await perform(path, accept: mime, accessToken: accessToken,
                                                     query: [URLQueryItem(name: "resource", value: "live-" + part)])
            guard response.mimeType == mime, !data.isEmpty else { throw APIError.invalidResponse }
            try await offlineStore.saveAsset(data: data, key: key, ext: ext)
        }
        guard let files = try await offlineStore.relationLivePhotoFiles(id: id, format: format) else { throw OfflineError.unavailable }
        return files
    }

    /// Modules that expose MCP write tools must prefer fresh online data when reachable,
    /// falling back cleanly to the offline cache only when the network request fails.
    static func prefersNetworkFirst(_ path: [String]) -> Bool {
        guard let first = path.first else { return false }
        if path.last == "archive" || path.contains("photos") || path.contains("image") { return false }
        switch first {
        case "body", "mind", "kitchen", "family", "play", "relation",
             "work", "wardrobe", "today", "dots", "ops",
             "finance", "digital-assets", "library", "annual-plan", "dashboard":
            return path != ["work", "assets"]
        default:
            return false
        }
    }

    private static func isUnauthorized(_ error: Error) -> Bool {
        switch error {
        case APIError.httpStatus(401), APIError.server(401, _, _, _):
            return true
        default:
            return false
        }
    }

    private static func isTransientNetworkFailure(_ error: Error) -> Bool {
        if error is URLError { return true }
        switch error {
        case APIError.httpStatus(let code), APIError.server(let code, _, _, _):
            return code == 502 || code == 503 || code == 504
        default:
            return false
        }
    }

    func send<Value: Decodable>(
        _ path: [String], method: String = "GET", body: Data? = nil, contentType: String = "application/json",
        accept: String = "application/json", accessToken: String? = nil, query: [URLQueryItem] = [],
        headers: [String: String] = [:]
    ) async throws -> Value {
        let key = OfflineStore.key(path, query: query)
        let persist = method == "GET" && path.first != "auth" && path.first != "sync" && path != ["me"]
        let isOfflineWritable = method != "GET" && OfflineStore.supports(path, method: method) && body != nil
        let tryNetworkFirst = !offlineOnly && (networkOnly || (persist && Self.prefersNetworkFirst(path)) || isOfflineWritable)
        if let offlineStore, !tryNetworkFirst, !networkOnly {
            if persist, let cached = await offlineStore.read(key) {
                return try decode(cached)
            }
            if OfflineStore.supports(path, method: method), let body {
                let local = try await offlineStore.enqueue(path: path, method: method, body: body)
                return try decode(local)
            }
        }
        if offlineOnly {
            if persist, let cached = await offlineStore?.read(key) { return try decode(cached) }
            if let offlineStore, isOfflineWritable, let body {
                let local = try await offlineStore.enqueue(path: path, method: method, body: body)
                return try decode(local)
            }
            throw OfflineError.unavailable
        }
        let bytes: Data
        do {
            let (fetched, _) = try await perform(
                path, method: method, body: body, contentType: contentType, accept: accept, accessToken: accessToken,
                query: query, headers: headers
            )
            bytes = fetched
        } catch {
            if Self.isUnauthorized(error) { throw error }
            if persist, !networkOnly, let cached = await offlineStore?.read(key) {
                return try decode(cached)
            }
            if let offlineStore, isOfflineWritable, !networkOnly, let body, Self.isTransientNetworkFailure(error) {
                let local = try await offlineStore.enqueue(path: path, method: method, body: body)
                return try decode(local)
            }
            throw error
        }
        let value: Value = try decode(bytes)
        if method != "GET", path.first != "auth", path.first != "sync" {
            await offlineStore?.noteRemoteMutation()
        }
        if persist, let offlineStore {
            if path.last == "archive" {
                let archive: RelationChatPage = try decode(bytes)
                guard archive.meta.available, archive.nextCursor == nil, archive.messages.count == archive.total else { throw OfflineError.invalidData }
            }
            let envelope = try JSONSerialization.jsonObject(with: bytes) as? [String: Any]
            let stored = try JSONSerialization.data(withJSONObject: ["data": envelope?["data"] ?? NSNull()], options: [.sortedKeys])
            try await offlineStore.save(stored, key: key)
        }
        return value
    }

    func decode<Value: Decodable>(_ bytes: Data) throws -> Value {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
            if let date = try? fractional.parse(value) { return date }
            return try Date.ISO8601FormatStyle().parse(value)
        }
        do {
            return try decoder.decode(SuccessEnvelope<Value>.self, from: bytes).data
        } catch {
            let preview = String(decoding: bytes.prefix(160), as: UTF8.self)
            throw APIError.server(
                status: 200,
                code: "DECODE_ERROR",
                message: "响应解析失败（\(error.localizedDescription)）\(preview)",
                requestID: nil
            )
        }
    }

    func perform(
        _ path: [String], method: String = "GET", body: Data? = nil, contentType: String = "application/json",
        accept: String = "application/json", accessToken: String?, query: [URLQueryItem] = [],
        headers: [String: String] = [:]
    ) async throws -> (Data, HTTPURLResponse) {
        var request = try makeRequest(
            path, method: method, body: body, contentType: body == nil ? nil : contentType,
            accept: accept, accessToken: accessToken, query: query
        )
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let (bytes, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else {
            throw responseError(status: response.statusCode, bytes: bytes)
        }
        return (bytes, response)
    }

    func makeRequest(
        _ path: [String], method: String = "GET", body: Data? = nil, contentType: String? = nil,
        accept: String = "application/json", accessToken: String? = nil, query: [URLQueryItem] = []
    ) throws -> URLRequest {
        let base = path.reduce(baseURL) { $0.appendingPathComponent($1) }
        let url: URL
        if query.isEmpty {
            url = base
        } else {
            guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
                throw APIError.invalidServerURL
            }
            components.queryItems = query
            guard let resolved = components.url else { throw APIError.invalidServerURL }
            url = resolved
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue(accept, forHTTPHeaderField: "Accept")
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }
        if let accessToken { request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization") }
        return request
    }

    func responseError(status: Int, bytes: Data) -> APIError {
        let failure = try? JSONDecoder().decode(FailureEnvelope.self, from: bytes)
        guard let error = failure?.error else { return .httpStatus(status) }
        return .server(status: status, code: error.code, message: error.message, requestID: failure?.meta?.requestId)
    }
}

private final class RejectRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

private struct LoginInput: Encodable { let email: String; let password: String }
private struct RefreshInput: Encodable { let refreshToken: String }
private struct LogoutResult: Decodable { let loggedOut: Bool }
public struct McpTokenStatus: Codable, Sendable {
    public let status: String // "active" | "expired" | "none"
    public let ttlDays: Int?
    public let createdAt: Date?
    public let expiresAt: Date?
    public let remainingSeconds: Int
    public let token: String?

    public var isActive: Bool { status == "active" && remainingSeconds > 0 }
    public var isExpired: Bool { status == "expired" }
}

private struct McpTokenCreateInput: Encodable {
    let ttlDays: Int
}

extension APIClient {
    public func mcpTokenStatus(accessToken: String) async throws -> McpTokenStatus {
        var remote = self
        remote.networkOnly = true
        return try await remote.send(["mcp", "token"], accessToken: accessToken)
    }

    public func generateMcpToken(ttlDays: Int = 3, accessToken: String) async throws -> McpTokenStatus {
        var remote = self
        remote.networkOnly = true
        let body = try JSONEncoder().encode(McpTokenCreateInput(ttlDays: ttlDays))
        return try await remote.send(["mcp", "token"], method: "POST", body: body, accessToken: accessToken)
    }

    public func revokeMcpToken(accessToken: String) async throws -> McpTokenStatus {
        var remote = self
        remote.networkOnly = true
        return try await remote.send(["mcp", "token"], method: "DELETE", accessToken: accessToken)
    }
}

private struct ShoppingInput: Encodable { let name: String }
private struct ShoppingCompletion: Encodable { let completed: Bool }
private struct PlanUpdate: Encodable { let content: [AnnualPlan.Section]; let version: Int }
private struct SuccessEnvelope<Value: Decodable>: Decodable { let data: Value }

private struct FailureEnvelope: Decodable {
    struct Problem: Decodable { let code: String; let message: String }
    struct Meta: Decodable { let requestId: String }
    let error: Problem?
    let meta: Meta?
}
