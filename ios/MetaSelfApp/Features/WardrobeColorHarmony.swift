import Foundation
import SwiftUI

/// Exact 1:1 port of Wardrobe Color Harmony specification v1.0 (`matrices.ts` + `harmony.ts`).
enum WardrobeColorHarmony {
    static let generalNames = ["黑", "白", "灰", "米", "棕", "蓝", "绿", "红", "黄", "紫"]
    static let topNames = ["黑", "白", "灰", "米", "棕", "蓝", "绿", "酒红", "黄", "紫"]
    static let shoeNames = ["白", "米白", "黑", "灰", "浅棕", "深棕", "藏青", "绿", "酒红"]
    static let pantNames = StandardPantColor.allCases.map(\.rawValue)

    static let generalMatrix: [[Int]] = [
        [2, 2, 2, 2, 2, 2, 2, 2, 2, 2],
        [2, 2, 2, 2, 2, 2, 2, 2, 2, 2],
        [2, 2, 2, 2, 2, 2, 2, 2, 2, 2],
        [2, 2, 2, 2, 2, 2, 2, 2, 1, 1],
        [2, 2, 2, 2, 2, 2, 2, 1, 1, 1],
        [2, 2, 2, 2, 2, 2, 2, 1, 1, 1],
        [2, 2, 2, 2, 2, 2, 2, 0, 1, 1],
        [2, 2, 2, 2, 1, 1, 0, 2, 0, 0],
        [2, 2, 2, 1, 1, 1, 1, 0, 2, 0],
        [2, 2, 2, 1, 1, 1, 1, 0, 0, 2],
    ]

    static let topMatrix: [[Int]] = [
        [2, 2, 2, 2, 2, 2, 2, 2, 1, 1],
        [2, 2, 2, 2, 2, 2, 2, 2, 1, 2],
        [2, 2, 2, 1, 1, 2, 2, 2, 1, 2],
        [2, 2, 2, 2, 2, 2, 2, 2, 1, 2],
        [2, 2, 2, 2, 2, 2, 2, 2, 1, 1],
        [2, 2, 2, 2, 2, 2, 2, 2, 1, 1],
        [2, 2, 2, 2, 2, 2, 1, 1, 1, 1],
        [2, 2, 2, 2, 2, 2, 2, 1, 1, 1],
    ]

    static let shoeMatrix: [[Int]] = [
        [2, 2, 2, 2, 1, 1, 1, 1, 1],
        [2, 2, 2, 2, 1, 2, 2, 1, 2],
        [2, 2, 2, 2, 1, 1, 2, 1, 2],
        [2, 2, 1, 2, 2, 2, 2, 2, 1],
        [2, 2, 1, 1, 2, 2, 2, 1, 1],
        [2, 2, 2, 2, 2, 2, 1, 1, 2],
        [2, 2, 2, 2, 2, 1, 2, 1, 1],
        [2, 2, 2, 1, 2, 2, 1, 1, 1],
    ]

    static let namedColors: [(name: String, hex: String)] = [
        ("黑", "#222225"), ("炭黑", "#292929"), ("深灰", "#454448"), ("灰", "#8d8b85"), ("浅灰", "#c3c3c0"),
        ("白", "#fdfcf8"), ("象牙白", "#f4ede1"), ("奶油白", "#f3ecda"), ("米白", "#e5dac4"),
        ("米", "#e1d4bd"), ("燕麦", "#d5c8ae"), ("米黄", "#d9c8ac"), ("杏", "#e8c9a6"), ("卡其", "#ba9b71"),
        ("驼", "#b88e64"), ("浅棕", "#a98059"), ("焦糖", "#a5693e"), ("棕", "#815238"), ("咖啡", "#654636"), ("深棕", "#593724"),
        ("浅蓝", "#aec4d6"), ("牛仔蓝", "#7392aa"), ("蓝", "#4771a2"), ("深蓝", "#253a55"), ("靛蓝", "#283750"), ("藏青", "#202b40"),
        ("橄榄绿", "#66684b"), ("军绿", "#54583c"), ("绿", "#508761"),
        ("酒红", "#702c31"), ("红", "#b33028"), ("粉", "#edbac3"), ("橙", "#e38e4f"), ("黄", "#e8bf48"), ("紫", "#745989"),
    ]

    static let namedColorMap: [String: String] = Dictionary(uniqueKeysWithValues: namedColors.map { ($0.name, $0.hex) })

    static let familyDisplayNames: [(key: String, title: String)] = [
        ("black", "黑"), ("white", "白 / 米白"), ("gray", "灰"), ("beige", "米 / 卡其"),
        ("brown", "棕"), ("blue", "蓝"), ("green", "绿"), ("red", "红"),
        ("yellow", "黄"), ("purple", "紫"), ("pink", "粉"), ("orange", "橙"),
    ]

