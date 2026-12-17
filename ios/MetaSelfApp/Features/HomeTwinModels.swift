import Foundation
import SwiftUI

// MARK: - Data Authenticity

enum DataVerificationState: String, Codable, CaseIterable, Identifiable {
    case verified
    case estimated
    case pending

    var id: String { rawValue }

    var label: String {
        switch self {
        case .verified: "实测"
        case .estimated: "估算"
        case .pending: "待确认"
        }
    }

    var tint: Color {
        switch self {
        case .verified: MetaSelfStyle.mint
        case .estimated: MetaSelfStyle.amber
        case .pending: MetaSelfStyle.secondary
        }
    }
}

// MARK: - Top-Level Tabs & Modes

enum HomeTwinTab: String, CaseIterable, Identifiable {
    case space
    case assets
    case design
    case archive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .space: "空间"
        case .assets: "资产"
        case .design: "设计"
        case .archive: "档案"
        }
    }

    var symbol: String {
        switch self {
        case .space: "square.split.bottomrightquarter"
        case .assets: "sofa"
        case .design: "swatchpalette"
        case .archive: "folder"
        }
    }

    var accent: Color {
        switch self {
        case .space: MetaSelfStyle.coral
        case .assets: MetaSelfStyle.amber
        case .design: MetaSelfStyle.violet
        case .archive: MetaSelfStyle.info
        }
    }
}

enum FloorPlanLayer: String, CaseIterable, Identifiable {
    case architectural
    case furniture
    case zoning

    var id: String { rawValue }

    var title: String {
        switch self {
        case .architectural: "建筑平面"
        case .furniture: "家具平面"
        case .zoning: "空间分区"
        }
    }

    var description: String {
        switch self {
        case .architectural: "墙体、门窗、房间与尺寸标注"
        case .furniture: "床、桌椅、柜体、家电摆放位置"
        case .zoning: "公共、私密与功能空间边界"
        }
    }
}

enum FloorPlanVersion: String, CaseIterable, Identifiable {
    case calibrated
    case original

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calibrated: "校正版"
        case .original: "原始户型图"
        }
    }
}

enum Home3DViewMode: String, CaseIterable, Identifiable {
    case aerial
    case firstPerson
    case roomFocus

    var id: String { rawValue }

    var title: String {
        switch self {
        case .aerial: "全屋鸟瞰"
        case .firstPerson: "第一人称"
        case .roomFocus: "房间观察"
        }
    }

    var symbol: String {
        switch self {
        case .aerial: "view.3d"
        case .firstPerson: "figure.walk"
        case .roomFocus: "cube.transparent"
        }
    }
}

// MARK: - Root Archive

struct HomeTwinArchive: Codable, Equatable {
    var version: Int = 1
    var updatedAt: Date = Date()
    var profile: HomeProfile
    var floorPlan: HomeFloorPlanData
    var rooms: [HomeRoom]
    var assets: [HomeAsset]
    var colorPalette: [HomeColorSwatch]
    var designPrinciples: [HomeDesignExperience]
    var livingReviews: [HomeLivingReview]
    var documents: [HomeArchiveDocument]
    var checklist: [HomeChecklistItem]
}

// MARK: - Profile & Floor Plan Metadata

struct HomeProfile: Codable, Equatable {
    var name: String
    var residenceType: String
    var residenceTypeState: DataVerificationState
    var areaSummary: String
    var areaState: DataVerificationState
    var layoutSummary: String
    var layoutState: DataVerificationState
    var styleName: String
    var styleTags: [String]
    var styleDescription: String
    var ceilingHeight: String
    var ceilingHeightState: DataVerificationState
    var renovationTime: String
    var totalCost: String
    var coverPhotoFilename: String?
}

struct HomeFloorPlanData: Codable, Equatable {
    var isCalibrated: Bool
    var calibratedImageFilename: String?
    var originalImageFilename: String?
    var calibrationNote: String
}

// MARK: - Spatial Geometry & Room Dossier

enum RoomZone: String, Codable, CaseIterable, Identifiable {
    case social
    case privateSpace
    case utility

    var id: String { rawValue }

    var title: String {
        switch self {
        case .social: "公共空间"
        case .privateSpace: "私密空间"
        case .utility: "功能空间"
        }
    }

    var tint: Color {
        switch self {
        case .social: Color(red: 0.85, green: 0.65, blue: 0.48)
        case .privateSpace: Color(red: 0.62, green: 0.71, blue: 0.82)
        case .utility: Color(red: 0.73, green: 0.69, blue: 0.63)
        }
    }
}

/// Normalized rectangle on a 14.0m × 10.0m architectural floor plan canvas (0...1).
struct FloorRect: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    var centerX: Double { x + width / 2 }
    var centerY: Double { y + height / 2 }
}

enum WallEdge: String, Codable {
    case top, bottom, left, right
}

struct FloorOpening: Codable, Equatable, Identifiable {
    var id: String
    var edge: WallEdge
    var offset: Double   // 0...1 along edge
    var span: Double     // 0...1 along edge
    var isWindow: Bool
}

struct RoomFinishes: Codable, Equatable {
    var wall: String
    var floor: String
    var ceiling: String
    var lighting: String
    var colorScheme: String
}

struct HomeRoom: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var symbol: String
    var zone: RoomZone
    var purpose: String
    var areaText: String
    var areaState: DataVerificationState
    var dimensionsText: String
    var ceilingHeightText: String
    var structureSummary: String
    var layoutNotes: String
    var styleName: String
    var primaryColors: String
    var finishes: RoomFinishes
    var designExperience: String
    var improvementNotes: String
    var floorRect: FloorRect
    var openings: [FloorOpening]
    var photoFilenames: [String]
}

// MARK: - Assets Dossier

enum HomeAssetCategory: String, Codable, CaseIterable, Identifiable {
    case furniture
    case appliance
    case fixture
    case material

    var id: String { rawValue }

    var title: String {
        switch self {
        case .furniture: "活动家具"
        case .appliance: "家用电器"
        case .fixture: "固定设施"
        case .material: "装修材料"
        }
    }

    var symbol: String {
        switch self {
        case .furniture: "sofa"
        case .appliance: "washer"
        case .fixture: "cabinet"
        case .material: "square.on.square"
        }
    }

    var tint: Color {
        switch self {
        case .furniture: MetaSelfStyle.coral
        case .appliance: MetaSelfStyle.info
        case .fixture: MetaSelfStyle.amber
        case .material: MetaSelfStyle.violet
        }
    }
}

