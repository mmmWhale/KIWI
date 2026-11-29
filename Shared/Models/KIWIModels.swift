import Foundation
import SwiftUI

// MARK: - 1. AI Platform Dual-Window Quota Models (5H Rolling Window + 7D Weekly Quota)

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
        case .antigravity: return Color(red: 0.38, green: 0.82, blue: 1.00)
        case .codex: return Color(red: 0.22, green: 0.88, blue: 0.66)
        case .claudeCode: return Color(red: 1.00, green: 0.62, blue: 0.38)
        case .cursor: return Color(red: 0.68, green: 0.78, blue: 1.00)
        case .openRouter: return Color(red: 0.78, green: 0.62, blue: 1.00)
        case .deepSeek: return Color(red: 0.36, green: 0.68, blue: 1.00)
        }
    }
}

public enum QuotaWindowScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case dual = "dual"
    case fiveHour = "fiveHour"
    case weekly = "weekly"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dual: return "5H + 周额度同屏"
        case .fiveHour: return "5H 实时额度"
        case .weekly: return "7D 周额度"
        }
    }
}

public struct AIQuotaAccount: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var platform: AIQuotaPlatform
    public var planLabel: String

    // Primary 5-Hour Rolling Window Quota
    public var usedValue: Double
    public var totalLimit: Double
    public var unit: String
    public var resetDate: Date

    // 7-Day Weekly Pool Quota
    public var weeklyUsedValue: Double
    public var weeklyTotalLimit: Double
    public var weeklyResetDate: Date

    public var secondaryLabel: String
    public var endpointURL: String
    public var apiKeyHint: String
    public var isEnabled: Bool
    public var lastSyncedAt: Date

    public init(
        id: UUID = UUID(),
        platform: AIQuotaPlatform,
        planLabel: String,
        usedValue: Double,
        totalLimit: Double = 100,
        unit: String = "%",
        resetDate: Date,
        weeklyUsedValue: Double = 26,
        weeklyTotalLimit: Double = 100,
        weeklyResetDate: Date = Date().addingTimeInterval(4 * 86400 + 11 * 3600),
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
        self.weeklyUsedValue = weeklyUsedValue
        self.weeklyTotalLimit = max(weeklyTotalLimit, 0.01)
        self.weeklyResetDate = weeklyResetDate
        self.secondaryLabel = secondaryLabel
        self.endpointURL = endpointURL
        self.apiKeyHint = apiKeyHint
        self.isEnabled = isEnabled
        self.lastSyncedAt = lastSyncedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        platform = try c.decode(AIQuotaPlatform.self, forKey: .platform)
        planLabel = try c.decodeIfPresent(String.self, forKey: .planLabel) ?? "Pro"
        usedValue = try c.decodeIfPresent(Double.self, forKey: .usedValue) ?? 30
        totalLimit = max(0.01, try c.decodeIfPresent(Double.self, forKey: .totalLimit) ?? 100)
        unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? "%"
        resetDate = try c.decodeIfPresent(Date.self, forKey: .resetDate) ?? Date().addingTimeInterval(3 * 3600)
        weeklyUsedValue = try c.decodeIfPresent(Double.self, forKey: .weeklyUsedValue) ?? 28
        weeklyTotalLimit = max(0.01, try c.decodeIfPresent(Double.self, forKey: .weeklyTotalLimit) ?? 100)
        weeklyResetDate = try c.decodeIfPresent(Date.self, forKey: .weeklyResetDate) ?? Date().addingTimeInterval(4 * 86400)
        secondaryLabel = try c.decodeIfPresent(String.self, forKey: .secondaryLabel) ?? ""
        endpointURL = try c.decodeIfPresent(String.self, forKey: .endpointURL) ?? ""
        apiKeyHint = try c.decodeIfPresent(String.self, forKey: .apiKeyHint) ?? ""
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        lastSyncedAt = try c.decodeIfPresent(Date.self, forKey: .lastSyncedAt) ?? Date()
    }

    // 5H Computed Properties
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

    // Weekly Computed Properties
    public var weeklyUsageFraction: Double {
        min(max(weeklyUsedValue / max(weeklyTotalLimit, 0.001), 0.0), 1.0)
    }
    public var weeklyRemainingFraction: Double {
        max(0.0, 1.0 - weeklyUsageFraction)
    }
    public var weeklyRemainingPercentInt: Int {
        max(0, 100 - Int((weeklyUsageFraction * 100.0).rounded()))
    }

    public func formattedResetCountdown(from now: Date = Date()) -> String {
        Self.formatInterval(resetDate.timeIntervalSince(now))
    }

    public func formattedWeeklyResetCountdown(from now: Date = Date()) -> String {
        Self.formatInterval(weeklyResetDate.timeIntervalSince(now))
    }

    private static func formatInterval(_ rawSeconds: TimeInterval) -> String {
        let diff = max(0, Int(rawSeconds))
        let hours = diff / 3600
        let minutes = (diff % 3600) / 60
        if hours >= 24 {
            let days = hours / 24
            return "\(days)d \(hours % 24)h"
        }
        return String(format: "%02d:%02d", hours, minutes)
    }
}

