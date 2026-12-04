import Foundation

public struct HouseholdAsset: Codable, Identifiable, Sendable {
    public static let nameLimit = 120
    public static let maximumFen = 9_999_999_999_999

    public let id: String
    public let name: String
    public let valueFen: Int

    public static func parseYuan(_ input: String, decimalSeparator: String = ".") -> Int? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: decimalSeparator, with: ".")
        guard value.range(of: #"^(?:[0-9]+(?:\.[0-9]{0,2})?|\.[0-9]{1,2})$"#, options: .regularExpression) != nil,
              let amount = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")) else {
            return nil
        }
        let fen = amount * 100
        guard fen >= 0, fen <= Decimal(maximumFen) else { return nil }
        return NSDecimalNumber(decimal: fen).intValue
    }
}

extension APIClient {
    public func householdAssets(accessToken: String) async throws -> [HouseholdAsset] {
        do {
            return try await send(["family", "assets"], accessToken: accessToken)
        } catch OfflineError.unavailable where offlineOnly && offlineStore != nil {
            return []
        }
    }

    public func saveHouseholdAsset(
        existing: HouseholdAsset?, name: String, valueFen: Int, accessToken: String
    ) async throws -> HouseholdAsset {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.utf16.count <= HouseholdAsset.nameLimit,
              (0...HouseholdAsset.maximumFen).contains(valueFen) else { throw InvalidHouseholdAsset() }
        let path = ["family", "assets"]
        let encoder = JSONEncoder()
        if let existing {
            let change = HouseholdAssetInput(
                name: title == existing.name ? nil : title,
                valueFen: valueFen == existing.valueFen ? nil : valueFen
            )
            if change.name == nil && change.valueFen == nil { return existing }
            return try await send(
                path + [existing.id], method: "PATCH", body: encoder.encode(change), accessToken: accessToken
            )
        }
        return try await send(
            path, method: "POST", body: encoder.encode(HouseholdAssetInput(name: title, valueFen: valueFen)),
            accessToken: accessToken
        )
    }
}

private struct HouseholdAssetInput: Encodable {
    let name: String?
    let valueFen: Int?
}

private struct InvalidHouseholdAsset: LocalizedError {
    var errorDescription: String? { "请输入物品名称和有效的人民币估值。" }
}
