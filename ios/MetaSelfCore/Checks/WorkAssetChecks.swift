import Foundation
import MetaSelfCore

enum WorkAssetChecks {
    static func run() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let address = env["METASELF_IOS_TEST_URL"], let url = URL(string: address),
              let email = env["METASELF_IOS_TEST_EMAIL"], let password = env["METASELF_IOS_TEST_PASSWORD"] else {
            throw AssetCheckFailure(message: "Provide an isolated work asset test account.")
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MetaSelfWorkChecks-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let remote = try APIClient(baseURL: url)
        let credentials = try await remote.login(email: email, password: password)
        let store = try OfflineStore(scope: "work-asset-test", root: root)
        let client = remote.usingOfflineStore(store)
        do {
            _ = try await client.workAssets(accessToken: credentials.accessToken, refresh: true)
            let samples = [
                ("项目方案.docx", "Word fixture"),
                ("研究报告.pdf", "%PDF-1.7"),
                ("交付说明.html", "<article>交付内容</article>"),
                ("归档资料.zip", "Archive fixture"),
            ]
            for (name, content) in samples {
                let file = root.appendingPathComponent(name)
                let bytes = Data(content.utf8)
                try bytes.write(to: file)
                let operation = UUID()
                let item = try await client.uploadWorkAsset(file: file, operationID: operation, accessToken: credentials.accessToken)
                try check(item.originalName == name && item.sizeBytes == bytes.count, "Uploaded metadata must match the original.")
                let retry = try await client.uploadWorkAsset(file: file, operationID: operation, accessToken: credentials.accessToken)
                try check(item.id == retry.id, "Retry must reuse the uploaded record.")

                let reopened = try OfflineStore(scope: "work-asset-test", root: root)
                let offline = remote.usingOfflineStore(reopened).disallowingNetwork(true)
                let catalog = try await offline.workAssets(accessToken: "expired")
                try check(catalog.contains { $0.id == item.id }, "Uploaded metadata must survive offline restart.")
                let saved = try await offline.downloadWorkAsset(item, accessToken: "expired")
                try check(saved.url.lastPathComponent == name, "Export must preserve the original name.")
                let savedBytes = try Data(contentsOf: saved.url)
                try check(savedBytes == bytes, "Offline file must preserve original bytes.")
                let online = try await remote.downloadWorkAsset(item, accessToken: credentials.accessToken)
                let serverBytes = try Data(contentsOf: online.url)
                try check(serverBytes == bytes, "Server download must preserve original bytes.")
            }
            try await remote.logout(refreshToken: credentials.refreshToken)
            print("Swift work asset checks passed for Word, PDF, HTML, ZIP, idempotency and offline reopen.")
        } catch {
            try? await remote.logout(refreshToken: credentials.refreshToken)
            throw error
        }
    }

    private static func check(_ condition: Bool, _ message: String) throws {
        guard condition else { throw AssetCheckFailure(message: message) }
    }

    private struct AssetCheckFailure: Error {
        let message: String
    }
}
