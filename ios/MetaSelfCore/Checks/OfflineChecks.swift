import CoreGraphics
import Foundation
import MetaSelfCore

enum OfflineChecks {
    static func run() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try OfflineStore(scope: "https://a.example\nowner", root: root)
        let snapshot = Data(#"{"data":{"profile":null,"logs":[],"page":1,"hasMore":false}}"#.utf8)
        try await store.save(snapshot, key: "/mind?page=1")
        let client = try APIClient(baseURL: URL(string: "https://must-not-connect.invalid")!)
            .usingOfflineStore(store).disallowingNetwork(true)
        let profile = try await client.mindWorkspace(accessToken: "expired-token")
        try expect(profile.logs.isEmpty, "Local reads must not require a live token")
        let log: MindLog
        do { log = try await client.addMindLog(emotion: "离线心情", psyche: "断网保存", accessToken: "expired-token") }
        catch { throw Failure(message: "Local log response failed: \(error); fixture: \(String(decoding: await store.status().pending.first?.result ?? Data(), as: UTF8.self))") }
        let reopened = try OfflineStore(scope: "https://a.example\nowner", root: root)
        try expect(await reopened.status().pending.count == 1, "Outbox must survive process restart")
        let restored = try await client.mindWorkspace(accessToken: "expired-token")
        try expect(restored.logs.first?.id == log.id, "Record and operation must commit together")
        try await store.save(snapshot, key: "/mind?page=1")
        let pendingView = try await client.mindWorkspace(accessToken: "expired-token")
        try expect(pendingView.logs.count == 1, "A remote refresh cannot overwrite pending edits")
        let other = try OfflineStore(scope: "https://a.example\nother", root: root)
        let otherServer = try OfflineStore(scope: "https://b.example\nowner", root: root)
        try expect(await other.read("/mind?page=1") == nil, "Accounts must be isolated")
        try expect(await otherServer.read("/mind?page=1") == nil, "Servers must be isolated")
        let image = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR42mPQSvhIU8QwasGoBaMWjFowasGoBaMWDBULAMqL7ExUxSMLAAAAAElFTkSuQmCC")!
        let ideasScope = "idea-assets"
        let originalIdeaStore = try OfflineStore(scope: ideasScope, root: root)
        let idea = try await client.usingOfflineStore(originalIdeaStore)
            .addIdea(text: "  记下这张图的想法  ", image: image, format: .png)
        try await originalIdeaStore.save(Data(#"{"data":[]}"#.utf8), key: "/personal/ideas")
        let ideaStore = try OfflineStore(scope: ideasScope, root: root)
        let offlineIdeas = client.usingOfflineStore(ideaStore)
        let ideas = try await offlineIdeas.ideaAssets(accessToken: "expired-token")
        try expect(ideas.map(\.id) == [idea.id] && ideas.first?.text == "记下这张图的想法",
                   "Pending ideas survive a remote refresh and relaunch")
        let localImage = try await offlineIdeas.ideaImageFile(idea, accessToken: "expired-token")
        try expect(try Data(contentsOf: localImage) == image, "Offline ideas keep the original image")
        let pendingIdea = await ideaStore.status().pending.first(where: { IdeaAsset.isUploadPath($0.path) })
        try expect(pendingIdea?.id == idea.id && pendingIdea?.method == "PUT", "Idea upload keeps its local identifier")
        try expect(try await client.usingOfflineStore(other).ideaAssets(accessToken: "expired-token").isEmpty,
                   "Idea listings are isolated by account")
        let wardrobe = try OfflineStore(scope: "wardrobe", root: root)
        let wardrobeClient = client.usingOfflineStore(wardrobe)
        let sample = WardrobePhoto(bytes: image, format: .png)
        let tops = try await wardrobeClient.addWardrobeItems(category: .top, name: "  白色 T 恤 ", photos: [sample])
        let shoes = try await wardrobeClient.addWardrobeItems(category: .shoes, name: nil, photos: [sample, sample])
        try await wardrobe.save(Data(#"{"data":[]}"#.utf8), key: "/play/wardrobe")
        let wardrobeReopened = try OfflineStore(scope: "wardrobe", root: root)
        let reopenedWardrobeClient = client.usingOfflineStore(wardrobeReopened)
        let wardrobeItems = try await reopenedWardrobeClient.wardrobeItems(accessToken: "expired-token")
        try expect(wardrobeItems.count == 3 && wardrobeItems.filter { $0.category == .shoes }.count == 2,
                   "Offline wardrobe categories and batches survive refresh and a restart")
        try expect(wardrobeItems.first(where: { $0.id == tops.first?.id })?.name == "白色 T 恤",
                   "Wardrobe preserves the display name without surrounding whitespace")
        guard let shoe = shoes.first else { throw Failure(message: "Expected a shoe") }
        let shoeFile = try await reopenedWardrobeClient.wardrobeImageFile(shoe, accessToken: "expired-token")
        try expect(try Data(contentsOf: shoeFile) == image, "Wardrobe stores accepted photos on the device")
        let queuedWardrobe = await wardrobeReopened.status().pending
        try expect(Set(queuedWardrobe.filter { WardrobeItem.isUploadPath($0.path) }.map(\.id)) == Set(wardrobeItems.map(\.id)),
                   "Every wardrobe photo has one persistent upload operation")
        try expect(try await client.usingOfflineStore(other).wardrobeItems(accessToken: "expired-token").isEmpty,
                   "Wardrobe listings are isolated by account")
        do {
            _ = try await client.workWorkspace(accessToken: "expired-token")
            throw Failure(message: "Missing offline data must not become an empty workspace")
        } catch OfflineError.unavailable {}

        try expect(HouseholdAsset.parseYuan("12.34") == 1234, "Currency must preserve cents")
        try expect(HouseholdAsset.parseYuan("0") == 0 && HouseholdAsset.parseYuan("1.001") == nil,
                   "An asset may be worth zero, but cannot contain fractional cents")
        let bounds = CGRect(x: 0, y: 0, width: 350, height: 340)
        let tiles = HouseholdAssetMap.frames(values: [8_000, 4_000, 0], in: bounds)
        let areas = tiles.map { $0.width * $0.height }
        try expect(areas.count == 3 && areas[0] > areas[1] && areas[1] > areas[2] && areas[2] > 0,
                   "The asset map must weight tiles while giving zero-value objects room")
        try expect(abs(areas.reduce(0, +) - bounds.width * bounds.height) < 0.01, "Tiles must fill the map")

        let assetStore = try OfflineStore(scope: "household-assets", root: root)
        let localAssets = client.usingOfflineStore(assetStore)
        let asset = try await localAssets.saveHouseholdAsset(existing: nil, name: "Camera", valueFen: 450099, accessToken: "expired-token")
        _ = try await localAssets.saveHouseholdAsset(existing: asset, name: asset.name, valueFen: 500000, accessToken: "expired-token")
        let reopenedAssets = try OfflineStore(scope: "household-assets", root: root)
        let offlineAssets = client.usingOfflineStore(reopenedAssets)
        let assets = try await offlineAssets.householdAssets(accessToken: "expired-token")
        try expect(assets.count == 1 && assets.first?.valueFen == 500000, "An offline asset and its edited value must survive restart")

        let restaurantStore = try OfflineStore(scope: "play-restaurants", root: root)
        let localRestaurants = client.usingOfflineStore(restaurantStore)
        try expect(try await localRestaurants.playSavedPlaces(.dining, accessToken: "expired-token").isEmpty,
                   "A first-use restaurant collection must be available offline")
        var draft = PlaySavedPlaceDraft()
        draft.name = "  山间小馆 "
        draft.recommendation = "菌菇饭"
        let restaurant = try await localRestaurants.savePlayPlace(.dining, id: nil, draft: draft, accessToken: "expired-token")
        draft = PlaySavedPlaceDraft(restaurant)
        draft.recommendation = ""
        draft.location = "河边"
        _ = try await localRestaurants.savePlayPlace(.dining, id: restaurant.id, draft: draft, accessToken: "expired-token")
        try await restaurantStore.save(Data(#"{"data":[]}"#.utf8), key: "/play/restaurants")
        let reopenedRestaurants = try OfflineStore(scope: "play-restaurants", root: root)
        let records = try await client.usingOfflineStore(reopenedRestaurants).playSavedPlaces(.dining, accessToken: "expired-token")
        try expect(records.count == 1 && records[0].id == restaurant.id && records[0].name == "山间小馆"
                   && records[0].location == "河边" && records[0].recommendation == nil, "Offline edits and cleared fields must survive restart")
        let restaurantOperations = await reopenedRestaurants.status().pending
        try expect(restaurantOperations.map(\.method) == ["POST", "PATCH"]
                   && restaurantOperations.last?.path == "/play/restaurants/" + restaurant.id, "The edit must replay after creation")

        draft = PlaySavedPlaceDraft()
        draft.name = "河畔公园"
        draft.recommendation = "看日落"
        let outing = try await localRestaurants.savePlayPlace(.outing, id: nil, draft: draft, accessToken: "expired-token")
        draft = PlaySavedPlaceDraft(outing)
        draft.location = "河畔东门"
        draft.travelRange = .away
        _ = try await localRestaurants.savePlayPlace(.outing, id: outing.id, draft: draft, accessToken: "expired-token")
        let reopenedPlaces = try OfflineStore(scope: "play-restaurants", root: root)
        let offlinePlaces = client.usingOfflineStore(reopenedPlaces)
        let outings = try await offlinePlaces.playSavedPlaces(.outing, accessToken: "expired-token")
        let dining = try await offlinePlaces.playSavedPlaces(.dining, accessToken: "expired-token")
        try expect(outings.map(\.id) == [outing.id] && outings.first?.recommendation == "看日落"
                   && outings.first?.location == "河畔东门" && outings.first?.travelRange == .away
                   && dining.first?.travelRange == nil && dining.map(\.id) == [restaurant.id],
                   "Outings must persist independently of existing dining records")
        let placeOperations = await reopenedPlaces.status().pending
        try expect(placeOperations.suffix(2).map(\.path) == ["/play/outings", "/play/outings/" + outing.id],
                   "Outing changes must use their own sync queue paths")
        try expect(PlayPlaceSyncSupport.records.allows(placeOperations[2])
                   && !PlayPlaceSyncSupport.records.allows(placeOperations[3])
                   && PlayPlaceSyncSupport.outingRanges.allows(placeOperations[3]),
                   "Older servers may replay legacy outings while range edits wait on-device")

        let savedSummary = try await localRestaurants.addPlayQuote(
            category: .own, text: "补记总结", author: nil, summaryDay: "2024-02-29", accessToken: "expired-token"
        )
        let summaryReplica = try OfflineStore(scope: "play-restaurants", root: root)
        let reopenedSummaries = try await client.usingOfflineStore(summaryReplica).playQuotes(accessToken: "expired-token")
        let summaryOperations = await summaryReplica.status().pending
        try expect(reopenedSummaries.first?.summaryDay == "2024-02-29" && reopenedSummaries.first?.id == savedSummary.id
                   && summaryOperations.last?.requiredQuoteSupport == .summaryDay,
                   "A backdated summary must retain its calendar date locally and in the upload queue")

        let judgment = try await localRestaurants.addPlayQuote(
            category: .judgment, text: "  保留自己的判断  ", author: "不存作者", accessToken: "expired-token"
        )
        let reopenedQuotes = try OfflineStore(scope: "play-restaurants", root: root)
        let localQuotes = try await client.usingOfflineStore(reopenedQuotes).playQuotes(accessToken: "expired-token")
        let judgmentOperation = await reopenedQuotes.status().pending.last
        try expect(localQuotes.contains { $0.id == savedSummary.id && $0.summaryDay == "2024-02-29" }
                   && localQuotes.contains { $0.id == judgment.id && $0.category == .judgment && $0.author == nil
                       && $0.text == "保留自己的判断" },
                   "Judgments must survive restart alongside dated personal summaries")
        try expect(judgmentOperation?.requiredQuoteSupport == .judgment
                   && !PlayQuoteSyncSupport.summaryDay.isSuperset(of: .judgment),
                   "Servers that support summary dates alone must leave judgments queued")

        let attribution = try await localRestaurants.addPlayQuote(
            category: .other, text: "初稿", author: "作者", accessToken: "expired-token"
        )
        let revised = try await localRestaurants.updatePlayQuote(
            attribution, text: " 修订稿 ", author: nil, accessToken: "expired-token"
        )
        let editedQuoteStore = try OfflineStore(scope: "play-restaurants", root: root)
        let editedQuotes = try await client.usingOfflineStore(editedQuoteStore).playQuotes(accessToken: "expired-token")
        let edit = await editedQuoteStore.status().pending.last
        try expect(revised.id == attribution.id && revised.createdAt == attribution.createdAt && revised.author == nil
                   && editedQuotes.filter { $0.id == attribution.id }.map(\.text) == ["修订稿"],
                   "Quote edits and cleared authors must survive restart without creating a duplicate")
        try expect(edit?.path == "/play/quotes/" + attribution.id && edit?.requiredQuoteSupport == .editing,
                   "Editing must queue a PATCH that waits for server support")

        let source = root.appendingPathComponent("original")
        try Data("attachment".utf8).write(to: source)
        let saved = try await store.saveAsset(source: source, key: "private-photo", ext: "jpg")
        let cached = try await reopened.assetURL(key: "private-photo", ext: "jpg", expectedSize: 10)
        try expect(cached == saved, "Attachments must survive a store restart")
        try Data("corruption".utf8).write(to: saved)
        try expect(try await store.assetURL(key: "private-photo", ext: "jpg") == nil, "Corrupt attachments must not be shown")

        let messages = (1...161).map { index -> [String: Any] in
            ["id": "msg-\(index)", "time": "2026-10-01 12:00:00", "sender": index % 2 == 0 ? "我" : "bc",
             "isSelf": index % 2 == 0, "kind": "text", "text": "消息\(index)"]
        }
        let archiveData = try JSONSerialization.data(withJSONObject: ["messages": messages, "total": 161,
            "nextCursor": NSNull(), "meta": ["available": true]])
        let archive = try JSONDecoder().decode(RelationChatPage.self, from: archiveData)
        try expect(archive.filtered(["page": "2"]).messages.count == 80, "Local chat pagination must preserve page size")
        try expect(archive.filtered(["page": "3"]).messages.count == 1, "Final chat page must be complete")
        try expect(archive.filtered(["sender": "self"]).total == 80, "Local sender filter must match the server")
        try expect(archive.filtered(["search": "消息161"]).messages.first?.id == "msg-161", "Search must work across the complete archive")
        try expect(archive.filtered(["start": "2026-10-02"]).total == 0, "Date filters must exclude out-of-range records")

        // Force a disk commit failure and prove in-memory state is not published.
        let blocked = try OfflineStore(scope: "blocked", root: root)
        try await blocked.save(snapshot, key: "/mind?page=1")
        let directory = await blocked.directory
        let moved = root.appendingPathComponent("moved")
        try FileManager.default.moveItem(at: directory, to: moved)
        try Data().write(to: directory)
        do {
            _ = try await blocked.enqueue(path: ["mind", "logs"], method: "POST", body: Data(#"{"emotion":"must fail"}"#.utf8))
            throw Failure(message: "Disk failure must reject local save")
        } catch let failure as Failure { throw failure } catch {}
        try expect(await blocked.status().pending.isEmpty, "Disk failure must not publish a queued operation")
        try expect(await blocked.read("/mind?page=1") == snapshot, "Disk failure must preserve the last committed record")

        try await store.acknowledge(log.id)
        try expect(await store.status().pending.isEmpty, "Confirmed operations must leave the outbox")
        print("Offline checks passed: restart, atomic writes, account isolation, expired-token reads, attachments and chat filtering.")
    }

    private static func expect(_ value: Bool, _ message: String) throws {
        if !value { throw Failure(message: message) }
    }
    private struct Failure: Error { let message: String }
}
