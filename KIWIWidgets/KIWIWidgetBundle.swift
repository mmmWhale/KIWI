import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Unified Timeline Entry & Provider

struct KIWITimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: KIWIDashboardSnapshot
    let configuration: KIWIWidgetStyleIntent

    var effectiveTheme: KIWIThemeConfiguration {
        configuration.resolvedTheme(from: snapshot.theme)
    }

    func account(for platform: AIQuotaPlatform) -> AIQuotaAccount {
        if let found = snapshot.quotaAccounts.first(where: { $0.platform == platform }) {
            return found
        }
        let defaults = KIWIStore.defaultSnapshot(now: date).quotaAccounts
        return defaults.first(where: { $0.platform == platform })
            ?? AIQuotaAccount(
                platform: platform,
                planLabel: "Pro",
                usedValue: 30,
                totalLimit: 100,
                resetDate: date.addingTimeInterval(3 * 3600),
                weeklyUsedValue: 35,
                weeklyTotalLimit: 100,
                secondaryLabel: platform.displayName
            )
    }

    var resolvedFolder: LauncherFolder {
        let folders = snapshot.folders
        if folders.isEmpty {
            return KIWIStore.defaultSnapshot(now: date).folders[0]
        }
        let idx = max(0, min(folders.count - 1, configuration.slotIndex - 1))
        return folders[idx]
    }

    var resolvedFolderTheme: KIWIThemeConfiguration {
        resolvedFolder.resolvedTheme(fallback: effectiveTheme)
    }
}

enum WidgetRefreshScope: Sendable {
    case localOnly   // Folders, Countdowns, CPU/RAM — instant render from shared App Group snapshot
    case weather     // Weather widget — fetches weather only (instant if main app updated < 45s ago)
    case quota       // AI Quota widgets — fetches quotas only (instant if main app synced < 30s ago)
    case calendar    // Calendar widget — EventKit only
}

struct KIWITimelineProvider: AppIntentTimelineProvider {
    let scope: WidgetRefreshScope

    init(scope: WidgetRefreshScope = .localOnly) {
        self.scope = scope
    }

    func placeholder(in context: Context) -> KIWITimelineEntry {
        KIWITimelineEntry(
            date: Date(),
            snapshot: KIWIStore.defaultSnapshot(),
            configuration: KIWIWidgetStyleIntent()
        )
    }

    func snapshot(for configuration: KIWIWidgetStyleIntent, in context: Context) async -> KIWITimelineEntry {
        var snap = KIWIStore.loadSnapshot()
        snap.telemetry = SystemTelemetryService.shared.sampleNow()
        return KIWITimelineEntry(date: Date(), snapshot: snap, configuration: configuration)
    }

    func timeline(for configuration: KIWIWidgetStyleIntent, in context: Context) async -> Timeline<KIWITimelineEntry> {
        let now = Date()
        var snap = KIWIStore.loadSnapshot()
        let telemetry = SystemTelemetryService.shared.sampleNow()

        switch scope {
        case .localOnly:
            snap.telemetry = telemetry

        case .weather:
            // If the main app just switched or refreshed this city within 45s, render immediately
            // so Home Screen widgets reflect city changes instantaneously without WidgetKit timeout!
            let weatherAge = now.timeIntervalSince(snap.weather.updatedAt)
            if !snap.weather.hasValidReading || weatherAge > 45 {
                let requestedCity = snap.weather.cityName
                let freshWeather = await WeatherService.fetchWeather(
                    cityName: snap.weather.cityName,
                    latitude: snap.weather.latitude,
                    longitude: snap.weather.longitude,
                    fallback: snap.weather
                )
                snap = KIWIStore.mergeAndPersistRuntimeData(
                    telemetry: telemetry,
                    weather: freshWeather,
                    weatherRequestedCity: requestedCity
                )
            } else {
                snap.telemetry = telemetry
            }

        case .quota:
            // Only hit quota APIs if there is a live remote/API target AND data wasn't just synced by the main app
            let enabledAccounts = snap.quotaAccounts.filter(\.isEnabled)
            let newestSync = enabledAccounts.map(\.lastSyncedAt).max() ?? .distantPast
            let hasLiveTarget = !snap.quotaBridgeURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || enabledAccounts.contains(where: { $0.connectionMode == .directAPI || $0.connectionMode == .customEndpoint })
            let quotaAge = now.timeIntervalSince(newestSync)
            if hasLiveTarget && (quotaAge > 30 || !enabledAccounts.contains(where: \.hasAnyDisplayData)) {
                let quotas = await QuotaMonitorService.refreshAccounts(
                    existing: snap.quotaAccounts,
                    bridgeURLString: snap.quotaBridgeURL
                )
                snap = KIWIStore.mergeAndPersistRuntimeData(
                    telemetry: telemetry,
                    refreshedQuotas: quotas,
                    requestedBridgeURL: snap.quotaBridgeURL
                )
            } else {
                snap.telemetry = telemetry
            }

        case .calendar:
            let events = await CalendarService.fetchUpcomingSystemEvents(fallback: snap.calendarEvents)
            snap = KIWIStore.mergeAndPersistRuntimeData(
                telemetry: telemetry,
                calendarEvents: events
            )
        }

        let refreshedNow = Date()
        var entries: [KIWITimelineEntry] = []
        for offsetMin in stride(from: 0, through: 45, by: 15) {
            let entryDate = refreshedNow.addingTimeInterval(TimeInterval(offsetMin * 60))
            entries.append(KIWITimelineEntry(date: entryDate, snapshot: snap, configuration: configuration))
        }

        return Timeline(entries: entries, policy: .after(refreshedNow.addingTimeInterval(15 * 60)))
    }
}

