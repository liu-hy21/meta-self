import Foundation

public enum GiftRecipient: String, CaseIterable, Identifiable, Codable, Sendable {
    case elders = "ELDERS"
    case partner = "PARTNER"
    public var id: Self { self }
}

public struct FamilyGift: Identifiable, Decodable, Sendable {
    public let id: String
    public let recipient: GiftRecipient
    public let name: String
    public let occasion: String?
    public let note: String?
    public let createdAt: Date

    public static let path = ["family", "gifts"]
    public static let key = "/family/gifts"
}

extension APIClient {
    public func familyGifts(accessToken: String, refresh: Bool = false) async throws -> [FamilyGift] {
        if let offlineStore, (!refresh || offlineOnly) {
            guard let saved = await offlineStore.read(FamilyGift.key) else { return [] }
            return try decode(saved)
        }
        var client = self
        client.networkOnly = true
        let remote: [FamilyGift] = try await client.send(FamilyGift.path, accessToken: accessToken)
        guard let saved = await offlineStore?.read(FamilyGift.key) else { return remote }
        return try decode(saved)
    }

    public func familyGiftsAvailable(accessToken: String) async throws -> Bool {
        if offlineOnly { return false }
        do {
            let (_, response) = try await perform(FamilyGift.path, method: "HEAD", accessToken: accessToken)
            return response.value(forHTTPHeaderField: "X-MetaSelf-Gifts") == "1"
        } catch APIError.httpStatus(let code) where code == 404 || code == 405 {
            return false
        } catch APIError.server(let code, _, _, _) where code == 404 || code == 405 {
            return false
        }
    }

    public func addFamilyGift(recipient: GiftRecipient, name: String, occasion: String, note: String,
                              accessToken: String) async throws -> FamilyGift {
        let fields = ["recipient": recipient.rawValue, "name": name, "occasion": occasion, "note": note]
            .mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let name = fields["name"], !name.isEmpty, name.utf16.count <= 120,
              occasion.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count <= 80,
              note.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count <= 2000 else {
            throw FamilyGiftInputError.invalidFields
        }
        return try await send(FamilyGift.path, method: "POST", body: JSONEncoder().encode(fields), accessToken: accessToken)
    }
}

private enum FamilyGiftInputError: LocalizedError {
    case invalidFields
    var errorDescription: String? { "请检查礼物名称、场合和备注的长度。" }
}