// MARK: - 2. Countdown & Time Progress Models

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
        accentHex: String = "#5CE1F5",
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
        return (total / 86400, (total % 86400) / 3600, (total % 3600) / 60)
    }

    public func progressFraction(at now: Date = Date()) -> Double {
        let totalSpan = targetDate.timeIntervalSince(startDate)
        guard totalSpan > 0 else { return 1.0 }
        return min(max(now.timeIntervalSince(startDate) / totalSpan, 0.0), 1.0)
    }
}

// MARK: - 3. Real-Time iPhone Duo Hardware Telemetry

public struct TelemetrySnapshot: Codable, Equatable, Sendable {
    public var cpuUsage: Double
    public var memoryUsage: Double
    public var memoryUsedGB: Double
    public var memoryTotalGB: Double
    public var storageUsage: Double
    public var storageFreeGB: Double
    public var batteryLevel: Double
    public var isCharging: Bool
    public var thermalLabel: String
    public var deviceModel: String
    public var sampledAt: Date

    public init(
        cpuUsage: Double = 0.22,
        memoryUsage: Double = 0.56,
        memoryUsedGB: Double = 6.72,
        memoryTotalGB: Double = 12.00,
        storageUsage: Double = 0.48,
        storageFreeGB: Double = 264.0,
        batteryLevel: Double = 0.88,
        isCharging: Bool = false,
        thermalLabel: String = "NOMINAL",
        deviceModel: String = "iPhone Duo",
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
    public var humidity: Int
    public var uvIndex: Int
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
        aqi: Int = 32,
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

    public init(id: String = UUID().uuidString, title: String, timeText: String, colorHex: String = "#5CE1F5", isAllDay: Bool = false) {
        self.id = id
        self.title = title
        self.timeText = timeText
        self.colorHex = colorHex
        self.isAllDay = isAllDay
    }
}

// MARK: - 6. Large Folder with INDEPENDENT Per-Folder Appearance Settings!

public enum FolderGridLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case grid2x2 = "2x2"
    case grid2x4 = "2x4"
    case grid3x3 = "3x3"
    case grid3x4 = "3x4"
    case grid4x4 = "4x4" // Tailored for unfolded 7.6" iPhone Duo ExtraLarge canvas!

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .grid2x2: return "2×2 极简四宫格 (4 应用)"
        case .grid2x4: return "2×4 宽幅八宫格 (8 应用)"
        case .grid3x3: return "3×3 经典九宫格 (9 应用)"
        case .grid3x4: return "3×4 满载大文件夹 (12 应用)"
        case .grid4x4: return "4×4 Duo 展开内屏矩阵 (16 应用)"
        }
    }

    public var columns: Int {
        switch self {
        case .grid2x2: return 2
        case .grid2x4, .grid3x4, .grid4x4: return 4
        case .grid3x3: return 3
        }
    }

    public var maxItems: Int {
        switch self {
        case .grid2x2: return 4
        case .grid2x4: return 8
        case .grid3x3: return 9
        case .grid3x4: return 12
        case .grid4x4: return 16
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
        self.urlScheme = urlScheme
        self.name = name
        self.symbolName = symbolName
        self.tintHex = tintHex
        self.category = category
    }

    public var launchURL: URL {
        URL(string: urlScheme) ?? URL(string: "kiwi://open")!
    }
}

