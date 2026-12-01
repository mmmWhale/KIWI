import Foundation
#if canImport(CoreLocation)
import CoreLocation
#endif

// MARK: - Live Zero-Key Dual-Provider Weather Service + Native CLGeocoder & Open-Meteo City Search

public struct WeatherCityPreset: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { "\(name)-\(String(format: "%.2f", latitude))-\(String(format: "%.2f", longitude))" }
    public let name: String
    public let subtitle: String
    public let latitude: Double
    public let longitude: Double

    public init(name: String, subtitle: String = "", latitude: Double, longitude: Double) {
        self.name = name
        self.subtitle = subtitle
        self.latitude = latitude
        self.longitude = longitude
    }

    public static let presets: [WeatherCityPreset] = [
        WeatherCityPreset(name: "上海", subtitle: "中国", latitude: 31.2304, longitude: 121.4737),
        WeatherCityPreset(name: "北京", subtitle: "中国", latitude: 39.9042, longitude: 116.4074),
        WeatherCityPreset(name: "深圳", subtitle: "中国", latitude: 22.5431, longitude: 114.0579),
        WeatherCityPreset(name: "广州", subtitle: "中国", latitude: 23.1291, longitude: 113.2644),
        WeatherCityPreset(name: "杭州", subtitle: "中国", latitude: 30.2741, longitude: 120.1551),
        WeatherCityPreset(name: "成都", subtitle: "中国", latitude: 30.5728, longitude: 104.0668),
        WeatherCityPreset(name: "南京", subtitle: "中国", latitude: 32.0603, longitude: 118.7969),
        WeatherCityPreset(name: "武汉", subtitle: "中国", latitude: 30.5928, longitude: 114.3055),
        WeatherCityPreset(name: "重庆", subtitle: "中国", latitude: 29.5630, longitude: 106.5516),
        WeatherCityPreset(name: "西安", subtitle: "中国", latitude: 34.3416, longitude: 108.9398),
        WeatherCityPreset(name: "苏州", subtitle: "中国", latitude: 31.2989, longitude: 120.5853),
        WeatherCityPreset(name: "香港", subtitle: "中国", latitude: 22.3193, longitude: 114.1694),
        WeatherCityPreset(name: "台北", subtitle: "中国", latitude: 25.0330, longitude: 121.5654),
        WeatherCityPreset(name: "东京", subtitle: "日本", latitude: 35.6762, longitude: 139.6503),
        WeatherCityPreset(name: "新加坡", subtitle: "新加坡", latitude: 1.3521, longitude: 103.8198),
        WeatherCityPreset(name: "旧金山", subtitle: "美国", latitude: 37.7749, longitude: -122.4194),
        WeatherCityPreset(name: "纽约", subtitle: "美国", latitude: 40.7128, longitude: -74.0060),
        WeatherCityPreset(name: "伦敦", subtitle: "英国", latitude: 51.5074, longitude: -0.1278)
    ]
}

public enum WeatherService {
    private static let cityCacheKey = "kiwi.weather.citycache.v1"

    private static func cacheKey(cityName: String, latitude: Double, longitude: Double) -> String {
        let normalized = cityName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(normalized)|\(String(format: "%.2f", latitude)),\(String(format: "%.2f", longitude))"
    }

    public static func cachedWeather(cityName: String, latitude: Double, longitude: Double) -> WeatherSnapshot? {
        guard let data = KIWIStore.sharedDefaults.data(forKey: cityCacheKey),
              let map = try? JSONDecoder().decode([String: WeatherSnapshot].self, from: data) else {
            return nil
        }
        let exactKey = cacheKey(cityName: cityName, latitude: latitude, longitude: longitude)
        if let exact = map[exactKey], exact.hasValidReading {
            return exact
        }
        let normalized = cityName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let byName = map.values.first(where: { $0.cityName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized && $0.hasValidReading }) {
            return byName
        }
        return nil
    }