private func mapFamilyToSize(_ family: WidgetFamily) -> KIWICardSize {
    switch family {
    case .systemSmall: return .small
    case .systemMedium: return .medium
    case .systemLarge: return .large
    case .systemExtraLarge: return .extraLarge
    default: return .small
    }
}

// MARK: - Reusable Single-Platform Widget Entry View

struct StandalonePlatformWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry
    let fixedPlatform: AIQuotaPlatform?

    private var resolvedAccount: AIQuotaAccount {
        let p = fixedPlatform ?? entry.configuration.platformOption.toModelPlatform
        return entry.account(for: p)
    }

    var body: some View {
        let acc = resolvedAccount
        switch family {
        case .accessoryCircular:
            Gauge(value: acc.remainingFraction) {
                Text(acc.platform.shortCode)
            } currentValueLabel: {
                Text(acc.fiveHourDisplayString)
            }
            .gaugeStyle(.accessoryCircular)

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(acc.platform.displayName)
                        .font(.caption.bold())
                        .lineLimit(1)
                    Spacer()
                    Text("WK \(acc.weeklyDisplayString)")
                        .font(.caption2.monospacedDigit())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                HStack(spacing: 6) {
                    Text(acc.fiveHourDisplayString)
                        .font(.caption.bold().monospacedDigit())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    ProgressView(value: acc.weeklyRemainingFraction)
                }
            }

        default:
            SinglePlatformQuotaView(
                account: acc,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family)
            )
        }
    }
}

// MARK: - 1A. Dedicated Antigravity Standalone Widget

