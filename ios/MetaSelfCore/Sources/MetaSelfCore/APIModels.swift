import Foundation

public struct MobileCredentials: Codable, Sendable {
    public let accessToken: String
    public let accessExpiresAt: Date
    public let refreshToken: String
    public let refreshExpiresAt: Date
}

public struct AccountProfile: Codable, Sendable {
    public let id: String
    public let email: String
    public let displayName: String?
    public let timezone: String
}

public struct Dashboard: Codable, Sendable {
    public struct PlanSummary: Codable, Sendable {
        public let year: Int
        public let version: Int
        public let updatedAt: Date?
    }

    public let annualPlan: PlanSummary
}

public struct AnnualPlan: Codable, Sendable {
    public struct Section: Codable, Equatable, Sendable {
        public struct Task: Codable, Equatable, Sendable {
            public var title: String
            public var steps: [String]
        }

        public var name: String
        public var tasks: [Task]
    }

    public let year: Int
    public let version: Int
    public let updatedAt: Date?
    public let updatedBy: String?
    public var content: [Section]
}

public struct FamilyWorld: Codable, Sendable {
    public var plans: [FamilyPlan]
    public var shopping: [FamilyShoppingItem]
}

public struct FamilyPlan: Codable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let materials: String
    public let steps: String
    public let dishId: String?
    public let ingredients: [Ingredient]?

    public struct Ingredient: Codable, Identifiable, Sendable {
        public var id: String { normalized }
        public let name: String
        public let amount: String
        public let normalized: String
    }
}

public struct FamilyShoppingItem: Codable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let normalized: String?
    public let completedAt: Date?
}

public struct BodyMeasure: Codable, Identifiable, Sendable {
    public let id: String
    public let logDate: Date
    public let createdAt: Date
    public let weightKg: Double?
}

public struct WeightDraft: Codable, Identifiable, Sendable {
    public let clientOperationId: UUID
    public let weightKg: Double
    public let recordedAt: Date

    public var id: UUID { clientOperationId }

    public init(weightKg: Double, recordedAt: Date = Date()) {
        self.clientOperationId = UUID()
        self.weightKg = weightKg
        self.recordedAt = recordedAt
    }
}

public struct RelationPeopleAndPhotos: Codable, Sendable {
    public let people: [RelationPersonSummary]
    public let photos: [RelationPhotoSummary]

    public init(people: [RelationPersonSummary], photos: [RelationPhotoSummary]) {
        self.people = people
        self.photos = photos
    }
}

public struct RelationPersonSummary: Codable, Identifiable, Sendable {
    public let id: String
    public let name: String
}

public struct RelationPhotoSummary: Codable, Identifiable, Sendable {
    public let id: String
    public let caption: String
    public let createdAt: Date
    public let person: RelationPersonSummary
    public let livePhoto: RelationLivePhotoFormat?
}

public enum RelationLivePhotoFormat: String, Codable, Sendable {
    case jpeg, heic

    public var fileExtension: String { self == .jpeg ? "jpg" : "heic" }
    var mimeType: String { self == .jpeg ? "image/jpeg" : "image/heic" }
}

public struct RelationLivePhotoFiles: Sendable {
    public let format: RelationLivePhotoFormat
    public let still: URL
    public let video: URL

    public init(format: RelationLivePhotoFormat, still: URL, video: URL) {
        self.format = format
        self.still = still
        self.video = video
    }
}

public struct RelationPhotoDraft: Codable, Sendable {
    public let clientOperationId: UUID
    public var personId: String
    public let jpeg: Data
    public let livePhoto: RelationLivePhotoFormat?
    public var caption: String

    public init(personId: String, jpeg: Data, caption: String = "", livePhoto: RelationLivePhotoFormat? = nil) {
        clientOperationId = UUID()
        self.personId = personId
        self.jpeg = jpeg
        self.livePhoto = livePhoto
        self.caption = caption
    }
}

public struct PlayPlaces: Codable, Sendable {
    public var trips: [PlayTrip]
    public var districts: [PlayDistrict]
}

public struct PlayDistrict: Codable, Identifiable, Sendable {
    public let id: String
    public let district: String
    public let project: String
}

public struct PlayTrip: Codable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let traveler: String?
    public let note: String?
    public var entries: [PlayTripEntry]
}

public struct PlayTripEntry: Codable, Identifiable, Sendable {
    public let id: String
    public let kind: String
    public let origin: String?
    public let destination: String?
    public let flightNo: String?
    public let cabin: String?
    public let departTime: String?
    public let arriveTime: String?
    public let terminal: String?
    public let fareCents: Int?
    public let taxCents: Int?
    public let totalCents: Int?
    public let baggage: String?
    public let remark: String?
    public let hotelName: String?
    public let checkIn: String?
    public let checkOut: String?
    public let nights: Int?
    public let paidCents: Int?
    public let includes: String?
    public let happenedOn: String?
    public let timeLabel: String?
    public let body: String?
}
