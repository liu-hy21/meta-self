import CoreLocation
import CryptoKit
import Foundation
import Observation

struct StoredForecast: Codable, Equatable {
    let day: String
    let zone: String
    let location: String
    let weather: TodayWeather
    let fetched: Date

    func valid(at date: Date) -> Bool {
        guard let tz = TimeZone(identifier: zone) else { return false }
        let age = date.timeIntervalSince(fetched)
        return age >= 0 && age < 6 * 3600 && TodayDay(date: date, zone: tz).key == day
    }
}

struct TodayStorage {
    private let prefix: String
    init(scope: String) {
        prefix = "today.v1." + SHA256.hash(data: Data(scope.utf8)).map { String(format: "%02x", $0) }.joined() + "."
    }

    private func read<T: Decodable>(_ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: prefix + key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func write<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: prefix + key)
        }
    }

    var place: TodayPlace? { read("place") }
    var forecast: StoredForecast? { read("forecast") }
    var history: [TodayChoice] { read("choices") ?? [] }

    func saveForecast(_ value: StoredForecast) { write(value, "forecast") }
    func clearPlace() {
        UserDefaults.standard.removeObject(forKey: prefix + "place")
        UserDefaults.standard.removeObject(forKey: prefix + "forecast")
    }
    func select(_ place: TodayPlace) {
        UserDefaults.standard.removeObject(forKey: prefix + "forecast")
        write(place, "place")
    }

    func confirm(_ choice: TodayChoice) {
        let previous = history.filter { $0.day != choice.day }
        write([choice] + Array(previous.prefix(89)), "choices")
    }
}

enum TodayPlace: Codable, Equatable {
    case nearby
    case city(name: String, latitude: Double, longitude: Double, zone: String?)
}

enum TodayForecastAPI {
    struct City: Decodable, Identifiable {
        let id: Int
        let name: String
        let admin1: String?
        let country: String?
        let latitude: Double
        let longitude: Double
        let timezone: String?
    }

    struct Search: Decodable { let results: [City]? }

    static func cities(_ text: String) async throws -> [City] {
        let response: Search = try await request(host: "geocoding-api.open-meteo.com", path: "/v1/search",
                                                 parameters: ["name": text, "language": "zh", "count": "6"])
        return response.results ?? []
    }

    struct Response: Decodable {
        struct Hours: Decodable {
            let time: [TimeInterval]
            let apparent_temperature: [Double?]
            let precipitation_probability: [Double?]
            let precipitation: [Double?]
        }
        let timezone: String
        let hourly: Hours

        func summary(at now: Date, name: String) throws -> StoredForecast {
            guard let zone = TimeZone(identifier: timezone) else { throw URLError(.cannotParseResponse) }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let h = hourly
            guard [h.apparent_temperature.count, h.precipitation.count, h.precipitation_probability.count]
                .allSatisfy({ $0 == h.time.count }) else { throw URLError(.cannotParseResponse) }
            var temperatures: [Double] = []
            var rain = false
            for (i, unix) in h.time.enumerated() {
                let date = Date(timeIntervalSince1970: unix)
                guard calendar.isDate(now, inSameDayAs: date),
                      (7...20).contains(calendar.component(.hour, from: date)) else { continue }
                if let value = h.apparent_temperature[i] { temperatures.append(value) }
                if (h.precipitation_probability[i] ?? 0) >= 50 || (h.precipitation[i] ?? 0) >= 0.2 { rain = true }
            }
            guard temperatures.count >= 10, let low = temperatures.min(), let high = temperatures.max(),
                  low > -150, high < 150 else { throw URLError(.cannotParseResponse) }
            let weather = TodayWeather(low: Int(low.rounded()), high: Int(high.rounded()), rain: rain)
            return StoredForecast(day: TodayDay(date: now, zone: zone).key, zone: timezone,
                                  location: name, weather: weather, fetched: now)
        }
    }

    static func forecast(lat: Double, lon: Double, name: String) async throws -> StoredForecast {
        let response: Response = try await request(host: "api.open-meteo.com", path: "/v1/forecast", parameters: [
            "latitude": String((lat * 10).rounded() / 10), "longitude": String((lon * 10).rounded() / 10),
            "hourly": "apparent_temperature,precipitation_probability,precipitation",
            "timeformat": "unixtime", "timezone": "auto", "forecast_days": "2"
        ])
        return try response.summary(at: .now, name: name)
    }

