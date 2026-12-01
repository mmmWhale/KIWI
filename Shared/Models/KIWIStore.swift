import Foundation
import Combine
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

// MARK: - Shared Persistence Store (App Group + Atomic Field-Level Runtime Merge + Swift 6 @MainActor)

@MainActor
public final class KIWIStore: ObservableObject {
    nonisolated public static let appGroupID = "group.com.kiwi.widgets"
    // Bumped to v2 so legacy hardcoded fake demo numbers are cleanly replaced with honest unconfigured/live states
    nonisolated private static let snapshotKey = "kiwi.dashboard.snapshot.v2"
    nonisolated private static let snapshotLock = NSLock()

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
        let knownKeys = initial.quotaAccounts.flatMap { [$0.id.uuidString, "custom." + $0.id.uuidString] }
        KeychainVault.migrateAllLegacySecrets(knownAccountKeys: knownKeys)
        self.theme = initial.theme
        self.quotaAccounts = initial.quotaAccounts
        self.quotaBridgeURL = initial.quotaBridgeURL
        self.countdowns = initial.countdowns
        self.telemetry = initial.telemetry
        self.weather = initial.weather
        self.calendarEvents = initial.calendarEvents
        self.folders = initial.folders
    }

    nonisolated public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    nonisolated public static func loadSnapshot() -> KIWIDashboardSnapshot {
        snapshotLock.lock()
        defer { snapshotLock.unlock() }
        return loadSnapshotLocked()
    }

    nonisolated private static func loadSnapshotLocked() -> KIWIDashboardSnapshot {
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

    /// Synchronizes main-app in-memory store with a newly merged snapshot (e.g. after `RefreshKIWIWidgetsIntent`).
    public func applySnapshotFromDisk(_ snapshot: KIWIDashboardSnapshot) {
        self.theme = snapshot.theme
        self.quotaAccounts = snapshot.quotaAccounts
        self.quotaBridgeURL = snapshot.quotaBridgeURL
        self.countdowns = snapshot.countdowns
        self.telemetry = snapshot.telemetry
        self.weather = snapshot.weather
        self.calendarEvents = snapshot.calendarEvents
        self.folders = snapshot.folders
    }

    public func saveAndReloadWidgets() {
        let snap = currentSnapshot()
        Self.persistSnapshot(snap)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    nonisolated public static func persistSnapshot(_ snapshot: KIWIDashboardSnapshot) {
        snapshotLock.lock()
        defer { snapshotLock.unlock() }
        persistSnapshotLocked(snapshot)
    }

    nonisolated private static func persistSnapshotLocked(_ snapshot: KIWIDashboardSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        sharedDefaults.set(data, forKey: snapshotKey)
        UserDefaults.standard.set(data, forKey: snapshotKey)
    }

    /// Atomically re-reads the latest user-configured snapshot from disk and merges ONLY freshly sampled
    /// runtime fields (telemetry, quota metrics, weather, calendar) so background widget/intent refreshes
    /// NEVER overwrite concurrent user edits to theme, folders, countdowns, or account settings!
    @discardableResult
    nonisolated public static func mergeAndPersistRuntimeData(
        telemetry: TelemetrySnapshot? = nil,
        refreshedQuotas: [AIQuotaAccount]? = nil,
        weather: WeatherSnapshot? = nil,
        weatherRequestedCity: String? = nil,
        calendarEvents: [CalendarEventSummary]? = nil
    ) -> KIWIDashboardSnapshot {
        snapshotLock.lock()
        defer { snapshotLock.unlock() }

        var latest = loadSnapshotLocked()

        if let telemetry {
            latest.telemetry = telemetry
        }

        if let refreshedQuotas {
            let refreshedByID = Dictionary(refreshedQuotas.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
            for idx in latest.quotaAccounts.indices {
                let current = latest.quotaAccounts[idx]
                // Never clobber manual calibration or an account whose connectionMode changed mid-flight!
                guard current.connectionMode != .manualOrPush,
                      let fresh = refreshedByID[current.id],
                      fresh.connectionMode == current.connectionMode else {
                    continue
                }
                latest.quotaAccounts[idx].planLabel = fresh.planLabel
                latest.quotaAccounts[idx].usedValue = fresh.usedValue
                latest.quotaAccounts[idx].totalLimit = fresh.totalLimit
                latest.quotaAccounts[idx].unit = fresh.unit
                latest.quotaAccounts[idx].resetDate = fresh.resetDate
                latest.quotaAccounts[idx].weeklyUsedValue = fresh.weeklyUsedValue
                latest.quotaAccounts[idx].weeklyTotalLimit = fresh.weeklyTotalLimit
                latest.quotaAccounts[idx].weeklyResetDate = fresh.weeklyResetDate
                latest.quotaAccounts[idx].hasFiveHourData = fresh.hasFiveHourData
                latest.quotaAccounts[idx].hasWeeklyData = fresh.hasWeeklyData
                latest.quotaAccounts[idx].metricKind = fresh.metricKind
                latest.quotaAccounts[idx].syncState = fresh.syncState
                latest.quotaAccounts[idx].lastSyncMessage = fresh.lastSyncMessage
                latest.quotaAccounts[idx].secondaryLabel = fresh.secondaryLabel
                latest.quotaAccounts[idx].lastSyncedAt = fresh.lastSyncedAt
            }
        }

        if let weather {
            // Only apply weather if user did not switch to a different city while the fetch was in-flight
            if weatherRequestedCity == nil || latest.weather.cityName == weatherRequestedCity {
                latest.weather = weather
            }
        }

        if let calendarEvents {
            latest.calendarEvents = calendarEvents
        }

        persistSnapshotLocked(latest)
        return latest
    }

    /// Supports real external quota updates via iOS Shortcuts / CLI URL scheme:
    /// Example: `kiwi://update-quota?platform=antigravity&fiveHourRemaining=78&weeklyRemaining=81`
    @MainActor
    public func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "kiwi" else { return }
        guard url.host?.lowercased() == "update-quota",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = comps.queryItems else {
            return
        }

        let dict = Dictionary(items.compactMap { item -> (String, String)? in
            guard let val = item.value else { return nil }
            return (item.name, val)
        }, uniquingKeysWith: { _, last in last })

        guard let rawPlatform = dict["platform"],
              let platform = AIQuotaPlatform(rawValue: rawPlatform) else {
            return
        }

        let rem5H = Double(dict["fiveHourRemaining"] ?? "")
        let remWK = Double(dict["weeklyRemaining"] ?? "")
        let used5H = Double(dict["fiveHourUsed"] ?? "")
        let usedWK = Double(dict["weeklyUsed"] ?? "")

        if let idx = quotaAccounts.firstIndex(where: { $0.platform == platform }) {
            if let r5 = rem5H {
                quotaAccounts[idx].totalLimit = 100
                quotaAccounts[idx].usedValue = max(0, min(100, 100 - r5))
                quotaAccounts[idx].hasFiveHourData = true
            } else if let u5 = used5H {
                quotaAccounts[idx].usedValue = u5
                quotaAccounts[idx].hasFiveHourData = true
            }
            if let rw = remWK {
                quotaAccounts[idx].weeklyTotalLimit = 100
                quotaAccounts[idx].weeklyUsedValue = max(0, min(100, 100 - rw))
                quotaAccounts[idx].hasWeeklyData = true
            } else if let uw = usedWK {
                quotaAccounts[idx].weeklyUsedValue = uw
                quotaAccounts[idx].hasWeeklyData = true
            }
            quotaAccounts[idx].metricKind = .rollingWindow
            quotaAccounts[idx].syncState = .live
            quotaAccounts[idx].lastSyncedAt = Date()
            quotaAccounts[idx].lastSyncMessage = "已通过 URL Scheme 实时推送更新"
            saveAndReloadWidgets()
        }
    }

    // MARK: - Honest Default Snapshot (Zero Fake Quota Numbers!)

    nonisolated public static func defaultSnapshot(now: Date = Date()) -> KIWIDashboardSnapshot {
        let cal = Calendar.current
        let nextYear = cal.component(.year, from: now) + 1
        let newYearDate = cal.date(from: DateComponents(year: nextYear, month: 1, day: 1)) ?? now.addingTimeInterval(86400 * 32)
        let yearStart = cal.date(from: DateComponents(year: cal.component(.year, from: now), month: 1, day: 1)) ?? now.addingTimeInterval(-86400 * 300)

        // All AI quota accounts start honestly in `.unconfigured` (`--%`) until real API Token or Bridge connects!
        let quotas: [AIQuotaAccount] = [
            AIQuotaAccount(
                platform: .antigravity,
                planLabel: "Bridge / API",
                connectionMode: .lanBridge,
                syncState: .unconfigured,
                lastSyncMessage: "待接入电脑端 Bridge 或自定义接口"
            ),
            AIQuotaAccount(
                platform: .codex,
                planLabel: "OAuth / Org API",
                connectionMode: .directAPI,
                syncState: .unconfigured,
                lastSyncMessage: "待配置 Codex OAuth Token 或 Admin Key"
            ),
            AIQuotaAccount(
                platform: .claudeCode,
                planLabel: "OAuth API",
                connectionMode: .directAPI,
                syncState: .unconfigured,
                lastSyncMessage: "待配置 Claude OAuth Token"
            )
        ]

        let countdowns: [CountdownEvent] = [
            CountdownEvent(
                title: "\(nextYear) 跨年倒计时",
                startDate: yearStart,
                targetDate: newYearDate,
                iconName: "sparkles",
                accentHex: "#5CE1F5",
                isPinned: true,
                showHoursMinutes: true
            )
        ]

        let folders: [LauncherFolder] = [
            LauncherFolder(
                title: "本机常用应用",
                subtitle: "LOCAL APPS",
                iconName: "square.grid.3x3.fill",
                gridLayout: .grid3x3,
                showAppLabels: true,
                apps: Array(presetAppLibrary.prefix(9))
            ),
            LauncherFolder(
                title: "AI 与效率工具",
                subtitle: "WORKFLOW",
                iconName: "cpu.fill",
                gridLayout: .grid3x4,
                showAppLabels: true,
                apps: Array(presetAppLibrary.dropFirst(9).prefix(12))
            )
        ]

        return KIWIDashboardSnapshot(
            theme: KIWIThemeConfiguration(),
            quotaAccounts: quotas,
            quotaBridgeURL: "",
            countdowns: countdowns,
            telemetry: TelemetrySnapshot(sampledAt: now),
            weather: WeatherSnapshot(updatedAt: now),
            calendarEvents: [],
            folders: folders
        )
    }

    // MARK: - 48 Local iOS App Schemes (Matched with Info.plist LSApplicationQueriesSchemes for On-Device Install Detection!)

    nonisolated public static let presetAppLibrary: [LauncherAppItem] = [
        // 系统原生
        LauncherAppItem(name: "微信", urlScheme: "weixin://", bundleIdentifier: "com.tencent.xin", symbolName: "message.fill", tintHex: "#22C55E", category: "社交生活"),
        LauncherAppItem(name: "支付宝", urlScheme: "alipay://", bundleIdentifier: "com.alipay.iphoneclient", symbolName: "creditcard.fill", tintHex: "#3B82F6", category: "社交生活"),
        LauncherAppItem(name: "扫一扫", urlScheme: "alipayqr://platformapi/startapp?saId=10000007", bundleIdentifier: "com.alipay.iphoneclient", symbolName: "qrcode.viewfinder", tintHex: "#38BDF8", category: "社交生活"),
        LauncherAppItem(name: "相机", urlScheme: "camera://", bundleIdentifier: "com.apple.camera", symbolName: "camera.fill", tintHex: "#94A3B8", category: "系统原生"),
        LauncherAppItem(name: "相册", urlScheme: "photos-redirect://", bundleIdentifier: "com.apple.mobileslideshow", symbolName: "photo.on.rectangle.angled", tintHex: "#C084FC", category: "系统原生"),
        LauncherAppItem(name: "系统设置", urlScheme: "App-Prefs://", bundleIdentifier: "com.apple.Preferences", symbolName: "gearshape.fill", tintHex: "#94A3B8", category: "系统原生"),
        LauncherAppItem(name: "快捷指令", urlScheme: "shortcuts://", bundleIdentifier: "com.apple.shortcuts", symbolName: "square.stack.3d.up.fill", tintHex: "#60A5FA", category: "系统原生"),
        LauncherAppItem(name: "备忘录", urlScheme: "mobilenotes://", bundleIdentifier: "com.apple.mobilenotes", symbolName: "note.text", tintHex: "#FBBF24", category: "系统原生"),
        LauncherAppItem(name: "日历", urlScheme: "calshow://", bundleIdentifier: "com.apple.mobilecal", symbolName: "calendar", tintHex: "#FB7185", category: "系统原生"),

        // AI 与开发
        LauncherAppItem(name: "ChatGPT", urlScheme: "chatgpt://", bundleIdentifier: "com.openai.chat", symbolName: "bubble.left.and.text.bubble.right.fill", tintHex: "#10B981", category: "AI与开发"),
        LauncherAppItem(name: "Claude", urlScheme: "claude://", bundleIdentifier: "com.anthropic.claude", symbolName: "sparkles", tintHex: "#F97316", category: "AI与开发"),
        LauncherAppItem(name: "DeepSeek", urlScheme: "deepseek://", bundleIdentifier: "com.deepseek.chat", symbolName: "waveform.path.ecg", tintHex: "#3B82F6", category: "AI与开发"),
        LauncherAppItem(name: "豆包", urlScheme: "doubao://", bundleIdentifier: "com.larus.nova", symbolName: "sparkles.rectangle.stack.fill", tintHex: "#38BDF8", category: "AI与开发"),
        LauncherAppItem(name: "Kimi", urlScheme: "kimi://", bundleIdentifier: "com.moonshot.kimichat", symbolName: "moon.stars.fill", tintHex: "#818CF8", category: "AI与开发"),
        LauncherAppItem(name: "GitHub", urlScheme: "github://", bundleIdentifier: "com.github.stormbreaker", symbolName: "chevron.left.forwardslash.chevron.right", tintHex: "#F8FAFC", category: "AI与开发"),
        LauncherAppItem(name: "Termius", urlScheme: "termius://", bundleIdentifier: "com.termius.ios", symbolName: "terminal.fill", tintHex: "#A3E635", category: "AI与开发"),
        LauncherAppItem(name: "Working Copy", urlScheme: "working-copy://", bundleIdentifier: "com.appliedphasor.working-copy", symbolName: "arrow.triangle.branch", tintHex: "#60A5FA", category: "AI与开发"),
        LauncherAppItem(name: "Notion", urlScheme: "notion://", bundleIdentifier: "notion.id", symbolName: "doc.text.fill", tintHex: "#E2E8F0", category: "效率办公"),

        // 效率办公与高频本地应用
        LauncherAppItem(name: "飞书", urlScheme: "feishu://", bundleIdentifier: "com.bytedance.ee.lark", symbolName: "paperplane.circle.fill", tintHex: "#38BDF8", category: "效率办公"),
        LauncherAppItem(name: "钉钉", urlScheme: "dingtalk://", bundleIdentifier: "com.laiwang.DingTalk", symbolName: "bolt.horizontal.circle.fill", tintHex: "#2563EB", category: "效率办公"),
        LauncherAppItem(name: "企业微信", urlScheme: "wxwork://", bundleIdentifier: "com.tencent.ww", symbolName: "building.2.fill", tintHex: "#3B82F6", category: "效率办公"),
        LauncherAppItem(name: "小红书", urlScheme: "xhsdiscover://", bundleIdentifier: "com.xingin.discover", symbolName: "book.closed.fill", tintHex: "#F43F5E", category: "社交生活"),
        LauncherAppItem(name: "抖音", urlScheme: "snssdk1128://", bundleIdentifier: "com.ss.iphone.ugc.Aweme", symbolName: "music.quarternote.3", tintHex: "#F43F5E", category: "影音娱乐"),
        LauncherAppItem(name: "哔哩哔哩", urlScheme: "bilibili://", bundleIdentifier: "tv.danmaku.bilianime", symbolName: "play.tv.fill", tintHex: "#EC4899", category: "影音娱乐"),
        LauncherAppItem(name: "美团", urlScheme: "imeituan://", bundleIdentifier: "com.meituan.imeituan", symbolName: "bag.fill", tintHex: "#FACC15", category: "社交生活"),
        LauncherAppItem(name: "淘宝", urlScheme: "taobao://", bundleIdentifier: "com.taobao.taobao4iphone", symbolName: "cart.fill", tintHex: "#FB923C", category: "社交生活"),
        LauncherAppItem(name: "京东", urlScheme: "openapp.jdmobile://", bundleIdentifier: "com.360buy.jdmobile", symbolName: "shippingbox.fill", tintHex: "#EF4444", category: "社交生活"),
        LauncherAppItem(name: "拼多多", urlScheme: "pinduoduo://", bundleIdentifier: "com.xunmeng.pinduoduo", symbolName: "tag.fill", tintHex: "#F87171", category: "社交生活"),
        LauncherAppItem(name: "高德地图", urlScheme: "iosamap://", bundleIdentifier: "com.autonavi.amap", symbolName: "location.north.line.fill", tintHex: "#38BDF8", category: "出行导航"),
        LauncherAppItem(name: "百度地图", urlScheme: "baidumap://", bundleIdentifier: "com.baidu.map", symbolName: "map.fill", tintHex: "#60A5FA", category: "出行导航"),
        LauncherAppItem(name: "Apple 地图", urlScheme: "maps://", bundleIdentifier: "com.apple.Maps", symbolName: "location.fill", tintHex: "#34D399", category: "出行导航"),
        LauncherAppItem(name: "网易云音乐", urlScheme: "orpheus://", bundleIdentifier: "com.netease.cloudmusic", symbolName: "headphones", tintHex: "#EF4444", category: "影音娱乐"),
        LauncherAppItem(name: "QQ音乐", urlScheme: "qqmusic://", bundleIdentifier: "com.tencent.QQMusic", symbolName: "music.note.list", tintHex: "#22C55E", category: "影音娱乐"),
        LauncherAppItem(name: "Apple Music", urlScheme: "music://", bundleIdentifier: "com.apple.Music", symbolName: "music.note", tintHex: "#FB7185", category: "影音娱乐"),
        LauncherAppItem(name: "Spotify", urlScheme: "spotify://", bundleIdentifier: "com.spotify.client", symbolName: "waveform.circle.fill", tintHex: "#22C55E", category: "影音娱乐"),
        LauncherAppItem(name: "YouTube", urlScheme: "youtube://", bundleIdentifier: "com.google.ios.youtube", symbolName: "play.rectangle.fill", tintHex: "#EF4444", category: "影音娱乐"),
        LauncherAppItem(name: "QQ", urlScheme: "mqq://", bundleIdentifier: "com.tencent.mqq", symbolName: "bubble.right.fill", tintHex: "#38BDF8", category: "社交生活"),
        LauncherAppItem(name: "微博", urlScheme: "sinaweibo://", bundleIdentifier: "com.sina.weibo", symbolName: "flame.fill", tintHex: "#F97316", category: "社交生活"),
        LauncherAppItem(name: "知乎", urlScheme: "zhihu://", bundleIdentifier: "com.zhihu.ios", symbolName: "questionmark.bubble.fill", tintHex: "#3B82F6", category: "社交生活"),
        LauncherAppItem(name: "Telegram", urlScheme: "tg://", bundleIdentifier: "ph.telegra.Telegraph", symbolName: "paperplane.fill", tintHex: "#38BDF8", category: "社交生活"),
        LauncherAppItem(name: "X", urlScheme: "twitter://", bundleIdentifier: "com.atebits.Tweetie2", symbolName: "at", tintHex: "#E2E8F0", category: "社交生活"),
        LauncherAppItem(name: "电话", urlScheme: "tel://", bundleIdentifier: "com.apple.mobilephone", symbolName: "phone.fill", tintHex: "#22C55E", category: "系统原生"),
        LauncherAppItem(name: "信息", urlScheme: "sms://", bundleIdentifier: "com.apple.MobileSMS", symbolName: "message.badge.filled.fill", tintHex: "#4ADE80", category: "系统原生"),
        LauncherAppItem(name: "邮件", urlScheme: "mailto://", bundleIdentifier: "com.apple.mobilemail", symbolName: "envelope.fill", tintHex: "#38BDF8", category: "系统原生"),
        LauncherAppItem(name: "提醒事项", urlScheme: "x-apple-reminderkit://", bundleIdentifier: "com.apple.reminders", symbolName: "checklist", tintHex: "#F97316", category: "系统原生"),
        LauncherAppItem(name: "文件", urlScheme: "shareddocuments://", bundleIdentifier: "com.apple.DocumentsApp", symbolName: "folder.fill", tintHex: "#60A5FA", category: "系统原生"),
        LauncherAppItem(name: "播客", urlScheme: "podcasts://", bundleIdentifier: "com.apple.podcasts", symbolName: "mic.fill", tintHex: "#A855F7", category: "系统原生"),
        LauncherAppItem(name: "图书", urlScheme: "ibooks://", bundleIdentifier: "com.apple.iBooks", symbolName: "book.fill", tintHex: "#FB923C", category: "系统原生")
    ]
}
