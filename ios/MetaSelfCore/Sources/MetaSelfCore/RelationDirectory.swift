import Foundation

public struct RelationDirectory: Sendable {
    public struct PhotoWall: Identifiable, Sendable {
        public var id: String { name }
        public let name: String
        public let person: RelationPersonRecord?
    }

    public let primary: RelationPersonRecord?
    public let photoWalls: [PhotoWall]
    public let otherPeople: [RelationPersonRecord]

    public init(people: [RelationPersonRecord], showsPrivateDetails: Bool) {
        let primary = people.first { Self.matches($0.name, "BC") }
        self.primary = primary

        if showsPrivateDetails {
            let photoWalls = ["XX", "YY"].map { name in
                PhotoWall(name: name, person: people.first { Self.matches($0.name, name) })
            }
            self.photoWalls = photoWalls
            let namedPersonIDs = Set(photoWalls.compactMap { $0.person?.id })
            otherPeople = people.filter { $0.id != primary?.id && !namedPersonIDs.contains($0.id) }
        } else {
            photoWalls = []
            otherPeople = []
        }
    }

    static func matches(_ name: String, _ comparable: String) -> Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .compare(comparable, options: [.caseInsensitive, .widthInsensitive]) == .orderedSame
    }
}
