import Foundation

enum OutfitSeasonGroup: String, CaseIterable {
    case transitional, summer, winter

    init(season: OutfitSeason) {
        switch season {
        case .spring, .autumn: self = .transitional
        case .summer: self = .summer
        case .winter: self = .winter
        }
    }

    var title: String {
        switch self {
        case .transitional: "春秋"
        case .summer: "夏"
        case .winter: "冬"
        }
    }
}

enum OutfitSeason: String {
    case spring, summer, autumn, winter

    static var current: Self {
        switch Calendar(identifier: .gregorian).component(.month, from: .now) {
        case 3...5: .spring
        case 6...8: .summer
        case 9...11: .autumn
        default: .winter
        }
    }

    var imageName: String { "Outfit" + rawValue.capitalized }
    var piecesImageName: String { "OutfitPieces" + rawValue.capitalized }

    var look: OutfitLook {
        switch self {
        case .spring:
            OutfitLook(
                title: "轻量叠穿",
                summary: "薄外套敞开穿，让白色内搭提亮整套。",
                palette: [
                    ("橄榄绿", 0x767A5C), ("深靛蓝", 0x303C4A), ("米白", 0xEBE4D5)
                ],
                top: ("橄榄绿工装夹克", "薄棉夹克配白色圆领 T 恤。早晚凉时加一件薄针织。"),
                trousers: ("深靛直筒牛仔裤", "选无破洞深色款，裤脚轻碰鞋面，避免堆褶。"),
                shoes: ("米白帆布鞋", "低帮款露出脚踝线条。雨天可换米白皮面运动鞋。"),
                hat: ("米色棒球帽", "选无大标、帽型偏低的款式。"),
                accessory: ("深棕细皮带", "配一只表盘干净的腕表即可。"),
                adjustment: "想稍正式一点，把白 T 恤换成白色牛津纺衬衫。"
            )
        case .summer:
            OutfitLook(
                title: "清爽通透",
                summary: "浅色上衣配深色长裤，领口留一点空间。",
                palette: [
                    ("象牙白", 0xECE6DA), ("炭灰", 0x44464B), ("深棕", 0x50392D)
                ],
                top: ("象牙白亚麻混纺衬衫", "选宽松的短袖开领款，衣摆落在胯部附近。"),
                trousers: ("炭灰轻薄直筒裤", "选轻薄棉或亚麻混纺。很热时可换膝上直筒短裤。"),
                shoes: ("深棕乐福鞋", "搭隐形袜；长时间走路可以换透气的低帮帆布鞋。"),
                hat: ("浅灰棉质棒球帽", "室外遮阳，帽色与浅上衣呼应。"),
                accessory: ("深棕太阳镜", "窄一点的镜框与鞋色相呼应。"),
                adjustment: "想穿得更随意，把开领衬衫换成有挺度的浅色圆领 T 恤。"
            )
        case .autumn:
            OutfitLook(
                title: "暖调层次",
                summary: "深咖和燕麦色叠穿，用面料区分层次。",
                palette: [
                    ("深咖", 0x574137), ("燕麦色", 0xC4B4A1), ("炭灰", 0x49474A)
                ],
                top: ("深咖麂皮夹克", "里面配燕麦色圆领针织，夹克下摆落在胯部附近。"),
                trousers: ("炭灰单褶羊毛裤", "直筒裤腿保留垂感，单褶给大腿留空间。"),
                shoes: ("深棕麂皮德比鞋", "选圆头厚底款，接住裤腿的重量。下雨换光面皮鞋。"),
                hat: ("炭灰针织帽", "风大时用薄款，颜色与裤子呼应。"),
                accessory: ("棕皮表带", "少量皮革就能呼应夹克和鞋的颜色。"),
                adjustment: "日常走动多时，可以换深色复古跑鞋，裤脚仍保持利落。"
            )
        case .winter:
            OutfitLook(
                title: "紧凑保暖",
                summary: "中款外套配直筒长裤，把保暖层留在里面。",
                palette: [
                    ("炭黑", 0x2B2B2D), ("暖灰", 0x817C73), ("墨黑", 0x181819)
                ],
                top: ("炭黑中款羽绒服", "哑光外套搭深灰针织。更冷时在针织里加贴身保暖层。"),
                trousers: ("暖灰直筒厚裤", "选羊毛混纺或磨毛斜纹布，裤脚自然落在靴口。"),
                shoes: ("黑色厚底皮靴", "潮湿路面选有明显纹路的橡胶底，内搭厚袜。"),
                hat: ("深灰罗纹毛帽", "翻边款容易调节，和内搭保持同一色系。"),
                accessory: ("炭灰羊毛围巾", "收在外套领口，减少胸前堆叠。"),
                adjustment: "正式场合可换深灰羊毛大衣，保留直筒裤和皮靴。"
            )
        }
    }
}

struct OutfitLook {
    let title: String
    let summary: String
    let palette: [(name: String, hex: UInt32)]
    let top: (name: String, advice: String)
    let trousers: (name: String, advice: String)
    let shoes: (name: String, advice: String)
    let hat: (name: String, advice: String)
    let accessory: (name: String, advice: String)
    let adjustment: String
}
