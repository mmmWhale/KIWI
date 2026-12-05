import Foundation
#if canImport(CoreLocation)
import CoreLocation
#endif

// MARK: - Live Zero-Key Triple-Provider Weather Service + Native CLGeocoder & Open-Meteo City Search
// Providers (in order, 5s timeout each, null-safe decoding):
//   1. Open-Meteo Forecast API
//   2. Met.no Locationforecast 2.0 (Norwegian Meteorological Institute — fast global HTTPS JSON, zero API key)
//   3. wttr.in JSON API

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
    private static let cityCacheFileName = "kiwi_weather_citycache_v1.json"

    private static var sharedCityCacheURL: URL? {
        KIWIStore.sharedContainerURL?.appendingPathComponent(cityCacheFileName, isDirectory: false)
    }

    private static func cacheKey(cityName: String, latitude: Double, longitude: Double) -> String {
        let normalized = cityName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(normalized)|\(String(format: "%.2f", latitude)),\(String(format: "%.2f", longitude))"
    }

    private static func loadCityCacheMap() -> [String: WeatherSnapshot] {
        if let fileURL = sharedCityCacheURL,
           let data = try? Data(contentsOf: fileURL),
           let map = try? JSONDecoder().decode([String: WeatherSnapshot].self, from: data) {
            return map
        }
        if let stdData = UserDefaults.standard.data(forKey: cityCacheKey),
           let map = try? JSONDecoder().decode([String: WeatherSnapshot].self, from: stdData) {
            return map
        }
        return [:]
    }

    public static func cachedWeather(cityName: String, latitude: Double, longitude: Double) -> WeatherSnapshot? {
        let map = loadCityCacheMap()
        guard !map.isEmpty else { return nil }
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
        var map = loadCityCacheMap()
        let key = cacheKey(cityName: snapshot.cityName, latitude: snapshot.latitude, longitude: snapshot.longitude)
        map[key] = snapshot
        if map.count > 24 {
            let sortedKeys = map.sorted { $0.value.updatedAt > $1.value.updatedAt }.prefix(24).map(\.key)
            map = Dictionary(uniqueKeysWithValues: sortedKeys.compactMap { k in map[k].map { (k, $0) } })
        }
        if let encoded = try? JSONEncoder().encode(map) {
            if let fileURL = sharedCityCacheURL {
                try? encoded.write(to: fileURL, options: .atomic)
            }
            UserDefaults.standard.set(encoded, forKey: cityCacheKey)
        }
    }

    /// Fetches live weather for the chosen city by racing Open-Meteo and Met.no concurrently (preventing
    /// 16s sequential timeouts from triggering WidgetKit watchdog kills on cellular networks), with wttr.in as
    /// tertiary fallback. Never copies another city's temperature onto the requested city when offline.
    public static func fetchWeather(
        cityName: String,
        latitude: Double,
        longitude: Double,
        fallback: WeatherSnapshot
    ) async -> WeatherSnapshot {
        // 1 & 2. Race Primary Providers (Open-Meteo + Met.no) concurrently so slow/blocked routes never stall WidgetKit!
        let racedPrimary: WeatherSnapshot? = await withTaskGroup(of: WeatherSnapshot?.self) { group in
            group.addTask {
                await fetchFromOpenMeteo(cityName: cityName, latitude: latitude, longitude: longitude, fallback: fallback)
            }
            group.addTask {
                await fetchFromMetNo(cityName: cityName, latitude: latitude, longitude: longitude, fallback: fallback)
            }

            for await candidate in group {
                if let valid = candidate, valid.hasValidReading {
                    group.cancelAll()
                    return valid
                }
            }
            return nil
        }

        if let racedPrimary {
            storeCityCache(racedPrimary)
            return racedPrimary
        }

        // 3. Tertiary Provider: wttr.in JSON API (coordinate first, then city name)
        if let wttr = await fetchFromWttr(cityName: cityName, latitude: latitude, longitude: longitude, fallback: fallback) {
            storeCityCache(wttr)
            return wttr
        }

        // 4. Offline Per-City Cache Fallback (preserves original `updatedAt`, NEVER mixes cities!)
        if let cached = cachedWeather(cityName: cityName, latitude: latitude, longitude: longitude) {
            return cached
        }
        if fallback.cityName == cityName && fallback.hasValidReading {
            return fallback
        }

        // 5. Honest Uncached Offline Placeholder (displays `--°` instead of another city's temperature!)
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

    #if canImport(CoreLocation) && !KIWI_WIDGET_EXTENSION
    public struct LocationLookupError: LocalizedError, Sendable {
        public let message: String
        public var errorDescription: String? { message }
    }

    /// Resolves the user's current physical city/district via CoreLocation + CLGeocoder (Main App only).
    @MainActor
    public static func resolveCurrentDeviceCity() async -> Result<WeatherCityPreset, LocationLookupError> {
        await OneShotLocationCoordinator.shared.requestCurrentCity()
    }
    #endif

    /// Searches any city/district worldwide or in China using Apple CoreLocation `CLGeocoder` first
    /// (works natively in China without proxy), then Open-Meteo Geocoding API as fallback.
    public static func searchCities(query: String) async -> [WeatherCityPreset] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var results: [WeatherCityPreset] = []

        // 0. Instant local preset substring match so built-in Chinese/global cities work even offline
        let lowerQ = trimmed.lowercased()
        for preset in WeatherCityPreset.presets {
            if preset.name.lowercased().contains(lowerQ) || preset.subtitle.lowercased().contains(lowerQ) {
                results.append(preset)
            }
        }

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
                req.timeoutInterval = 5.0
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

    // MARK: - Provider 1: Open-Meteo (Null-Safe Decoding)

    private static func fetchFromOpenMeteo(
        cityName: String,
        latitude: Double,
        longitude: Double,
        fallback: WeatherSnapshot
    ) async -> WeatherSnapshot? {
        let urlString =
            "https://api.open-meteo.com/v1/forecast" +
            "?latitude=\(String(format: "%.4f", latitude))&longitude=\(String(format: "%.4f", longitude))" +
            "&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m" +
            "&hourly=temperature_2m,weather_code,precipitation_probability" +
            "&daily=temperature_2m_max,temperature_2m_min,uv_index_max,precipitation_probability_max" +
            "&forecast_days=2&timezone=auto"

        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 4.5
        request.cachePolicy = .reloadIgnoringLocalCacheData

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(OpenMeteoDTO.self, from: data),
              let currentTemp = decoded.current.temperature_2m else {
            return nil
        }

        let isDay = Int((decoded.current.is_day ?? 1.0).rounded()) == 1
        let curCode = Int((decoded.current.weather_code ?? 0.0).rounded())
        let cond = mapWMO(code: curCode, isDay: isDay)

        var hourlyItems: [HourlyForecastItem] = []
        var currentRainProb: Int? = nil
        if let hourly = decoded.hourly,
           let times = hourly.time,
           let temps = hourly.temperature_2m,
           let codes = hourly.weather_code {
            let currentHourISO = String((decoded.current.time ?? "").prefix(13))
            let startIndex = currentHourISO.isEmpty ? 0 : (times.firstIndex(where: { $0.hasPrefix(currentHourISO) }) ?? 0)
            if let probs = hourly.precipitation_probability, startIndex < probs.count, let p = probs[startIndex] {
                currentRainProb = Int(p.rounded())
            }

            for step in 0..<5 {
                let idx = startIndex + step
                guard idx < times.count, idx < temps.count, idx < codes.count,
                      let hTemp = temps[idx] else { continue }
                let label: String
                if step == 0 {
                    label = "NOW"
                } else {
                    let raw = times[idx]
                    if raw.count >= 16 {
                        let start = raw.index(raw.startIndex, offsetBy: 11)
                        let end = raw.index(raw.startIndex, offsetBy: 16)
                        label = String(raw[start..<end])
                    } else {
                        label = "+\(step)H"
                    }
                }
                let hCode = codes[idx].map { Int($0.rounded()) } ?? curCode
                let hCond = mapWMO(code: hCode, isDay: isDay)
                hourlyItems.append(
                    HourlyForecastItem(
                        hourLabel: label,
                        temperature: Int(hTemp.rounded()),
                        condition: hCond
                    )
                )
            }
        }

        let maxT = decoded.daily?.temperature_2m_max?.compactMap { $0 }.first ?? (currentTemp + 3)
        let minT = decoded.daily?.temperature_2m_min?.compactMap { $0 }.first ?? (currentTemp - 4)
        let uv = Int((decoded.daily?.uv_index_max?.compactMap { $0 }.first ?? 4.0).rounded())
        let dailyRainProb = decoded.daily?.precipitation_probability_max?.compactMap { $0 }.first.map { Int($0.rounded()) }
        let rainProb = min(100, max(0, max(currentRainProb ?? 0, dailyRainProb ?? 0)))

        return WeatherSnapshot(
            cityName: cityName,
            latitude: latitude,
            longitude: longitude,
            temperature: Int(currentTemp.rounded()),
            highTemp: Int(maxT.rounded()),
            lowTemp: Int(minT.rounded()),
            feelsLike: Int((decoded.current.apparent_temperature ?? currentTemp).rounded()),
            humidity: Int((decoded.current.relative_humidity_2m ?? 50.0).rounded()),
            uvIndex: uv,
            windSpeedKph: decoded.current.wind_speed_10m ?? 10.0,
            aqi: fallback.aqi,
            precipitationProbability: rainProb,
            condition: cond,
            hourly: hourlyItems,
            hasValidReading: true,
            updatedAt: Date()
        )
    }

    // MARK: - Provider 2: Met.no Locationforecast 2.0 (Fast Global Zero-Key HTTPS JSON)

    private static func fetchFromMetNo(
        cityName: String,
        latitude: Double,
        longitude: Double,
        fallback: WeatherSnapshot
    ) async -> WeatherSnapshot? {
        let latStr = String(format: "%.4f", latitude)
        let lonStr = String(format: "%.4f", longitude)
        guard let url = URL(string: "https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=\(latStr)&lon=\(lonStr)") else {
            return nil
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 4.5
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("KIWIWidgetStudio/1.0 (https://github.com/mmmWhale/KIWI)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        struct MetResp: Decodable {
            struct Props: Decodable {
                struct Entry: Decodable {
                    struct EntryData: Decodable {
                        struct Instant: Decodable {
                            struct Details: Decodable {
                                let air_temperature: Double?
                                let relative_humidity: Double?
                                let wind_speed: Double?
                            }
                            let details: Details?
                        }
                        struct Period: Decodable {
                            struct Summary: Decodable {
                                let symbol_code: String?
                            }
                            struct PeriodDetails: Decodable {
                                let probability_of_precipitation: Double?
                                let precipitation_amount: Double?
                            }
                            let summary: Summary?
                            let details: PeriodDetails?
                        }
                        let instant: Instant?
                        let next_1_hours: Period?
                        let next_6_hours: Period?
                    }
                    let time: String?
                    let data: EntryData?
                }
                let timeseries: [Entry]?
            }
            let properties: Props?
        }

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(MetResp.self, from: data),
              let series = decoded.properties?.timeseries,
              !series.isEmpty else {
            return nil
        }

        let now = Date()
        let iso = ISO8601DateFormatter()
        var bestIdx = 0
        var smallestDelta = TimeInterval.greatestFiniteMagnitude
        for (idx, entry) in series.prefix(6).enumerated() {
            guard entry.data?.instant?.details?.air_temperature != nil else { continue }
            if let rawTime = entry.time, let entryDate = iso.date(from: rawTime) {
                let delta = abs(entryDate.timeIntervalSince(now))
                if delta < smallestDelta {
                    smallestDelta = delta
                    bestIdx = idx
                }
            }
        }

        let currentEntry = series[bestIdx]
        guard let curTemp = currentEntry.data?.instant?.details?.air_temperature else {
            return nil
        }

        let symbolCode = currentEntry.data?.next_1_hours?.summary?.symbol_code
            ?? currentEntry.data?.next_6_hours?.summary?.symbol_code
            ?? "partlycloudy_day"
        let cond = mapMetSymbol(symbolCode)

        let next24Temps = series.dropFirst(bestIdx).prefix(24).compactMap { $0.data?.instant?.details?.air_temperature }
        let hi = Int((next24Temps.max() ?? (curTemp + 3)).rounded())
        let lo = Int((next24Temps.min() ?? (curTemp - 4)).rounded())

        var hourlyItems: [HourlyForecastItem] = []
        for (step, entry) in series.dropFirst(bestIdx).prefix(5).enumerated() {
            guard let t = entry.data?.instant?.details?.air_temperature else { continue }
            let code = entry.data?.next_1_hours?.summary?.symbol_code
                ?? entry.data?.next_6_hours?.summary?.symbol_code
                ?? symbolCode
            hourlyItems.append(
                HourlyForecastItem(
                    hourLabel: step == 0 ? "NOW" : "+\(step)H",
                    temperature: Int(t.rounded()),
                    condition: mapMetSymbol(code)
                )
            )
        }

        let humidity = Int((currentEntry.data?.instant?.details?.relative_humidity ?? 52.0).rounded())
        let windKph = (currentEntry.data?.instant?.details?.wind_speed ?? 3.0) * 3.6
        let metRainProb: Int = {
            if let p = currentEntry.data?.next_1_hours?.details?.probability_of_precipitation
                ?? currentEntry.data?.next_6_hours?.details?.probability_of_precipitation {
                return min(100, max(0, Int(p.rounded())))
            }
            let precipMM = max(
                currentEntry.data?.next_1_hours?.details?.precipitation_amount ?? 0,
                currentEntry.data?.next_6_hours?.details?.precipitation_amount ?? 0
            )
            if precipMM >= 2.0 { return 85 }
            if precipMM >= 0.4 { return 65 }
            if precipMM > 0.0 { return 40 }
            switch cond {
            case .thunderstorm: return 85
            case .rain, .snow: return 70
            case .cloudy, .fog: return 20
            case .partlyCloudy: return 10
            case .clearDay, .clearNight: return 0
            }
        }()

        return WeatherSnapshot(
            cityName: cityName,
            latitude: latitude,
            longitude: longitude,
            temperature: Int(curTemp.rounded()),
            highTemp: hi,
            lowTemp: lo,
            feelsLike: Int(curTemp.rounded()),
            humidity: humidity,
            uvIndex: 4,
            windSpeedKph: windKph,
            aqi: fallback.aqi,
            precipitationProbability: metRainProb,
            condition: cond,
            hourly: hourlyItems,
            hasValidReading: true,
            updatedAt: Date()
        )
    }

    // MARK: - Provider 3: wttr.in JSON Fallback

    private static func fetchFromWttr(
        cityName: String,
        latitude: Double,
        longitude: Double,
        fallback: WeatherSnapshot
    ) async -> WeatherSnapshot? {
        let coordStr = String(format: "%.4f,%.4f", latitude, longitude)
        var candidateURLs: [URL] = []
        if let coordURL = URL(string: "https://wttr.in/\(coordStr)?format=j1") {
            candidateURLs.append(coordURL)
        }
        let cleanCity = cityName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanCity.isEmpty,
           let encodedCity = cleanCity.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let cityURL = URL(string: "https://wttr.in/\(encodedCity)?format=j1") {
            candidateURLs.append(cityURL)
        }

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
                struct Hourly: Decodable {
                    let chanceofrain: String?
                }
                let maxtempC: String?
                let mintempC: String?
                let hourly: [Hourly]?
            }
            let current_condition: [CurrentCond]?
            let weather: [WeatherDay]?
        }

        let parseInt: (String?) -> Int? = { raw in
            guard let raw, let d = Double(raw.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
            return Int(d.rounded())
        }

        for url in candidateURLs {
            var req = URLRequest(url: url)
            req.timeoutInterval = 3.8
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.setValue("curl/8.4.0", forHTTPHeaderField: "User-Agent")

            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let decoded = try? JSONDecoder().decode(WttrResp.self, from: data),
                  let cur = decoded.current_condition?.first,
                  let temp = parseInt(cur.temp_C) else {
                continue
            }

            let code = parseInt(cur.weatherCode) ?? 116
            let cond = mapWttrCode(code)
            let day = decoded.weather?.first
            let hi = parseInt(day?.maxtempC) ?? (temp + 3)
            let lo = parseInt(day?.mintempC) ?? (temp - 4)
            let wttrRain = day?.hourly?.compactMap { parseInt($0.chanceofrain) }.max() ?? 0

            return WeatherSnapshot(
                cityName: cityName,
                latitude: latitude,
                longitude: longitude,
                temperature: temp,
                highTemp: hi,
                lowTemp: lo,
                feelsLike: parseInt(cur.FeelsLikeC) ?? temp,
                humidity: parseInt(cur.humidity) ?? 50,
                uvIndex: parseInt(cur.uvIndex) ?? 4,
                windSpeedKph: Double(cur.windspeedKmph ?? "") ?? 10.0,
                aqi: fallback.aqi,
                precipitationProbability: min(100, max(0, wttrRain)),
                condition: cond,
                hourly: [],
                hasValidReading: true,
                updatedAt: Date()
            )
        }
        return nil
    }

    public static func mapMetSymbol(_ symbol: String) -> KIWIWeatherCondition {
        let s = symbol.lowercased()
        if s.contains("thunder") { return .thunderstorm }
        if s.contains("snow") || s.contains("sleet") { return .snow }
        if s.contains("rain") || s.contains("drizzle") { return .rain }
        if s.contains("fog") { return .fog }
        if s.contains("clearsky_night") || s.contains("fair_night") { return .clearNight }
        if s.contains("clearsky") || s.contains("fair") { return .clearDay }
        if s.contains("partlycloudy") { return .partlyCloudy }
        return .cloudy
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
        let time: String?
        let temperature_2m: Double?
        let relative_humidity_2m: Double?
        let apparent_temperature: Double?
        let is_day: Double?
        let weather_code: Double?
        let wind_speed_10m: Double?
    }
    struct HourlyBlock: Decodable {
        let time: [String]?
        let temperature_2m: [Double?]?
        let weather_code: [Double?]?
        let precipitation_probability: [Double?]?
    }
    struct DailyBlock: Decodable {
        let temperature_2m_max: [Double?]?
        let temperature_2m_min: [Double?]?
        let uv_index_max: [Double?]?
        let precipitation_probability_max: [Double?]?
    }
    let current: CurrentBlock
    let hourly: HourlyBlock?
    let daily: DailyBlock?
}