enum ReuseVerdict: String, Codable, CaseIterable, Identifiable {
    case keep
    case conditional
    case leaveBehind
    case pending

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keep: "值得带走"
        case .conditional: "视新房尺寸"
        case .leaveBehind: "随房留置"
        case .pending: "待评估"
        }
    }

    var tint: Color {
        switch self {
        case .keep: MetaSelfStyle.mint
        case .conditional: MetaSelfStyle.amber
        case .leaveBehind: MetaSelfStyle.secondary
        case .pending: MetaSelfStyle.muted
        }
    }
}

enum FurnitureMeshKind: String, Codable, CaseIterable {
    case diningTable
    case diningChair
    case sofa
    case coffeeTable
    case tvConsole
    case bed
    case wardrobe
    case desk
    case cabinet
    case kitchenCounter
    case fridge
    case washer
    case vanity
    case fixtureLight
    case airConditioner
    case materialSample
}

struct AssetPlacement: Codable, Equatable {
    /// Normalized coordinates in full house plan (0...1)
    var x: Double
    var y: Double
    var width: Double
    var depth: Double
    var heightMeters: Double
    var elevationMeters: Double
    var rotationDegrees: Double
    var meshKind: FurnitureMeshKind
    var hexColor: String
}

struct HomeAsset: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var category: HomeAssetCategory
    var roomID: String
    var dataState: DataVerificationState
    var brand: String
    var model: String
    var dimensions: String
    var price: String
    var material: String
    var color: String
    var purchaseChannel: String
    var experience: String
    var relocationReuse: String
    var reuseVerdict: ReuseVerdict
    var placement: AssetPlacement?
    var linkedDesignIDs: [String]
    var photoFilenames: [String]
}

// MARK: - Design System & Experience Library

struct HomeColorSwatch: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var areaRole: String
    var hex: String
    var proportionPercent: Int
    var pairingNote: String
    var dataState: DataVerificationState
}

enum DesignReuseIntent: String, Codable, CaseIterable, Identifiable {
    case keepUsing
    case refineThenUse
    case avoidNextTime
    case observing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keepUsing: "继续采用"
        case .refineThenUse: "改良后采用"
        case .avoidNextTime: "不再采用"
        case .observing: "继续观察"
        }
    }

    var tint: Color {
        switch self {
        case .keepUsing: MetaSelfStyle.mint
        case .refineThenUse: MetaSelfStyle.amber
        case .avoidNextTime: MetaSelfStyle.hardwareRed
        case .observing: MetaSelfStyle.secondary
        }
    }
}

struct HomeDesignExperience: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var summary: String
    var principle: String
    var applicableCondition: String
    var pros: String
    var cons: String
    var reuseIntent: DesignReuseIntent
    var linkedRoomIDs: [String]
    var linkedAssetIDs: [String]
    var photoFilenames: [String]
}

enum LivingReviewCategory: String, Codable, CaseIterable, Identifiable {
    case keep
    case improve
    case avoid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keep: "值得保留"
        case .improve: "需要改进"
        case .avoid: "不再采用"
        }
    }

    var subtitle: String {
        switch self {
        case .keep: "未来装修仍然愿意采用的设计"
        case .improve: "有一定价值，但实际使用存在不足"
        case .avoid: "未来装修明确需要避免的设计"
        }
    }

    var symbol: String {
        switch self {
        case .keep: "checkmark.seal"
        case .improve: "slider.horizontal.3"
        case .avoid: "xmark.octagon"
        }
    }

    var tint: Color {
        switch self {
        case .keep: MetaSelfStyle.mint
        case .improve: MetaSelfStyle.amber
        case .avoid: MetaSelfStyle.hardwareRed
        }
    }
}

struct HomeLivingReview: Codable, Equatable, Identifiable {
    var id: String
    var category: LivingReviewCategory
    var title: String
    var detail: String
    var roomID: String?
    var createdAt: Date
}

// MARK: - Raw Archive Documents & Checklist

enum ArchiveDocumentKind: String, Codable, CaseIterable, Identifiable {
    case video
    case floorPlan
    case photo
    case measurement
    case contract
    case receipt
    case utilities
    case manual

    var id: String { rawValue }

    var title: String {
        switch self {
        case .video: "实拍视频"
        case .floorPlan: "户型图纸"
        case .photo: "实景照片"
        case .measurement: "测量记录"
        case .contract: "装修合同"
        case .receipt: "采购凭证"
        case .utilities: "水电管线"
        case .manual: "说明书/保修"
        }
    }

    var symbol: String {
        switch self {
        case .video: "video"
        case .floorPlan: "map"
        case .photo: "photo"
        case .measurement: "ruler"
        case .contract: "doc.text"
        case .receipt: "receipt"
        case .utilities: "bolt.horizontal"
        case .manual: "book.closed"
        }
    }
}

struct HomeArchiveDocument: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var kind: ArchiveDocumentKind
    var subtitle: String
    var note: String
    var dataState: DataVerificationState
    var roomID: String?
    var assetID: String?
    var localFilename: String?
    var fileExtension: String?
    var createdAt: Date
}

enum ChecklistPriority: String, Codable, CaseIterable, Identifiable {
    case p0
    case p1
    case p2

    var id: String { rawValue }

    var badge: String { rawValue.uppercased() }

    var title: String {
        switch self {
        case .p0: "P0 · 空间还原必需"
        case .p1: "P1 · 住宅细节完善"
        case .p2: "P2 · 长期知识补充"
        }
    }

    var tint: Color {
        switch self {
        case .p0: MetaSelfStyle.coral
        case .p1: MetaSelfStyle.amber
        case .p2: MetaSelfStyle.info
        }
    }
}

struct HomeChecklistItem: Codable, Equatable, Identifiable {
    var id: String
    var priority: ChecklistPriority
    var title: String
    var isCompleted: Bool
}

// MARK: - Color Hex Utility

