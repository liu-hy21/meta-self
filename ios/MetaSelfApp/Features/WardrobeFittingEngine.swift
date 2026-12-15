import Foundation

/// Exact 1:1 port of Wardrobe season filtering & multi-layer fitting rules (`season.ts` + `fitting.ts`).
enum WardrobeFittingEngine {
    enum Slot: String, CaseIterable, Codable, Hashable {
        case single = "单穿"
        case inner = "内层"
        case middle = "中层"
        case outer = "外套"
        case bottom = "裤装"
        case shoes = "鞋履"

        var category: StudioCategory {
            switch self {
            case .bottom: .bottom
            case .shoes: .shoes
            default: .top
            }
        }

        var topLayer: TopLayer? {
            switch self {
            case .single: .single
            case .inner: .inner
            case .middle: .middle
            case .outer: .outer
            case .bottom, .shoes: nil
            }
        }
    }

    struct RowState: Codable, Equatable {
        var id: String = ""
        var filter: String = "全部"
        var locked: Bool = false
        var waiting: Bool = false
    }

    struct FittingState: Codable, Equatable {
        var count: Int = 1 // 1, 2, or 3
        var focus: TopLayer = .single
        var rows: [Slot: RowState] = Dictionary(uniqueKeysWithValues: Slot.allCases.map { ($0, RowState()) })

        func row(_ slot: Slot) -> RowState {
            rows[slot] ?? RowState()
        }

        mutating func setRow(_ slot: Slot, _ value: RowState) {
            rows[slot] = value
        }
    }

    struct FittingBook: Codable, Equatable {
        var season: StudioSeason = .current
        var history: [StudioSeason: FittingState] = [:]
    }

    struct ResolvedFitting {
        let state: FittingState
        let roles: [TopLayer]
        let chosen: [Slot: StudioGarment]
        let visibleSlots: [Slot]
        let lists: [[StudioGarment]] // corresponds 1:1 with visibleSlots: [focus, .bottom, .shoes]
        let selectedItems: [StudioGarment] // ordered inner->outer, bottom, shoes
        let issue: String
        let ready: Bool
        let topFilters: [String]
    }

    static func arrangement(for count: Int) -> [TopLayer] {
        switch count {
        case 2: [.inner, .outer]
        case 3: [.inner, .middle, .outer]
        default: [.single]
        }
    }

    static func counts(for season: StudioSeason) -> [Int] {
        season == .summer ? [1, 2] : [1, 2, 3]
    }

    static func sleeve(of item: StudioGarment) -> SleeveLength? {
        if let s = item.attrs.sleeve { return s }
        if item.name.contains("短袖") { return .short }
        if item.name.contains("长袖") { return .long }
        return nil
    }

    static func weightRank(of item: StudioGarment) -> Int {
        if item.subcategory == "羽绒服" || item.name.contains("羽绒服") {
            return GarmentThickness.heaviest.rank
        }
        return item.attrs.thickness?.rank ?? -1
    }

    static func subGroup(of item: StudioGarment) -> String? {
        item.subcategory == "羽绒服" ? "外套" : item.subcategory
    }

    static func isAvailable(_ item: StudioGarment, in season: StudioSeason, role: TopLayer? = nil) -> Bool {
        guard item.effectiveSeasons.contains(season) else { return false }
        if item.category != .top {
            if role != nil { return false }
            if item.category == .shoes { return true }
            let isShort = item.attrs.trouserLength == .shorts
                || (item.attrs.trouserLength == nil && (item.attrs.length == "短裤" || item.name.contains("短裤")))
            return !(season == .winter && isShort)
        }
        guard let role else {
            return TopLayer.allCases.contains { isAvailable(item, in: season, role: $0) }
        }
        if let wear = item.attrs.wear, !wear.isEmpty {
            if !StudioSeason.parse(wear[role.rawValue]).contains(season) { return false }
        } else if let sub = subGroup(of: item) {
            if (sub == "外套") != (role == .outer) { return false }
        }
        if sleeve(of: item) == .short && (role != .single || season == .winter) { return false }
        let w = weightRank(of: item)
        if w == GarmentThickness.heaviest.rank && (season != .winter || role != .outer) { return false }
        if season == .summer && (role == .middle || w > 0) { return false }
        if season == .winter && role == .outer && w == 0 { return false }
        return true
    }

    static func layerIssues(tops: [StudioGarment?], season: StudioSeason) -> String {
        guard tops.count == 3 else { return "" }
        if season == .summer { return "夏季最多穿两件上装" }
        let w = tops.map { $0.map(weightRank(of:)) ?? -1 }
        let roles = arrangement(for: 3)
        for (a, b) in [(0, 1), (1, 2), (0, 2)] {
            if w[a] >= 0 && w[b] >= 0 && w[a] > w[b] {
                return "\(roles[a].rawValue)比\(roles[b].rawValue)厚，请更换其中一件"
            }
        }
        if w[2] >= 0 && w[2] < GarmentThickness.thickish.rank {
            return "三件叠穿时，请选择偏厚或更厚的外套"
        }
        return ""
    }

    static func options(from items: [StudioGarment], season: StudioSeason, slot: Slot) -> [StudioGarment] {
        items.filter { $0.category == slot.category && isAvailable($0, in: season, role: slot.topLayer) }
    }

    private static func matchesFilter(_ item: StudioGarment, _ filter: String) -> Bool {
        filter == "全部" || subGroup(of: item) == filter
    }

