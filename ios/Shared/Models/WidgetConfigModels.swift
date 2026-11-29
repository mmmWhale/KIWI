import Foundation

// MARK: - 1. vTimer Countdown & Time Visualization Models
public enum TimeProgressScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case day = "day"
    case month = "month"
    case year = "year"

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .day: return "今日流逝"
        case .month: return "本月点阵"
        case .year: return "年度点阵"
        }
    }
}

public struct CountdownEvent: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var subtitle: String
    public var targetDate: Date
    public var startDate: Date
    public var iconSymbol: String
    public var progressScope: TimeProgressScope

    public init(
        id: UUID = UUID(),
        title: String,
        subtitle: String = "目标日倒计时",
        targetDate: Date,
        startDate: Date = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date(),
        iconSymbol: String = "hourglass",
        progressScope: TimeProgressScope = .year
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.targetDate = targetDate
        self.startDate = startDate
        self.iconSymbol = iconSymbol
        self.progressScope = progressScope
    }

    public func daysRemaining(from now: Date = Date()) -> Int {
        max(0, Int(ceil(targetDate.timeIntervalSince(now) / 86400.0)))
    }

    public static var sampleEvents: [CountdownEvent] {
        let now = Date()
        return [
            CountdownEvent(
                title: "2027 新年跨年",
                subtitle: "vTimer 年度时间进度",
                targetDate: Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 1)) ?? now.addingTimeInterval(86400 * 33),
                iconSymbol: "sparkles",
                progressScope: .year
            ),
            CountdownEvent(
                title: "AI Agent 正式发布",
                subtitle: "Sprint 里程碑冲刺",
                targetDate: now.addingTimeInterval(86400 * 14 + 3600 * 6),
                iconSymbol: "bolt.horizontal.circle.fill",
                progressScope: .month
            )
        ]
    }
}

// MARK: - 2. System Hardware Telemetry Snapshot (iPhone Duo A20 Pro)
public struct SystemMetricsSnapshot: Codable, Equatable, Sendable {
    public var cpuUsagePercent: Int           // 0...100
    public var performanceCoreLoad: [Double]  // 2 P-Cores + 4 E-Cores on A20 Pro
    public var memoryUsedGB: Double           // e.g. 9.4 GB
    public var memoryTotalGB: Double          // 16.0 GB Unified Memory on iPhone Duo
    public var memoryPressurePercent: Int
    public var gpuUsagePercent: Int
    public var thermalCelsius: Int
    public var batteryPercent: Int
    public var isCharging: Bool
    public var sampledAt: Date

    public init(
        cpuUsagePercent: Int = 28,
        performanceCoreLoad: [Double] = [0.46, 0.38, 0.24, 0.19, 0.16, 0.22],
        memoryUsedGB: Double = 9.4,
        memoryTotalGB: Double = 16.0,
        memoryPressurePercent: Int = 59,
        gpuUsagePercent: Int = 18,
        thermalCelsius: Int = 34,
        batteryPercent: Int = 86,
        isCharging: Bool = false,
        sampledAt: Date = Date()
    ) {
        self.cpuUsagePercent = cpuUsagePercent
        self.performanceCoreLoad = performanceCoreLoad
        self.memoryUsedGB = memoryUsedGB
        self.memoryTotalGB = memoryTotalGB
        self.memoryPressurePercent = memoryPressurePercent
        self.gpuUsagePercent = gpuUsagePercent
        self.thermalCelsius = thermalCelsius
        self.batteryPercent = batteryPercent
        self.isCharging = isCharging
        self.sampledAt = sampledAt
    }
}

// MARK: - 3. Weather Snapshot Model
public struct HourlyWeatherPoint: Codable, Equatable, Identifiable, Sendable {
    public var id: String { hourLabel }
    public var hourLabel: String
    public var tempCelsius: Int
    public var symbolName: String

    public init(hourLabel: String, tempCelsius: Int, symbolName: String) {
        self.hourLabel = hourLabel
        self.tempCelsius = tempCelsius
        self.symbolName = symbolName
    }
}

public struct WeatherSnapshot: Codable, Equatable, Sendable {
    public var cityName: String
    public var conditionText: String
    public var symbolName: String
    public var currentTempC: Int
    public var highTempC: Int
    public var lowTempC: Int
    public var humidityPercent: Int
    public var aqiValue: Int
    public var hourly: [HourlyWeatherPoint]

    public init(
        cityName: String = "上海 · 静安",
        conditionText: String = "晴间多云",
        symbolName: String = "cloud.sun.fill",
        currentTempC: Int = 17,
        highTempC: Int = 20,
        lowTempC: Int = 11,
        humidityPercent: Int = 54,
        aqiValue: Int = 28,
        hourly: [HourlyWeatherPoint] = [
            .init(hourLabel: "22:00", tempCelsius: 16, symbolName: "moon.stars.fill"),
            .init(hourLabel: "23:00", tempCelsius: 15, symbolName: "moon.stars.fill"),
            .init(hourLabel: "00:00", tempCelsius: 14, symbolName: "cloud.moon.fill"),
            .init(hourLabel: "01:00", tempCelsius: 13, symbolName: "cloud.moon.fill"),
            .init(hourLabel: "02:00", tempCelsius: 12, symbolName: "moon.fill")
        ]
    ) {
        self.cityName = cityName
        self.conditionText = conditionText
        self.symbolName = symbolName
        self.currentTempC = currentTempC
        self.highTempC = highTempC
        self.lowTempC = lowTempC
        self.humidityPercent = humidityPercent
        self.aqiValue = aqiValue
        self.hourly = hourly
    }

