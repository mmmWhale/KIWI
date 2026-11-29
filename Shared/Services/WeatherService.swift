import Foundation

// MARK: - Live Zero-Key Weather Service (Open-Meteo Forecast API + Preset Cities)

public struct WeatherCityPreset: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let latitude: Double
    public let longitude: Double

    public static let presets: [WeatherCityPreset] = [
        WeatherCityPreset(name: "Shanghai", latitude: 31.2304, longitude: 121.4737),
        WeatherCityPreset(name: "Beijing", latitude: 39.9042, longitude: 116.4074),
        WeatherCityPreset(name: "Shenzhen", latitude: 22.5431, longitude: 114.0579),
        WeatherCityPreset(name: "Hangzhou", latitude: 30.2741, longitude: 120.1551),
        WeatherCityPreset(name: "Chengdu", latitude: 30.5728, longitude: 104.0668),
        WeatherCityPreset(name: "Guangzhou", latitude: 23.1291, longitude: 113.2644),
        WeatherCityPreset(name: "Hong Kong", latitude: 22.3193, longitude: 114.1694),
        WeatherCityPreset(name: "Tokyo", latitude: 35.6762, longitude: 139.6503),
        WeatherCityPreset(name: "San Francisco", latitude: 37.7749, longitude: -122.4194),
        WeatherCityPreset(name: "New York", latitude: 40.7128, longitude: -74.0060)
    ]
}

public enum WeatherService {
    public static func fetchWeather(
        cityName: String,
        latitude: Double,
        longitude: Double,
        fallback: WeatherSnapshot
    ) async -> WeatherSnapshot {
        let urlString =
            "https://api.open-meteo.com/v1/forecast" +
            "?latitude=\(latitude)&longitude=\(longitude)" +
            "&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m" +
            "&hourly=temperature_2m,weather_code" +
            "&daily=temperature_2m_max,temperature_2m_min,uv_index_max" +
            "&forecast_days=2&timezone=auto"

        guard let url = URL(string: urlString) else { return fallback }
        var request = URLRequest(url: url)
        request.timeoutInterval = 6.0

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(OpenMeteoDTO.self, from: data) else {
            return fallback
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