    private static func storeCityCache(_ snapshot: WeatherSnapshot) {
        guard snapshot.hasValidReading else { return }
        var map: [String: WeatherSnapshot] = [:]
        if let data = KIWIStore.sharedDefaults.data(forKey: cityCacheKey),
           let decoded = try? JSONDecoder().decode([String: WeatherSnapshot].self, from: data) {
            map = decoded
        }
        let key = cacheKey(cityName: snapshot.cityName, latitude: snapshot.latitude, longitude: snapshot.longitude)
        map[key] = snapshot
        if map.count > 24 {
            let sortedKeys = map.sorted { $0.value.updatedAt > $1.value.updatedAt }.prefix(24).map(\.key)
            map = Dictionary(uniqueKeysWithValues: sortedKeys.compactMap { k in map[k].map { (k, $0) } })
        }
        if let encoded = try? JSONEncoder().encode(map) {
            KIWIStore.sharedDefaults.set(encoded, forKey: cityCacheKey)
        }
    }

    /// Fetches live weather for the chosen city.
    /// Never copies another city's temperature onto the requested city when offline:
    /// returns THIS city's last cached snapshot (preserving its original `updatedAt`), or an honest
    /// `hasValidReading = false` placeholder if this city has never been fetched.
    public static func fetchWeather(
        cityName: String,
        latitude: Double,
        longitude: Double,
        fallback: WeatherSnapshot
    ) async -> WeatherSnapshot {
        // 1. Primary Provider: Open-Meteo Forecast API
        if let openMeteo = await fetchFromOpenMeteo(cityName: cityName, latitude: latitude, longitude: longitude, fallback: fallback) {
            storeCityCache(openMeteo)
            return openMeteo
        }

        // 2. Secondary Provider: wttr.in JSON API (reliable fallback when Open-Meteo is unreachable)
        if let wttr = await fetchFromWttr(cityName: cityName, latitude: latitude, longitude: longitude, fallback: fallback) {
            storeCityCache(wttr)
            return wttr
        }

        // 3. Offline Per-City Cache Fallback (preserves original `updatedAt`, NEVER mixes cities!)
        if let cached = cachedWeather(cityName: cityName, latitude: latitude, longitude: longitude) {
            return cached
        }
        if fallback.cityName == cityName && fallback.hasValidReading {
            return fallback
        }

        // 4. Honest Uncached Offline Placeholder (displays `--°` instead of another city's temperature!)
        return WeatherSnapshot(
            cityName: cityName,
            latitude: latitude,
            longitude: longitude,
            temperature: 0,
            highTemp: 0,
            lowTemp: 0,
            feelsLike: 0,
            humidity: 0,
            uvIndex: 0,
            windSpeedKph: 0,
            aqi: 0,
            condition: .cloudy,
            hourly: [],
            hasValidReading: false,
            updatedAt: Date()
        )
    }

    /// Searches any city/district worldwide or in China using Apple CoreLocation `CLGeocoder` first
    /// (works natively in China without proxy), then Open-Meteo Geocoding API as fallback.
    public static func searchCities(query: String) async -> [WeatherCityPreset] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var results: [WeatherCityPreset] = []

        // 1. Native Apple CLGeocoder (Main app only — Zero VPN required, works reliably across China & global regions)
        #if canImport(CoreLocation) && !KIWI_WIDGET_EXTENSION
        let geocoder = CLGeocoder()
        if let placemarks = try? await geocoder.geocodeAddressString(trimmed) {
            for pm in placemarks.prefix(5) {
                guard let loc = pm.location else { continue }
                let label = pm.locality ?? pm.subAdministrativeArea ?? pm.name ?? trimmed
                let sub = [pm.administrativeArea, pm.country].compactMap { $0 }.filter { $0 != label }.joined(separator: " · ")
                let preset = WeatherCityPreset(
                    name: label,
                    subtitle: sub,
                    latitude: loc.coordinate.latitude,
                    longitude: loc.coordinate.longitude
                )
                if !results.contains(where: { $0.name == preset.name && abs($0.latitude - preset.latitude) < 0.08 }) {
                    results.append(preset)
                }
            }
        }
        #endif

