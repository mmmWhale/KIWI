import Foundation
import SwiftUI

// MARK: - 1. AI Platform Quota Models (Codex / Antigravity / Claude / Cursor / Custom)

public enum AIQuotaPlatform: String, Codable, CaseIterable, Identifiable, Sendable {
    case antigravity = "antigravity"
    case codex = "codex"
    case claudeCode = "claudeCode"
    case cursor = "cursor"
    case openRouter = "openRouter"
    case deepSeek = "deepSeek"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .antigravity: return "Antigravity"
        case .codex: return "OpenAI Codex"
        case .claudeCode: return "Claude Code"
        case .cursor: return "Cursor Pro"
        case .openRouter: return "OpenRouter"
        case .deepSeek: return "DeepSeek API"
        }
    }

    public var shortCode: String {
        switch self {
        case .antigravity: return "AGY"
        case .codex: return "CDX"
        case .claudeCode: return "CLD"
        case .cursor: return "CSR"
        case .openRouter: return "OPR"
        case .deepSeek: return "DSK"
        }
    }

    public var symbolName: String {
        switch self {
        case .antigravity: return "sparkles"
        case .codex: return "terminal.fill"
        case .claudeCode: return "brain.head.profile"
        case .cursor: return "cursorarrow.rays"
        case .openRouter: return "point.3.connected.trianglepath.dotted"
        case .deepSeek: return "waveform.path.ecg"
        }
    }

    public var brandColor: Color {
        switch self {
        case .antigravity: return Color(red: 0.38, green: 0.65, blue: 0.98) // Google Blue/Cyan
        case .codex: return Color(red: 0.06, green: 0.73, blue: 0.51)       // OpenAI Emerald
        case .claudeCode: return Color(red: 0.85, green: 0.47, blue: 0.34)  // Anthropic Terracotta
        case .cursor: return Color(red: 0.64, green: 0.90, blue: 0.21)      // Neon Lime
        case .openRouter: return Color(red: 0.58, green: 0.44, blue: 0.98)  // Violet
        case .deepSeek: return Color(red: 0.22, green: 0.55, blue: 0.98)    // Deep Blue
        }
    }
}

public struct AIQuotaAccount: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var platform: AIQuotaPlatform
    public var planLabel: String           // e.g. "Ultra · 5h Window", "Plus / API", "Max 20x"
    public var usedValue: Double           // e.g. 64.0 or $38.50
    public var totalLimit: Double          // e.g. 100.0 or $100.00
    public var unit: String                // "%" or "$" or "req"
    public var resetDate: Date             // Rolling window reset or billing cycle reset
    public var secondaryLabel: String      // e.g. "Gemini 4 / Claude" or "o3 / codex-1"
    public var endpointURL: String         // Optional custom bridge or API URL
    public var apiKeyHint: String          // Stored token/key if direct API sync is enabled
    public var isEnabled: Bool
    public var lastSyncedAt: Date

    public init(
        id: UUID = UUID(),
        platform: AIQuotaPlatform,
        planLabel: String,
        usedValue: Double,
        totalLimit: Double,
        unit: String = "%",
        resetDate: Date,
        secondaryLabel: String,
        endpointURL: String = "",
        apiKeyHint: String = "",
        isEnabled: Bool = true,
        lastSyncedAt: Date = Date()
    ) {
        self.id = id
        self.platform = platform
        self.planLabel = planLabel
        self.usedValue = usedValue
        self.totalLimit = max(totalLimit, 0.01)
        self.unit = unit
        self.resetDate = resetDate
        self.secondaryLabel = secondaryLabel
        self.endpointURL = endpointURL
        self.apiKeyHint = apiKeyHint
        self.isEnabled = isEnabled
        self.lastSyncedAt = lastSyncedAt
    }

    public var usageFraction: Double {
        min(max(usedValue / max(totalLimit, 0.001), 0.0), 1.0)
    }

    public var remainingFraction: Double {
        max(0.0, 1.0 - usageFraction)
    }

    public var usagePercentInt: Int {
        Int((usageFraction * 100.0).rounded())
    }

    public var remainingPercentInt: Int {
        max(0, 100 - usagePercentInt)
    }

    public func formattedResetCountdown(from now: Date = Date()) -> String {
        let diff = max(0, Int(resetDate.timeIntervalSince(now)))
        let hours = diff / 3600
        let minutes = (diff % 3600) / 60
        if hours >= 24 {
            let days = hours / 24
            return "\(days)D \(hours % 24)H"
        }
        return String(format: "%02d:%02d", hours, minutes)
    }
}

// MARK: - 2. VTimer Countdown & Time Progress Models

