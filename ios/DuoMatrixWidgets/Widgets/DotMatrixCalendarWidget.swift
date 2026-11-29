import SwiftUI
import WidgetKit

// MARK: - Minimal Borderless Liquid Glass Calendar Widget
struct CalendarEntry: TimelineEntry {
    let date: Date
    let schedules: [CalendarScheduleItem]
    let config: LiquidGlassConfig
}

struct CalendarProvider: TimelineProvider {
    func placeholder(in context: Context) -> CalendarEntry {
        CalendarEntry(date: Date(), schedules: CalendarScheduleItem.sampleList, config: LiquidGlassConfig())
    }

    @MainActor
    func getSnapshot(in context: Context, completion: @escaping (CalendarEntry) -> Void) {
        let store = AppGroupStore.shared
        completion(CalendarEntry(date: Date(), schedules: store.schedules, config: store.glassConfig))
    }

    @MainActor
    func getTimeline(in context: Context, completion: @escaping (Timeline<CalendarEntry>) -> Void) {
        let store = AppGroupStore.shared
        let now = Date()
        let tomorrow = Calendar.current.startOfDay(for: now.addingTimeInterval(86400))
        completion(Timeline(entries: [CalendarEntry(date: now, schedules: store.schedules, config: store.glassConfig)], policy: .after(tomorrow)))
    }
}

struct DotMatrixCalendarWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CalendarEntry

    private let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
    private var accent: Color { entry.config.palette.primaryColor }

    var body: some View {
        let cal = Calendar.current
        let dayNum = cal.component(.day, from: entry.date)
        let monthNum = cal.component(.month, from: entry.date)

        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(format: "%02d月 · %@", monthNum, weekdayText(for: entry.date)))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    DotMatrixText(String(format: "%02d", dayNum), dotSize: 4.8, dotSpacing: 1.3, activeColor: accent, glowRadius: 2.0, useSquareDots: entry.config.squareMatrixDots)
                    Spacer()
                    if let next = entry.schedules.first {
                        Text("\(next.timeText) \(next.title)")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            } else {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(format: "%02d月 · %@", monthNum, weekdayText(for: entry.date)))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        DotMatrixText(String(format: "%02d", dayNum), dotSize: 4.2, dotSpacing: 1.2, activeColor: accent, glowRadius: 2.0, useSquareDots: entry.config.squareMatrixDots)
                        Spacer()
                        if let next = entry.schedules.first {
                            Text("\(next.timeText) \(next.title)")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(width: 98, alignment: .leading)

                    Rectangle()
                        .fill(.primary.opacity(0.10))
                        .frame(width: 0.75)

                    monthGrid(for: entry.date)
                }
            }
        }
        .duoWidgetContainerBackground(config: entry.config)
    }

    private func monthGrid(for date: Date) -> some View {
        let cal = Calendar.current
        let today = cal.component(.day, from: date)
        let daysInMonth = cal.range(of: .day, in: .month, for: date)?.count ?? 30
        let first = cal.date(from: cal.dateComponents([.year, .month], from: date)) ?? date
        let leading = cal.component(.weekday, from: first) - 1
        let cols = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

        return LazyVGrid(columns: cols, spacing: 3) {
            ForEach(weekdays, id: \.self) { wd in
                Text(wd).font(.system(size: 8.5)).foregroundStyle(.secondary)
            }
            ForEach(0..<(leading + daysInMonth), id: \.self) { idx in
                if idx < leading {
                    Text("")
                } else {
                    let d = idx - leading + 1
                    Text("\(d)")
                        .font(.system(size: 9, weight: d == today ? .bold : .regular, design: .monospaced))
                        .frame(width: 17, height: 15)
                        .background(d == today ? AnyShapeStyle(accent) : AnyShapeStyle(Color.clear), in: Capsule())
                        .foregroundStyle(d == today ? Color.black : Color.primary)
                }
            }
        }
    }

    private func weekdayText(for date: Date) -> String {
        let idx = Calendar.current.component(.weekday, from: date) - 1
        return "周\(weekdays[max(0, min(6, idx))])"
    }
}

public struct DotMatrixCalendarWidget: Widget {
    public let kind = "com.kiwi.duomatrix.calendar"
    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CalendarProvider()) { entry in
            DotMatrixCalendarWidgetView(entry: entry)
        }
        .configurationDisplayName("极简点阵日历")
        .description("无边框呼吸感月历网格与大号点阵日期。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
