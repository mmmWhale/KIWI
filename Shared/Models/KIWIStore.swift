import Foundation
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Unified Widget Data Snapshot

public struct KIWIDashboardSnapshot: Codable, Sendable {
    public var theme: KIWIThemeConfiguration
    public var quotaAccounts: [AIQuotaAccount]
    public var quotaBridgeURL: String
    public var countdowns: [CountdownEvent]
    public var telemetry: TelemetrySnapshot
    public var weather: WeatherSnapshot
    public var calendarEvents: [CalendarEventSummary]
    public var folders: [LauncherFolder]

    public init(
        theme: KIWIThemeConfiguration,
        quotaAccounts: [AIQuotaAccount],
        quotaBridgeURL: String,
        countdowns: [CountdownEvent],
        telemetry: TelemetrySnapshot,
        weather: WeatherSnapshot,
        calendarEvents: [CalendarEventSummary],
        folders: [LauncherFolder]
    ) {
        self.theme = theme
        self.quotaAccounts = quotaAccounts
        self.quotaBridgeURL = quotaBridgeURL
        self.countdowns = countdowns
        self.telemetry = telemetry
        self.weather = weather
        self.calendarEvents = calendarEvents
        self.folders = folders
    }
}

// MARK: - Shared Persistence Store (App Group + Standard Fallback)

public final class KIWIStore: ObservableObject {
    public static let appGroupID = "group.com.kiwi.widgets"
    private static let snapshotKey = "kiwi.dashboard.snapshot.v1"

    @Published public var theme: KIWIThemeConfiguration
    @Published public var quotaAccounts: [AIQuotaAccount]
    @Published public var quotaBridgeURL: String
    @Published public var countdowns: [CountdownEvent]
    @Published public var telemetry: TelemetrySnapshot
    @Published public var weather: WeatherSnapshot
    @Published public var calendarEvents: [CalendarEventSummary]
    @Published public var folders: [LauncherFolder]

    public static let shared = KIWIStore()

    public init() {
        let initial = Self.loadSnapshot()
        self.theme = initial.theme
        self.quotaAccounts = initial.quotaAccounts
        self.quotaBridgeURL = initial.quotaBridgeURL
        self.countdowns = initial.countdowns
        self.telemetry = initial.telemetry
        self.weather = initial.weather
        self.calendarEvents = initial.calendarEvents
        self.folders = initial.folders
    }

    public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    public static func loadSnapshot() -> KIWIDashboardSnapshot {
        let defaults = sharedDefaults
        if let data = defaults.data(forKey: snapshotKey),
           let decoded = try? JSONDecoder().decode(KIWIDashboardSnapshot.self, from: data) {
            return decoded
        }
        if let stdData = UserDefaults.standard.data(forKey: snapshotKey),
           let decoded = try? JSONDecoder().decode(KIWIDashboardSnapshot.self, from: stdData) {
            return decoded
        }
        return defaultSnapshot()
    }

    public func currentSnapshot() -> KIWIDashboardSnapshot {
        KIWIDashboardSnapshot(
            theme: theme,
            quotaAccounts: quotaAccounts,
            quotaBridgeURL: quotaBridgeURL,
            countdowns: countdowns,
            telemetry: telemetry,
            weather: weather,
            calendarEvents: calendarEvents,
            folders: folders
        )
    }