public struct CountdownEvent: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var startDate: Date
    public var targetDate: Date
    public var iconName: String
    public var accentHex: String
    public var isPinned: Bool
    public var showHoursMinutes: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        startDate: Date,
        targetDate: Date,
        iconName: String = "timer",
        accentHex: String = "#A3E635",
        isPinned: Bool = false,
        showHoursMinutes: Bool = true
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.targetDate = targetDate
        self.iconName = iconName
        self.accentHex = accentHex
        self.isPinned = isPinned
        self.showHoursMinutes = showHoursMinutes
    }

    public func daysRemaining(from now: Date = Date()) -> Int {
        let seconds = targetDate.timeIntervalSince(now)
        if seconds <= 0 { return 0 }
        return Int(ceil(seconds / 86400.0))
    }

    public func hmsComponents(from now: Date = Date()) -> (days: Int, hours: Int, minutes: Int) {
        let total = max(0, Int(targetDate.timeIntervalSince(now)))
        let d = total / 86400
        let h = (total % 86400) / 3600
        let m = (total % 3600) / 60
        return (d, h, m)
    }

    public func progressFraction(at now: Date = Date()) -> Double {
        let totalSpan = targetDate.timeIntervalSince(startDate)
        guard totalSpan > 0 else { return 1.0 }
        let elapsed = now.timeIntervalSince(startDate)
        return min(max(elapsed / totalSpan, 0.0), 1.0)
    }
}

// MARK: - 3. Real-Time iPhone CPU / Memory / Disk / Battery Telemetry

public struct TelemetrySnapshot: Codable, Equatable, Sendable {
    public var cpuUsage: Double            // 0.0 ... 1.0
    public var memoryUsage: Double         // 0.0 ... 1.0
    public var memoryUsedGB: Double
    public var memoryTotalGB: Double
    public var storageUsage: Double        // 0.0 ... 1.0
    public var storageFreeGB: Double
    public var batteryLevel: Double        // 0.0 ... 1.0
    public var isCharging: Bool
    public var thermalLabel: String        // "NOMINAL", "FAIR", "SERIOUS"
    public var deviceModel: String
    public var sampledAt: Date

    public init(
        cpuUsage: Double = 0.24,
        memoryUsage: Double = 0.62,
        memoryUsedGB: Double = 4.96,
        memoryTotalGB: Double = 8.00,
        storageUsage: Double = 0.58,
        storageFreeGB: Double = 107.4,
        batteryLevel: Double = 0.86,
        isCharging: Bool = false,
        thermalLabel: String = "NOMINAL",
        deviceModel: String = "iPhone",
        sampledAt: Date = Date()
    ) {
        self.cpuUsage = cpuUsage
        self.memoryUsage = memoryUsage
        self.memoryUsedGB = memoryUsedGB
        self.memoryTotalGB = memoryTotalGB
        self.storageUsage = storageUsage
        self.storageFreeGB = storageFreeGB
        self.batteryLevel = batteryLevel
        self.isCharging = isCharging
        self.thermalLabel = thermalLabel
        self.deviceModel = deviceModel
        self.sampledAt = sampledAt
    }
}

// MARK: - 4. Weather Snapshot

public enum KIWIWeatherCondition: String, Codable, CaseIterable, Sendable {
    case clearDay = "clearDay"
    case clearNight = "clearNight"
    case partlyCloudy = "partlyCloudy"
    case cloudy = "cloudy"
    case rain = "rain"
    case thunderstorm = "thunderstorm"
    case snow = "snow"
    case fog = "fog"

    public var labelCN: String {
        switch self {
        case .clearDay: return "晴朗"
        case .clearNight: return "晴夜"
        case .partlyCloudy: return "多云"
        case .cloudy: return "阴天"
        case .rain: return "阵雨"
        case .thunderstorm: return "雷暴"
        case .snow: return "降雪"
        case .fog: return "薄雾"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .clearDay: return "sun.max.fill"
        case .clearNight: return "moon.stars.fill"
        case .partlyCloudy: return "cloud.sun.fill"
        case .cloudy: return "cloud.fill"
        case .rain: return "cloud.rain.fill"
        case .thunderstorm: return "cloud.bolt.rain.fill"
        case .snow: return "snowflake"
        case .fog: return "cloud.fog.fill"
        }
    }
}

public struct HourlyForecastItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String { hourLabel }
    public var hourLabel: String
    public var temperature: Int
    public var condition: KIWIWeatherCondition

    public init(hourLabel: String, temperature: Int, condition: KIWIWeatherCondition) {
        self.hourLabel = hourLabel
        self.temperature = temperature
        self.condition = condition
    }
}

