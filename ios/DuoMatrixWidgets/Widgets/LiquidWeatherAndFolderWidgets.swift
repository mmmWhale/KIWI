import SwiftUI
import WidgetKit

// MARK: - 5. Minimal Monochrome Weather Widget
struct WeatherEntry: TimelineEntry {
    let date: Date
    let weather: WeatherSnapshot
    let config: LiquidGlassConfig
}

struct WeatherProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeatherEntry {
        WeatherEntry(date: Date(), weather: .sample, config: LiquidGlassConfig())
    }

    @MainActor
    func getSnapshot(in context: Context, completion: @escaping (WeatherEntry) -> Void) {
        let store = AppGroupStore.shared
        completion(WeatherEntry(date: Date(), weather: store.weatherSnapshot, config: store.glassConfig))
    }

    @MainActor
    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherEntry>) -> Void) {
        let store = AppGroupStore.shared
        let now = Date()
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        completion(Timeline(entries: [WeatherEntry(date: now, weather: store.weatherSnapshot, config: store.glassConfig)], policy: .after(next)))
    }
}

struct LiquidWeatherWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WeatherEntry

    private var accent: Color { entry.config.palette.primaryColor }

    var body: some View {
        let w = entry.weather
        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: w.symbolName).font(.caption).foregroundStyle(.secondary)
                        Text(w.cityName).font(.caption.weight(.semibold)).lineLimit(1)
                    }
                    Spacer()
                    DotMatrixText("\(w.currentTempC)°", dotSize: 4.6, dotSpacing: 1.2, activeColor: accent, glowRadius: 2.0, useSquareDots: entry.config.squareMatrixDots)
                    Text("\(w.conditionText) · \(w.lowTempC)°/\(w.highTempC)°")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            } else {
                VStack(spacing: 12) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Image(systemName: w.symbolName).font(.caption).foregroundStyle(.secondary)
                                Text(w.cityName).font(.caption.weight(.semibold))
                            }
                            Text("\(w.conditionText) · \(w.lowTempC)°/\(w.highTempC)° · AQI \(w.aqiValue)")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        DotMatrixText("\(w.currentTempC)°", dotSize: 3.9, dotSpacing: 1.1, activeColor: accent, glowRadius: 2.0, useSquareDots: entry.config.squareMatrixDots)
                    }

                    Divider().opacity(0.22)

                    HStack(spacing: 8) {
                        ForEach(w.hourly) { pt in
                            VStack(spacing: 5) {
                                Text(pt.hourLabel)
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                Image(systemName: pt.symbolName)
                                    .font(.caption)
                                    .foregroundStyle(.primary.opacity(0.82))
                                Text("\(pt.tempCelsius)°")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
        .duoWidgetContainerBackground(config: entry.config)
    }
}

public struct LiquidWeatherWidget: Widget {
    public let kind = "com.kiwi.duomatrix.weather"
    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeatherProvider()) { entry in
            LiquidWeatherWidgetView(entry: entry)
        }
        .configurationDisplayName("极简点阵天气")
        .description("单色线性天气图标搭配大号点阵温度与清爽逐小时预报条。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - 6. Minimal Unified Liquid Glass Large Folder Widget
struct FolderEntry: TimelineEntry {
    let date: Date
    let folder: LargeFolderConfig
    let config: LiquidGlassConfig
}

struct FolderProvider: TimelineProvider {
    func placeholder(in context: Context) -> FolderEntry {
        FolderEntry(date: Date(), folder: .sampleAIWorkspace, config: LiquidGlassConfig())
    }

    @MainActor
    func getSnapshot(in context: Context, completion: @escaping (FolderEntry) -> Void) {
        let store = AppGroupStore.shared
        completion(FolderEntry(date: Date(), folder: store.largeFolder, config: store.glassConfig))
    }

    @MainActor
    func getTimeline(in context: Context, completion: @escaping (Timeline<FolderEntry>) -> Void) {
        let store = AppGroupStore.shared
        completion(Timeline(entries: [FolderEntry(date: Date(), folder: store.largeFolder, config: store.glassConfig)], policy: .never))
    }
}

struct LargeFolderWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FolderEntry

    var body: some View {
        let items = entry.folder.items
        let columnsCount = family == .systemLarge ? 3 : 4
        let cols = Array(repeating: GridItem(.flexible(), spacing: 12), count: columnsCount)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(entry.folder.folderTitle)
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)
                Spacer()
                let unreadTotal = items.reduce(0) { $0 + $1.unreadCount }
                if unreadTotal > 0 {
                    DotMatrixText("\(unreadTotal)", dotSize: 2.0, dotSpacing: 0.7, activeColor: entry.config.palette.primaryColor, inactiveOpacity: 0)
                }
            }

            LazyVGrid(columns: cols, spacing: 12) {
                ForEach(items.prefix(family == .systemLarge ? 8 : 4)) { app in
                    if let url = URL(string: app.urlScheme) {
                        Link(destination: url) {
                            VStack(spacing: 5) {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: app.systemIcon)
                                        .font(.system(size: 19, weight: .regular))
                                        .frame(width: 48, height: 48)
                                        .liquidGlassCard(config: entry.config, cornerRadius: 14, isSubCard: true)

                                    if app.unreadCount > 0 {
                                        Text("\(app.unreadCount)")
                                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                            .padding(.horizontal, 4.5)
                                            .padding(.vertical, 1)
                                            .background(entry.config.palette.primaryColor, in: Capsule())
                                            .foregroundStyle(.black)
                                            .offset(x: 4, y: -4)
                                    }
                                }
                                Text(app.name)
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }

                if family == .systemLarge && items.count > 8 {
                    let overflow = Array(items.dropFirst(8).prefix(4))
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)], spacing: 4) {
                        ForEach(overflow) { mini in
                            Image(systemName: mini.systemIcon)
                                .font(.system(size: 9.5))
                                .frame(width: 17, height: 17)
                                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                        }
                    }
                    .frame(width: 48, height: 48)
                    .liquidGlassCard(config: entry.config, cornerRadius: 14, isSubCard: true)
                }
            }
        }
        .duoWidgetContainerBackground(config: entry.config)
    }
}

public struct LargeFolderWidget: Widget {
    public let kind = "com.kiwi.duomatrix.large-folder"
    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FolderProvider()) { entry in
            LargeFolderWidgetView(entry: entry)
        }
        .configurationDisplayName("极简透明大文件夹")
        .description("统一单色液态玻璃图标网格，一键 URL Scheme 启动与 2×2 子格展开。")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