extension Color {
    init(homeHex: String) {
        let cleaned = homeHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((int >> 16) & 0xFF) / 255
            g = Double((int >> 8) & 0xFF) / 255
            b = Double(int & 0xFF) / 255
        } else {
            r = 0.85; g = 0.82; b = 0.77
        }
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - Initial Warm-Minimalist 140m² Seed Dataset

extension HomeTwinArchive {
    static func initialSeed() -> HomeTwinArchive {
        let now = Date()
        return HomeTwinArchive(
            version: 1,
            updatedAt: now,
            profile: HomeProfile(
                name: "我的家",
                residenceType: "大平层住宅（初步识别）",
                residenceTypeState: .estimated,
                areaSummary: "约 140 m²",
                areaState: .estimated,
                layoutSummary: "三卧、一书房、两卫",
                layoutState: .pending,
                styleName: "现代暖调极简主义",
                styleTags: ["低饱和度", "隐藏式照明", "嵌入式设计", "圆角家具", "整体化柜体", "低视觉噪声"],
                styleDescription: "通过统一的色彩、连续的材质、隐藏式设施以及简洁的家具造型，建立安静、温暖、整体性较强的居住环境。",
                ceilingHeight: "待测量",
                ceilingHeightState: .pending,
                renovationTime: "待补充",
                totalCost: "待补充",
                coverPhotoFilename: nil
            ),
            floorPlan: HomeFloorPlanData(
                isCalibrated: false,
                calibratedImageFilename: nil,
                originalImageFilename: nil,
                calibrationNote: "当前平面与三维空间基于约 140 m² 三卧一书房两卫格局构建，具体墙体尺寸与结构差异待实测校正。"
            ),
            rooms: [
                HomeRoom(
                    id: "entryway",
                    name: "玄关",
                    symbol: "door.left.hand.open",
                    zone: .social,
                    purpose: "入户过渡、鞋包收纳与落尘区",
                    areaText: "待测量",
                    areaState: .pending,
                    dimensionsText: "待测量",
                    ceilingHeightText: "待测量",
                    structureSummary: "正对入户门，南侧衔接客厅，西侧连通餐厅与过道。",
                    layoutNotes: "通顶隐形鞋柜靠东侧墙面嵌入，中部留空做随手置物与隐藏灯带。",
                    styleName: "暖调极简",
                    primaryColors: "暖白、米白、奶咖木饰面",
                    finishes: RoomFinishes(
                        wall: "暖白乳胶漆（#E9E4DA 估算）",
                        floor: "浅米灰连纹地砖通铺",
                        ceiling: "平顶无主灯，内嵌防眩射灯",
                        lighting: "柜底及中空感应暖光灯带",
                        colorScheme: "暖白墙面 + 米白通顶柜体"
                    ),
                    designExperience: "通顶玄关柜与墙面保持同色系，弱化柜体体量感，进门视野开阔。",
                    improvementNotes: "待记录日常换鞋凳与快递拆箱动线体验。",
                    floorRect: FloorRect(x: 0.72, y: 0.66, width: 0.24, height: 0.28),
                    openings: [
                        FloorOpening(id: "ent-door", edge: .bottom, offset: 0.35, span: 0.32, isWindow: false),
                        FloorOpening(id: "ent-pass", edge: .left, offset: 0.22, span: 0.50, isWindow: false)
                    ],
                    photoFilenames: []
                ),
                HomeRoom(
                    id: "living",
                    name: "客厅",
                    symbol: "sofa",
                    zone: .social,
                    purpose: "日常起居、观影与家庭交流",
                    areaText: "待测量",
                    areaState: .pending,
                    dimensionsText: "待测量",
                    ceilingHeightText: "待测量",
                    structureSummary: "南向大面积落地采光窗，与餐厅呈一体化横厅连通。",
                    layoutNotes: "低饱和度圆润弧形沙发居中围合，电视墙采用整面收纳柜隐形整合。",
                    styleName: "暖调极简",
                    primaryColors: "暖白、浅米灰、奶咖",
                    finishes: RoomFinishes(
                        wall: "暖白哑光漆 + 局部奶咖木饰面",
                        floor: "浅米灰大规格地砖连续铺装",
                        ceiling: "双层隐形反光灯槽 + 线型风口",
                        lighting: "3000K-3500K 隐藏式灯带配重点射灯",
                        colorScheme: "暖白底色 + 奶咖木质过渡"
                    ),
                    designExperience: "客餐厅地面连续铺装且无过门石，配合隐藏灯槽让公共空间连成整体。",
                    improvementNotes: "待补充窗帘盒深度与观影反光复盘。",
                    floorRect: FloorRect(x: 0.34, y: 0.56, width: 0.38, height: 0.38),
                    openings: [
                        FloorOpening(id: "liv-win", edge: .bottom, offset: 0.12, span: 0.76, isWindow: true),
                        FloorOpening(id: "liv-top", edge: .top, offset: 0.15, span: 0.70, isWindow: false)
                    ],
                    photoFilenames: []
                ),
                HomeRoom(
                    id: "dining",
                    name: "餐厅",
                    symbol: "fork.knife",
                    zone: .social,
                    purpose: "日常用餐与简餐水吧",
                    areaText: "实际面积待测量",
                    areaState: .pending,
                    dimensionsText: "待测量",
                    ceilingHeightText: "待测量",
                    structureSummary: "衔接客厅与厨房，北侧连通厨房移门，西侧通往卧室过道。",
                    layoutNotes: "圆角长餐桌居中摆放，靠墙设置嵌入式通顶餐边柜，留足四周通行空间。",
                    styleName: "暖调极简",
                    primaryColors: "暖白、浅木色",
                    finishes: RoomFinishes(
                        wall: "暖白乳胶漆",
                        floor: "浅米灰地砖通铺（与客厅连续）",
                        ceiling: "无主灯嵌入式线性光源",
                        lighting: "餐桌上方柔和吊灯/线型灯 + 餐边柜操作灯带",
                        colorScheme: "暖白、米白柜体、浅木色点缀"
                    ),
                    designExperience: "柜体与墙面保持统一的色彩关系，减少独立家具带来的视觉割裂。",
                    improvementNotes: "待补充餐边柜插座数量与小家电散热体验。",
                    floorRect: FloorRect(x: 0.34, y: 0.24, width: 0.34, height: 0.32),
                    openings: [
                        FloorOpening(id: "din-kit", edge: .top, offset: 0.25, span: 0.45, isWindow: false)
                    ],
                    photoFilenames: []
                ),
                HomeRoom(
                    id: "kitchen",
                    name: "厨房",
                    symbol: "flame",
                    zone: .utility,
                    purpose: "日常烹饪、备餐与嵌入式厨电收纳",
                    areaText: "待测量",
                    areaState: .pending,
                    dimensionsText: "待测量",
                    ceilingHeightText: "待测量",
                    structureSummary: "紧邻餐厅北侧，配备炭黑窄框玻璃门与北向采光窗。",
                    layoutNotes: "U 型/L 型操作台面，冰箱、洗碗机与蒸烤箱尽量采用嵌入式平齐设计。",
                    styleName: "暖调极简",
                    primaryColors: "米白、浅米灰、炭黑点缀",
                    finishes: RoomFinishes(
                        wall: "浅米灰哑光大板墙砖",
                        floor: "防滑浅米灰地砖",
                        ceiling: "防水石膏板平顶 + 防眩筒灯",
                        lighting: "吊柜底手扫照明 + 顶面均匀基础光",
                        colorScheme: "米白肤感柜门 + 炭黑电器点缀"
                    ),
                    designExperience: "厨电与定制柜体齐平嵌入，减少视觉零碎感并降低积灰死角。",
                    improvementNotes: "待记录油烟机噪音与台面抗污实测体验。",
                    floorRect: FloorRect(x: 0.34, y: 0.04, width: 0.34, height: 0.20),
                    openings: [
                        FloorOpening(id: "kit-win", edge: .top, offset: 0.20, span: 0.60, isWindow: true)
                    ],
                    photoFilenames: []
                ),
                HomeRoom(
                    id: "study",
                    name: "书房",
                    symbol: "desktopcomputer",
                    zone: .privateSpace,
                    purpose: "专注办公、阅读与资料收纳",
                    areaText: "待测量",
                    areaState: .pending,
                    dimensionsText: "待测量",
                    ceilingHeightText: "待测量",
                    structureSummary: "位于东北部安静区，北向采光，门朝向餐客厅过道。",
                    layoutNotes: "长条悬浮书桌配合整面墙柜一体化书架，预留走线槽减少桌面线缆杂乱。",
                    styleName: "暖调极简",
                    primaryColors: "暖白、奶咖木饰面、炭黑设备",
                    finishes: RoomFinishes(
                        wall: "暖白漆 + 局部奶咖木格栅/护墙",
                        floor: "浅木纹地板/浅米灰瓷砖",
                        ceiling: "极简平顶 + 隐藏空调风口",
                        lighting: "桌面无频闪工作灯 + 书柜层板灯带",
                        colorScheme: "暖白 + 奶咖木色 + 炭黑设备"
                    ),
                    designExperience: "将桌面走线与电源藏进柜体和桌下，维持低视觉噪声的工作环境。",
                    improvementNotes: "待补充长时间办公的隔音与采光眩光反馈。",
                    floorRect: FloorRect(x: 0.68, y: 0.04, width: 0.28, height: 0.28),
                    openings: [
                        FloorOpening(id: "stu-win", edge: .top, offset: 0.20, span: 0.56, isWindow: true),
                        FloorOpening(id: "stu-door", edge: .left, offset: 0.64, span: 0.28, isWindow: false)
                    ],
                    photoFilenames: []
                ),
                HomeRoom(
                    id: "masterBedroom",
                    name: "主卧",
                    symbol: "bed.double",
                    zone: .privateSpace,
                    purpose: "主休寝空间与独立衣帽收纳",
                    areaText: "待测量",
                    areaState: .pending,
                    dimensionsText: "待测量",
                    ceilingHeightText: "待测量",
                    structureSummary: "南向采光主套房，北侧直接连通主卫，东侧连接客厅过道。",
                    layoutNotes: "床头背景以暖白与奶咖半墙收口，通顶一门到顶衣柜隐藏拉手。",
                    styleName: "暖调极简",
                    primaryColors: "暖白、米白、奶咖",
                    finishes: RoomFinishes(
                        wall: "暖白艺术漆 + 奶咖床头护墙",
                        floor: "温润浅木色地板",
                        ceiling: "局部边吊藏空调与窗帘盒，床头设反光灯槽",
                        lighting: "2700K 助眠间接光 + 独立阅读壁灯",
                        colorScheme: "低饱和暖调，避免刺眼直射光源"
                    ),
                    designExperience: "卧室取消正对床面的直射射灯，仅以间接灯槽与床头柔光照明，夜晚非常放松。",
                    improvementNotes: "待补充衣柜内部挂衣区与叠放区比例复盘。",
                    floorRect: FloorRect(x: 0.04, y: 0.56, width: 0.30, height: 0.38),
                    openings: [
                        FloorOpening(id: "mb-win", edge: .bottom, offset: 0.16, span: 0.68, isWindow: true),
                        FloorOpening(id: "mb-door", edge: .right, offset: 0.14, span: 0.22, isWindow: false)
                    ],
                    photoFilenames: []
                ),
                HomeRoom(
                    id: "mainBath",
                    name: "主卫",
                    symbol: "shower",
                    zone: .utility,
                    purpose: "主卧专属洗漱与淋浴空间",
                    areaText: "待测量",
                    areaState: .pending,
                    dimensionsText: "待测量",
                    ceilingHeightText: "待测量",
                    structureSummary: "紧邻主卧北侧，干湿分离布局。",
                    layoutNotes: "悬挂式浴室柜便于地面清洁，淋浴区采用极简炭黑五金与长条隐形地漏。",
                    styleName: "暖调极简",
                    primaryColors: "浅米灰、炭黑五金",
                    finishes: RoomFinishes(
                        wall: "墙地同色浅米灰微水泥感瓷砖",
                        floor: "防滑浅米灰瓷砖",
                        ceiling: "防水石膏板 + 线性暖风机",
                        lighting: "镜柜上下隐藏洗墙灯带",
                        colorScheme: "浅米灰通铺 + 炭黑五金"
                    ),
                    designExperience: "墙地通色减少接缝切割感，小空间视觉更整洁。",
                    improvementNotes: "待记录镜柜防雾与淋浴区坡度排水表现。",
                    floorRect: FloorRect(x: 0.04, y: 0.34, width: 0.18, height: 0.22),
                    openings: [
                        FloorOpening(id: "mbath-door", edge: .bottom, offset: 0.35, span: 0.34, isWindow: false)
                    ],
                    photoFilenames: []
                ),
                HomeRoom(
                    id: "secondBedroom",
                    name: "次卧",
                    symbol: "bed.double.fill",
                    zone: .privateSpace,
                    purpose: "家人或长住卧室",
                    areaText: "待测量",
                    areaState: .pending,
                    dimensionsText: "待测量",
                    ceilingHeightText: "待测量",
                    structureSummary: "位于西北角，北向窗采光，紧邻客卫。",
                    layoutNotes: "通顶衣柜与床体留出合理通道，保留简洁无压迫感的立面。",
                    styleName: "暖调极简",
                    primaryColors: "暖白、米白",
                    finishes: RoomFinishes(
                        wall: "暖白乳胶漆",
                        floor: "温润浅木地板",
                        ceiling: "极简边吊 + 隐藏空调出风口",
                        lighting: "均匀柔和基础照明",
                        colorScheme: "暖白与米白为主"
                    ),
                    designExperience: "保持和主卧一致的门板与地板语言，全屋风格连贯。",
                    improvementNotes: "待拍摄影像并补充实际净尺寸。",
                    floorRect: FloorRect(x: 0.04, y: 0.04, width: 0.30, height: 0.30),
                    openings: [
                        FloorOpening(id: "sb-win", edge: .top, offset: 0.20, span: 0.60, isWindow: true),
                        FloorOpening(id: "sb-door", edge: .right, offset: 0.65, span: 0.24, isWindow: false)
                    ],
                    photoFilenames: []
                ),
                HomeRoom(
                    id: "thirdBedroom",
                    name: "客卧 / 多功能房",
                    symbol: "moon.stars",
                    zone: .privateSpace,
                    purpose: "访客居住或弹性功能空间",
                    areaText: "待测量",
                    areaState: .pending,
                    dimensionsText: "待测量",
                    ceilingHeightText: "待测量",
                    structureSummary: "位于东侧中段，衔接玄关与书房。",
                    layoutNotes: "保留灵活活动家具布局，方便根据人生阶段调整用途。",
                    styleName: "暖调极简",
                    primaryColors: "暖白、浅木色",
                    finishes: RoomFinishes(
                        wall: "暖白乳胶漆",
                        floor: "浅木色地板",
                        ceiling: "极简平顶",
                        lighting: "柔光主照明 + 床头灯",
                        colorScheme: "暖白与浅木"
                    ),
                    designExperience: "尽量不做不可逆的固定榻榻米，保留未来调整的自由度。",
                    improvementNotes: "待补充影像与具体家具配置。",
                    floorRect: FloorRect(x: 0.68, y: 0.32, width: 0.28, height: 0.34),
                    openings: [
                        FloorOpening(id: "tb-win", edge: .right, offset: 0.22, span: 0.50, isWindow: true),
                        FloorOpening(id: "tb-door", edge: .left, offset: 0.24, span: 0.24, isWindow: false)
                    ],
                    photoFilenames: []
                ),
                HomeRoom(
                    id: "guestBath",
                    name: "客卫",
                    symbol: "drop",
                    zone: .utility,
                    purpose: "公共区域洗漱与家政洗衣区",
                    areaText: "待测量",
                    areaState: .pending,
                    dimensionsText: "待测量",
                    ceilingHeightText: "待测量",
                    structureSummary: "位于次卧与客厅之间，方便公共区及次卧使用。",
                    layoutNotes: "干湿分离，洗烘叠放预留检修与排水空间。",
                    styleName: "暖调极简",
                    primaryColors: "浅米灰、米白、炭黑",
                    finishes: RoomFinishes(
                        wall: "浅米灰哑光墙砖",
                        floor: "防滑浅米灰地砖",
                        ceiling: "防水石膏板平顶",
                        lighting: "镜前柔光 + 顶面防眩筒灯",
                        colorScheme: "浅米灰 + 炭黑五金"
                    ),
                    designExperience: "干区外置或紧凑收纳可显著提升日常使用效率。",
                    improvementNotes: "待实测洗烘位置净深与开门半径。",
                    floorRect: FloorRect(x: 0.22, y: 0.34, width: 0.12, height: 0.22),
                    openings: [
                        FloorOpening(id: "gbath-door", edge: .right, offset: 0.32, span: 0.34, isWindow: false)
                    ],
                    photoFilenames: []
                )
            ],
            assets: [
                HomeAsset(
                    id: "asset-dining-table",
                    name: "餐桌",
                    category: .furniture,
                    roomID: "dining",
                    dataState: .pending,
                    brand: "待补充",
                    model: "待补充",
                    dimensions: "待测量（估算约 180 × 90 × 75 cm）",
                    price: "待补充",
                    material: "待确认（哑光岩板 / 浅木）",
                    color: "暖白 / 浅木色（待确认）",
                    purchaseChannel: "待补充",
                    experience: "圆角造型对日常通行非常友好，不易磕碰，视觉上也柔化了餐厅直线柜体。",
                    relocationReuse: "若未来新房餐厅净宽 ≥ 2.8m，非常值得保留搬迁。",
                    reuseVerdict: .keep,
                    placement: AssetPlacement(
                        x: 0.50, y: 0.40, width: 0.14, depth: 0.08,
                        heightMeters: 0.75, elevationMeters: 0, rotationDegrees: 0,
                        meshKind: .diningTable, hexColor: "#D9D1C5"
                    ),
                    linkedDesignIDs: ["design-rounded-furniture"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-dining-chairs",
                    name: "餐椅（一组）",
                    category: .furniture,
                    roomID: "dining",
                    dataState: .pending,
                    brand: "待补充",
                    model: "待补充",
                    dimensions: "待测量",
                    price: "待补充",
                    material: "浅木 / 暖调软包（待确认）",
                    color: "米白 / 奶咖",
                    purchaseChannel: "待补充",
                    experience: "记录久坐腰背支撑感、耐污性及推入桌底的顺滑度。",
                    relocationReuse: "活动家具搬迁成本低，适合随餐桌成套复用。",
                    reuseVerdict: .keep,
                    placement: AssetPlacement(
                        x: 0.50, y: 0.32, width: 0.11, depth: 0.035,
                        heightMeters: 0.80, elevationMeters: 0, rotationDegrees: 0,
                        meshKind: .diningChair, hexColor: "#A98770"
                    ),
                    linkedDesignIDs: ["design-rounded-furniture"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-sideboard",
                    name: "嵌入式餐边柜",
                    category: .fixture,
                    roomID: "dining",
                    dataState: .estimated,
                    brand: "全屋定制（待补充）",
                    model: "待补充",
                    dimensions: "待测量",
                    price: "待补充",
                    material: "米白肤感板材（待确认）",
                    color: "米白 #D9D1C5（估算）",
                    purchaseChannel: "待补充",
                    experience: "与墙面齐平同色，视觉存在感极低；中空操作台方便放置饮水机与咖啡器具。",
                    relocationReuse: "固定定制柜无法搬迁，但配色比例与中空高度参数可复用到下一套房。",
                    reuseVerdict: .leaveBehind,
                    placement: AssetPlacement(
                        x: 0.65, y: 0.40, width: 0.045, depth: 0.22,
                        heightMeters: 2.65, elevationMeters: 0, rotationDegrees: 0,
                        meshKind: .cabinet, hexColor: "#D9D1C5"
                    ),
                    linkedDesignIDs: ["design-wall-cabinet", "design-hidden-lighting"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-dining-light",
                    name: "餐厅隐形照明设施",
                    category: .fixture,
                    roomID: "dining",
                    dataState: .estimated,
                    brand: "待补充",
                    model: "待补充",
                    dimensions: "待测量",
                    price: "待补充",
                    material: "铝型材灯槽 + 高显色灯带",
                    color: "暖白光（3000K-3500K 估算）",
                    purchaseChannel: "待补充",
                    experience: "高显色暖光让食物更有食欲，且不抢占空间视觉焦点。",
                    relocationReuse: "记录色温、显指 Ra 与瓦数参数，未来装修可直接照抄。",
                    reuseVerdict: .leaveBehind,
                    placement: nil,
                    linkedDesignIDs: ["design-hidden-lighting"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-living-sofa",
                    name: "客厅主沙发",
                    category: .furniture,
                    roomID: "living",
                    dataState: .pending,
                    brand: "待补充",
                    model: "待补充",
                    dimensions: "待测量（估算约 320 × 105 × 78 cm）",
                    price: "待补充",
                    material: "低饱和度科技布 / 磨砂布艺（待确认）",
                    color: "暖白 / 米灰",
                    purchaseChannel: "待补充",
                    experience: "圆润饱满轮廓平衡了大面积直线墙面，坐深与回弹待补充长期体验。",
                    relocationReuse: "需核对未来新房客厅开间与电梯门尺寸，判断是否搬迁。",
                    reuseVerdict: .conditional,
                    placement: AssetPlacement(
                        x: 0.53, y: 0.72, width: 0.24, depth: 0.09,
                        heightMeters: 0.78, elevationMeters: 0, rotationDegrees: 0,
                        meshKind: .sofa, hexColor: "#E9E4DA"
                    ),
                    linkedDesignIDs: ["design-rounded-furniture"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-coffee-table",
                    name: "圆角茶几",
                    category: .furniture,
                    roomID: "living",
                    dataState: .pending,
                    brand: "待补充",
                    model: "待补充",
                    dimensions: "待测量",
                    price: "待补充",
                    material: "浅木 / 哑光漆面（待确认）",
                    color: "奶咖 / 米白",
                    purchaseChannel: "待补充",
                    experience: "体量轻盈、无尖角，留出充裕的客厅中心活动区。",
                    relocationReuse: "尺寸适中，搬家适配度高。",
                    reuseVerdict: .keep,
                    placement: AssetPlacement(
                        x: 0.53, y: 0.83, width: 0.11, depth: 0.055,
                        heightMeters: 0.36, elevationMeters: 0, rotationDegrees: 0,
                        meshKind: .coffeeTable, hexColor: "#A98770"
                    ),
                    linkedDesignIDs: ["design-rounded-furniture"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-tv-cabinet",
                    name: "客厅一体化电视柜",
                    category: .fixture,
                    roomID: "living",
                    dataState: .estimated,
                    brand: "全屋定制（待补充）",
                    model: "待补充",
                    dimensions: "待测量",
                    price: "待补充",
                    material: "米白板材 + 奶咖木饰面",
                    color: "米白 / 奶咖",
                    purchaseChannel: "待补充",
                    experience: "将机顶盒、路由器与电源线全部藏入柜内，立面干净整洁。",
                    relocationReuse: "随房固定设施，重点沉淀散热孔与检修门设计经验。",
                    reuseVerdict: .leaveBehind,
                    placement: AssetPlacement(
                        x: 0.53, y: 0.915, width: 0.28, depth: 0.04,
                        heightMeters: 0.48, elevationMeters: 0, rotationDegrees: 0,
                        meshKind: .tvConsole, hexColor: "#D9D1C5"
                    ),
                    linkedDesignIDs: ["design-wall-cabinet", "design-invisible-devices"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-master-bed",
                    name: "主卧双人床",
                    category: .furniture,
                    roomID: "masterBedroom",
                    dataState: .pending,
                    brand: "待补充",
                    model: "待补充",
                    dimensions: "待测量（估算约 215 × 195 × 95 cm）",
                    price: "待补充",
                    material: "软包 / 实木框架（待确认）",
                    color: "米白 / 暖灰",
                    purchaseChannel: "待补充",
                    experience: "记录床垫支撑度、床架静音表现以及扫地机能否进入床底。",
                    relocationReuse: "优质床垫与静音床架适合随换房带走。",
                    reuseVerdict: .keep,
                    placement: AssetPlacement(
                        x: 0.17, y: 0.76, width: 0.16, depth: 0.18,
                        heightMeters: 0.55, elevationMeters: 0, rotationDegrees: 0,
                        meshKind: .bed, hexColor: "#E9E4DA"
                    ),
                    linkedDesignIDs: ["design-rounded-furniture"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-master-wardrobe",
                    name: "主卧通顶衣柜",
                    category: .fixture,
                    roomID: "masterBedroom",
                    dataState: .estimated,
                    brand: "全屋定制（待补充）",
                    model: "待补充",
                    dimensions: "待测量",
                    price: "待补充",
                    material: "米白哑光门板（待确认）",
                    color: "米白 #D9D1C5（估算）",
                    purchaseChannel: "待补充",
                    experience: "一门到顶无外露拉手，保持墙柜一体化观感。",
                    relocationReuse: "随房固定设施，记录最顺手的内部挂衣高度与抽屉分布。",
                    reuseVerdict: .leaveBehind,
                    placement: AssetPlacement(
                        x: 0.065, y: 0.74, width: 0.045, depth: 0.28,
                        heightMeters: 2.65, elevationMeters: 0, rotationDegrees: 0,
                        meshKind: .wardrobe, hexColor: "#D9D1C5"
                    ),
                    linkedDesignIDs: ["design-wall-cabinet"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-study-desk",
                    name: "书房工作桌",
                    category: .furniture,
                    roomID: "study",
                    dataState: .pending,
                    brand: "待补充",
                    model: "待补充",
                    dimensions: "待测量（估算约 180 × 75 × 75 cm）",
                    price: "待补充",
                    material: "奶咖木饰面 / 实木（待确认）",
                    color: "奶咖 #A98770",
                    purchaseChannel: "待补充",
                    experience: "桌面纵深充足，预留走线管理槽，日常视觉干净专注。",
                    relocationReuse: "若为独立成品桌则非常适合搬迁复用。",
                    reuseVerdict: .keep,
                    placement: AssetPlacement(
                        x: 0.82, y: 0.12, width: 0.18, depth: 0.065,
                        heightMeters: 0.75, elevationMeters: 0, rotationDegrees: 0,
                        meshKind: .desk, hexColor: "#A98770"
                    ),
                    linkedDesignIDs: ["design-invisible-devices"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-kitchen-fridge",
                    name: "嵌入式冰箱",
                    category: .appliance,
                    roomID: "kitchen",
                    dataState: .pending,
                    brand: "待补充",
                    model: "待补充",
                    dimensions: "待测量（需记净深与散热间隙）",
                    price: "待补充",
                    material: "金属 / 哑光面板",
                    color: "炭黑 / 暖白（待确认）",
                    purchaseChannel: "待补充",
                    experience: "零嵌平齐设计提升厨房整体感，待补充容量与静音体验。",
                    relocationReuse: "嵌入式尺寸依赖橱柜预留，换房需先核对预留洞口。",
                    reuseVerdict: .conditional,
                    placement: AssetPlacement(
                        x: 0.62, y: 0.11, width: 0.065, depth: 0.065,
                        heightMeters: 1.92, elevationMeters: 0, rotationDegrees: 0,
                        meshKind: .fridge, hexColor: "#292929"
                    ),
                    linkedDesignIDs: ["design-invisible-devices"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-washer-dryer",
                    name: "洗烘套装",
                    category: .appliance,
                    roomID: "guestBath",
                    dataState: .pending,
                    brand: "待补充",
                    model: "待补充",
                    dimensions: "待测量",
                    price: "待补充",
                    material: "金属机身",
                    color: "炭黑 #292929",
                    purchaseChannel: "待补充",
                    experience: "记录烘干除皱效果、毛屑过滤清理便利度与夜间噪音。",
                    relocationReuse: "标准 600mm 宽度通用性强，值得带走或按同型号复购。",
                    reuseVerdict: .keep,
                    placement: AssetPlacement(
                        x: 0.26, y: 0.41, width: 0.055, depth: 0.055,
                        heightMeters: 1.70, elevationMeters: 0, rotationDegrees: 0,
                        meshKind: .washer, hexColor: "#292929"
                    ),
                    linkedDesignIDs: ["design-invisible-devices"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-floor-tile",
                    name: "客餐厅浅米灰通铺地砖",
                    category: .material,
                    roomID: "living",
                    dataState: .estimated,
                    brand: "待补充",
                    model: "待补充（需记录批次与色号）",
                    dimensions: "待确认（如 750×1500 / 900×1800 mm）",
                    price: "待补充",
                    material: "哑光微水泥质感通体砖",
                    color: "浅米灰 #C3B7A6（视觉估算）",
                    purchaseChannel: "待补充",
                    experience: "大规格通铺减少砖缝，脚感温润且耐脏，日常扫拖轻松。",
                    relocationReuse: "记录真实品牌、规格与美缝色号，作为下一套房选材基准。",
                    reuseVerdict: .leaveBehind,
                    placement: nil,
                    linkedDesignIDs: ["design-continuous-floor"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-wall-paint",
                    name: "全屋暖白墙漆",
                    category: .material,
                    roomID: "living",
                    dataState: .estimated,
                    brand: "待补充",
                    model: "色号待实测核对",
                    dimensions: "全屋公共区与卧室墙面",
                    price: "待补充",
                    material: "哑光环保乳胶漆",
                    color: "暖白 #E9E4DA（视觉估算）",
                    purchaseChannel: "待补充",
                    experience: "在不同时间自然光与暖光下均显柔和，不发青也不发黄腻。",
                    relocationReuse: "补漆维修与未来新房刷墙最核心的参数，建议尽快确认真实色号。",
                    reuseVerdict: .leaveBehind,
                    placement: nil,
                    linkedDesignIDs: ["design-wall-cabinet"],
                    photoFilenames: []
                ),
                HomeAsset(
                    id: "asset-central-ac",
                    name: "隐藏式中央空调与线型风口",
                    category: .fixture,
                    roomID: "living",
                    dataState: .pending,
                    brand: "待补充",
                    model: "待补充",
                    dimensions: "待补充（风口长度与检修口位置）",
                    price: "待补充",
                    material: "加长隐形铝合金属风口",
                    color: "炭黑内槽 / 暖白边框",
                    purchaseChannel: "待补充",
                    experience: "融入吊顶边吊与灯槽，视觉完全隐形；需确认检修口预留是否方便维保。",
                    relocationReuse: "沉淀出风方向避开直吹床头与沙发的排布经验。",
                    reuseVerdict: .leaveBehind,
                    placement: nil,
                    linkedDesignIDs: ["design-invisible-devices"],
                    photoFilenames: []
                )
            ],
            colorPalette: [
                HomeColorSwatch(
                    id: "color-warm-white",
                    name: "暖白",
                    areaRole: "墙面",
                    hex: "#E9E4DA",
                    proportionPercent: 45,
                    pairingNote: "作为全屋空间基底，弱化建筑体块边界，提升自然光漫反射柔和度。",
                    dataState: .estimated
                ),
                HomeColorSwatch(
                    id: "color-beige-white",
                    name: "米白",
                    areaRole: "柜体",
                    hex: "#D9D1C5",
                    proportionPercent: 25,
                    pairingNote: "与暖白墙面形成极轻的明度过渡，实现墙柜一体化的安静立面。",
                    dataState: .estimated
                ),
                HomeColorSwatch(
                    id: "color-light-taupe",
                    name: "浅米灰",
                    areaRole: "地面",
                    hex: "#C3B7A6",
                    proportionPercent: 18,
                    pairingNote: "略深于墙柜的地面锚点色，大面积连续铺装既稳重又耐脏。",
                    dataState: .estimated
                ),
                HomeColorSwatch(
                    id: "color-milk-coffee",
                    name: "奶咖",
                    areaRole: "木饰面",
                    hex: "#A98770",
                    proportionPercent: 8,
                    pairingNote: "在玄关、书房、护墙与家具局部引入温暖木质肌理，避免空间苍白。",
                    dataState: .estimated
                ),
                HomeColorSwatch(
                    id: "color-charcoal",
                    name: "炭黑",
                    areaRole: "门及设备点缀",
                    hex: "#292929",
                    proportionPercent: 4,
                    pairingNote: "克制用于极窄门框、风口、厨电与五金线条，为暖调空间建立清晰骨架。",
                    dataState: .estimated
                )
            ],
            designPrinciples: [
                HomeDesignExperience(
                    id: "design-wall-cabinet",
                    title: "墙柜一体化",
                    summary: "柜体与墙面保持统一的颜色及立面关系，降低家具的存在感。",
                    principle: "通过通顶无明拉手柜体与相近色漆面齐平衔接，消除零碎储物柜带来的压迫感与视觉割裂。",
                    applicableCondition: "玄关、客厅、卧室、书房等需要大面积收纳且希望显大的空间。",
                    pros: "收纳容量大、立面极简安静、顶部无积灰死角。",
                    cons: "对墙面垂直度与收口精度要求高，定制周期与成本相对更高。",
                    reuseIntent: .keepUsing,
                    linkedRoomIDs: ["entryway", "living", "dining", "masterBedroom"],
                    linkedAssetIDs: ["asset-sideboard", "asset-tv-cabinet", "asset-master-wardrobe"],
                    photoFilenames: []
                ),
                HomeDesignExperience(
                    id: "design-hidden-lighting",
                    title: "隐藏式照明",
                    summary: "弱化灯具本身的装饰性，通过间接光线建立空间氛围。",
                    principle: "见光不见灯，利用吊顶反光灯槽、柜体层板与防眩深杯射灯塑造柔和层次。",
                    applicableCondition: "公共空间、卧室及需要放松光环境的日常动线区域。",
                    pros: "不刺眼、空间显得更高更通透、夜晚氛围温暖治愈。",
                    cons: "需要提前预留变压器检修位，灯带坏损时更换比明装吸顶灯复杂。",
                    reuseIntent: .keepUsing,
                    linkedRoomIDs: ["living", "dining", "masterBedroom"],
                    linkedAssetIDs: ["asset-dining-light", "asset-sideboard"],
                    photoFilenames: []
                ),
                HomeDesignExperience(
                    id: "design-continuous-floor",
                    title: "连续地面铺装",
                    summary: "减少空间之间不必要的地面材质切换，强化视觉连续性。",
                    principle: "在客餐厅与过道采用同色大规格地砖通铺，取消多余过门石与波导线。",
                    applicableCondition: "客餐厅及相邻公共区域、面积 100 m² 以上的通透大平层。",
                    pros: "显著放大空间视觉面积，扫拖机器人通行顺畅无门槛阻隔。",
                    cons: "大板铺贴损耗率略高，对地面找平与预排版要求严格。",
                    reuseIntent: .keepUsing,
                    linkedRoomIDs: ["entryway", "living", "dining"],
                    linkedAssetIDs: ["asset-floor-tile"],
                    photoFilenames: []
                ),
                HomeDesignExperience(
                    id: "design-rounded-furniture",
                    title: "圆润家具造型",
                    summary: "通过圆角和柔和轮廓，平衡大面积建筑直线带来的生硬感。",
                    principle: "建筑硬装以干净直线定型，活动软装引入弧线与圆角，兼顾安全与亲和力。",
                    applicableCondition: "餐桌、沙发、茶几、边几等高频绕行与接触的活动家具。",
                    pros: "大幅降低日常磕碰风险，视觉氛围松弛温和。",
                    cons: "异形/弧形家具在贴墙摆放时空间利用率略低于纯直角款。",
                    reuseIntent: .keepUsing,
                    linkedRoomIDs: ["living", "dining", "masterBedroom"],
                    linkedAssetIDs: ["asset-dining-table", "asset-dining-chairs", "asset-living-sofa", "asset-coffee-table", "asset-master-bed"],
                    photoFilenames: []
                ),
                HomeDesignExperience(
                    id: "design-invisible-devices",
                    title: "设备隐形化",
                    summary: "将空调、照明及部分电器融入建筑空间，减少设备对整体视觉的干扰。",
                    principle: "通过嵌入式厨电、隐藏风口、弱电箱与线缆内藏，让功能服务于生活而不破坏画面。",
                    applicableCondition: "吊顶、厨房、书房桌面、电视墙及定制柜体。",
                    pros: "极低视觉噪声，界面整洁耐看，减少外露线缆落灰。",
                    cons: "必须提前确认散热空间、检修口尺寸和未来换代兼容性。",
                    reuseIntent: .refineThenUse,
                    linkedRoomIDs: ["living", "kitchen", "study", "guestBath"],
                    linkedAssetIDs: ["asset-tv-cabinet", "asset-kitchen-fridge", "asset-washer-dryer", "asset-central-ac", "asset-study-desk"],
                    photoFilenames: []
                )
            ],
            livingReviews: [
                HomeLivingReview(
                    id: "review-keep-1",
                    category: .keep,
                    title: "低饱和暖调墙柜同色体系",
                    detail: "长期居住耐看且不焦虑，早晚不同光线环境下都很舒服，未来换房会继续沿用这套色板。",
                    roomID: "living",
                    createdAt: now
                ),
                HomeLivingReview(
                    id: "review-improve-1",
                    category: .improve,
                    title: "隐藏设备与灯带变压器的检修便利性",
                    detail: "视觉隐形很加分，但下一次装修会更早把所有驱动电源、弱电与阀门检修口标注在档案图纸上。",
                    roomID: "dining",
                    createdAt: now
                ),
                HomeLivingReview(
                    id: "review-avoid-1",
                    category: .avoid,
                    title: "未实测家具尺寸前盲目定插座与灯位",
                    detail: "真实家具尺寸决定了插座是否被遮挡、吊灯是否居中，未来必须先落位家具平面再水电交底。",
                    roomID: nil,
                    createdAt: now
                )
            ],
            documents: [
                HomeArchiveDocument(
                    id: "doc-video-01",
                    title: "住宅实拍视频 01",
                    kind: .video,
                    subtitle: "原始视频 · 约 19 秒",
                    note: "用于对照客餐厅空间比例、光照及硬装材质。点击可导入本机真实视频文件离线播放。",
                    dataState: .pending,
                    roomID: "living",
                    assetID: nil,
                    localFilename: nil,
                    fileExtension: "mov",
                    createdAt: now
                ),
                HomeArchiveDocument(
                    id: "doc-video-02",
                    title: "住宅实拍视频 02",
                    kind: .video,
                    subtitle: "原始视频 · 约 26 秒",
                    note: "用于核对过道、卧室及柜体立面细节。点击可导入本机真实视频文件离线播放。",
                    dataState: .pending,
                    roomID: "dining",
                    assetID: nil,
                    localFilename: nil,
                    fileExtension: "mov",
                    createdAt: now
                ),
                HomeArchiveDocument(
                    id: "doc-floorplan-raw",
                    title: "原始建筑户型图",
                    kind: .floorPlan,
                    subtitle: "存在结构差异 · 待校正",
                    note: "保留开发商或原始建筑户型图纸，与实测校正版对照留档。点击可导入原始户型图图片或 PDF。",
                    dataState: .pending,
                    roomID: nil,
                    assetID: nil,
                    localFilename: nil,
                    fileExtension: "png",
                    createdAt: now
                )
            ],
            checklist: [
                HomeChecklistItem(id: "chk-room-dims", priority: .p0, title: "各房间实际长宽", isCompleted: false),
                HomeChecklistItem(id: "chk-ceiling", priority: .p0, title: "住宅实际层高", isCompleted: false),
                HomeChecklistItem(id: "chk-openings", priority: .p0, title: "门窗尺寸及位置", isCompleted: false),
                HomeChecklistItem(id: "chk-structure-diff", priority: .p0, title: "户型图与实际结构差异", isCompleted: false),
                HomeChecklistItem(id: "chk-furniture-dims", priority: .p1, title: "家具实际尺寸", isCompleted: false),
                HomeChecklistItem(id: "chk-missing-media", priority: .p1, title: "未拍摄房间的影像", isCompleted: false),
                HomeChecklistItem(id: "chk-material-codes", priority: .p2, title: "装修材料及实际色号", isCompleted: false),
                HomeChecklistItem(id: "chk-brands-prices", priority: .p2, title: "家具家电品牌、型号及价格", isCompleted: false),
                HomeChecklistItem(id: "chk-utilities-map", priority: .p2, title: "隐蔽水电及管线资料", isCompleted: false)
            ]
        )
    }
}