    private static let familyAliases: [String: [String]] = [
        "black": ["黑", "炭黑"],
        "white": ["白", "米白", "象牙白", "奶油白", "ivory", "offwhite", "off-white"],
        "gray": ["灰", "深灰", "浅灰", "grey", "darkgray", "lightgray"],
        "beige": ["米", "卡其", "米黄", "燕麦", "杏", "khaki", "oatmeal"],
        "brown": ["棕", "深棕", "浅棕", "咖啡", "焦糖", "驼", "darkbrown", "lightbrown"],
        "blue": ["蓝", "藏青", "靛蓝", "深蓝", "浅蓝", "牛仔蓝", "navy", "lightblue", "darkblue", "denim", "indigo"],
        "green": ["绿", "橄榄绿", "军绿", "olive"],
        "red": ["红", "酒红", "burgundy"],
        "yellow": ["黄"],
        "purple": ["紫"],
        "pink": ["粉"],
        "orange": ["橙"],
    ]

    private static let familyLookup: [String: String] = {
        var map: [String: String] = [:]
        for (family, keys) in familyAliases {
            map[normalize(family)] = family
            for key in keys { map[normalize(key)] = family }
        }
        return map
    }()

    private static let pantAliases: [String: StandardPantColor] = [
        "黑": .black, "深灰": .darkGray, "浅灰": .lightGray, "米白": .offWhite,
        "卡其": .khaki, "靛蓝": .darkBlue, "深蓝": .darkBlue, "浅蓝": .lightBlue, "橄榄绿": .oliveGreen,
    ]

    private static func normalize(_ value: String) -> String {
        var s = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.hasSuffix("色") { s.removeLast() }
        return s.replacingOccurrences(of: "[ _-]", with: "", options: .regularExpression)
    }

    static func colorValue(_ name: String?) -> String? {
        guard let raw = name?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let key = raw.hasSuffix("色") ? String(raw.dropLast()) : raw
        if let hex = namedColorMap[key] { return hex }
        return validHex(raw) ? raw : nil
    }

    static func knownFamily(_ value: String) -> String? {
        familyLookup[normalize(value)]
    }

    static func validHex(_ hex: String) -> Bool {
        hex.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil
    }

    static func validPalette(_ list: [GarmentColorComponent]) -> Bool {
        guard !list.isEmpty else { return false }
        let ok = list.allSatisfy {
            !$0.name.trimmingCharacters(in: .whitespaces).isEmpty
                && !$0.family.trimmingCharacters(in: .whitespaces).isEmpty
                && validHex($0.hex)
                && $0.ratio > 0 && $0.ratio <= 1
        }
        guard ok else { return false }
        let sum = list.reduce(0.0) { $0 + $1.ratio }
        return abs(sum - 1.0) < 1e-6
    }

    static func palette(for item: StudioGarment) -> [GarmentColorComponent]? {
        if let explicit = item.attrs.colors {
            return validPalette(explicit) ? explicit : nil
        }
        guard let color = item.attrs.color?.trimmingCharacters(in: .whitespacesAndNewlines), !color.isEmpty else { return nil }
        if let accent = item.attrs.accent?.trimmingCharacters(in: .whitespacesAndNewlines), !accent.isEmpty {
            return nil
        }
        guard let family = knownFamily(color),
              let hex = item.attrs.swatch ?? colorValue(color),
              validHex(hex) else { return nil }
        return [GarmentColorComponent(name: color, hex: hex, family: family, ratio: 1.0)]
    }

    static func standardPant(for item: StudioGarment) -> StandardPantColor? {
        guard item.category == .bottom else { return nil }
        if let explicit = item.attrs.pantColor { return explicit }
        if item.name.contains("炭黑") { return nil }
        let key = normalize(item.attrs.colors?.first?.name ?? item.attrs.color ?? "")
        return pantAliases[key]
    }

    static func visibleWeights(topCount: Int, closed: Bool = false) -> [Double] {
        let tops: [Double]
        if closed {
            switch topCount {
            case 1: tops = [45]
            case 2: tops = [3, 42]
            default: tops = [1, 2, 42]
            }
        } else {
            switch topCount {
            case 1: tops = [45]
            case 2: tops = [10, 35]
            default: tops = [4, 9, 32]
            }
        }
        return tops + [40, 15]
    }

    private static func isVivid(_ hex: String, rules: WardrobeColorRules) -> Bool {
        guard validHex(hex) else { return false }
        let stripped = String(hex.dropFirst())
        guard let val = Int(stripped, radix: 16) else { return false }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        let mx = max(r, max(g, b))
        let mn = min(r, min(g, b))
        let l = (mx + mn) / 2.0
        let s = mx == mn ? 0.0 : (mx - mn) / (1.0 - abs(2.0 * l - 1.0))
        return s * 100.0 + 1e-8 >= rules.saturation
            && l * 100.0 + 1e-8 >= rules.lightMin
            && l * 100.0 <= rules.lightMax + 1e-8
    }

    private static func generalLabel(_ family: String) -> String? {
        familyDisplayNames.first(where: { $0.key == family })?.title.components(separatedBy: " ").first
    }

