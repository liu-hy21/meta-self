import Foundation
import MetaSelfCore
import Security

struct SavedSession: Codable {
    let server: URL
    let account: AccountProfile
    var credentials: MobileCredentials
    var storageScope: String?

    init(server: URL, account: AccountProfile, credentials: MobileCredentials, storageScope: String? = nil) {
        self.server = server
        self.account = account
        self.credentials = credentials
        self.storageScope = storageScope
    }

    var scope: String { storageScope ?? "\(server.absoluteString)\n\(account.id)" }
}

struct SessionVault {
    let service: String

    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "mobile-session"
        ]
    }

    func read() throws -> SavedSession? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw VaultError.access }
        return try JSONDecoder().decode(SavedSession.self, from: data)
    }

    func save(_ session: SavedSession) throws {
        let data = try JSONEncoder().encode(session)
        let changes = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, changes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw VaultError.access }
        } else if status != errSecSuccess {
            throw VaultError.access
        }
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw VaultError.access }
    }

    enum VaultError: LocalizedError {
        case access

        var errorDescription: String? { "暂时无法访问系统钥匙串，请解锁设备后重试。" }
    }
}
