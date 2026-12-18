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
        let primary = people.first { Self.matches($0.name, "BC") || Self.matches($0.name, "邵冰婵") }
        self.primary = primary

        if showsPrivateDetails {
            // Only synthesize offline placeholder walls when no remote people have ever been loaded.
            // Once real characters exist, never resurrect phantom "XX" / "YY" rows after renaming.
            if people.isEmpty {
                self.photoWalls = ["XX", "YY"].map { PhotoWall(name: $0, person: nil) }
                self.otherPeople = []
            } else {
                self.photoWalls = []
                self.otherPeople = people.filter { $0.id != primary?.id }
            }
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