    private static func specificLabel(color: GarmentColorComponent, family: String, isShoe: Bool) -> String? {
        let name = normalize(color.name)
        if family == "red" { return ["酒红", "burgundy"].contains(name) ? "酒红" : nil }
        if isShoe {
            if family == "white" && ["米白", "象牙白", "奶油白", "ivory", "offwhite"].contains(name) { return "米白" }
            if family == "brown" {
                if ["深棕", "咖啡", "darkbrown"].contains(name) { return "深棕" }
                if ["浅棕", "lightbrown"].contains(name) { return "浅棕" }
                return nil
            }
            if family == "blue" { return ["藏青", "navy"].contains(name) ? "藏青" : nil }
        }
        return generalLabel(family)
    }

    private static func matrixLookup(_ matrix: [[Int]], rows: [String], cols: [String], row: String?, col: String?) -> Int? {
        guard let row, let col, let y = rows.firstIndex(of: row), let x = cols.firstIndex(of: col) else { return nil }
        return matrix[y][x]
    }

    private static func meets(_ area: Double, _ threshold: Double) -> Bool {
        area + 1e-8 >= threshold
    }

    /// Evaluates color harmony for `[tops (inner->outer), bottom, shoes]`.
    /// Returns `true` (✓), `false` (×), or `nil` (incomplete color data -> hide icon).
    static func evaluate(items: [StudioGarment], rules: WardrobeColorRules = WardrobeColorRules(), closed: Bool = false) -> Bool? {
        let n = items.count - 2
        guard n >= 1, n <= 3 else { return nil }
        for (idx, item) in items.enumerated() {
            let expected: StudioCategory = idx < n ? .top : (idx == n ? .bottom : .shoes)
            if item.category != expected { return nil }
        }

        let weights = visibleWeights(topCount: n, closed: closed)
        struct Group { var family: String; var weight: Double; var vivid: Double }
        struct Part { let color: GarmentColorComponent; let family: String; let area: Double; let index: Int }

        var groups: [String: Group] = [:]
        var parts: [Part] = []

        for (idx, item) in items.enumerated() {
            guard weights[idx] > 0 else { continue }
            guard let colors = palette(for: item) else { return nil }
            for c in colors {
                let family = knownFamily(c.family) ?? c.family.trimmingCharacters(in: .whitespaces).lowercased()
                var g = groups[family] ?? Group(family: family, weight: 0, vivid: 0)
                let area = weights[idx] * c.ratio
                g.weight += area
                if isVivid(c.hex, rules: rules) { g.vivid += area }
                groups[family] = g
                parts.append(Part(color: c, family: family, area: area, index: idx))
            }
        }

        guard let topPart = parts.filter({ $0.index < n }).max(by: { $0.area < $1.area }),
              let pantPart = parts.filter({ $0.index == n }).max(by: { $0.area < $1.area }),
              let shoePart = parts.filter({ $0.index == n + 1 }).max(by: { $0.area < $1.area }) else {
            return nil
        }

        let allGroups = Array(groups.values)
        let isGroupVivid: (Group) -> Bool = { meets($0.vivid, rules.vividArea) }
        let isConflict: (Int?, Group?, Group?) -> Bool = { val, a, b in
            guard val == 0, let a, let b else { return false }
            return meets(a.weight, rules.conflictArea) && meets(b.weight, rules.conflictArea) && (isGroupVivid(a) || isGroupVivid(b))
        }

        let anchor = standardPant(for: items[n])?.rawValue
        let pairChecks: [(Int?, Group?, Group?)] = [
            (matrixLookup(topMatrix, rows: pantNames, cols: topNames, row: anchor, col: specificLabel(color: topPart.color, family: topPart.family, isShoe: false)), groups[pantPart.family], groups[topPart.family]),
            (matrixLookup(shoeMatrix, rows: pantNames, cols: shoeNames, row: anchor, col: specificLabel(color: shoePart.color, family: shoePart.family, isShoe: true)), groups[pantPart.family], groups[shoePart.family]),
            (matrixLookup(generalMatrix, rows: generalNames, cols: generalNames, row: generalLabel(topPart.family), col: generalLabel(shoePart.family)), groups[topPart.family], groups[shoePart.family]),
        ]

        var materialConflict = pairChecks.contains { isConflict($0.0, $0.1, $0.2) }
        if !materialConflict {
            outer: for i in 0..<allGroups.count {
                for j in (i + 1)..<allGroups.count {
                    let a = allGroups[i], b = allGroups[j]
                    let val = matrixLookup(generalMatrix, rows: generalNames, cols: generalNames, row: generalLabel(a.family), col: generalLabel(b.family))
                    if isConflict(val, a, b) {
                        materialConflict = true
                        break outer
                    }
                }
            }
        }

        let significantCount = allGroups.filter { meets($0.weight, rules.countArea) }.count
        let vividCount = allGroups.filter(isGroupVivid).count
        return significantCount <= 3 && vividCount <= 1 && !materialConflict
    }

    static func swiftUIColor(hex: String?) -> Color {
        guard let hex, validHex(hex), let val = Int(hex.dropFirst(), radix: 16) else {
            return Color.secondary.opacity(0.25)
        }
        return Color(
            red: Double((val >> 16) & 0xFF) / 255.0,
            green: Double((val >> 8) & 0xFF) / 255.0,
            blue: Double(val & 0xFF) / 255.0
        )
    }
}
