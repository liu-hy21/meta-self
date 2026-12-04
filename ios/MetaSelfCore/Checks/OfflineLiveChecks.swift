import Foundation
import MetaSelfCore

enum OfflineLiveChecks {
    static func run() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let address = env["METASELF_IOS_TEST_URL"], let url = URL(string: address),
              let email = env["METASELF_IOS_TEST_EMAIL"], let password = env["METASELF_IOS_TEST_PASSWORD"] else {
            throw OfflineError.unavailable
        }
        let remote = try APIClient(baseURL: url)
        let credentials = try await remote.login(email: email, password: password)
        do {
            let account = try await remote.currentUser(accessToken: credentials.accessToken)
            let preserved = env["METASELF_OFFLINE_PRESERVE_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            let root = preserved ?? FileManager.default.temporaryDirectory.appendingPathComponent("MetaSelfOfflineLive-" + UUID().uuidString)
            defer { if preserved == nil { try? FileManager.default.removeItem(at: root) } }
            let store = try OfflineStore(scope: address + "\n" + account.id, root: root)
            let client = remote.usingOfflineStore(store)
            let failures = try await client.synchronizeOfflineData(token: credentials.accessToken) { print("Downloaded:", $0) }
            guard failures.isEmpty else { throw LiveFailure(message: "Incomplete domains: " + failures.joined(separator: ", ")) }
            // Reopen the actual disk replica and prohibit every network request.
            let reopened = try OfflineStore(scope: address + "\n" + account.id, root: root)
            let offline = remote.usingOfflineStore(reopened).disallowingNetwork(true)
            _ = try await offline.kitchenWorkspace(accessToken: "expired")
            _ = try await offline.familyChores(accessToken: "expired")
            _ = try await offline.familySupport(accessToken: "expired")
            _ = try await offline.bodyWorkspace(accessToken: "expired")
            _ = try await offline.mindWorkspace(accessToken: "expired")
            _ = try await offline.workWorkspace(accessToken: "expired")
            _ = try await offline.finance(accessToken: "expired")
            _ = try await offline.playVideos(accessToken: "expired")
            let people = try await offline.relationPeople(token: "expired")
            for person in people where person.archive?.available == true {
                let page = try await offline.relationChat(person.id, filters: ["page": "1"], token: "expired")
                print("Complete offline chat:", page.total, "messages")
                let end = try await offline.relationChat(person.id, filters: ["page": String(max(1, (page.total + 79) / 80))], token: "expired")
                guard end.nextCursor == nil, !end.messages.isEmpty || page.total == 0 else { throw OfflineError.invalidData }
                _ = try await offline.relationAnalysis(person.id, token: "expired")
                _ = try await offline.relationReport(person.id, token: "expired")
            }
            print("Live offline download and restart checks passed; datasets:", await reopened.status().responses)
            try await remote.logout(refreshToken: credentials.refreshToken)
        } catch {
            try? await remote.logout(refreshToken: credentials.refreshToken)
            throw error
        }
    }
    private struct LiveFailure: Error { let message: String }
}
