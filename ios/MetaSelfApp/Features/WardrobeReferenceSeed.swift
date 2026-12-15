import Foundation
import MetaSelfCore
import Observation

@MainActor
@Observable
final class WardrobeStudioStore {
    static let shared = WardrobeStudioStore()

    private struct Snapshot: Codable {
        var attributesByItemID: [String: WardrobeItemAttributes] = [:]
        var outfits: [WardrobeOutfitRecord] = []
        var notes: [WardrobeStyleNote] = []
        var colorRules: WardrobeColorRules = WardrobeColorRules()
        var guide: WardrobeStyleGuide = WardrobeReferenceSeed.initialGuide
        var book: WardrobeFittingEngine.FittingBook = WardrobeFittingEngine.FittingBook()
    }

    var attributesByItemID: [String: WardrobeItemAttributes] = [:]
    var outfits: [WardrobeOutfitRecord] = []
    var notes: [WardrobeStyleNote] = []
    var colorRules: WardrobeColorRules = WardrobeColorRules()
    var guide: WardrobeStyleGuide = WardrobeReferenceSeed.initialGuide
    var book: WardrobeFittingEngine.FittingBook = WardrobeFittingEngine.FittingBook()

    private let fileURL: URL

    private init() {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("MetaSelfWardrobe", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("studio-v1.json")
        load()
    }

    func garments(from items: [WardrobeItem]) -> [StudioGarment] {
        items.map { item in
            let attrs: WardrobeItemAttributes
            if let local = attributesByItemID[item.id] {
                attrs = local
            } else if let data = item.attributesJSON,
                      let remote = try? JSONDecoder().decode(WardrobeItemAttributes.self, from: data) {
                attrs = remote
            } else {
                attrs = WardrobeItemAttributes()
            }
            return StudioGarment(base: item, attrs: attrs)
        }
    }

    func attributes(for id: String) -> WardrobeItemAttributes {
        attributesByItemID[id] ?? WardrobeItemAttributes()
    }

    func saveAttributes(_ attrs: WardrobeItemAttributes, for id: String) {
        attributesByItemID[id] = attrs
        persist()
    }

    func updateBook(_ newBook: WardrobeFittingEngine.FittingBook) {
        book = newBook
        persist()
    }

    func saveOutfit(_ outfit: WardrobeOutfitRecord) {
        outfits.removeAll { $0.id == outfit.id }
        outfits.insert(outfit, at: 0)
        persist()
    }

    func confirmOutfit(id: String) {
        guard let idx = outfits.firstIndex(where: { $0.id == id }) else { return }
        outfits[idx].confirmed = true
        persist()
    }

    func deleteOutfit(id: String) {
        outfits.removeAll { $0.id == id }
        persist()
    }

    func saveNote(_ note: WardrobeStyleNote) {
        if let idx = notes.firstIndex(where: { $0.id == note.id }) {
            notes[idx] = note
        } else {
            notes.insert(note, at: 0)
        }
        persist()
    }

    func deleteNote(id: String) {
        notes.removeAll { $0.id == id }
        persist()
    }

    func saveColorRules(_ rules: WardrobeColorRules) {
        colorRules = rules
        persist()
    }

    func updateProfile(_ profile: BodyStyleProfile) {
        guide.profile = profile
        guide.version += 1
        persist()
    }

    func updateMeasurement(_ record: FitMeasurementRecord) {
        if let idx = guide.measurements.firstIndex(where: { $0.id == record.id }) {
            guide.measurements[idx] = record
            guide.version += 1
            persist()
        }
    }

    func saveBrandRule(_ rule: BrandRuleRecord) {
        if let idx = guide.brandRules.firstIndex(where: { $0.id == rule.id }) {
            guide.brandRules[idx] = rule
        } else {
            guide.brandRules.insert(rule, at: 0)
        }
        guide.version += 1
        persist()
    }

    func deleteBrandRule(id: String) {
        guide.brandRules.removeAll { $0.id == id }
        guide.version += 1
        persist()
    }

    func toggleCompatibility(pantsColorId: String, shoeColorId: String) {
        if let idx = guide.compatibility.firstIndex(where: { $0.pantsColorId == pantsColorId && $0.shoeColorId == shoeColorId }) {
            guide.compatibility[idx].level = guide.compatibility[idx].level == 2 ? 1 : 2
            guide.version += 1
            persist()
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        attributesByItemID = snap.attributesByItemID
        outfits = snap.outfits
        notes = snap.notes
        colorRules = snap.colorRules
        guide = snap.guide
        book = snap.book
    }

    private func persist() {
        let snap = Snapshot(
            attributesByItemID: attributesByItemID,
            outfits: outfits,
            notes: notes,
            colorRules: colorRules,
            guide: guide,
            book: book
        )
        if let data = try? JSONEncoder().encode(snap) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}

// MARK: - Complete Reference Seed (1:1 from Wardrobe/server/referenceSeed.ts)

enum WardrobeReferenceSeed {
    static let capabilityCuts = ["外套", "针织", "内搭", "休闲裤", "西裤", "牛仔裤"]
    static let capabilityRatings = ["非主力", "谨慎", "可选", "优先"]

    static let initialGuide: WardrobeStyleGuide = {
        var brands: [BrandRuleRecord] = []
        func addBrand(
            _ brand: String, _ cat: StudioCategory, _ pri: BrandPriority, _ series: String,
            _ buy: String, _ avoid: String = "", _ featured: Bool = false,
            _ size: String = "", _ sku: String = "", _ model: String = ""
        ) {
            brands.append(BrandRuleRecord(
                id: "brand-\(brands.count + 1)", brand: brand, category: cat, priority: pri,
                series: series, model: model, buyNotes: buy, avoidNotes: avoid,
                sizeHint: size, referenceSku: sku, featured: featured
            ))
        }
        func addAvoid(_ names: String, _ cat: StudioCategory, _ series: String, _ reason: String, _ pri: BrandPriority = .avoid) {
            for name in names.components(separatedBy: "、") {
                addBrand(name, cat, pri, series, "", reason)
            }
        }

        // Pants
        addBrand("COS", .bottom, .primary, "Relaxed Fit Straight Leg", "微宽松直筒西裤、褶裥裤", "极宽阔腿、过度廓形", true, "W29–30 / EU44–46，按款式", "1315382002")
        addBrand("UNIQLO U / C", .bottom, .primary, "宽松直筒", "垂感休闲裤、褶裥裤、直筒牛仔裤", "弯刀裤、锥形裤、极宽款", true, "S / M 或 W29–30", "490628（牛仔裤）")
        addBrand("GXG", .bottom, .primary, "宽松直筒长裤", "微宽松直筒西裤", "夸张联名、复杂拼接、极宽裤", true, "W29–30", "G25X024129、G25X021038、G26X054083")
        addBrand("Levi’s", .bottom, .primary, "555 Relaxed Straight", "深蓝、浅蓝或黑色牛仔裤", "510、511、极宽款", true, "W29–30 / L28–30", "", "555")
        addBrand("MUJI Labo", .bottom, .supplement, "棉质直筒休闲裤", "自然垂坠的棉质直筒裤", "过宽中性款", false, "S / M")
        addBrand("Massimo Dutti", .bottom, .supplement, "休闲直筒西裤", "顺直、有余量的西裤", "传统商务、修身西裤", false, "EU38–40")

        // Tops
        addBrand("FILA", .top, .primary, "高尔夫 / 意式系列", "Polo、针织、复古运动夹克", "大面积标识、紧身训练款", true)
        addBrand("COS", .top, .primary, "短夹克 / 针织", "短外套、针织衫、短袖、衬衫", "超长外套、过度廓形", true)
        addBrand("GXG", .top, .primary, "哈灵顿夹克", "微阔短夹克、短外套", "夸张联名、复杂拼接", true)
        addBrand("Massimo Dutti", .top, .supplement, "麂皮 / 羊毛", "麂皮短夹克、羊毛外套、针织 Polo、衬衫", "过度商务", true)
        addBrand("UNIQLO U / C", .top, .primary, "UNIQLO U", "重磅内搭、短袖、短夹克、衬衫", "过长、过度宽松")
        addBrand("MUJI Labo", .top, .supplement, "基础款", "短工装、短袖、衬衫", "缺少轮廓的基础款")
        addBrand("Lacoste", .top, .supplement, "针织 Polo", "针织 Polo、复古运动夹克、简约卫衣", "传统商务 Polo")

        for (name, line, focus, avoid) in [
            ("UNITED ARROWS", "Green Label Relaxing", "日系都市轻熟", "传统商务、过窄裤型"),
            ("BEAMS", "BEAMS PLUS", "日系复古休闲、City Boy", "过宽工装、夸张层次"),
            ("LEMAIRE", "低饱和配色", "整体轮廓、自然垂坠", "过长或过宽款"),
        ] {
            addBrand(name, .top, .reference, line, focus, avoid)
            addBrand(name, .bottom, .reference, line, focus, avoid)
        }
        addBrand("Studio Nicholson", .bottom, .reference, "褶裥裤", "垂坠、褶裥、自然空间感", "过宽廓形、高价盲购")

        // Shoes
        addBrand("New Balance", .shoes, .primary, "复古跑鞋", "灰、米白色系", "9060 注意鞋身体量", true, "", "", "990（含 990v6）、2002R、1906R、9060")
        addBrand("ASICS", .shoes, .primary, "复古跑鞋", "银灰或米白，精致运动", "", true, "", "", "GEL-KAYANO 14、GEL-NYC")
        addBrand("Nike", .shoes, .primary, "科技复古", "轻快、年轻的复古跑鞋", "", true, "", "", "P-6000、Vomero 5")
        addBrand("FILA", .shoes, .supplement, "运动时尚系列", "简约复古休闲鞋，延续上装风格")
        addBrand("ECCO", .shoes, .supplement, "皮质休闲鞋", "简洁系带款", "", false, "", "", "SOFT 7")
        addBrand("Adidas", .shoes, .supplement, "复古跑鞋", "适度体量", "薄底浅口系列", false, "", "", "Response CL")

        // Avoid & Caution
        addAvoid("FILA", .bottom, "高尔夫修身", "修身弹力高尔夫裤、收脚裤贴腿")
        addAvoid("Levi’s", .bottom, "510 / 511", "紧身或明显窄脚")
        addAvoid("Lacoste", .bottom, "Slim Fit", "裤腿过窄")
        addAvoid("G-Star RAW、Diesel", .bottom, "修身系列", "过度弹力、破洞、夸张水洗")
        addAvoid("ZARA、H&M、九牧王、雅戈尔、海澜之家", .bottom, "修身与极宽系列", "筛掉 Skinny、Slim、极宽 Baggy 及传统商务修身款", .caution)
        addAvoid("海澜之家、七匹狼、劲霸、柒牌、雅戈尔、报喜鸟、金利来、罗蒙", .top, "传统商务", "商务夹克、正装衬衫、商务 Polo，年轻化系列可例外", .caution)
        addAvoid("BAPE、AAPE、Supreme、EVISU、OFF-WHITE、BOY LONDON", .top, "强街头", "大 Logo、夸张印花、迷彩、极宽廓形")
        addAvoid("森马、美特斯邦威、唐狮、以纯", .top, "少年系列", "卡通印花、学生感、复杂撞色", .caution)
        addAvoid("Nike、Adidas、Under Armour、安踏、李宁", .top, "专业训练", "压缩衣、紧身速干，仅供训练", .caution)
        addAvoid("Nike、Adidas、Under Armour、安踏、李宁", .bottom, "专业训练", "收脚训练裤，仅供训练", .caution)
        addAvoid("太平鸟、JACK & JONES、Puma、Adidas Originals", .top, "选择性购买", "按版型与整体风格筛选，避开过紧和夸张款", .caution)
        addAvoid("太平鸟、JACK & JONES、Puma、Adidas Originals", .bottom, "选择性购买", "按版型与整体风格筛选，避开过紧和夸张款", .caution)
        for (name, line) in [
            ("Converse", "All Star / Chuck 70"), ("Vans", "Classic Slip-On"),
            ("鬼塚虎", "Mexico 66"), ("Adidas", "Samba OG"),
        ] {
            addAvoid(name, .shoes, line, "薄底或浅口，鞋腔与后跟需要实测")
        }
        addAvoid("Balenciaga", .shoes, "Triple S", "视觉体量过大")
        addAvoid("奥康、红蜻蜓、金利来、Clarks", .shoes, "传统尖头商务款", "日常穿着过度商务")

        let pantPriorities = ["P0", "P0", "P1", "P0", "P1", "P0", "P1", "P2"]
        let shoeColors: [(String, String, String)] = [
            ("白色", "#FAFAF8", "主力"), ("米白色", "#E8DFCE", "主力"), ("灰色", "#96999B", "主力"),
            ("黑色", "#242424", "补充"), ("棕色", "#76523B", "补充"), ("藏青色", "#293D56", "补充"),
        ]
        var palette: [ReferencePaletteColor] = StandardPantColor.allCases.enumerated().map { idx, c in
            ReferencePaletteColor(id: "p\(idx)", category: .bottom, name: c.rawValue, hex: c.hex, priority: pantPriorities[idx])
        }
        palette += shoeColors.enumerated().map { idx, s in
            ReferencePaletteColor(id: "s\(idx)", category: .shoes, name: s.0, hex: s.1, priority: s.2)
        }

        let matrixRows = ["222211", "222222", "222212", "222122", "221122", "222221", "222222", "221221"]
        var compatibility: [ReferenceCompatibilityCell] = []
        for (i, row) in matrixRows.enumerated() {
            for (j, ch) in row.enumerated() {
                compatibility.append(ReferenceCompatibilityCell(pantsColorId: "p\(i)", shoeColorId: "s\(j)", level: Int(String(ch)) ?? 1))
            }
        }

        let measurements: [FitMeasurementRecord] = [
            FitMeasurementRecord(id: "thigh", metric: "大腿平铺宽", unit: "cm", measurementMethod: "裆底下约 2.5 cm，横量单腿", initialRange: [30, 33], comparisonRange: [28, 30]),
            FitMeasurementRecord(id: "knee", metric: "膝部平铺宽", unit: "cm", measurementMethod: "可取内长中点，记录实际位置", initialRange: [22, 25], comparisonRange: [20, 22]),
            FitMeasurementRecord(id: "hem", metric: "裤脚平铺宽", unit: "cm", measurementMethod: "沿单腿裤脚开口横量", initialRange: [20, 23], comparisonRange: [18, 20]),
            FitMeasurementRecord(id: "waist", metric: "人体腰围", unit: "cm", measurementMethod: "自然站立，记录量取的腰线"),
            FitMeasurementRecord(id: "hip", metric: "人体臀围", unit: "cm", measurementMethod: "水平绕臀部最宽处"),
            FitMeasurementRecord(id: "leg", metric: "人体大腿围", unit: "cm", measurementMethod: "绕单侧大腿，记录量取位置"),
            FitMeasurementRecord(id: "garment-waist", metric: "成衣腰围", unit: "cm", measurementMethod: "沿裤腰量一周"),
            FitMeasurementRecord(id: "garment-hip", metric: "成衣臀围", unit: "cm", measurementMethod: "量取成衣臀围，记录腰下距离"),
            FitMeasurementRecord(id: "front", metric: "前裆", unit: "cm", measurementMethod: "前腰口到裆缝交点"),
            FitMeasurementRecord(id: "back", metric: "后裆", unit: "cm", measurementMethod: "后腰口到裆缝交点"),
            FitMeasurementRecord(id: "outside", metric: "外长", unit: "cm", measurementMethod: "沿外侧缝从腰口量到裤脚"),
            FitMeasurementRecord(id: "inside", metric: "内长", unit: "cm", measurementMethod: "沿内侧缝从裆底量到裤脚"),
        ]

        let fits: [FitGuideRule] = [
            FitGuideRule(id: "skinny", category: .bottom, fitName: "紧身", status: "排除", criteria: "腿部贴合，裤脚明显收紧"),
            FitGuideRule(id: "straight", category: .bottom, fitName: "标准直筒", status: "试穿", criteria: "站立时裤腿不贴肤才考虑"),
            FitGuideRule(id: "relaxed-straight", category: .bottom, fitName: "微宽松直筒", status: "首选", criteria: "中腰或中高腰，腰臀合身，膝到裤脚自然顺直。坐下、下蹲时不紧绷，穿实际鞋与增高垫后裤脚刚触鞋面，最多留一道轻微折痕。", exclusions: "避开明显收口、拖地堆积的裤型。不要靠买大腰围换取宽松。"),
            FitGuideRule(id: "wide", category: .bottom, fitName: "极宽阔腿", status: "排除", criteria: "裤脚明显外扩，横向体量过大"),
            FitGuideRule(id: "shoes", category: .shoes, fitName: "适度体量的系带休闲鞋", status: "首选", criteria: "简约休闲鞋、复古跑鞋、质感系带鞋。鞋身与裤腿自然衔接。", exclusions: "不买靴子。避开笨重厚底和传统尖头皮鞋，谨慎选择浅口薄底鞋。"),
            FitGuideRule(id: "top", category: .top, fitName: "短款或常规偏短", status: "首选", criteria: "下摆不遮盖过多腿部，腰线清楚。", exclusions: "过长、过紧、过度宽松、大 Logo、过度商务、少年化或强街头风格。"),
        ]

        let purchaseRules: [PurchaseRuleRecord] = [
            PurchaseRuleRecord(id: "color", category: "通用", severity: "一般经验", title: "配色", text: "全身主要可见色尽量不超过三种，近色可归并。优先低饱和度，只留一个视觉重点。"),
            PurchaseRuleRecord(id: "buy", category: "通用", severity: "一般经验", title: "购买顺序", text: "先确定裤型，再试鞋，最后挑上装。试着与已有衣物搭出三套，避免重复购买。"),
            PurchaseRuleRecord(id: "pants", category: "裤装", severity: "个人约束", title: "裤装", text: "不穿紧身小脚裤、极宽阔腿裤。"),
            PurchaseRuleRecord(id: "lift", category: "鞋履", severity: "个人约束", title: "增高垫", text: "带自己的鞋垫试穿。原鞋垫可拆，鞋腔有余量，系带可调，后跟稳定，前掌不挤，走路自然。不适配就放弃，不买靴子。"),
            PurchaseRuleRecord(id: "surface", category: "鞋履", severity: "一般经验", title: "鞋面主色", text: "忽略小面积鞋带、鞋底和标识，明显撞色除外。"),
            PurchaseRuleRecord(id: "shoulder", category: "上装", severity: "一般经验", title: "肩线", text: "自然肩线或轻微落肩。"),
            PurchaseRuleRecord(id: "chest", category: "上装", severity: "一般经验", title: "胸腹", text: "保留活动余量，不松垮。"),
            PurchaseRuleRecord(id: "fabric", category: "上装", severity: "一般经验", title: "面料", text: "挺括或自然垂坠，针织、麂皮、羊毛可以增加质感。"),
            PurchaseRuleRecord(id: "focus", category: "上装", severity: "一般经验", title: "风格", text: "材质、版型、颜色或层次，一套只突出一处。"),
        ]

        let styles: [StyleFormulaRecord] = [
            StyleFormulaRecord(id: "clean", name: "韩系清爽轻熟", priority: "主力", outfitFormula: "短夹克 / 米白裤 / 白鞋", description: "干净、精致、亲和"),
            StyleFormulaRecord(id: "city", name: "都市冷感", priority: "主力", outfitFormula: "黑夹克 / 深灰裤 / 白鞋", description: "利落、沉稳"),
            StyleFormulaRecord(id: "texture", name: "低调质感", priority: "主力", outfitFormula: "燕麦针织 / 深灰裤 / 米白鞋", description: "面料与剪裁"),
            StyleFormulaRecord(id: "boy", name: "City Boy", priority: "补充", outfitFormula: "橄榄外套 / 米白裤 / 米白鞋", description: "自然松弛"),
            StyleFormulaRecord(id: "retro", name: "复古运动休闲", priority: "补充", outfitFormula: "浅蓝上装 / 深蓝牛仔 / 灰鞋", description: "年轻活力"),
            StyleFormulaRecord(id: "classic", name: "经典轻熟", priority: "公式", outfitFormula: "藏青夹克 / 卡其裤 / 白鞋", description: "可复用的搭配"),
        ]

        let capabilities: [BrandCapabilityRow] = [
            BrandCapabilityRow(brand: "COS", values: [3, 3, 2, 3, 3, 2]),
            BrandCapabilityRow(brand: "UNIQLO U / C", values: [3, 2, 3, 3, 3, 3]),
            BrandCapabilityRow(brand: "GXG", values: [3, 2, 2, 3, 3, 2]),
            BrandCapabilityRow(brand: "FILA", values: [3, 3, 2, 1, 0, 0]),
            BrandCapabilityRow(brand: "Massimo Dutti", values: [3, 3, 2, 2, 3, 2]),
            BrandCapabilityRow(brand: "Levi’s", values: [2, 1, 2, 2, 0, 3]),
            BrandCapabilityRow(brand: "MUJI Labo", values: [2, 2, 3, 3, 1, 2]),
            BrandCapabilityRow(brand: "Lacoste", values: [3, 3, 2, 1, 1, 1]),
        ]

        let tiers: [AestheticTierRecord] = [
            AestheticTierRecord(title: "审美标杆", brands: ["Studio Nicholson", "LEMAIRE"], notes: "看垂坠、空间感、克制配色与整体轮廓，过宽的裤型不必照搬。"),
            AestheticTierRecord(title: "日系风格拓展", brands: ["UNITED ARROWS", "BEAMS"], notes: "关注 Green Label Relaxing 和 BEAMS PLUS，借鉴都市轻熟、复古与 City Boy。"),
            AestheticTierRecord(title: "主力购买", brands: ["COS", "UNIQLO U / C", "GXG"], notes: "先试微宽松直筒、褶裥西裤、棉质休闲裤和短夹克。"),
            AestheticTierRecord(title: "运动与质感补充", brands: ["FILA", "Massimo Dutti", "Lacoste"], notes: "保留精致运动、针织 Polo、麂皮短外套，避开修身运动裤。"),
            AestheticTierRecord(title: "专项购买", brands: ["Levi’s 555", "New Balance", "ASICS", "Nike"], notes: "分开选购牛仔裤和复古休闲鞋。MUJI Labo 可补充日系基础款。"),
        ]

        let keywords = SearchKeywordsRecord(
            include: ["微宽松直筒", "宽松直筒西裤", "垂感直筒休闲裤", "中高腰褶裥直筒", "Relaxed Straight", "Relaxed Fit Straight Leg"],
            exclude: ["Skinny", "Slim Fit", "Super Slim", "Tapered", "Super Wide", "Jogger", "过度 Baggy"]
        )

        return WardrobeStyleGuide(
            version: 1,
            profile: BodyStyleProfile(heightCm: 172, weightKg: 65, ageRange: "27–28", bodyNote: "身材匀称，有健身基础", liftCmMin: 2, liftCmMax: 3),
            palette: palette,
            matrixVersion: "购物速查 1.1",
            compatibility: compatibility,
            measurements: measurements,
            fits: fits,
            purchaseRules: purchaseRules,
            styles: styles,
            brandRules: brands,
            capabilities: capabilities,
            tiers: tiers,
            keywords: keywords
        )
    }()
}