        // 2. Open-Meteo Geocoding API (supplements global cities & districts)
        if results.count < 5,
           var comps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search") {
            comps.queryItems = [
                URLQueryItem(name: "name", value: trimmed),
                URLQueryItem(name: "count", value: "8"),
                URLQueryItem(name: "language", value: "zh"),
                URLQueryItem(name: "format", value: "json")
            ]
            if let url = comps.url {
                var req = URLRequest(url: url)
                req.timeoutInterval = 6.0
                struct GeoResp: Decodable {
                    struct Item: Decodable {
                        let name: String
                        let admin1: String?
                        let country: String?
                        let latitude: Double
                        let longitude: Double
                    }
                    let results: [Item]?
                }
                if let (data, resp) = try? await URLSession.shared.data(for: req),
                   let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                   let decoded = try? JSONDecoder().decode(GeoResp.self, from: data) {
                    for item in decoded.results ?? [] {
                        let sub = [item.admin1, item.country].compactMap { $0 }.filter { $0 != item.name }.joined(separator: " · ")
                        let preset = WeatherCityPreset(
                            name: item.name,
                            subtitle: sub,
                            latitude: item.latitude,
                            longitude: item.longitude
                        )
                        if !results.contains(where: { $0.name == preset.name && abs($0.latitude - preset.latitude) < 0.08 }) {
                            results.append(preset)
                        }
                    }
                }
            }
        }

        return results
    }

    // MARK: - Provider 1: Open-Meteo

    private static func fetchFromOpenMeteo(
        cityName: String,
        latitude: Double,
        longitude: Double,
        fallback: WeatherSnapshot
    ) async -> WeatherSnapshot? {
        let urlString =
            "https://api.open-meteo.com/v1/forecast" +
            "?latitude=\(latitude)&longitude=\(longitude)" +
            "&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m" +
            "&hourly=temperature_2m,weather_code" +
            "&daily=temperature_2m_max,temperature_2m_min,uv_index_max" +
            "&forecast_days=2&timezone=auto"

        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8.0

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(OpenMeteoDTO.self, from: data) else {
            return nil
        }

        let isDay = (decoded.current.is_day ?? 1) == 1
        let cond = mapWMO(code: decoded.current.weather_code, isDay: isDay)

        var hourlyItems: [HourlyForecastItem] = []
        let currentHourISO = String(decoded.current.time.prefix(13))
        let startIndex = decoded.hourly.time.firstIndex(where: { $0.hasPrefix(currentHourISO) }) ?? 0

        for step in 0..<5 {
            let idx = startIndex + step
            guard idx < decoded.hourly.time.count,
                  idx < decoded.hourly.temperature_2m.count,
                  idx < decoded.hourly.weather_code.count else { break }

            let label: String
            if step == 0 {
                label = "NOW"
            } else {
                let raw = decoded.hourly.time[idx]
                if raw.count >= 16 {
                    let start = raw.index(raw.startIndex, offsetBy: 11)
                    let end = raw.index(raw.startIndex, offsetBy: 16)
                    label = String(raw[start..<end])
                } else {
                    label = "+\(step)H"
                }
            }
            let hCond = mapWMO(code: decoded.hourly.weather_code[idx], isDay: isDay)
            hourlyItems.append(
                HourlyForecastItem(
                    hourLabel: label,
                    temperature: Int(decoded.hourly.temperature_2m[idx].rounded()),
                    condition: hCond
                )
            )
        }

        let maxT = decoded.daily.temperature_2m_max.first ?? (decoded.current.temperature_2m + 3)
        let minT = decoded.daily.temperature_2m_min.first ?? (decoded.current.temperature_2m - 4)
        let uv = Int((decoded.daily.uv_index_max?.first ?? 4.0).rounded())

        return WeatherSnapshot(
            cityName: cityName,
            latitude: latitude,
            longitude: longitude,
            temperature: Int(decoded.current.temperature_2m.rounded()),
            highTemp: Int(maxT.rounded()),
            lowTemp: Int(minT.rounded()),
            feelsLike: Int((decoded.current.apparent_temperature ?? decoded.current.temperature_2m).rounded()),
            humidity: decoded.current.relative_humidity_2m ?? 50,
            uvIndex: uv,
            windSpeedKph: decoded.current.wind_speed_10m ?? 10.0,
            aqi: fallback.aqi,
            condition: cond,
            hourly: hourlyItems.isEmpty ? fallback.hourly : hourlyItems,
            updatedAt: Date()
        )
    }

    // MARK: - Provider 2: wttr.in JSON Fallback

    private static func fetchFromWttr(
        cityName: String,
        latitude: Double,
        longitude: Double,
        fallback: WeatherSnapshot
    ) async -> WeatherSnapshot? {
        let coordStr = String(format: "%.4f,%.4f", latitude, longitude)
        guard let url = URL(string: "https://wttr.in/\(coordStr)?format=j1") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8.0
        req.setValue("KIWI-iOS/1.0", forHTTPHeaderField: "User-Agent")

        struct WttrResp: Decodable {
            struct CurrentCond: Decodable {
                let temp_C: String?
                let FeelsLikeC: String?
                let humidity: String?
                let uvIndex: String?
                let windspeedKmph: String?
                let weatherCode: String?
            }
            struct WeatherDay: Decodable {
                let maxtempC: String?
                let mintempC: String?
            }
            let current_condition: [CurrentCond]?
            let weather: [WeatherDay]?
        }

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(WttrResp.self, from: data),
              let cur = decoded.current_condition?.first,
              let temp = Int(cur.temp_C ?? "") else {
            return nil
        }

        let code = Int(cur.weatherCode ?? "116") ?? 116
        let cond = mapWttrCode(code)
        let day = decoded.weather?.first
        let hi = Int(day?.maxtempC ?? "") ?? (temp + 3)
        let lo = Int(day?.mintempC ?? "") ?? (temp - 4)

        return WeatherSnapshot(
            cityName: cityName,
            latitude: latitude,
            longitude: longitude,
            temperature: temp,
            highTemp: hi,
            lowTemp: lo,
            feelsLike: Int(cur.FeelsLikeC ?? "") ?? temp,
            humidity: Int(cur.humidity ?? "") ?? fallback.humidity,
            uvIndex: Int(cur.uvIndex ?? "") ?? fallback.uvIndex,
            windSpeedKph: Double(cur.windspeedKmph ?? "") ?? fallback.windSpeedKph,
            aqi: fallback.aqi,
            condition: cond,
            hourly: fallback.hourly,
            updatedAt: Date()
        )
    }

    public static func mapWttrCode(_ code: Int) -> KIWIWeatherCondition {
        switch code {
        case 113: return .clearDay
        case 116: return .partlyCloudy
        case 119, 122: return .cloudy
        case 143, 248, 260: return .fog
        case 200, 386, 389, 392, 395: return .thunderstorm
        case 227, 230, 323...338, 368...371: return .snow
        default: return .rain
        }
    }

    public static func mapWMO(code: Int, isDay: Bool) -> KIWIWeatherCondition {
        switch code {
        case 0:
            return isDay ? .clearDay : .clearNight
        case 1, 2:
            return .partlyCloudy
        case 3:
            return .cloudy
        case 45, 48:
            return .fog
        case 51...67, 80...82:
            return .rain
        case 71...77, 85, 86:
            return .snow
        case 95...99:
            return .thunderstorm
        default:
            return isDay ? .clearDay : .partlyCloudy
        }
    }
}

private struct OpenMeteoDTO: Decodable {
    struct CurrentBlock: Decodable {
        let time: String
        let temperature_2m: Double
        let relative_humidity_2m: Int?
        let apparent_temperature: Double?
        let is_day: Int?
        let weather_code: Int
        let wind_speed_10m: Double?
    }
    struct HourlyBlock: Decodable {
        let time: [String]
        let temperature_2m: [Double]
        let weather_code: [Int]
    }
    struct DailyBlock: Decodable {
        let temperature_2m_max: [Double]
        let temperature_2m_min: [Double]
        let uv_index_max: [Double]?
    }
    let current: CurrentBlock
    let hourly: HourlyBlock
    let daily: DailyBlock
}