struct KIWIAntigravityWidget: Widget {
    let kind: String = "KIWIAntigravityWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider(scope: .quota)) { entry in
            StandalonePlatformWidgetEntryView(entry: entry, fixedPlatform: .antigravity)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("Antigravity 独立控件")
        .description("极简点阵显示 Antigravity 额度，右上角 WK 百分比配 1:1 等大圆点矩阵。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

// MARK: - 1B. Dedicated OpenAI Codex Standalone Widget

struct KIWICodexWidget: Widget {
    let kind: String = "KIWICodexWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider(scope: .quota)) { entry in
            StandalonePlatformWidgetEntryView(entry: entry, fixedPlatform: .codex)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("OpenAI Codex 独立控件")
        .description("极简点阵显示 Codex 额度，右上角 WK 百分比配 1:1 等大圆点矩阵。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

// MARK: - 1C. Dedicated Claude Code Standalone Widget

struct KIWIClaudeWidget: Widget {
    let kind: String = "KIWIClaudeWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider(scope: .quota)) { entry in
            StandalonePlatformWidgetEntryView(entry: entry, fixedPlatform: .claudeCode)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("Claude Code 独立控件")
        .description("极简点阵显示 Claude 额度，右上角 WK 百分比配 1:1 等大圆点矩阵。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

// MARK: - 1D. Dedicated Multi-Platform Combined Single Widget (2–4 AI Platforms in ONE Card!)

struct KIWIMultiPlatformWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        MultiPlatformQuotaCardView(
            accounts: entry.snapshot.quotaAccounts,
            theme: entry.effectiveTheme,
            size: mapFamilyToSize(family),
            now: entry.date
        )
    }
}

struct KIWIMultiPlatformWidget: Widget {
    let kind: String = "KIWIMultiPlatformWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider(scope: .quota)) { entry in
            KIWIMultiPlatformWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("多平台同屏聚合控件")
        .description("在同一个透明小组件内同时显示多个 AI 平台（中号 2 平台、大号 3-4 平台、Duo 超大号 2×2 四平台）。")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

// MARK: - 1E. Configurable AI Platform Widget (Switchable Between Multi-Platform & Any Single Platform)

struct KIWIQuotaWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let size = mapFamilyToSize(family)
        let isMulti = (entry.configuration.quotaLayoutMode == .multiPlatform && size != .small)

        QuotaWidgetContentView(
            accounts: entry.snapshot.quotaAccounts,
            theme: entry.effectiveTheme,
            size: size,
            selectedPlatform: entry.configuration.platformOption.toModelPlatform,
            multiPlatform: isMulti,
            now: entry.date
        )
    }
}

struct KIWIQuotaWidget: Widget {
    let kind: String = "KIWIQuotaWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider(scope: .quota)) { entry in
            KIWIQuotaWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("AI 额度灵活控件（单/多平台）")
        .description("长按自由切换多平台同屏显示或任选单一平台（Cursor / OpenRouter / DeepSeek 等）。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

// MARK: - 2. Countdown Widget

struct KIWICountdownWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let list = entry.snapshot.countdowns
        let idx = max(0, min(list.count - 1, entry.configuration.slotIndex - 1))
        let chosen = list.isEmpty ? KIWIStore.defaultSnapshot().countdowns[0] : list[idx]

        CountdownMatrixContentView(
            event: chosen,
            theme: entry.effectiveTheme,
            size: mapFamilyToSize(family),
            now: entry.date
        )
    }
}

struct KIWICountdownWidget: Widget {
    let kind: String = "KIWICountdownWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider()) { entry in
            KIWICountdownWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("点阵倒计时组件")
        .description("点阵数字倒计时与月度圆点矩形点阵。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - 3. System CPU / RAM Telemetry Widget

struct KIWISystemWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        SystemTelemetryContentView(
            telemetry: entry.snapshot.telemetry,
            theme: entry.effectiveTheme,
            size: mapFamilyToSize(family)
        )
    }
}

struct KIWISystemWidget: Widget {
    let kind: String = "KIWISystemWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider()) { entry in
            KIWISystemWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("CPU / 内存性能组件")
        .description("实时显示处理器与内存占用。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - 4. Weather Matrix Widget

struct KIWIWeatherWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        WeatherMatrixContentView(
            weather: entry.snapshot.weather,
            theme: entry.effectiveTheme,
            size: mapFamilyToSize(family)
        )
    }
}

struct KIWIWeatherWidget: Widget {
    let kind: String = "KIWIWeatherWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider(scope: .weather)) { entry in
            KIWIWeatherWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("点阵天气组件")
        .description("辉光点阵温度与点阵天气图标。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - 5. Calendar Matrix Widget

struct KIWICalendarWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        CalendarMatrixContentView(
            events: entry.snapshot.calendarEvents,
            theme: entry.effectiveTheme,
            size: mapFamilyToSize(family),
            now: entry.date
        )
    }
}

struct KIWICalendarWidget: Widget {
    let kind: String = "KIWICalendarWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider(scope: .calendar)) { entry in
            KIWICalendarWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("点阵月历组件")
        .description("点阵今日日期与简洁月历日程。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - 6. Independent Large Folder Widget

struct KIWILargeFolderWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        LargeFolderContentView(
            folder: entry.resolvedFolder,
            theme: entry.effectiveTheme,
            size: mapFamilyToSize(family)
        )
    }
}

struct KIWILargeFolderWidget: Widget {
    let kind: String = "KIWILargeFolderWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider()) { entry in
            KIWILargeFolderWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.resolvedFolderTheme)
        }
        .configurationDisplayName("透明大文件夹 · 独立外观")
        .description("支持单独配置透明底色与材质风格，点击图标直达对应应用。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

// MARK: - Widget Bundle Entry Point

@main
struct KIWIWidgetBundle: WidgetBundle {
    var body: some Widget {
        KIWIMultiPlatformWidget()
        KIWIAntigravityWidget()
        KIWICodexWidget()
        KIWIClaudeWidget()
        KIWIQuotaWidget()
        KIWILargeFolderWidget()
        KIWICountdownWidget()
        KIWISystemWidget()
        KIWIWeatherWidget()
        KIWICalendarWidget()
    }
}