#if canImport(CoreLocation) && !KIWI_WIDGET_EXTENSION
@MainActor
private final class OneShotLocationCoordinator: NSObject, CLLocationManagerDelegate {
    static let shared = OneShotLocationCoordinator()

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<Result<CLLocation, WeatherService.LocationLookupError>, Never>?

    private override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func requestCurrentCity() async -> Result<WeatherCityPreset, WeatherService.LocationLookupError> {
        let locResult: Result<CLLocation, WeatherService.LocationLookupError> = await withCheckedContinuation { cont in
            if let prev = self.continuation {
                prev.resume(returning: .failure(.init(message: "定位请求已更新")))
            }
            self.continuation = cont

            let status = manager.authorizationStatus
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                manager.requestLocation()
            case .notDetermined:
                manager.requestWhenInUseAuthorization()
            case .denied, .restricted:
                self.continuation = nil
                cont.resume(returning: .failure(.init(message: "定位权限未开启，请在系统设置中允许 KIWI 使用位置信息")))
            @unknown default:
                manager.requestLocation()
            }
        }

        switch locResult {
        case .failure(let err):
            return .failure(err)
        case .success(let loc):
            let lat = loc.coordinate.latitude
            let lon = loc.coordinate.longitude
            let geocoder = CLGeocoder()
            if let pms = try? await geocoder.reverseGeocodeLocation(loc), let pm = pms.first {
                let city = pm.subLocality ?? pm.locality ?? pm.administrativeArea ?? "当前位置"
                let sub = [pm.locality, pm.administrativeArea].compactMap { $0 }.filter { $0 != city }.joined(separator: " · ")
                return .success(WeatherCityPreset(name: city, subtitle: sub, latitude: lat, longitude: lon))
            }
            return .success(WeatherCityPreset(name: "当前位置", subtitle: String(format: "%.2f, %.2f", lat, lon), latitude: lat, longitude: lon))
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard self.continuation != nil else { return }
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                self.manager.requestLocation()
            case .denied, .restricted:
                let cont = self.continuation
                self.continuation = nil
                cont?.resume(returning: .failure(.init(message: "未授予位置权限，请直接搜索或点选城市")))
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            let cont = self.continuation
            self.continuation = nil
            cont?.resume(returning: .success(loc))
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            let cont = self.continuation
            self.continuation = nil
            cont?.resume(returning: .failure(.init(message: "获取当前定位失败，请检查定位开关或直接搜索城市")))
        }
    }
}
#endif