    public func saveAndReloadWidgets() {
        let snap = currentSnapshot()
        Self.persistSnapshot(snap)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    public static func persistSnapshot(_ snapshot: KIWIDashboardSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        sharedDefaults.set(data, forKey: snapshotKey)
        UserDefaults.standard.set(data, forKey: snapshotKey)
    }

    // MARK: - Rich Default Presets

    public static func defaultSnapshot(now: Date = Date()) -> KIWIDashboardSnapshot {
        let cal = Calendar.current
        let nextYear = cal.component(.year, from: now) + 1
        let newYearDate = cal.date(from: DateComponents(year: nextYear, month: 1, day: 1)) ?? now.addingTimeInterval(86400 * 32)
        let yearStart = cal.date(from: DateComponents(year: cal.component(.year, from: now), month: 1, day: 1)) ?? now.addingTimeInterval(-86400 * 300)

        let quotas: [AIQuotaAccount] = [
            AIQuotaAccount(
                platform: .antigravity,
                planLabel: "Google AI Ultra",
                usedValue: 22, // 78% Remaining -> Healthy Mint-Cyan
                totalLimit: 100,
                unit: "%",
                resetDate: now.addingTimeInterval(2 * 3600 + 18 * 60),
                weeklyUsedValue: 19, // 81% Remaining
                weeklyTotalLimit: 100,
                weeklyResetDate: now.addingTimeInterval(4 * 86400 + 11 * 3600),
                secondaryLabel: "Gemini 4 · Claude"
            ),
            AIQuotaAccount(
                platform: .codex,
                planLabel: "Codex Pro · CLI",
                usedValue: 58, // 42% Remaining -> Moderate Warm Amber
                totalLimit: 100,
                unit: "%",
                resetDate: now.addingTimeInterval(3 * 3600 + 42 * 60),
                weeklyUsedValue: 41, // 59% Remaining
                weeklyTotalLimit: 100,
                weeklyResetDate: now.addingTimeInterval(3 * 86400 + 16 * 3600),
                secondaryLabel: "codex-1 · o3"
            ),
            AIQuotaAccount(
                platform: .claudeCode,
                planLabel: "Max 20x",
                usedValue: 84, // 16% Remaining -> Low Quota Orange-Red!
                totalLimit: 100,
                unit: "%",
                resetDate: now.addingTimeInterval(1 * 3600 + 12 * 60),
                weeklyUsedValue: 82, // 18% Remaining -> Low Quota Orange-Red!
                weeklyTotalLimit: 100,
                weeklyResetDate: now.addingTimeInterval(1 * 86400 + 4 * 3600),
                secondaryLabel: "Opus · Sonnet"
            ),
            AIQuotaAccount(
                platform: .cursor,
                planLabel: "Pro Pool",
                usedValue: 18,
                totalLimit: 100,
                unit: "%",
                resetDate: now.addingTimeInterval(4 * 3600 + 50 * 60),
                weeklyUsedValue: 36,
                weeklyTotalLimit: 100,
                weeklyResetDate: now.addingTimeInterval(6 * 86400),
                secondaryLabel: "Fast Requests"
            )
        ]

        let countdowns: [CountdownEvent] = [
            CountdownEvent(
                title: "\(nextYear) 跨年倒计时",
                startDate: yearStart,
                targetDate: newYearDate,
                iconName: "sparkles",
                accentHex: "#A3E635",
                isPinned: true,
                showHoursMinutes: true
            ),
            CountdownEvent(
                title: "KIWI v2 里程碑发布",
                startDate: now.addingTimeInterval(-86400 * 10),
                targetDate: now.addingTimeInterval(86400 * 14 + 3600 * 6),
                iconName: "rocket.fill",
                accentHex: "#22D3EE",
                isPinned: false,
                showHoursMinutes: true
            ),
            CountdownEvent(
                title: "周末假期充电",
                startDate: now.addingTimeInterval(-86400 * 3),
                targetDate: now.addingTimeInterval(86400 * 5 + 3600 * 3),
                iconName: "sun.haze.fill",
                accentHex: "#FFB800",
                isPinned: false,
                showHoursMinutes: true
            )
        ]

        let events: [CalendarEventSummary] = [
            CalendarEventSummary(title: "KIWI Liquid Glass 设计评审", timeText: "10:30", colorHex: "#A3E635"),
            CalendarEventSummary(title: "Antigravity Agent 自动化联调", timeText: "14:00", colorHex: "#22D3EE"),
            CalendarEventSummary(title: "夜跑 5KM · 心率恢复", timeText: "20:00", colorHex: "#FB7185")
        ]

        let folders: [LauncherFolder] = [
            LauncherFolder(
                title: "AI & 极客工作台",
                subtitle: "DEV · AGENTS",
                iconName: "cpu.fill",
                gridLayout: .grid3x3,
                showAppLabels: true,
                apps: Array(presetAppLibrary.prefix(9))
            ),
            LauncherFolder(
                title: "高频效率矩阵",
                subtitle: "DAILY FLOW",
                iconName: "square.grid.3x3.topleft.filled",
                gridLayout: .grid3x4,
                showAppLabels: true,
                apps: Array(presetAppLibrary.suffix(12))
            )
        ]

        return KIWIDashboardSnapshot(
            theme: KIWIThemeConfiguration(),
            quotaAccounts: quotas,
            quotaBridgeURL: "",
            countdowns: countdowns,
            telemetry: TelemetrySnapshot(sampledAt: now),
            weather: WeatherSnapshot(updatedAt: now),
            calendarEvents: events,
            folders: folders
        )
    }

    // MARK: - Built-in 24 Popular iOS App URL Schemes for Large Folder Widget

    public static let presetAppLibrary: [LauncherAppItem] = [
        LauncherAppItem(name: "ChatGPT", urlScheme: "chatgpt://", symbolName: "bubble.left.and.text.bubble.right.fill", tintHex: "#10B981", category: "AI"),
        LauncherAppItem(name: "Claude", urlScheme: "claude://", symbolName: "sparkles", tintHex: "#D97757", category: "AI"),
        LauncherAppItem(name: "GitHub", urlScheme: "github://", symbolName: "chevron.left.forwardslash.chevron.right", tintHex: "#F5F7FC", category: "开发"),
        LauncherAppItem(name: "快捷指令", urlScheme: "shortcuts://", symbolName: "square.stack.3d.up.fill", tintHex: "#60A5FA", category: "系统"),
        LauncherAppItem(name: "终端 SSH", urlScheme: "termius://", symbolName: "terminal.fill", tintHex: "#A3E635", category: "开发"),
        LauncherAppItem(name: "Notion", urlScheme: "notion://", symbolName: "doc.text.fill", tintHex: "#E2E8F0", category: "效率"),
        LauncherAppItem(name: "备忘录", urlScheme: "mobilenotes://", symbolName: "note.text", tintHex: "#FBBF24", category: "系统"),
        LauncherAppItem(name: "日历", urlScheme: "calshow://", symbolName: "calendar", tintHex: "#FB7185", category: "系统"),
        LauncherAppItem(name: "Safari", urlScheme: "x-web-search://", symbolName: "safari.fill", tintHex: "#38BDF8", category: "系统"),

        LauncherAppItem(name: "微信", urlScheme: "weixin://", symbolName: "message.fill", tintHex: "#22C55E", category: "社交"),
        LauncherAppItem(name: "支付宝", urlScheme: "alipay://", symbolName: "creditcard.fill", tintHex: "#3B82F6", category: "生活"),
        LauncherAppItem(name: "扫一扫", urlScheme: "alipayqr://platformapi/startapp?saId=10000007", symbolName: "qrcode.viewfinder", tintHex: "#22D3EE", category: "生活"),
        LauncherAppItem(name: "小红书", urlScheme: "xhsdiscover://", symbolName: "book.closed.fill", tintHex: "#F43F5E", category: "社交"),
        LauncherAppItem(name: "哔哩哔哩", urlScheme: "bilibili://", symbolName: "play.tv.fill", tintHex: "#EC4899", category: "影音"),
        LauncherAppItem(name: "Apple Music", urlScheme: "music://", symbolName: "music.note", tintHex: "#FB7185", category: "影音"),
        LauncherAppItem(name: "Spotify", urlScheme: "spotify://", symbolName: "waveform.circle.fill", tintHex: "#22C55E", category: "影音"),
        LauncherAppItem(name: "Telegram", urlScheme: "tg://", symbolName: "paperplane.fill", tintHex: "#38BDF8", category: "社交"),
        LauncherAppItem(name: "X / Twitter", urlScheme: "twitter://", symbolName: "at", tintHex: "#E2E8F0", category: "社交"),
        LauncherAppItem(name: "相机", urlScheme: "camera://", symbolName: "camera.fill", tintHex: "#94A3B8", category: "系统"),
        LauncherAppItem(name: "相册", urlScheme: "photos-redirect://", symbolName: "photo.on.rectangle.angled", tintHex: "#C084FC", category: "系统"),
        LauncherAppItem(name: "地图", urlScheme: "maps://", symbolName: "location.fill", tintHex: "#34D399", category: "出行"),
        LauncherAppItem(name: "提醒事项", urlScheme: "x-apple-reminderkit://", symbolName: "checklist", tintHex: "#F97316", category: "效率"),
        LauncherAppItem(name: "文件", urlScheme: "shareddocuments://", symbolName: "folder.fill", tintHex: "#60A5FA", category: "系统"),
        LauncherAppItem(name: "设置", urlScheme: "App-Prefs://", symbolName: "gearshape.fill", tintHex: "#94A3B8", category: "系统")
    ]
}