    private static func request<T: Decodable>(host: String, path: String, parameters: [String: String]) async throws -> T {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = host
        parts.path = path
        parts.queryItems = parameters.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = parts.url else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 9))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

@MainActor @Observable
final class TodayForecast: NSObject, @preconcurrency CLLocationManagerDelegate {
    let storage: TodayStorage
    private(set) var place: TodayPlace?
    private(set) var value: StoredForecast?
    private(set) var status = ""
    private(set) var day: TodayDay
    @ObservationIgnored private var manager: CLLocationManager?
    @ObservationIgnored private var request: Task<Void, Never>?
    @ObservationIgnored private var waitingForPermission = false

    init(scope: String) {
        let storage = TodayStorage(scope: scope)
        self.storage = storage
        place = storage.place
        let forecast = storage.forecast
        value = forecast?.valid(at: .now) == true ? forecast : nil
        day = TodayDay(date: .now, zone: .current)
        super.init()
        updateDay()
    }

    func select(_ newPlace: TodayPlace, online: Bool) {
        stop()
        place = newPlace
        value = nil
        storage.select(newPlace)
        refresh(online: online, explicit: true)
    }

    func useSeasonOnly() {
        stop()
        storage.clearPlace()
        value = nil
        place = nil
        status = "设置天气"
        updateDay()
    }

    func stop() {
        request?.cancel()
        request = nil
        manager?.delegate = nil
        manager = nil
        waitingForPermission = false
    }

    private func updateDay() {
        var zone = TimeZone.current
        if let value { zone = TimeZone(identifier: value.zone) ?? zone }
        else if case let .city(_, _, _, id?) = place { zone = TimeZone(identifier: id) ?? zone }
        day = TodayDay(date: .now, zone: zone)
    }

    func refresh(online: Bool, explicit: Bool = false) {
        if value?.valid(at: .now) != true { value = nil }
        updateDay()
        guard online else {
            stop()
            status = value == nil ? "离线，按季节搭配" : "缓存"
            return
        }
        guard let place else { status = "设置天气"; return }
        if !explicit, let value, Date().timeIntervalSince(value.fetched) < 3600 {
            status = ""
            return
        }
        guard manager == nil, request == nil else { return }
        status = value == nil ? "正在获取天气" : "缓存"
        switch place {
        case let .city(name, lat, lon, _):
            fetch(lat, lon, name)
        case .nearby:
            // Core Location delivers callbacks on the run loop that created this manager (main).
            let locator = CLLocationManager()
            manager = locator
            locator.desiredAccuracy = kCLLocationAccuracyThreeKilometers
            locator.delegate = self
            switch locator.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: locator.requestLocation()
            case .notDetermined where explicit:
                waitingForPermission = true
                locator.requestWhenInUseAuthorization()
            default: fail("定位不可用，选择城市")
            }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager === self.manager, manager.authorizationStatus != .notDetermined else { return }
        if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            fail("定位不可用，选择城市")
        } else if waitingForPermission {
            waitingForPermission = false
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard manager === self.manager else { return }
        guard let location = locations.last, location.horizontalAccuracy >= 0,
              abs(location.timestamp.timeIntervalSinceNow) < 900 else { fail("定位失败，选择城市"); return }
        stop()
        fetch(location.coordinate.latitude, location.coordinate.longitude, "当前位置")
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if manager === self.manager { fail("定位失败，选择城市") }
    }

    private func fail(_ message: String) {
        stop()
        status = value == nil ? message : "缓存"
    }

    private func fetch(_ lat: Double, _ lon: Double, _ name: String) {
        request = Task {
            do {
                let forecast = try await TodayForecastAPI.forecast(lat: lat, lon: lon, name: name)
                guard !Task.isCancelled else { return }
                value = forecast
                storage.saveForecast(forecast)
                updateDay()
                status = ""
                request = nil
            } catch {
                if !Task.isCancelled { fail("预报不可用，按季节搭配") }
            }
        }
    }
}