public struct WeatherSnapshot: Codable, Equatable, Sendable {
    public var cityName: String
    public var latitude: Double
    public var longitude: Double
    public var temperature: Int
    public var highTemp: Int
    public var lowTemp: Int
    public var feelsLike: Int
    public var humidity: Int               // 0...100
    public var uvIndex: Int                // 0...11
    public var windSpeedKph: Double
    public var aqi: Int
    public var condition: KIWIWeatherCondition
    public var hourly: [HourlyForecastItem]
    public var updatedAt: Date

    public init(
        cityName: String = "Shanghai",
        latitude: Double = 31.2304,
        longitude: Double = 121.4737,
        temperature: Int = 18,
        highTemp: Int = 21,
        lowTemp: Int = 12,
        feelsLike: Int = 17,
        humidity: Int = 54,
        uvIndex: Int = 4,
        windSpeedKph: Double = 13.5,
        aqi: Int = 36,
        condition: KIWIWeatherCondition = .partlyCloudy,
        hourly: [HourlyForecastItem] = [
            HourlyForecastItem(hourLabel: "NOW", temperature: 18, condition: .partlyCloudy),
            HourlyForecastItem(hourLabel: "+1H", temperature: 19, condition: .clearDay),
            HourlyForecastItem(hourLabel: "+2H", temperature: 18, condition: .clearDay),
            HourlyForecastItem(hourLabel: "+3H", temperature: 16, condition: .partlyCloudy),
            HourlyForecastItem(hourLabel: "+4H", temperature: 14, condition: .clearNight)
        ],
        updatedAt: Date = Date()
    ) {
        self.cityName = cityName
        self.latitude = latitude
        self.longitude = longitude
        self.temperature = temperature
        self.highTemp = highTemp
        self.lowTemp = lowTemp
        self.feelsLike = feelsLike
        self.humidity = humidity
        self.uvIndex = uvIndex
        self.windSpeedKph = windSpeedKph
        self.aqi = aqi
        self.condition = condition
        self.hourly = hourly
        self.updatedAt = updatedAt
    }
}

// MARK: - 5. Calendar Event Summary

public struct CalendarEventSummary: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var timeText: String
    public var colorHex: String
    public var isAllDay: Bool

    public init(id: String = UUID().uuidString, title: String, timeText: String, colorHex: String = "#A3E635", isAllDay: Bool = false) {
        self.id = id
        self.title = title
        self.timeText = timeText
        self.colorHex = colorHex
        self.isAllDay = isAllDay
    }
}

// MARK: - 6. Large Folder (Multi-App Launcher) Models

public enum FolderGridLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case grid2x2 = "2x2"
    case grid2x4 = "2x4"
    case grid3x3 = "3x3"
    case grid3x4 = "3x4"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .grid2x2: return "2×2 大图标 (4 应用)"
        case .grid2x4: return "2×4 中号文件夹 (8 应用)"
        case .grid3x3: return "3×3 经典大文件夹 (9 应用)"
        case .grid3x4: return "3×4 满载大文件夹 (12 应用)"
        }
    }

    public var columns: Int {
        switch self {
        case .grid2x2: return 2
        case .grid2x4, .grid3x4: return 4
        case .grid3x3: return 3
        }
    }

    public var maxItems: Int {
        switch self {
        case .grid2x2: return 4
        case .grid2x4: return 8
        case .grid3x3: return 9
        case .grid3x4: return 12
        }
    }
}

public struct LauncherAppItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var urlScheme: String
    public var symbolName: String
    public var tintHex: String
    public var category: String

    public init(
        id: UUID = UUID(),
        name: String,
        urlScheme: String,
        symbolName: String,
        tintHex: String,
        category: String = "常用"
    ) {
        self.id = id
        self.name = name
        self.urlScheme = urlScheme
        self.symbolName = symbolName
        self.tintHex = tintHex
        self.category = category
    }

    public var launchURL: URL {
        if let encoded = URL(string: urlScheme) {
            return encoded
        }
        return URL(string: "kiwi://open")!
    }
}

public struct LauncherFolder: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var subtitle: String
    public var iconName: String
    public var gridLayout: FolderGridLayout
    public var showAppLabels: Bool
    public var apps: [LauncherAppItem]

    public init(
        id: UUID = UUID(),
        title: String,
        subtitle: String = "QUICK LAUNCH",
        iconName: String = "square.grid.3x3.fill",
        gridLayout: FolderGridLayout = .grid3x3,
        showAppLabels: Bool = true,
        apps: [LauncherAppItem]
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.iconName = iconName
        self.gridLayout = gridLayout
        self.showAppLabels = showAppLabels
        self.apps = apps
    }
}

// MARK: - Color Hex Helper

public extension Color {
    init(kiwiHex hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (163, 230, 53)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}
