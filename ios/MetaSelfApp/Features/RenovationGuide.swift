import Foundation

enum RenovationStage: String, CaseIterable, Identifiable {
    case planning, concealed, finishes, installation, handover

    var id: Self { self }

    var title: String {
        switch self {
        case .planning: "开工准备"
        case .concealed: "水电与防水"
        case .finishes: "泥木与墙面"
        case .installation: "安装与调试"
        case .handover: "验收与交付"
        }
    }

    var subtitle: String {
        switch self {
        case .planning: "需求、预算与合同"
        case .concealed: "点位确认、封闭前验收"
        case .finishes: "铺贴排版、墙顶收口"
        case .installation: "柜体、门窗与家电"
        case .handover: "逐间检查、复验与留档"
        }
    }

    var symbol: String {
        switch self {
        case .planning: "list.bullet.clipboard"
        case .concealed: "drop"
        case .finishes: "square.grid.3x3"
        case .installation: "wrench.adjustable"
        case .handover: "checkmark.seal"
        }
    }

    var articles: [RenovationArticle] {
        RenovationArticle.library.filter { $0.stage == self }
    }
}

struct RenovationArticle: Identifiable {
    struct Check: Identifiable {
        let id: String
        let text: String

        init(_ id: String, _ text: String) {
            self.id = id
            self.text = text
        }
    }

    let id: String
    let stage: RenovationStage
    let title: String
    let summary: String
    let guidance: String
    let keywords: String
    let checks: [Check]
    var reference: RenovationReference? = nil

    func checkID(_ check: Check) -> String { "\(id).\(check.id)" }

    func matches(_ term: String) -> Bool {
        [title, summary, guidance, stage.title, stage.subtitle, keywords]
            .contains { $0.localizedStandardContains(term) }
            || checks.contains { $0.text.localizedStandardContains(term) }
    }
}

enum RenovationReference {
    case contract, waterproofing, customCabinetry

    var title: String {
        switch self {
        case .contract: "市场监管总局 · 家装施工合同示范文本"
        case .waterproofing: "北京市住建委 · 防水与渗漏防治指南"
        case .customCabinetry: "市场监管总局 · 全屋定制合同示范文本"
        }
    }

    var url: URL? {
        switch self {
        case .contract:
            URL(string: "https://htsfwb.samr.gov.cn/View?id=ea7c9e75-f763-4996-997f-ec9bb314e9c8")
        case .waterproofing:
            URL(string: "https://zjw.beijing.gov.cn/bjjs/xxgk/zcwj2024/qtzcwj/xxyx13/436473157/index.shtml")
        case .customCabinetry:
            URL(string: "https://htsfwb.samr.gov.cn/View?id=eb70112b-103d-47ec-97b0-01abbabeb18b")
        }
    }
}

