import Foundation
import MetaSelfCore

// MARK: - Core Wardrobe Studio Enums

enum StudioCategory: String, CaseIterable, Codable, Identifiable {
    case top = "上装"
    case bottom = "裤装"
    case shoes = "鞋履"

    var id: String { rawValue }

    var subcategories: [String] {
        switch self {
        case .top: ["外套", "内搭"]
        case .bottom: ["牛仔", "休闲"]
        case .shoes: ["休闲", "运动"]
        }
    }

    var toWardrobeCategory: WardrobeCategory {
        switch self {
        case .top: .top
        case .bottom: .trousers
        case .shoes: .shoes
        }
    }

    static func from(_ category: WardrobeCategory) -> StudioCategory {
        switch category {
        case .outerwear, .top: .top
        case .trousers: .bottom
        case .shoes: .shoes
        case .hat, .accessories, .other: .top
        }
    }
}

enum StudioSeason: String, CaseIterable, Codable, Identifiable {
    case spring = "春"
    case summer = "夏"
    case autumn = "秋"
    case winter = "冬"

    var id: String { rawValue }

    static var current: StudioSeason {
        let month = Calendar(identifier: .gregorian).component(.month, from: .now)
        switch month {
        case 3...5: return .spring
        case 6...8: return .summer
        case 9...11: return .autumn
        default: return .winter
        }
    }

    var toWardrobeSeason: WardrobeSeason {
        switch self {
        case .summer: .summer
        case .winter: .winter
        case .spring, .autumn: .transitional
        }
    }

    static func from(_ season: WardrobeSeason?) -> [StudioSeason] {
        switch season {
        case .summer: [.summer]
        case .winter: [.winter]
        case .transitional: [.spring, .autumn]
        case nil: []
        }
    }

    static func parse(_ input: String?) -> [StudioSeason] {
        guard let raw = input?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return [] }
        if ["四季", "四季皆宜", "四季通用", "全年"].contains(raw) { return allCases }
        let cleaned = raw.replacingOccurrences(of: "[季天、，,·\\s/／和与]+", with: "", options: .regularExpression)
        guard !cleaned.isEmpty, cleaned.allSatisfy({ "春夏秋冬".contains($0) }) else { return [] }
        return allCases.filter { cleaned.contains($0.rawValue) }
    }

    static func format(_ seasons: [StudioSeason]) -> String {
        let ordered = allCases.filter { seasons.contains($0) }
        return ordered.map(\.rawValue).joined()
    }
}

enum TopLayer: String, CaseIterable, Codable, Identifiable {
    case single = "单穿"
    case inner = "内层"
    case middle = "中层"
    case outer = "外套"

    var id: String { rawValue }
}

enum GarmentThickness: String, CaseIterable, Codable, Identifiable {
    case thin = "薄"
    case medium = "适中"
    case thickish = "偏厚"
    case thick = "厚"
    case heaviest = "最厚"

    var id: String { rawValue }

    var rank: Int {
        switch self {
        case .thin: 0
        case .medium: 1
        case .thickish: 2
        case .thick: 3
        case .heaviest: 4
        }
    }
}

enum SleeveLength: String, CaseIterable, Codable, Identifiable {
    case short = "短袖"
    case long = "长袖"
    var id: String { rawValue }
}

enum TrouserLength: String, CaseIterable, Codable, Identifiable {
    case shorts = "短裤"
    case pants = "长裤"
    var id: String { rawValue }
}

enum OwnershipStatus: String, CaseIterable, Codable, Identifiable {
    case owned = "已拥有"
    case wishlist = "待购买"
    var id: String { rawValue }
}

enum LiftFitStatus: String, CaseIterable, Codable, Identifiable {
    case compatible = "适配"
    case incompatible = "不适配"
    var id: String { rawValue }
}

