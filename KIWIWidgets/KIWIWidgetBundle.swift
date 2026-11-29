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
}

struct KIWITimelineProvider: AppIntentTimelineProvider {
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
        var snap = KIWIStore.loadSnapshot()
        snap.telemetry = SystemTelemetryService.shared.sampleNow()
        snap.quotaAccounts = await QuotaMonitorService.refreshAccounts(
            existing: snap.quotaAccounts,
            bridgeURLString: snap.quotaBridgeURL
        )
        snap.weather = await WeatherService.fetchWeather(
            cityName: snap.weather.cityName,
            latitude: snap.weather.latitude,
            longitude: snap.weather.longitude,
            fallback: snap.weather
        )
        snap.calendarEvents = await CalendarService.fetchUpcomingSystemEvents(fallback: snap.calendarEvents)
        KIWIStore.persistSnapshot(snap)

        let now = Date()
        var entries: [KIWITimelineEntry] = []
        // Generate 4 timeline steps at 15-minute intervals for smooth clock/countdown/telemetry progression
        for offsetMin in stride(from: 0, through: 45, by: 15) {
            let entryDate = now.addingTimeInterval(TimeInterval(offsetMin * 60))
            entries.append(KIWITimelineEntry(date: entryDate, snapshot: snap, configuration: configuration))
        }

        let nextRefresh = now.addingTimeInterval(15 * 60)
        return Timeline(entries: entries, policy: .after(nextRefresh))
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

// MARK: - 1. Codex / Antigravity AI Quota Widget

struct KIWIQuotaWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            let first = entry.snapshot.quotaAccounts.first ?? KIWIStore.defaultSnapshot().quotaAccounts[0]
            Gauge(value: first.remainingFraction) {
                Text(first.platform.shortCode)
            } currentValueLabel: {
                Text("\(first.remainingPercentInt)%")
            }
            .gaugeStyle(.accessoryCircular)

        case .accessoryRectangular:
            let items = entry.snapshot.quotaAccounts.prefix(2)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(items)) { acc in
                    HStack {
                        Text(acc.platform.shortCode).bold()
                        ProgressView(value: acc.remainingFraction)
                        Text("\(acc.remainingPercentInt)%")
                    }
                    .font(.caption2)
                }
            }

        default:
            QuotaWidgetContentView(
                accounts: entry.snapshot.quotaAccounts,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                now: entry.date
            )
        }
    }
}

struct KIWIQuotaWidget: Widget {
    let kind: String = "KIWIQuotaWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider()) { entry in
            KIWIQuotaWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("5H & 周额度监控 (Codex / Antigravity)")
        .description("专为 iPhone Duo 设计，实时显示 5H 滚动窗口与 7D 周额度余量及重置倒计时。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge, .accessoryCircular, .accessoryRectangular])
    }
}

// MARK: - 2. Dot-Matrix Time Progress & Countdown Widget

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
        .configurationDisplayName("点阵倒计时与时间进度")
        .description("点阵数字倒计时与年/月/日时间感知矩阵，支持 Liquid Glass 极透明与毛玻璃风格。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - 3. System CPU / RAM Telemetry Widget

struct KIWISystemWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: entry.snapshot.telemetry.memoryUsage) {
                Text("RAM")
            } currentValueLabel: {
                Text("\(Int((entry.snapshot.telemetry.memoryUsage * 100).rounded()))%")
            }
            .gaugeStyle(.accessoryCircular)

        default:
            SystemTelemetryContentView(
                telemetry: entry.snapshot.telemetry,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family)
            )
        }
    }
}

struct KIWISystemWidget: Widget {
    let kind: String = "KIWISystemWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider()) { entry in
            KIWISystemWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("CPU / 内存实时性能监控")
        .description("Mach 内核级 iPhone CPU 负载、活跃内存、剩余存储与电池温度仪表盘。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular])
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
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider()) { entry in
            KIWIWeatherWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("点阵天气 · 极透明气象站")
        .description("9×9 像素点阵天气图标、点阵温度、温湿度/紫外线双环与逐小时预报。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - 5. Calendar & Schedule Matrix Widget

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
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider()) { entry in
            KIWICalendarWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("点阵月历与日程")
        .description("点阵大号日期、全月日历矩阵与系统日历近期事项。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - 6. Large Folder Multi-App Launcher Widget

struct KIWILargeFolderWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let folders = entry.snapshot.folders
        let idx = max(0, min(folders.count - 1, entry.configuration.slotIndex - 1))
        let folder = folders.isEmpty ? KIWIStore.defaultSnapshot().folders[0] : folders[idx]

        LargeFolderContentView(
            folder: folder,
            theme: entry.effectiveTheme,
            size: mapFamilyToSize(family)
        )
    }
}

struct KIWILargeFolderWidget: Widget {
    let kind: String = "KIWILargeFolderWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider()) { entry in
            let folders = entry.snapshot.folders
            let idx = max(0, min(folders.count - 1, entry.configuration.slotIndex - 1))
            let folder = folders.isEmpty ? KIWIStore.defaultSnapshot().folders[0] : folders[idx]
            let folderTheme = folder.resolvedTheme(fallback: entry.effectiveTheme)

            KIWILargeFolderWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: folderTheme)
        }
        .configurationDisplayName("透明大文件夹 · 独立外观启动器")
        .description("支持单独配置透明底色、材质风格与网格密度，适配 iPhone Duo 内外双屏。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

// MARK: - 7. All-in-One KIWI Bento Dashboard Widget

struct KIWIBentoWidget: Widget {
    let kind: String = "KIWIBentoWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KIWIWidgetStyleIntent.self, provider: KIWITimelineProvider()) { entry in
            KIWIBentoDashboardContentView(
                snapshot: entry.snapshot,
                theme: entry.effectiveTheme,
                now: entry.date
            )
            .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("KIWI 全能看板 (Bento All-in-One)")
        .description("集点阵时钟、实时天气、Codex/Antigravity 额度、CPU/内存双环、倒计时与四宫格应用于一体。")
        .supportedFamilies([.systemLarge])
    }
}

// MARK: - Widget Bundle Entry Point

@main
struct KIWIWidgetBundle: WidgetBundle {
    var body: some Widget {
        KIWIQuotaWidget()
        KIWICountdownWidget()
        KIWISystemWidget()
        KIWIWeatherWidget()
        KIWICalendarWidget()
        KIWILargeFolderWidget()
        KIWIBentoWidget()
    }
}
