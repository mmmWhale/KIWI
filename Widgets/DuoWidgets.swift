import SwiftUI
import WidgetKit
import AppIntents

enum WidgetLook: String, AppEnum {
    case inherit, liquid, frost, material
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "外观"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .inherit: "跟随应用", .liquid: "Liquid Glass", .frost: "高斯玻璃", .material: "Material"
    ]
}
enum WidgetMeter: String, AppEnum {
    case inherit, bar, ring
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "进度样式"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .inherit: "跟随应用", .bar: "进度条", .ring: "圆环"
    ]
}
protocol DuoConfiguration {
    var look: WidgetLook { get }
    var meter: WidgetMeter { get }
    var quotaID: String? { get }
}
struct AppearanceIntent: WidgetConfigurationIntent, DuoConfiguration {
    static let title: LocalizedStringResource = "组件外观"
    @Parameter(title: "风格", default: .inherit) var look: WidgetLook
    @Parameter(title: "进度样式", default: .inherit) var meter: WidgetMeter
    var quotaID: String? { nil }
}

struct QuotaChoice: AppEntity {
    let id: String
    let platform: String
    let window: String
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "额度窗口"
    static let defaultQuery = QuotaQuery()
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(platform)", subtitle: "\(window)") }
}
struct QuotaQuery: EntityQuery {
    func suggestedEntities() async throws -> [QuotaChoice] {
        (Board.load().feed?.quotas ?? []).map { QuotaChoice(id: $0.id, platform: $0.platform, window: $0.window) }
    }
    func entities(for identifiers: [String]) async throws -> [QuotaChoice] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }
}
struct QuotaAppearanceIntent: WidgetConfigurationIntent, DuoConfiguration {
    static let title: LocalizedStringResource = "额度小组件"
    @Parameter(title: "额度窗口") var window: QuotaChoice?
    @Parameter(title: "风格", default: .inherit) var look: WidgetLook
    @Parameter(title: "进度样式", default: .inherit) var meter: WidgetMeter
    var quotaID: String? { window?.id }
}

struct DuoEntry: TimelineEntry {
    let date: Date
    let board: Board
}

struct Provider<Intent: WidgetConfigurationIntent & DuoConfiguration>: AppIntentTimelineProvider {
    let module: Module

    func placeholder(in context: Context) -> DuoEntry { DuoEntry(date: .now, board: Board(prefs: Preferences())) }

    private func configured(_ intent: Intent) -> Board {
        var board = Board.load()
        if let look = Look(rawValue: intent.look.rawValue) { board.prefs.look = look }
        if let meter = Meter(rawValue: intent.meter.rawValue) { board.prefs.meter = meter }
        board.widgetQuotaID = intent.quotaID
        return board
    }
    func snapshot(for configuration: Intent, in context: Context) async -> DuoEntry {
        DuoEntry(date: .now, board: configured(configuration))
    }
    func timeline(for configuration: Intent, in context: Context) async -> Timeline<DuoEntry> {
        var board = configured(configuration)
        let now = Date()
        let nextDay = Dates.calendar.date(byAdding: .day, value: 1, to: Dates.calendar.startOfDay(for: now))!
        var next = nextDay
        var dates = [now]
        switch module {
        case .weather:
            if board.weather.map({ now.timeIntervalSince($0.time) > 900 }) ?? true,
               let fresh = try? await RemoteData.weather(board.prefs.city) {
                board.weather = fresh
                SharedStore.write(fresh, key: SharedStore.weatherKey(board.prefs.city))
            }
            next = now.addingTimeInterval(1800)
        case .quota:
            if board.prefs.usesPairedQuota, let pair = try? QuotaVault.load(), pair.source == board.prefs.feedURL {
                let fresh = try? await QuotaConnection(pair).read()
                if SharedStore.preferences.feedURL != pair.source { board = configured(configuration) }
                else if let fresh {
                    board.feed = (try? QuotaDisk.saveLive(fresh, source: pair.source)) ?? fresh
                    if SharedStore.preferences.feedURL != pair.source { board = configured(configuration) }
                }
            }
            next = now.addingTimeInterval(900)
            if let row = board.selectedQuota, let fallback = board.feed?.updatedAt {
                let stale = (row.measuredAt ?? fallback).addingTimeInterval(120)
                dates += [stale, row.resetsAt].compactMap { $0 }.filter { $0 > now && $0 <= next }
                dates = Array(Set(dates)).sorted()
            }
        case .system:
            var sampler = SystemSampler()
            _ = sampler.sample()
            try? await Task.sleep(for: .milliseconds(350))
            let reading = sampler.sample()
            if reading.cpu != nil || reading.memory != nil { board.system = reading }
            next = now.addingTimeInterval(900)
        case .countdown:
            if let end = board.prefs.countdown.end, end > now { dates.append(end); next = end.addingTimeInterval(60) }
        case .calendar, .clock:
            // Queue day boundaries so the date rolls over even if a reload is delayed.
            dates.append(nextDay)
            if let following = Dates.calendar.date(byAdding: .day, value: 1, to: nextDay) { dates.append(following) }
        case .folder:
            break
        }
        return Timeline(entries: dates.map { DuoEntry(date: $0, board: board) }, policy: .after(next))
    }
}

