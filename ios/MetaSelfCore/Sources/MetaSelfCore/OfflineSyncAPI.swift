import Foundation

extension APIClient {
    public func currentOfflineBase(path: String, token: String) async throws -> String? {
        struct Snapshot: Decodable { let base: String? }
        let result: Snapshot = try await send(["sync", "mutations"], accessToken: token, query: [URLQueryItem(name: "path", value: path)])
        return result.base
    }

    public func sendOfflineOperation(_ operation: OfflineOperation, token: String) async throws {
        if operation.method == "DELETE" {
            let segments = operation.path.split(separator: "/").map(String.init)
            guard !segments.isEmpty else { return }
            do {
                _ = try await perform(segments, method: "DELETE", accessToken: token)
            } catch APIError.server(404, _, _, _) {
                // Already deleted on server.
            } catch APIError.httpStatus(404) {
                // Already deleted on server.
            }
            return
        }
        if IdeaAsset.isUploadPath(operation.path) {
            try await uploadIdea(operation, token: token)
            return
        }
        if WardrobeItem.isUploadPath(operation.path) {
            try await uploadWardrobeItem(operation, token: token)
            return
        }
        if WorkAsset.isUploadPath(operation.path) {
            try await syncPendingWorkAssetUpload(operation, token: token)
            return
        }
        if DigitalAsset.isUploadPath(operation.path) {
            try await syncPendingDigitalAssetUpload(operation, token: token)
            return
        }
        if operation.path.hasPrefix("/work/credentials/upload/") {
            try await syncPendingWorkCredentialUpload(operation, token: token)
            return
        }
        if operation.path.hasPrefix("/body/reimbursements/upload/") {
            try await syncPendingReimbursementUpload(operation, token: token)
            return
        }
        if operation.path.hasPrefix("/body/exams/upload/") {
            try await syncPendingBodyExamUpload(operation, token: token)
            return
        }
        if operation.path.hasPrefix("/play/videos/upload/") {
            try await syncPendingPlayVideoUpload(operation, token: token)
            return
        }
        if operation.path.hasPrefix("/relation/photos/upload/") {
            try await syncPendingRelationPhotoUpload(operation, token: token)
            return
        }
        struct Input: Encodable {
            let id: String
            let path: String
            let method: String
            let body: String
            let base: String?
            let createdAt: Date
        }
        struct Receipt: Decodable { let accepted: Bool }
        let input = Input(id: operation.id, path: operation.path, method: operation.method,
                          body: String(decoding: operation.body, as: UTF8.self),
                          base: operation.base.map { String(decoding: $0, as: UTF8.self) }, createdAt: operation.createdAt)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var field = encoder.singleValueContainer()
            try field.encode(date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        let _: Receipt = try await send(["sync", "mutations"], method: "POST", body: encoder.encode(input), accessToken: token)
    }

    public func downloadRelationArchive(_ personID: String, token: String) async throws -> RelationChatPage {
        try await send(["relation", "people", personID, "archive"], accessToken: token)
    }

    public func localRelationChat(_ personID: String, filters: [String: String]) async throws -> RelationChatPage? {
        guard let offlineStore,
              let bytes = await offlineStore.read(OfflineStore.key(["relation", "people", personID, "archive"])) else { return nil }
        let archive: RelationChatPage = try decode(bytes)
        return archive.filtered(filters)
    }
}

extension RelationChatPage {
    public func filtered(_ filters: [String: String]) -> RelationChatPage {
        let search = (filters["search"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = messages.filter { message in
            let day = String(message.time.prefix(10))
            if let start = filters["start"], !start.isEmpty, day < start { return false }
            if let end = filters["end"], !end.isEmpty, day > end { return false }
            if filters["sender"] == "self", !message.isSelf { return false }
            if filters["sender"] == "other", message.isSelf { return false }
            if let kind = filters["kind"], !kind.isEmpty, kind != "all", message.kind != kind { return false }
            return search.isEmpty || "\(message.id) \(message.sender) \(message.text)".localizedStandardContains(search)
        }
        let page = max(1, min(Int(filters["page"] ?? "1") ?? 1, 100_000))
        let start = min((page - 1) * 80, matches.count)
        let end = min(start + 80, matches.count)
        return RelationChatPage(messages: Array(matches[start..<end]), total: matches.count,
                                nextCursor: end < matches.count ? end : nil, meta: meta)
    }
}
