import Foundation
import MetaSelfCore

struct TodayDay: Equatable {
    let key: String
    let zone: TimeZone
    let season: StudioSeason

    init(date: Date, zone: TimeZone) {
        self.zone = zone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let month = calendar.component(.month, from: date)
        key = String(format: "%04d-%02d-%02d", calendar.component(.year, from: date),
                     month, calendar.component(.day, from: date))
        switch month {
        case 3...5: season = .spring
        case 6...8: season = .summer
        case 9...11: season = .autumn
        default: season = .winter
        }
    }
}

struct TodayWeather: Codable, Equatable {
    let low: Int
    let high: Int
    let rain: Bool

    // Whole daytime window, not the temperature at the instant the app opens.
    var layers: [Int] {
        switch low {
        case ..<8: [3, 2]
        case 8..<13: high >= 21 ? [2, 3] : [3, 2]
        case 13..<18: [2]
        case 18..<23: high - low >= 6 ? [2, 1] : [1, 2]
        default: [1]
        }
    }

    func hint(layers: Int) -> String {
        if rain { return "有雨，出门带伞。" }
        if high - low >= 8 && layers > 1 { return "早晚温差大，热了脱外套。" }
        if low < 8 { return "早晚冷，注意保暖。" }
        return ""
    }
}

struct TodayOutfit: Identifiable {
    let items: [StudioGarment] // inner → outer, trousers, shoes
    var ids: [String] { items.map(\.id) }
    var id: String { ids.joined(separator: "|") }
}

struct TodayChoice: Codable, Equatable {
    let day: String
    let ids: [String]
    let weather: TodayWeather?
}

enum TodayEngine {
    private typealias Fitting = WardrobeFittingEngine

    static func eligible(_ g: StudioGarment, guide: WardrobeStyleGuide) -> Bool {
        guard g.status == .owned, !g.effectiveSeasons.isEmpty else { return false }
        if g.attrs.categoryOverride == nil && [.hat, .other, .accessories].contains(g.base.category) { return false }
        let fit = g.attrs.fit ?? ""
        return !guide.fits.contains {
            $0.category == g.category && $0.status == "排除" && !$0.fitName.isEmpty && fit.contains($0.fitName)
        }
    }

