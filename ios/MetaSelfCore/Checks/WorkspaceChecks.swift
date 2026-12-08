import Foundation
import MetaSelfCore

enum WorkspaceChecks {
    static func run() throws {
        try checkRelationDirectory()
        try MusicChecks.run()
        let initial = try plan(version: 2, group: "初始内容")
        var local = PlanWorkspace(server: initial)
        var draft = initial.content
        draft[0].name = "离线草稿"
        local.saveDraft(draft, baseVersion: initial.version)

        let encoded = try JSONEncoder().encode(local)
        local = try JSONDecoder().decode(PlanWorkspace.self, from: encoded)
        try require(local.visibleContent == draft && local.pending?.baseVersion == 2 && !local.hasConflict)

        local.accept(try plan(version: 3, group: "网页修改"))
        try require(local.hasConflict && local.visibleContent == draft && local.server?.version == 3)
        local.accept(initial)
        try require(local.server?.version == 3 && local.hasConflict)

        var useServerVersion = local
        useServerVersion.discardDraft()
        try require(useServerVersion.visibleContent?.first?.name == "网页修改" && useServerVersion.pending == nil)

        local.keepDraftAgainstLatestVersion()
        try require(local.pending?.baseVersion == 3 && !local.hasConflict)
        local.accept(try plan(version: 4, group: "离线草稿"))
        try require(local.pending == nil && local.server?.version == 4)
        let travelScenes = try EnglishTravelScene.catalog()
        try require(travelScenes.map(\.id) == ["hotel", "mango", "reservation", "dining", "lv", "chanel"])
        try require(travelScenes[0].topics.map(\.id) == ["booking", "luggage", "wifi", "checkout", "checkout-leave", "info"])
        let phrases = travelScenes.flatMap(\.topics).flatMap(\.phrases)
        try require(phrases.count == 106)
        try require(phrases.contains { $0.role == .staff && !$0.en.isEmpty && !$0.zh.isEmpty })
        let guide = try MindGuide.load()
        try require(guide.harm.count == 4 && guide.traits.count == 4)
        try require(guide.recognition.count == 3 && guide.responses.count == 4 && guide.references.count == 3)
        let emotion = try JSONEncoder().encode(MindProfileUpdate.emotion(words: "", level: nil))
        let encodedEmotion = try JSONSerialization.jsonObject(with: emotion) as? [String: Any]
        try require(encodedEmotion?.keys.count == 2 && encodedEmotion?["emotionLevel"] is NSNull)
        let legacyPhoto = RelationPhotoDraft(personId: "history", jpeg: Data([1, 2]), caption: "团聚")
        let oldPhotoCache = try JSONEncoder().encode(LegacyPhotoCache(draft: legacyPhoto, queued: true))
        var photoWork = try JSONDecoder().decode(RelationPhotoWorkspace.self, from: oldPhotoCache)
        try require(photoWork.drafts.first?.clientOperationId == legacyPhoto.clientOperationId && photoWork.queued)
        let secondPhoto = RelationPhotoDraft(personId: "history", jpeg: Data([3]), caption: "团聚")
        photoWork.drafts.append(secondPhoto)
        let placeholder = RelationPersonRecord.photoWallPlaceholder(name: " XX ")
        try require(placeholder.id == RelationPersonRecord.photoWallPlaceholder(name: "xx").id)
        try require(placeholder.id == "local-wall-xx" && placeholder.name == "XX")
        photoWork.assignDraftPerson(placeholder.id)
        try require(photoWork.drafts.allSatisfy { $0.personId == placeholder.id })
        photoWork.removeDraft(legacyPhoto.clientOperationId)
        photoWork = try JSONDecoder().decode(RelationPhotoWorkspace.self, from: JSONEncoder().encode(photoWork))
        try require(photoWork.drafts.map(\.clientOperationId) == [secondPhoto.clientOperationId] && photoWork.queued)
        try require(photoWork.drafts.first?.personId == placeholder.id)
        photoWork.removeDraft(secondPhoto.clientOperationId)
        try require(photoWork.drafts.isEmpty && !photoWork.queued)
        print("Swift workspace check passed: draft reload, version conflict, both choices, and acknowledgement.")
    }

    private static func checkRelationDirectory() throws {
        let people = try JSONDecoder().decode([RelationPersonRecord].self, from: Data("""
        [{"id":"other","name":"已有角色","kinds":["OTHER"]},
         {"id":"xx","name":" ｘｘ ","kinds":["OTHER"]},
         {"id":"bc","name":" bc ","kinds":["OTHER"]}]
        """.utf8))

        let standard = RelationDirectory(people: people, showsPrivateDetails: false)
        try require(standard.primary?.id == "bc")
        try require(standard.photoWalls.isEmpty && standard.otherPeople.isEmpty)

        let privateView = RelationDirectory(people: people, showsPrivateDetails: true)
        try require(privateView.primary?.id == "bc")
        try require(privateView.photoWalls.map(\.name) == ["XX", "YY"])
        try require(privateView.photoWalls.first?.person?.id == "xx")
        try require(privateView.photoWalls.last?.person == nil)
        try require(privateView.otherPeople.map(\.id) == ["other"])

        let localOnly = RelationDirectory(people: [], showsPrivateDetails: true)
        try require(localOnly.primary == nil && localOnly.photoWalls.map(\.name) == ["XX", "YY"])

        let missingBC = RelationDirectory(people: people.filter { $0.id != "bc" }, showsPrivateDetails: false)
        try require(missingBC.primary == nil && missingBC.photoWalls.isEmpty && missingBC.otherPeople.isEmpty)
    }

    private struct LegacyPhotoCache: Encodable {
        let draft: RelationPhotoDraft
        let queued: Bool
    }

    private static func plan(version: Int, group: String) throws -> AnnualPlan {
        let json = """
        {"year":2027,"version":\(version),"updatedAt":null,"updatedBy":null,"content":[{"name":"\(group)","tasks":[]}]}
        """
        return try JSONDecoder().decode(AnnualPlan.self, from: Data(json.utf8))
    }

    private static func require(_ condition: Bool, line: UInt = #line) throws {
        guard condition else { throw CheckFailure.invalidState(line: line) }
    }

    private enum CheckFailure: Error {
        case invalidState(line: UInt)
    }
}
