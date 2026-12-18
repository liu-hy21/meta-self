import CryptoKit
import Foundation
import MetaSelfCore

/// Offline-first bidirectional sync for all local JSON stores (HomeTwin, Showcase,
/// Wardrobe Studio, Saved Outfits, Today Choices, App Preferences, and Music Index metadata).
///
/// Iron law: local data is ALWAYS highest priority.
/// - If a local JSON document exists, it is pushed UP to MySQL whenever its SHA-256 changes.
/// - Remote data is ONLY downloaded to hydrate a missing local document (e.g. fresh install).
@MainActor
enum LocalDocumentsSync {
    private static var isSyncing = false
    private static var lastUploadedHash: [String: String] = [:]

    private static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func sha256Hex(_ text: String) -> String {
        sha256Hex(Data(text.utf8))
    }

    static func syncAll(scope: String, session: AppSession) async {
        guard !isSyncing, session.isNetworkAvailable else { return }
        isSyncing = true
        defer { isSyncing = false }

        let digest = sha256Hex(scope)
        let appSupport = (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.temporaryDirectory

        // 1. File-backed JSON documents
        let files: [(String, URL)] = [
            ("home_twin", appSupport.appendingPathComponent("MetaSelfHomeTwin/\(digest)/archive.json")),
            ("showcase", appSupport.appendingPathComponent("MetaSelfShowcase/\(digest)/showcase.json")),
            ("wardrobe_studio", appSupport.appendingPathComponent("MetaSelfWardrobe/studio-v1.json")),
            ("music_index", appSupport.appendingPathComponent("MetaSelfMusic/\(digest)/library.json")),
        ]

        for (key, url) in files {
            await syncFile(key: key, url: url, scope: scope, scopeDigest: digest, session: session)
        }

        // 2. UserDefaults-backed JSON documents
        await syncUserDefaults(
            key: "wardrobe_saved_outfits",
            defaultsKey: "metaself.wardrobe.saved_outfits.v1",
            scopeDigest: digest,
            session: session
        )
        await syncUserDefaults(
            key: "today_choices",
            defaultsKey: "today.v1.\(digest).history",
            scopeDigest: digest,
            session: session
        )

        // 3. App preferences (high-frequency attention cards + hidden cards + nav mode)
        await syncPreferences(scopeDigest: digest, session: session)
    }

    private static let mcpWritableFileKeys: Set<String> = ["showcase", "home_twin"]

    private static func jsonUpdatedAt(_ data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let value = obj["updatedAt"] as? String, !value.isEmpty else {
            return nil
        }
        return value
    }

    private static func parseISODate(_ raw: String) -> Date? {
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFrac.date(from: raw) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: raw)
    }

    private static func syncFile(key: String, url: URL, scope: String, scopeDigest: String, session: AppSession) async {
        let cacheKey = "\(scopeDigest):\(key)"
        if let data = try? Data(contentsOf: url), !data.isEmpty,
           (try? JSONSerialization.jsonObject(with: data)) != nil {
            let localHash = sha256Hex(data)
            let localHasUnsyncedEdits = lastUploadedHash[cacheKey] != nil && lastUploadedHash[cacheKey] != localHash
            // For MCP-writable documents, only pull remote when local has NO unsynced offline edits AND remote is strictly newer by real Date.
            if mcpWritableFileKeys.contains(key),
               !localHasUnsyncedEdits,
               let remoteData = try? await session.authorized({ try await $0.fetchSyncDocument(key: key, accessToken: $1) }),
               !remoteData.isEmpty,
               (try? JSONSerialization.jsonObject(with: remoteData)) != nil,
               let remoteStr = jsonUpdatedAt(remoteData),
               let localStr = jsonUpdatedAt(data),
               let remoteDate = parseISODate(remoteStr),
               let localDate = parseISODate(localStr),
               remoteDate > localDate {
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? remoteData.write(to: url, options: .atomic)
                lastUploadedHash[cacheKey] = sha256Hex(remoteData)
                if key == "showcase" {
                    ShowcaseStore.shared(for: scope).reloadFromDisk()
                } else if key == "home_twin" {
                    HomeTwinStore.shared(for: scope).reloadFromDisk()
                }
                return
            }
            guard lastUploadedHash[cacheKey] != localHash else { return }
            do {
                try await session.authorized { api, token in
                    try await api.putSyncDocument(key: key, rawJSONPayload: data, accessToken: token)
                }
                lastUploadedHash[cacheKey] = localHash
            } catch {
                // Retry on next online pass; never mutate local file
            }
        } else {
            // Hydrate only when local file does not exist
            if let remoteData = try? await session.authorized({ try await $0.fetchSyncDocument(key: key, accessToken: $1) }),
               !remoteData.isEmpty {
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? remoteData.write(to: url, options: .atomic)
                lastUploadedHash[cacheKey] = sha256Hex(remoteData)
            }
        }
    }

    private static func syncUserDefaults(key: String, defaultsKey: String, scopeDigest: String, session: AppSession) async {
        let cacheKey = "\(scopeDigest):\(key)"
        if let data = UserDefaults.standard.data(forKey: defaultsKey), !data.isEmpty,
           (try? JSONSerialization.jsonObject(with: data)) != nil {
            let hash = sha256Hex(data)
            guard lastUploadedHash[cacheKey] != hash else { return }
            do {
                try await session.authorized { api, token in
                    try await api.putSyncDocument(key: key, rawJSONPayload: data, accessToken: token)
                }
                lastUploadedHash[cacheKey] = hash
            } catch {}
        } else {
            if let remoteData = try? await session.authorized({ try await $0.fetchSyncDocument(key: key, accessToken: $1) }),
               !remoteData.isEmpty {
                UserDefaults.standard.set(remoteData, forKey: defaultsKey)
                lastUploadedHash[cacheKey] = sha256Hex(remoteData)
            }
        }
    }

    private static func syncPreferences(scopeDigest: String, session: AppSession) async {
        let cacheKey = "\(scopeDigest):app_preferences"
        let payload: [String: Any] = [
            "navigationMode": session.navigationMode == .attention ? "attention" : "domain",
            "highFrequencyCards": session.orderedHighFrequencyCards.map(\.rawValue),
            "hiddenPrivacyCards": session.hiddenPrivacyCards.map(\.rawValue),
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) else { return }
        let hash = sha256Hex(data)
        guard lastUploadedHash[cacheKey] != hash else { return }
        do {
            try await session.authorized { api, token in
                try await api.putSyncDocument(key: "app_preferences", rawJSONPayload: data, accessToken: token)
            }
            lastUploadedHash[cacheKey] = hash
        } catch {}
    }
}