    public init(
        cityName: String,
        conditionText: String,
        symbol: String,
        currentTempC: Int,
        highTempC: Int,
        lowTempC: Int,
        humidityPercent: Int,
        aqiValue: Int,
        hourly: [HourlyWeatherPoint]
    ) {
        self.cityName = cityName
        self.conditionText = conditionText
        self.symbolName = symbol
        self.currentTempC = currentTempC
        self.highTempC = highTempC
        self.lowTempC = lowTempC
        self.humidityPercent = humidityPercent
        self.aqiValue = aqiValue
        self.hourly = hourly
    }

    public static let sample = WeatherSnapshot(
        cityName: "上海 · 静安",
        conditionText: "晴朗微风",
        symbol: "moon.stars.fill",
        currentTempC: 16,
        highTempC: 19,
        lowTempC: 11,
        humidityPercent: 52,
        aqiValue: 26,
        hourly: [
            .init(hourLabel: "22H", tempCelsius: 15, symbolName: "moon.stars.fill"),
            .init(hourLabel: "00H", tempCelsius: 14, symbolName: "cloud.moon.fill"),
            .init(hourLabel: "03H", tempCelsius: 12, symbolName: "moon.fill"),
            .init(hourLabel: "06H", tempCelsius: 13, symbolName: "sunrise.fill"),
            .init(hourLabel: "09H", tempCelsius: 17, symbolName: "sun.max.fill")
        ]
    )
}

// MARK: - 4. Calendar Agenda Item
public struct CalendarScheduleItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var timeText: String
    public var title: String
    public var accentHex: String

    public init(id: UUID = UUID(), timeText: String, title: String, accentHex: String = "#FF6B2B") {
        self.id = id
        self.timeText = timeText
        self.title = title
        self.accentHex = accentHex
    }

    public static let sampleList: [CalendarScheduleItem] = [
        .init(timeText: "10:00", title: "iPhone Duo 双屏设计评审", accentHex: "#FF6B2B"),
        .init(timeText: "15:30", title: "AI 模型推理配额巡检", accentHex: "#00F0FF")
    ]
}

// MARK: - 5. Aesthetic Large Folder (大文件夹启动器) Model
public struct LauncherAppItem: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var systemIcon: String
    public var urlScheme: String
    public var tintHex: String
    public var unreadCount: Int

    public init(
        id: UUID = UUID(),
        name: String,
        systemIcon: String,
        urlScheme: String,
        tintHex: String,
        unreadCount: Int = 0
    ) {
        self.id = id
        self.name = name
        self.systemIcon = systemIcon
        self.urlScheme = urlScheme
        self.tintHex = tintHex
        self.unreadCount = unreadCount
    }
}

public struct LargeFolderConfig: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var folderTitle: String
    public var gridColumns: Int
    public var items: [LauncherAppItem]

    public init(id: UUID = UUID(), folderTitle: String, gridColumns: Int = 3, items: [LauncherAppItem]) {
        self.id = id
        self.folderTitle = folderTitle
        self.gridColumns = gridColumns
        self.items = items
    }

    public static let sampleAIWorkspace = LargeFolderConfig(
        folderTitle: "AI 极客工作台",
        gridColumns: 3,
        items: [
            .init(name: "ChatGPT", systemIcon: "sparkles", urlScheme: "chatgpt://", tintHex: "#10A37F", unreadCount: 2),
            .init(name: "Claude", systemIcon: "brain.head.profile", urlScheme: "claude://", tintHex: "#D97757", unreadCount: 0),
            .init(name: "Gemini", systemIcon: "wand.and.stars", urlScheme: "googlegemini://", tintHex: "#4F8EF7", unreadCount: 1),
            .init(name: "DeepSeek", systemIcon: "waveform.path.ecg", urlScheme: "deepseek://", tintHex: "#4D6BFE", unreadCount: 0),
            .init(name: "GitHub", systemIcon: "chevron.left.forwardslash.chevron.right", urlScheme: "github://", tintHex: "#8B949E", unreadCount: 5),
            .init(name: "终端 SSH", systemIcon: "terminal.fill", urlScheme: "termius://", tintHex: "#32FF7E", unreadCount: 0),
            .init(name: "Perplexity", systemIcon: "magnifyingglass.circle.fill", urlScheme: "perplexity://", tintHex: "#20B8CD", unreadCount: 0),
            .init(name: "快捷指令", systemIcon: "square.stack.3d.up.fill", urlScheme: "shortcuts://", tintHex: "#FF6B2B", unreadCount: 0),
            .init(name: "日历日程", systemIcon: "calendar", urlScheme: "calshow://", tintHex: "#FF3B5C", unreadCount: 3)
        ]
    )
}