    static func resolve(items: [StudioGarment], season: StudioSeason, source: FittingState) -> ResolvedFitting {
        var f = source
        if !counts(for: season).contains(f.count) { f.count = 1 }
        let roles = arrangement(for: f.count)
        if !roles.contains(f.focus) { f.focus = roles[0] }

        let keys: [Slot] = roles.map { Slot(rawValue: $0.rawValue)! } + [.bottom, .shoes]
        var used = Set<String>()
        var chosen: [Slot: StudioGarment] = [:]
        var pool: [Slot: [StudioGarment]] = [:]

        for k in keys {
            var row = f.row(k)
            pool[k] = options(from: items, season: season, slot: k)
            if !k.category.subcategories.contains(row.filter) { row.filter = "全部" }
            if let item = pool[k]?.first(where: { $0.id == row.id && matchesFilter($0, row.filter) }), !used.contains(item.id) {
                chosen[k] = item
                used.insert(item.id)
                row.waiting = false
            } else {
                row.id = ""
                row.locked = false
            }
            f.setRow(k, row)
        }

        for k in keys {
            var row = f.row(k)
            if chosen[k] == nil && !row.waiting {
                if let item = pool[k]?.first(where: { matchesFilter($0, row.filter) && !used.contains($0.id) }) {
                    chosen[k] = item
                    row.id = item.id
                    used.insert(item.id)
                }
            }
            f.setRow(k, row)
        }

        let focusSlot = Slot(rawValue: f.focus.rawValue)!
        let visibleSlots: [Slot] = [focusSlot, .bottom, .shoes]
        let lists: [[StudioGarment]] = visibleSlots.map { k in
            let row = f.row(k)
            return (pool[k] ?? []).filter { item in
                matchesFilter(item, row.filter) && (!used.contains(item.id) || chosen[k]?.id == item.id)
            }
        }

        let tops = roles.map { chosen[Slot(rawValue: $0.rawValue)!] }
        let selectedItems = keys.compactMap { chosen[$0] }
        let issue = layerIssues(tops: tops, season: season)
        let focusPool = pool[focusSlot] ?? []
        let topFilters = StudioCategory.top.subcategories.filter { g in focusPool.contains { matchesFilter($0, g) } }

        return ResolvedFitting(
            state: f,
            roles: roles,
            chosen: chosen,
            visibleSlots: visibleSlots,
            lists: lists,
            selectedItems: selectedItems,
            issue: issue,
            ready: issue.isEmpty && selectedItems.count == keys.count,
            topFilters: topFilters
        )
    }

    static func changeCount(view: ResolvedFitting, season: StudioSeason, to count: Int) -> FittingState {
        var next = view.state
        let old = next.count
        guard count != old, counts(for: season).contains(count) else { return next }
        next.count = count
        if count == 1 {
            next.focus = .single
            if next.row(.single).id.isEmpty, let inner = view.chosen[.inner], isAvailable(inner, in: season, role: .single) {
                next.setRow(.single, RowState(id: inner.id))
            }
        } else {
            next.focus = count == 3 ? .middle : .outer
            if old == 1 {
                if let single = view.chosen[.single] {
                    if sleeve(of: single) == .short {
                        if !next.row(.inner).locked {
                            next.setRow(.inner, RowState(waiting: true))
                        }
                        next.focus = .inner
                    } else if isAvailable(single, in: season, role: .inner),
                              !next.row(.inner).locked,
                              next.row(.outer).id != single.id,
                              next.row(.middle).id != single.id {
                        next.setRow(.inner, RowState(id: single.id))
                    }
                }
            }
            if count == 3 && next.row(.middle).id.isEmpty {
                var mid = next.row(.middle)
                mid.waiting = true
                next.setRow(.middle, mid)
            }
        }
        return next
    }

    static func switchSeason(book: FittingBook, view: ResolvedFitting, to season: StudioSeason, items: [StudioGarment]) -> FittingBook {
        guard book.season != season else { return book }
        let previous = book.history[season]
        var next = previous ?? view.state
        if previous == nil {
            if season == .summer && next.count == 3 {
                next.count = 1
                next.focus = .single
            }
            for k in Slot.allCases {
                let choices = options(from: items, season: season, slot: k)
                if !choices.contains(where: { $0.id == next.row(k).id }) {
                    next.setRow(k, RowState())
                }
            }
            if season == .summer && next.count == 1 && next.row(.single).id.isEmpty {
                let shortTop = options(from: items, season: season, slot: .single).first { sleeve(of: $0) == .short }
                if let id = shortTop?.id { next.setRow(.single, RowState(id: id)) }
            }
        }
        var updatedHistory = book.history
        updatedHistory[book.season] = view.state
        updatedHistory[season] = resolve(items: items, season: season, source: next).state
        return FittingBook(season: season, history: updatedHistory)
    }

    static func recreate(outfit: WardrobeOutfitRecord) -> FittingState {
        let count = max(1, min(3, outfit.tops.count))
        var f = FittingState(count: count, focus: count == 1 ? .single : .outer)
        let roles = arrangement(for: count)
        for (idx, role) in roles.enumerated() where idx < outfit.tops.count {
            f.setRow(Slot(rawValue: role.rawValue)!, RowState(id: outfit.tops[idx]))
        }
        f.setRow(.bottom, RowState(id: outfit.bottom))
        f.setRow(.shoes, RowState(id: outfit.shoes))
        return f
    }
}
