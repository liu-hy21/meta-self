#if TODAY_CHECKS && targetEnvironment(simulator)
import MetaSelfCore
import UIKit

/// Compiled only in the isolated simulator check. No Keychain or live account.
@MainActor
enum TodaySimulatorChecks {
    static func run() async throws -> (SavedSession, OfflineStore, APIClient) {
        let scope = "today-check-" + UUID().uuidString
        let server = URL(string: "http://127.0.0.1:1")!
        let decoder = JSONDecoder()
        let account = try decoder.decode(AccountProfile.self, from: Data(#"{"id":"fixture","email":"fixture@example.invalid","timezone":"UTC"}"#.utf8))
        let credentials = try decoder.decode(MobileCredentials.self, from: Data(#"{"accessToken":"","refreshToken":"","accessExpiresAt":4000000000,"refreshExpiresAt":4000000000}"#.utf8))
        let saved = SavedSession(server: server, account: account, credentials: credentials, storageScope: scope)
        let offline = try OfflineStore(scope: scope, root: FileManager.default.temporaryDirectory)
        let api = try APIClient(baseURL: server).usingOfflineStore(offline).disallowingNetwork(true)
        let studio = WardrobeStudioStore.shared
        var garments: [StudioGarment] = []
        for (category, name, symbol, color) in [
            (WardrobeCategory.top, "燕麦色内搭", "tshirt.fill", UIColor.systemBrown),
            (.top, "藏青衬衫", "tshirt.fill", .systemIndigo),
            (.outerwear, "灰夹克", "jacket.fill", .systemGray),
            (.trousers, "深灰直筒裤", "pants", .darkGray),
            (.shoes, "白色休闲鞋", "shoe.fill", .lightGray)
        ] {
            let bytes = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 240)).jpegData(withCompressionQuality: 0.9) { ctx in
                UIColor.systemGray6.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 240, height: 240))
                if category == .trousers {
                    let legs = UIBezierPath()
                    legs.move(to: CGPoint(x: 72, y: 24))
                    for (x, y) in [(168, 24), (179, 216), (131, 216), (120, 92), (109, 216), (61, 216)] {
                        legs.addLine(to: CGPoint(x: x, y: y))
                    }
                    legs.close()
                    color.setFill()
                    legs.fill()
                } else {
                    let icon = UIImage(systemName: symbol) ?? UIImage(systemName: "hanger")!
                    icon.withTintColor(color, renderingMode: .alwaysOriginal).draw(in: CGRect(x: 36, y: 36, width: 168, height: 168))
                }
            }
            let records = try await api.addWardrobeItems(category: category, season: .transitional, name: name, photos: [WardrobePhoto(bytes: bytes, format: .jpeg)])
            let item = records[0]
            var attrs = WardrobeItemAttributes()
            attrs.seasonText = "四季"
            if category == .outerwear { attrs.thickness = .thickish }
            studio.saveAttributes(attrs, for: item.id)
            garments.append(StudioGarment(base: item, attrs: attrs))
        }
        let weather = TodayWeather(low: 14, high: 24, rain: true)
        func outfits(_ list: [StudioGarment], _ forecast: TodayWeather? = nil) -> [[String]] {
            TodayEngine.recommend(garments: list, guide: studio.guide, colors: studio.colorRules,
                                  saved: [], history: [], day: "2026-04-15", season: .spring,
                                  weather: forecast ?? weather).map(\.ids)
        }
        let pair = outfits(garments)
        precondition(pair.count == 2 && pair[0] != pair[1])
        precondition(pair == outfits(Array(garments.reversed())))
        precondition(pair.allSatisfy { $0.count == 4 && $0[1] == garments[2].id && Set($0).count == 4 })
        precondition(outfits(Array(garments.dropLast())).isEmpty)
        precondition(outfits(garments, TodayWeather(low: 29, high: 33, rain: false)).first?.count == 3)
        var attrs = garments[0].attrs
        attrs.status = .wishlist
        var reduced = garments
        reduced[0] = StudioGarment(base: garments[0].base, attrs: attrs)
        precondition(outfits(reduced).count == 1 && !outfits(reduced)[0].contains(garments[0].id))
        var pants = garments[3].attrs
        pants.fit = "紧身"
        reduced[3] = StudioGarment(base: garments[3].base, attrs: pants)
        precondition(outfits(reduced).isEmpty)
        precondition(TodayWeather(low: 12, high: 24, rain: false).layers.first == 2)
        precondition(TodayWeather(low: 3, high: 8, rain: false).layers.first == 3)
        try checkHours()
        let storage = TodayStorage(scope: scope)
        for ids in pair {
            storage.confirm(TodayChoice(day: "2001-01-01", ids: ids, weather: weather))
        }
        precondition(storage.history.count == 1 && storage.history.first?.ids == pair[1])
        precondition(TodayStorage(scope: scope + ".other").history.isEmpty)
        let day = TodayDay(date: .now, zone: .current)
        storage.saveForecast(StoredForecast(day: day.key, zone: day.zone.identifier, location: "测试城市",
                                             weather: weather, fetched: .now))
        if ProcessInfo.processInfo.arguments.contains("-inbox-fixture") {
            let idea = try await api.addIdea(text: "把想到的第一句话留住。")
            let pending = await offline.status().pending.first { $0.id == idea.id }
            precondition(pending.map { IdeaAssetSyncSupport.text.allows($0) } == true)
            precondition(pending.map { IdeaAssetSyncSupport.image.allows($0) } == false)
            let reopened = try OfflineStore(scope: scope, root: FileManager.default.temporaryDirectory)
            let reopenedClient = api.usingOfflineStore(reopened).disallowingNetwork(true)
            let retained = try await reopenedClient.ideaAssets(accessToken: "")
            precondition(retained.contains { $0.id == idea.id && !$0.hasImage })
            let quote = try decoder.decode(PlayQuote.self, from: Data(
                #"{"id":"fixture-quote","category":"OTHER","text":"有些答案是在路上找到的。","createdAt":0}"#.utf8
            ))
            InboxScheduler.shared.seedSimulatorInbox(scope: scope, idea: idea, quote: quote)
        }
        return (saved, offline, api)
    }

    private static func checkHours() throws {
        let zone = TimeZone(identifier: "Asia/Shanghai")!
        let midnight = Date(timeIntervalSince1970: 16 * 3600)
        let hours = (0..<24).map { midnight.timeIntervalSince1970 + Double($0 * 3600) }
        var temps = [Double?](repeating: 20, count: 24)
        temps[2] = -5
        temps[7] = 12
        temps[20] = 22
        var rain = [Double?](repeating: 0, count: 24)
        rain[13] = 60
        let data = TodayForecastAPI.Response.Hours(time: hours, apparent_temperature: temps,
                                                  precipitation_probability: rain, precipitation: [])
        let missing = TodayForecastAPI.Response(timezone: zone.identifier, hourly: data)
        precondition((try? missing.summary(at: midnight, name: "测试")) == nil)
        let valid = TodayForecastAPI.Response.Hours(time: hours, apparent_temperature: temps,
                                                   precipitation_probability: rain, precipitation: rain.map { _ in 0 })
        let result = try TodayForecastAPI.Response(timezone: zone.identifier, hourly: valid)
            .summary(at: midnight, name: "测试")
        precondition(result.day == "1970-01-02")
        precondition(result.weather == TodayWeather(low: 12, high: 22, rain: true))
        precondition(result.valid(at: midnight.addingTimeInterval(300)))
        precondition(!result.valid(at: midnight.addingTimeInterval(6 * 3600)))
    }
}
#endif