enum StandardPantColor: String, CaseIterable, Codable, Identifiable {
    case black = "黑色"
    case darkGray = "深灰色"
    case lightGray = "浅灰色"
    case offWhite = "米白色"
    case khaki = "卡其色"
    case darkBlue = "深蓝色"
    case lightBlue = "浅蓝色"
    case oliveGreen = "橄榄绿"

    var id: String { rawValue }

    var hex: String {
        switch self {
        case .black: "#242424"
        case .darkGray: "#4B4D50"
        case .lightGray: "#B4B5B7"
        case .offWhite: "#E8E1D3"
        case .khaki: "#B9A17D"
        case .darkBlue: "#293D56"
        case .lightBlue: "#9AB4CB"
        case .oliveGreen: "#747B59"
        }
    }

    var groupTitle: String {
        switch self {
        case .black, .darkGray, .darkBlue: "深色基础"
        case .lightGray, .offWhite: "浅色基础"
        case .khaki, .oliveGreen: "自然色"
        case .lightBlue: "休闲色"
        }
    }
}

// MARK: - Rich Item Attributes & Color Palette

struct GarmentColorComponent: Codable, Equatable, Identifiable {
    var id: String { "\(name)-\(hex)-\(family)-\(ratio)" }
    var name: String
    var hex: String
    var family: String
    var ratio: Double
}

struct WardrobeItemAttributes: Codable, Equatable {
    var categoryOverride: StudioCategory?
    var status: OwnershipStatus = .owned
    var subcategory: String?
    var nameOverride: String?
    var color: String?
    var swatch: String?
    var accent: String?
    var colors: [GarmentColorComponent]?
    var pantColor: StandardPantColor?
    var fit: String?
    var length: String?
    var seasonText: String? // e.g. "春秋", "夏", "" (unassigned)
    var sleeve: SleeveLength?
    var thickness: GarmentThickness?
    var wear: [String: String]? // TopLayer.rawValue -> seasonText
    var trouserLength: TrouserLength?
    var material: String?
    var brand: String?
    var size: String?
    var comfort: String?
    var remarks: String?
    var liftFit: LiftFitStatus?
    var liftCm: Double?
}

/// Unified view model combining a MetaSelf `WardrobeItem` with its rich studio attributes.
struct StudioGarment: Identifiable {
    let base: WardrobeItem
    let attrs: WardrobeItemAttributes

    var id: String { base.id }
    var category: StudioCategory { attrs.categoryOverride ?? StudioCategory.from(base.category) }
    var status: OwnershipStatus { attrs.status }
    var name: String {
        if let n = attrs.nameOverride?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty { return n }
        return base.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? base.name! : category.rawValue
    }
    var subcategory: String? {
        if let sub = attrs.subcategory, !sub.isEmpty { return sub }
        if base.category == .outerwear { return "外套" }
        return nil
    }
    var effectiveSeasons: [StudioSeason] {
        if let text = attrs.seasonText {
            return StudioSeason.parse(text)
        }
        return StudioSeason.from(base.season)
    }
    var colorName: String? { attrs.colors?.first?.name ?? attrs.color }
    var swatchHex: String? { attrs.colors?.first?.hex ?? attrs.swatch ?? WardrobeColorHarmony.colorValue(attrs.color) }
}

// MARK: - Outfits, Color Rules, Notes, and Style Guide

struct WardrobeColorRules: Codable, Equatable {
    var version: Int = 1
    var countArea: Double = 10
    var saturation: Double = 65
    var lightMin: Double = 20
    var lightMax: Double = 80
    var vividArea: Double = 5
    var conflictArea: Double = 10
}

struct WardrobeOutfitRecord: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var season: StudioSeason
    var tops: [String] // Ordered inner -> outer (1 to 3 items)
    var bottom: String
    var shoes: String
    var description: String = ""
    var source: String = "手动" // "手动" | "AI"
    var confirmed: Bool = true
    var createdAt: Date = .now
}