    static func recommend(garments: [StudioGarment], guide: WardrobeStyleGuide, colors: WardrobeColorRules,
                          saved: [WardrobeOutfitRecord], history: [TodayChoice], day: String,
                          season: StudioSeason, weather: TodayWeather?) -> [TodayOutfit] {
        let owned = garments.filter { eligible($0, guide: guide) }.sorted { $0.id < $1.id }
        let byID = Dictionary(owned.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let past = history.filter { $0.day < day }
        let liked = saved.filter(\.confirmed).map { $0.tops + [$0.bottom, $0.shoes] }
        let preference = Preference(past: past, liked: liked, items: byID, weather: weather)
        let layers = weather?.layers ?? (season == .winter ? [3, 2] : season == .summer ? [1] : [2, 1])
        let seasons = matchingSeasons(season, weather: weather)
        var random = DailyRandom(day: day)
        var scores: [String: (outfit: TodayOutfit, score: Double)] = [:]

        for (seasonIndex, climate) in seasons.enumerated() {
            for (layerIndex, count) in layers.enumerated() where Fitting.counts(for: climate).contains(count) {
                if Task.isCancelled { return [] }
                let roles = Fitting.arrangement(for: count)
                var pools = roles.map { role in
                    owned.filter { Fitting.isAvailable($0, in: climate, role: role) && suitable($0, role, weather) }
                }
                pools.append(owned.filter {
                    $0.category == .bottom && Fitting.isAvailable($0, in: climate)
                        && !((weather?.low ?? 25) < 18 && ($0.attrs.trouserLength == .shorts || $0.name.contains("短裤")))
                })
                pools.append(owned.filter { $0.category == .shoes && Fitting.isAvailable($0, in: climate) })
                guard pools.allSatisfy({ !$0.isEmpty }) else { continue }
                let allowed = pools.map { Set($0.map(\.id)) }

                func consider(_ items: [StudioGarment]) {
                    let outfit = TodayOutfit(items: items)
                    guard scores[outfit.id] == nil, Set(outfit.ids).count == items.count else { return }
                    let tops = Array(items.prefix(count))
                    guard Fitting.layerIssues(tops: tops, season: climate).isEmpty else { return }
                    let weights = tops.map { Fitting.weightRank(of: $0) }.filter { $0 >= 0 }
                    guard weights == weights.sorted() else { return }
                    let harmony = WardrobeColorHarmony.evaluate(items: items, rules: colors)
                    guard harmony != false else { return }

                    let pants = items[count], shoes = items[count + 1]
                    let thermal = thermalScore(tops, weather: weather, primary: layerIndex == 0, seasonal: seasonIndex == 0)
                    let style = styleScore(items, guide: guide)
                    let color = (harmony == true ? 14.0 : 6.0) + pairScore(pants, shoes, guide)
                    let score = thermal + style + color + preference.score(outfit)
                    scores[outfit.id] = (outfit, score)
                }

                // Always test known combinations before bounding the cross-product.
                for ids in liked + past.prefix(30).map(\.ids) where ids.count == pools.count {
                    if ids.indices.allSatisfy({ allowed[$0].contains(ids[$0]) }) {
                        consider(ids.compactMap { byID[$0] })
                    }
                }
                let limit = 640
                let total = pools.reduce(1) { min(limit + 1, $0 * $1.count) }
                for index in 0..<min(total, limit) {
                    if index.isMultiple(of: 32), Task.isCancelled { return [] }
                    var cursor = index
                    let items = pools.map { choices -> StudioGarment in
                        defer { cursor /= choices.count }
                        let pick = total > limit ? random.index(choices.count) : cursor % choices.count
                        return choices[pick]
                    }
                    consider(items)
                }
            }
            if scores.count >= 2 { break }
        }

        // Randomness only breaks near ties. Stable across launches and server ordering.
        let ranked = scores.keys.sorted().compactMap { scores[$0] }.map { entry in
            (entry.outfit, entry.score + Double(random.index(601)) / 100)
        }
        guard let first = ranked.max(by: { $0.1 < $1.1 }) else { return [] }
        let primary = Set(first.0.ids)
        let alternative = ranked.filter { Set($0.0.ids) != primary }.max { a, b in
            a.1 - Double(primary.intersection(a.0.ids).count * 3)
                < b.1 - Double(primary.intersection(b.0.ids).count * 3)
        }
        return [first.0] + (alternative.map { [$0.0] } ?? [])
    }

    private static func matchingSeasons(_ season: StudioSeason, weather: TodayWeather?) -> [StudioSeason] {
        guard let weather else { return [season] }
        let transition: [StudioSeason] = season == .spring || season == .summer ? [.spring, .autumn] : [.autumn, .spring]
        switch weather.low {
        case ..<8: return [.winter]
        case 8..<13: return [.winter] + transition
        case 13..<18: return transition + [.winter]
        case 18..<23: return transition + [.summer]
        case 23..<28: return [.summer] + transition
        default: return [.summer]
        }
    }

    private static func suitable(_ g: StudioGarment, _ role: TopLayer, _ weather: TodayWeather?) -> Bool {
        // An unclassified shirt may be worn alone or inside, never invent an outer layer.
        if role == .outer && Fitting.subGroup(of: g) != "外套" && g.attrs.wear?[role.rawValue] == nil { return false }
        guard let weather else { return true }
        let weight = Fitting.weightRank(of: g)
        if weather.low >= 23 && weight > 1 { return false }
        if weather.low >= 18 && weight >= 3 { return false }
        if weather.low >= 13 && weight >= 4 { return false }
        if weather.low < 13 && role == .outer && weight == 0 { return false }
        if weather.low < 8 && role == .outer && weight == 1 { return false }
        if weather.low < 21 && Fitting.sleeve(of: g) == .short { return false }
        return true
    }

    private static func thermalScore(_ tops: [StudioGarment], weather: TodayWeather?, primary: Bool, seasonal: Bool) -> Double {
        var result = 35.0 - (primary ? 0 : 6) - (seasonal ? 0 : 3)
        guard let weather, let outer = tops.last else { return result }
        let target = weather.low < 8 ? 3 : weather.low < 13 ? 2 : weather.low < 20 ? 1 : 0
        let rank = Fitting.weightRank(of: outer)
        result -= rank < 0 ? 3 : Double(abs(target - rank) * 4)
        if weather.low >= 28 && Fitting.sleeve(of: outer) != .short { result -= 5 }
        if weather.rain && outer.attrs.material?.contains("防水") == true { result += 2 }
        return min(result, 35)
    }

    private static func styleScore(_ items: [StudioGarment], guide: WardrobeStyleGuide) -> Double {
        let matches = items.filter { item in
            guide.fits.contains { rule in
                rule.category == item.category && rule.status == "首选" &&
                rule.fitName.components(separatedBy: "或").contains { (item.attrs.fit ?? "").contains($0) }
            }
        }
        return min(25, 10 + Double(matches.count * 5))
    }

    private static func pairScore(_ pants: StudioGarment, _ shoes: StudioGarment, _ guide: WardrobeStyleGuide) -> Double {
        let pantName = WardrobeColorHarmony.standardPant(for: pants)?.rawValue
        let shoeName = shoes.colorName?.replacingOccurrences(of: "色", with: "")
        guard let p = guide.palette.first(where: { $0.category == .bottom && $0.name == pantName }),
              let s = guide.palette.first(where: { $0.category == .shoes && $0.name.replacingOccurrences(of: "色", with: "") == shoeName }),
              let cell = guide.compatibility.first(where: { $0.pantsColorId == p.id && $0.shoeColorId == s.id }) else { return 2 }
        return cell.level == 2 ? 6 : 0
    }

    private struct Preference {
        var frequency: [String: Int] = [:]
        var pairs: [[String]: Int] = [:]
        var recent: Set<String> = []
        var saved: Set<[String]> = []
        var preferredLayers: [Int: Int] = [:]

        init(past: [TodayChoice], liked: [[String]], items: [String: StudioGarment], weather: TodayWeather?) {
            saved = Set(liked)
            recent = Set(past.prefix(2).flatMap(\.ids))
            for choice in past.prefix(60) {
                if let key = Self.pairKey(choice.ids.suffix(2).compactMap({ items[$0] })) {
                    pairs[key, default: 0] += 1
                }
                for id in choice.ids {
                    frequency[id, default: 0] += 1
                    if let g = items[id] {
                        for feature in Self.features(g) { frequency[feature, default: 0] += 1 }
                    }
                }
                if let low = weather?.low, let old = choice.weather?.low, abs(low - old) <= 3 {
                    preferredLayers[choice.ids.count - 2, default: 0] += 1
                }
            }
        }

        static func features(_ g: StudioGarment) -> [String] {
            [g.colorName, g.attrs.fit].compactMap { $0 }.filter { !$0.isEmpty }.map { g.category.rawValue + ":" + $0 }
        }

        static func pairKey(_ garments: [StudioGarment]) -> [String]? {
            guard garments.count == 2, let pant = WardrobeColorHarmony.standardPant(for: garments[0]),
                  let shoe = garments[1].colorName, !shoe.isEmpty else { return nil }
            return [pant.rawValue, shoe]
        }

        func score(_ outfit: TodayOutfit) -> Double {
            let affinity = outfit.items.reduce(0.0) { sum, item in
                let hits = ([item.id] + Self.features(item)).map { frequency[$0, default: 0] }.max() ?? 0
                return sum + Double(min(hits, 6))
            } / Double(outfit.items.count)
            let layers = preferredLayers[outfit.items.count - 2, default: 0]
            let pair = Self.pairKey(Array(outfit.items.suffix(2))).flatMap { pairs[$0] } ?? 0
            let learned = min(10, affinity + Double(min(layers, 3) + min(pair, 3)) + (saved.contains(outfit.ids) ? 6 : 0))
            let overlap = Double(recent.intersection(outfit.ids).count) / Double(outfit.items.count)
            return learned + 10 * (1 - overlap)
        }
    }

    // FNV-1a day seed, then SplitMix64. Swift's hashValue changes per process.
    private struct DailyRandom {
        var state: UInt64
        init(day: String) {
            state = day.utf8.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        }
        mutating func index(_ count: Int) -> Int {
            state &+= 0x9e3779b97f4a7c15
            var v = state
            v = (v ^ (v >> 30)) &* 0xbf58476d1ce4e5b9
            v = (v ^ (v >> 27)) &* 0x94d049bb133111eb
            return Int((v ^ (v >> 31)) % UInt64(count))
        }
    }
}