/// Allows each Large Folder to override global style, transparency, icon shape, and accent independently!
public struct FolderStyleSettings: Codable, Equatable, Hashable, Sendable {
    public var useIndependentStyle: Bool
    public var customStyle: KIWIVisualStyle
    public var customAccent: KIWIAccentPreset
    /// 0.0 = Frameless floating icons on pure invisible background; 0.35 = tinted glass card
    public var backgroundOpacity: Double
    /// 0.24 = iOS Squircle, 0.50 = Full Circle / Pill
    public var iconCornerRatio: Double
    public var showFolderHeader: Bool
    public var coloredGlyphs: Bool

    public init(
        useIndependentStyle: Bool = true,
        customStyle: KIWIVisualStyle = .liquidGlass,
        customAccent: KIWIAccentPreset = .cyberCyan,
        backgroundOpacity: Double = 0.03,
        iconCornerRatio: Double = 0.28,
        showFolderHeader: Bool = true,
        coloredGlyphs: Bool = false
    ) {
        self.useIndependentStyle = useIndependentStyle
        self.customStyle = customStyle
        self.customAccent = customAccent
        self.backgroundOpacity = backgroundOpacity
        self.iconCornerRatio = iconCornerRatio
        self.showFolderHeader = showFolderHeader
        self.coloredGlyphs = coloredGlyphs
    }
}

public struct LauncherFolder: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var subtitle: String
    public var iconName: String
    public var gridLayout: FolderGridLayout
    public var showAppLabels: Bool
    public var styleSettings: FolderStyleSettings
    public var apps: [LauncherAppItem]

    public init(
        id: UUID = UUID(),
        title: String,
        subtitle: String = "DUO LAUNCHER",
        iconName: String = "square.grid.3x3.fill",
        gridLayout: FolderGridLayout = .grid3x3,
        showAppLabels: Bool = true,
        styleSettings: FolderStyleSettings = FolderStyleSettings(),
        apps: [LauncherAppItem]
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.iconName = iconName
        self.gridLayout = gridLayout
        self.showAppLabels = showAppLabels
        self.styleSettings = styleSettings
        self.apps = apps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "大文件夹"
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? "DUO LAUNCHER"
        iconName = try c.decodeIfPresent(String.self, forKey: .iconName) ?? "square.grid.3x3.fill"
        gridLayout = try c.decodeIfPresent(FolderGridLayout.self, forKey: .gridLayout) ?? .grid3x3
        showAppLabels = try c.decodeIfPresent(Bool.self, forKey: .showAppLabels) ?? true
        styleSettings = try c.decodeIfPresent(FolderStyleSettings.self, forKey: .styleSettings) ?? FolderStyleSettings()
        apps = try c.decodeIfPresent([LauncherAppItem].self, forKey: .apps) ?? []
    }

    public func resolvedTheme(fallback global: KIWIThemeConfiguration) -> KIWIThemeConfiguration {
        guard styleSettings.useIndependentStyle else { return global }
        var custom = global
        custom.style = styleSettings.customStyle
        custom.accent = styleSettings.customAccent
        custom.glassOpacityLevel = styleSettings.backgroundOpacity
        return custom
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
            (r, g, b) = (92, 225, 245)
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
