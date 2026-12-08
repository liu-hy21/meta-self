import Foundation
import MetaSelfCore

@main
enum APIClientChecks {
    static func main() async throws {
        if CommandLine.arguments.contains("--work-assets-live") {
            try await WorkAssetChecks.run()
            return
        }
        if CommandLine.arguments.contains("--work-credential-photos-live") {
            try await WorkCredentialPhotoChecks.run()
            return
        }
        if CommandLine.arguments.contains("--offline-live") {
            try await OfflineLiveChecks.run()
            return
        }
        if CommandLine.arguments.contains("--offline-only") {
            try await OfflineChecks.run()
            try await LedgerChecks.run()
            return
        }
        if CommandLine.arguments.contains("--server-url-only") {
            _ = try APIClient(baseURL: URL(string: "https://example.com")!)
            _ = try APIClient(baseURL: URL(string: "http://127.0.0.1:3000")!)
            var rejected = ["http://example.com", "http://172.32.0.1:3000", "http://192.168.1.999", "http://10.0.0.1.example.com"]
            #if DEBUG
            for host in ["192.168.1.93", "10.0.0.2", "172.16.0.2", "172.31.255.2"] {
                _ = try APIClient(baseURL: URL(string: "http://\(host):3000")!)
            }
            #else
            rejected += ["http://192.168.1.93:3000", "http://10.0.0.2", "http://172.16.0.2"]
            #endif
            for address in rejected {
                do {
                    _ = try APIClient(baseURL: URL(string: address)!)
                    throw CheckFailure(message: "Unexpectedly accepted \(address)")
                } catch APIError.invalidServerURL { }
            }
            print("Server URL checks passed")
            return
        }
        if CommandLine.arguments.contains("--workspace-only") {
            try WorkspaceChecks.run()
            return
        }

        let env = ProcessInfo.processInfo.environment
        guard let address = env["METASELF_IOS_TEST_URL"], let url = URL(string: address),
              let email = env["METASELF_IOS_TEST_EMAIL"], let password = env["METASELF_IOS_TEST_PASSWORD"] else {
            throw CheckFailure(message: "Set METASELF_IOS_TEST_URL, METASELF_IOS_TEST_EMAIL and METASELF_IOS_TEST_PASSWORD.")
        }

        if let remoteHTTP = URL(string: "http://example.com") {
            do {
                _ = try APIClient(baseURL: remoteHTTP)
                throw CheckFailure(message: "Remote servers must use HTTPS")
            } catch APIError.invalidServerURL {
                // Expected: only local development can use HTTP.
            }
        }

        let client = try APIClient(baseURL: url)
        let login = try await client.login(email: email, password: password)
        try check(login.accessExpiresAt > Date(), "Login must return a usable token expiry")
        let user = try await client.currentUser(accessToken: login.accessToken)
        try check(user.email == email, "Profile must match the signed-in account")

        let rotated = try await client.refresh(refreshToken: login.refreshToken)
        try check(rotated.accessToken != login.accessToken, "Refresh must rotate the access token")
        let plan = try await client.annualPlan(accessToken: rotated.accessToken)
        try check(plan.year == 2027 && plan.content.count == 3, "Plan must decode with three sections")
        let dashboard = try await client.dashboard(accessToken: rotated.accessToken)
        try check(dashboard.annualPlan.version == plan.version, "Dashboard must reflect the same plan version")

        do {
            _ = try await client.saveAnnualPlan(
                content: plan.content, version: plan.version + 1, accessToken: rotated.accessToken
            )
            throw CheckFailure(message: "Mismatched versions must return a conflict")
        } catch APIError.server(409, "VERSION_CONFLICT", _, let requestID) {
            try check(requestID != nil, "Conflict responses must include a request ID")
        }

        try await client.logout(refreshToken: rotated.refreshToken)
        do {
            _ = try await client.currentUser(accessToken: rotated.accessToken)
            throw CheckFailure(message: "A logged-out token unexpectedly returned a profile")
        } catch APIError.server(401, "UNAUTHORIZED", _, _) {
            print("Swift API check passed: login, refresh, profile, dashboard, annual plan, version conflict and logout.")
        }
    }

    private static func check(_ condition: Bool, _ message: String) throws {
        guard condition else { throw CheckFailure(message: message) }
    }
}

private struct CheckFailure: Error {
    let message: String
}
