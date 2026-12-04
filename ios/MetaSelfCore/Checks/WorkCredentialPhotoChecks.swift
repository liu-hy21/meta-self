import Foundation
import MetaSelfCore

enum WorkCredentialPhotoChecks {
    static func run() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let address = env["METASELF_IOS_TEST_URL"], let url = URL(string: address),
              url.host == "127.0.0.1",
              let email = env["METASELF_IOS_TEST_EMAIL"], let password = env["METASELF_IOS_TEST_PASSWORD"] else {
            throw CheckFailure(message: "Use a loopback test server and isolated account for credential photo checks.")
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MetaSelfCredentialChecks-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let server = try APIClient(baseURL: url)
        let credentials = try await server.login(email: email, password: password)
        do {
            try await verify(server: server, url: url, token: credentials.accessToken, root: root)
            try await server.logout(refreshToken: credentials.refreshToken)
            print("Credential photo checks passed for local-first upload, offline restart, sync, retry and no removal.")
        } catch {
            try? await server.logout(refreshToken: credentials.refreshToken)
            throw error
        }
    }

    private static func verify(server: APIClient, url: URL, token: String, root: URL) async throws {
        let bytes = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR42mPQSvhIU8QwasGoBaMWjFowasGoBaMWDBULAMqL7ExUxSMLAAAAAElFTkSuQmCC")!
        let image = root.appendingPathComponent("Credential.PNG")
        try bytes.write(to: image)

        let blocked = try OfflineStore(scope: "blocked", root: root)
        let blockedDirectory = await blocked.directory
        try Data().write(to: blockedDirectory.appendingPathComponent("assets"))
        let blockedID = UUID()
        do {
            _ = try await server.usingOfflineStore(blocked).uploadWorkCredential(
                name: "Blocked photo", file: image, photoID: blockedID, accessToken: token
            )
            throw CheckFailure(message: "Upload succeeded without durable local storage.")
        } catch WorkCredentialError.localArchiveFailed {}
        let serverBeforeUpload = try await server.workWorkspace(accessToken: token)
        try check(!serverBeforeUpload.credentials.contains { $0.id == blockedID.uuidString.lowercased() },
                  "The server must not receive a photo when local storage fails.")

        let store = try OfflineStore(scope: "uploader", root: root)
        let key = OfflineStore.key(["work", "workspace"])
        let client = server.usingOfflineStore(store)
        _ = try await client.workWorkspace(accessToken: token)
        guard let previous = await store.read(key) else { throw CheckFailure(message: "Missing baseline workspace.") }
        let id = UUID()
        let photo = try await client.uploadWorkCredential(name: "Archived photo", file: image, photoID: id, accessToken: token)
        try check(photo.id == id.uuidString.lowercased(), "Upload must use the locally archived photo ID.")
        try await store.save(previous, key: key)

        let reopened = try OfflineStore(scope: "uploader", root: root)
        let offline = server.usingOfflineStore(reopened).disallowingNetwork(true)
        let catalog = try await offline.workWorkspace(accessToken: "offline")
        try check(catalog.credentials.contains { $0.id == photo.id }, "A stale refresh erased a confirmed photo record.")
        let local = try await offline.downloadWorkCredential(photo, accessToken: "offline")
        let localBytes = try Data(contentsOf: local.url)
        try check(localBytes == bytes, "Original photo bytes were not retained before first online viewing.")

        let retry = try await client.uploadWorkCredential(name: "Archived photo", file: image, photoID: id, accessToken: token)
        try check(retry.id == photo.id, "Retry duplicated the archived photo.")

        let second = try OfflineStore(scope: "second-device", root: root)
        let failures = try await server.usingOfflineStore(second).synchronizeOfflineData(token: token) { _ in }
        try check(!failures.contains("工作与证件照片"), "Automatic credential photo synchronization failed.")
        let secondOffline = server.usingOfflineStore(second).disallowingNetwork(true)
        let synced = try await secondOffline.downloadWorkCredential(photo, accessToken: "offline")
        let syncedBytes = try Data(contentsOf: synced.url)
        try check(syncedBytes == bytes, "A separate device failed to keep the original during normal sync.")

        let resource = url.appendingPathComponent("api/v1/work/credentials").appendingPathComponent(photo.id)
        for method in ["DELETE", "PATCH"] {
            var request = URLRequest(url: resource)
            request.httpMethod = method
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            let (_, response) = try await URLSession.shared.data(for: request)
            try check((response as? HTTPURLResponse)?.statusCode == 405, "\(method) must be rejected for an archived photo.")
        }
        let stored = try await server.downloadWorkCredential(photo, accessToken: token)
        let remoteBytes = try Data(contentsOf: stored.url)
        try check(remoteBytes == bytes, "Server original changed or disappeared.")
    }

    private static func check(_ condition: Bool, _ message: String) throws {
        guard condition else { throw CheckFailure(message: message) }
    }

    private struct CheckFailure: Error { let message: String }
}