enum StyleNoteTopic: String, CaseIterable, Codable, Identifiable {
    case color = "配色"
    case top = "上装"
    case bottom = "裤装"
    case shoes = "鞋履"
    case buying = "购买"
    var id: String { rawValue }
}

enum StyleNoteKind: String, CaseIterable, Codable, Identifiable {
    case general = "一般经验"
    case constraint = "个人约束"
    var id: String { rawValue }
}

struct WardrobeStyleNote: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var topic: StyleNoteTopic
    var kind: StyleNoteKind
    var title: String
    var content: String
    var createdAt: Date = .now
}

// MARK: - Style Reference Guide Models (v1.1)

struct BodyStyleProfile: Codable, Equatable {
    var heightCm: Int
    var weightKg: Int
    var ageRange: String
    var bodyNote: String
    var liftCmMin: Double
    var liftCmMax: Double
}

struct ReferencePaletteColor: Codable, Identifiable, Equatable {
    var id: String
    var category: StudioCategory // .bottom or .shoes
    var name: String
    var hex: String
    var priority: String // P0/P1/P2 or 主力/补充
}

struct ReferenceCompatibilityCell: Codable, Equatable {
    var pantsColorId: String
    var shoeColorId: String
    var level: Int // 2 = 优先, 1 = 需结合上装
}

struct FitMeasurementRecord: Codable, Identifiable, Equatable {
    var id: String
    var metric: String
    var unit: String
    var measurementMethod: String
    var initialRange: [Double]?
    var comparisonRange: [Double]?
    var measuredValue: Double?
    var position: String?
    var referenceItemId: String?
    var referenceName: String?
}

struct FitGuideRule: Codable, Identifiable, Equatable {
    var id: String
    var category: StudioCategory
    var fitName: String
    var status: String // 首选 / 试穿 / 排除
    var criteria: String
    var exclusions: String?
}

struct PurchaseRuleRecord: Codable, Identifiable, Equatable {
    var id: String
    var category: String // 通用 / 上装 / 裤装 / 鞋履
    var severity: String // 一般经验 / 个人约束
    var title: String
    var text: String
}

struct StyleFormulaRecord: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var priority: String // 主力 / 补充 / 公式
    var outfitFormula: String
    var description: String
}

enum BrandPriority: String, CaseIterable, Codable, Identifiable {
    case primary = "重点"
    case supplement = "补充"
    case reference = "参考"
    case caution = "慎选"
    case avoid = "避开"
    var id: String { rawValue }
}

struct BrandRuleRecord: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var brand: String
    var category: StudioCategory
    var priority: BrandPriority
    var series: String
    var model: String = ""
    var buyNotes: String = ""
    var avoidNotes: String = ""
    var sizeHint: String = ""
    var referenceSku: String = ""
    var featured: Bool = false
}

struct BrandCapabilityRow: Codable, Identifiable, Equatable {
    var id: String { brand }
    var brand: String
    var values: [Int] // 6 cuts: 外套, 针织, 内搭, 休闲裤, 西裤, 牛仔裤 (0..3)
}

struct AestheticTierRecord: Codable, Identifiable, Equatable {
    var id: String { title }
    var title: String
    var brands: [String]
    var notes: String
}

struct SearchKeywordsRecord: Codable, Equatable {
    var include: [String]
    var exclude: [String]
}

struct WardrobeStyleGuide: Codable, Equatable {
    var version: Int = 1
    var profile: BodyStyleProfile
    var palette: [ReferencePaletteColor]
    var matrixVersion: String
    var compatibility: [ReferenceCompatibilityCell]
    var measurements: [FitMeasurementRecord]
    var fits: [FitGuideRule]
    var purchaseRules: [PurchaseRuleRecord]
    var styles: [StyleFormulaRecord]
    var brandRules: [BrandRuleRecord]
    var capabilities: [BrandCapabilityRow]
    var tiers: [AestheticTierRecord]
    var keywords: SearchKeywordsRecord
}