struct WidgetFace: View {
    let module: Module
    let entry: DuoEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ModuleTile(module: module, board: entry.board, date: entry.date, wide: family != .systemSmall,
                   large: family == .systemLarge, inWidget: true, plainInk: scheme == .light)
            .containerBackground(for: .widget) { TileSurface(module: module, look: entry.board.prefs.look, inWidget: true) }
            .widgetURL(module.link)
            .privacySensitive(module == .quota)
    }
}
protocol DuoModuleWidget: Widget {
    static var module: Module { get }
}
extension DuoModuleWidget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "duo.\(Self.module.rawValue)", intent: AppearanceIntent.self, provider: Provider<AppearanceIntent>(module: Self.module)) { entry in
            WidgetFace(module: Self.module, entry: entry)
        }
        .configurationDisplayName(Text(Self.module.title))
        .description(Text(description))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
    private var description: String {
        switch Self.module {
        case .clock: return "用点阵数字显示当地时间与日期。"
        case .countdown: return "查看专注倒计时的剩余时间和进度。"
        case .calendar: return "查看本月日历与今天的位置。"
        case .quota: return "显示所选平台及额度窗口的最新读数。"
        case .system: return "查看设备 CPU 和内存的最近采样。"
        case .weather: return "查看所选城市的天气与气温。"
        case .folder: return "从主屏幕打开常用的应用和快捷指令。"
        }
    }
}

struct ClockWidget: DuoModuleWidget { static let module = Module.clock }
struct CountdownWidget: DuoModuleWidget { static let module = Module.countdown }
struct CalendarWidget: DuoModuleWidget { static let module = Module.calendar }
struct SystemWidget: DuoModuleWidget { static let module = Module.system }
struct WeatherWidget: DuoModuleWidget { static let module = Module.weather }
struct FolderWidget: DuoModuleWidget { static let module = Module.folder }

struct QuotaWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "duo.quota", intent: QuotaAppearanceIntent.self, provider: Provider<QuotaAppearanceIntent>(module: .quota)) { entry in
            WidgetFace(module: .quota, entry: entry)
        }
        .configurationDisplayName("平台额度")
        .description("每个组件可以独立选择平台和额度窗口。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

@main
struct DuoWidgetBundle: WidgetBundle {
    var body: some Widget {
        ClockWidget()
        CountdownWidget()
        CalendarWidget()
        dataWidgets
    }
    @WidgetBundleBuilder var dataWidgets: some Widget {
        QuotaWidget()
        SystemWidget()
        WeatherWidget()
        FolderWidget()
    }
}