extension RenovationArticle {
    static let library: [Self] = [
        .init(
            id: "layout", stage: .planning, title: "按生活习惯定布局",
            summary: "先在平面图上摆下家具和电器，再决定插座、照明与收纳。",
            guidance: "拿着平面图走一遍起床、做饭、洗衣和回家的路线。记录每天都要用的东西，以及它们在哪取、在哪放、是否要充电。用实际家具尺寸核对门扇、抽屉与走道会不会打架。",
            keywords: "动线 户型 插座 开关 尺寸 家具 收纳",
            checks: [
                .init("measure", "复核房间和门洞尺寸，记录现场与图纸的差异"),
                .init("furniture", "在平面图上标出主要家具、电器和开启方向"),
                .init("priorities", "列清每个房间必须满足的需求和可删减项")
            ]
        ),
        .init(
            id: "contract", stage: .planning, title: "看懂报价、合同和增项",
            summary: "用同一份施工范围和材料清单比价，签约前把变更与付款节点写清楚。",
            guidance: "逐项核对工程量、单位、单价、品牌型号，以及拆除、清运和成品保护是否计费。遇到暂估项，先问按什么方式计量。开工前和物业确认手续及施工限制，涉及建筑结构和公共管线的改动交由具备相应资质的专业人员判断。",
            keywords: "预算 报价 增项 减项 签约 付款 物业 清运 半包 全包",
            checks: [
                .init("quote", "确认报价单包含的工程范围、材料型号和暂估项"),
                .init("changes", "约定增减项先书面确认价格、范围和工期"),
                .init("payment", "写清每个验收节点、对应付款及保修范围")
            ],
            reference: .contract
        ),
        .init(
            id: "utilities", stage: .concealed, title: "水电点位与隐蔽工程",
            summary: "封槽和封板前，拿着点位图逐间核对，留下以后能定位的照片。",
            guidance: "和施工方一起走图，检查开关、插座、网口、给排水和检修口的位置能否满足日常使用。阀门和检修口应方便够到。由专业人员完成适用的功能、安全检查，并提供记录。",
            keywords: "水电 插座 网络网口 管线 打压 封槽 检修",
            checks: [
                .init("locations", "按房间逐一核对点位及检修口位置"),
                .init("record", "拿到适用的检查记录和最终管线走向"),
                .init("photos", "按房间拍全景和近照，标记位置与参照物")
            ]
        ),
        .init(
            id: "waterproofing", stage: .concealed, title: "防水验收和闭水记录",
            summary: "防水层被覆盖前，核对试验记录，再逐处查看容易渗漏的位置。",
            guidance: "把门口、墙地交接、地漏周边和穿管处列进现场检查。由施工方按项目适用要求组织蓄水或淋水试验，记录地点、时间和结果。有渗漏时先确认原因和复验结果，再安排后续覆盖工序。",
            keywords: "闭水 防水 漏水 渗漏 阳台 卫生间 地漏 蓄水",
            checks: [
                .init("junctions", "检查门口、管根和地漏周边，并拍照留存"),
                .init("test", "核对适用的防水试验记录及相邻受影响部位"),
                .init("recheck", "确认遗留问题已处理，保存验收或复验结论")
            ],
            reference: .waterproofing
        ),
        .init(
            id: "tiling", stage: .finishes, title: "瓷砖怎么排，铺好看哪里",
            summary: "先看排版样板，铺完再对照门口、墙角与地漏逐处检查。",
            guidance: "请施工方在铺贴前标出视线最容易看到的位置，确认砖缝、切边和相邻空间过渡。完工后查看错缝、崩边及破损；湿区请施工方演示排水，发现积水就记录具体位置。",
            keywords: "瓷砖 铺贴 泥工 砖缝 空鼓 排水 地漏",
            checks: [
                .init("layout", "查看干排或排版图，确认门口和墙角的切砖方式"),
                .init("edges", "核对砖缝、边角和相邻地面的收口"),
                .init("drainage", "看湿区排水演示，标记出现积水的位置")
            ]
        ),
        .init(
            id: "walls", stage: .finishes, title: "墙面、吊顶和收口",
            summary: "选色看现场光线，验收看接口和检修位置。",
            guidance: "在白天和常用灯光下分别看样板，把涂料色号和选中的样板记录下来。完工后关注踢脚线、门套、吊顶边缘和墙面接缝。需要维护的设备位置，应能顺畅打开检修口。",
            keywords: "腻子 油漆 乳胶漆 色号 吊顶 木工 踢脚线",
            checks: [
                .init("sample", "在现场确认样板颜色并记录色号"),
                .init("joins", "沿踢脚线、门套和吊顶逐处核对收口"),
                .init("access", "确认检修口好开启，设备位置有记录")
            ]
        ),
        .init(
            id: "cabinets", stage: .installation, title: "定制柜复尺与安装",
            summary: "确认现场尺寸和设备型号后再下单，安装后实际开合一遍。",
            guidance: "让定制方核对复尺条件和现场误差。橱柜图上要标清水槽、设备、插座、阀门和散热或检修空间。安装后逐个开合柜门和抽屉，确认与旁边门套、把手或设备没有干涉。",
            keywords: "全屋定制 橱柜 衣柜 封边 五金 复尺",
            checks: [
                .init("drawing", "签字确认复尺后的柜体图及材料、五金清单"),
                .init("clearance", "按设备说明确认预留、散热与检修需求"),
                .init("movement", "逐个开合柜门、抽屉，检查干涉与饰面损伤")
            ],
            reference: .customCabinetry
        ),
        .init(
            id: "fixtures", stage: .installation, title: "门窗、洁具和家电试用",
            summary: "交付前实际演示常用功能，记录型号和售后联系方式。",
            guidance: "逐扇检查门窗开合和锁闭，试用龙头、排水和冲水。空调、热水器及其他需专业安装的设备，由安装方按说明书调试，并演示基本操作和紧急停用方式。",
            keywords: "门窗 洁具 马桶 空调 热水器 家电 调试 试机",
            checks: [
                .init("doors", "核对门窗外观，逐扇开合并试锁"),
                .init("plumbing", "看龙头、排水和洁具的现场试用"),
                .init("manuals", "记录安装调试结果、设备型号和售后联系方式")
            ]
        ),
        .init(
            id: "inspection", stage: .handover, title: "拿着清单逐间验收",
            summary: "每个问题都记录位置、现象、处理方和复验日期。",
            guidance: "按房间走一圈，依次核对外观、开合、照明、给排水和设备运行。留一张能看出位置的照片，再拍问题细节。需要专业检查的项目请施工方提供相应报告；整改后按原问题逐项复验。",
            keywords: "竣工 验房 验收 漏项 整改 交房 交付 复验",
            checks: [
                .init("walkthrough", "按房间走查外观和可以演示的功能"),
                .init("snags", "把问题位置、照片、责任人和整改日期写下来"),
                .init("followup", "现场复验并更新处理状态，留存双方确认记录")
            ],
            reference: .contract
        ),
        .init(
            id: "handover", stage: .handover, title: "保修、结算与资料留档",
            summary: "把以后找得到的工程资料带走，再按合同核对结算。",
            guidance: "将合同、变更单、结算清单、阶段验收、管线图、设备说明和保修凭证归档。把保修起算日、承包方与品牌售后电话记在一起。以后要打孔、维修或报修时，先翻对应房间的图纸与照片。",
            keywords: "尾款 保修 发票 结算 竣工图 图纸 原始资料 售后",
            checks: [
                .init("documents", "归档图纸、管线照片、验收单及设备资料"),
                .init("warranty", "核对保修范围、起算日期和联系渠道"),
                .init("settlement", "将结算清单和合同、已签变更单逐项核对")
            ],
            reference: .contract
        )
    ]
}
