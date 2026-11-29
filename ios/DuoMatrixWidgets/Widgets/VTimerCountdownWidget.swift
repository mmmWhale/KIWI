import SwiftUI
import WidgetKit

// MARK: - Minimal vTimer Countdown & Open Dot-Matrix Progress Field
struct CountdownEntry: TimelineEntry {
    let date: Date
    let event: CountdownEvent
    let config: LiquidGlassConfig
}

struct CountdownProvider: TimelineProvider {
    func placeholder(in context: Context) -> CountdownEntry {
        CountdownEntry(date: Date(), event: CountdownEvent.sampleEvents[0], config: LiquidGlassConfig())
    }

    @MainActor
    func getSnapshot(in context: Context, completion: @escaping (CountdownEntry) -> Void) {
        let store = AppGroupStore.shared
        completion(CountdownEntry(date: Date(), event: store.countdownEvents.first ?? CountdownEvent.sampleEvents[0], config: store.glassConfig))
    }

    @MainActor
    func getTimeline(in context: Context, completion: @escaping (Timeline<CountdownEntry>) -> Void) {
        let store = AppGroupStore.shared
        let now = Date()
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: now) ?? now.addingTimeInterval(900)
        completion(Timeline(entries: [CountdownEntry(date: now, event: store.countdownEvents.first ?? CountdownEvent.sampleEvents[0], config: store.glassConfig)], policy: .after(next)))
    }
}

struct VTimerCountdownWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CountdownEntry

    private var accent: Color { entry.config.palette.primaryColor }

    private var yearStats: (day: Int, total: Int) {
        let cal = Calendar.current
        return (
            cal.ordinality(of: .day, in: .year, for: entry.date) ?? 333,
            cal.range(of: .day, in: .year, for: entry.date)?.count ?? 365
        )
    }

    var body: some View {
        let daysLeft = entry.event.daysRemaining(from: entry.date)
        let stats = yearStats

        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 10) {
                    Text(entry.event.title)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Spacer()
                    DotMatrixText("\(daysLeft)D", dotSize: 4.2, dotSpacing: 1.2, activeColor: accent, glowRadius: 2.0, useSquareDots: entry.config.squareMatrixDots)
                    DotMatrixProgressGrid(
                        totalDots: 30,
                        activeDots: Calendar.current.component(.day, from: entry.date),
                        columns: 10,
                        dotSize: 5.0,
                        spacing: 3.0,
                        activeColor: accent
                    )
                }
            } else {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("COUNTDOWN")
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(1.0)
                            .foregroundStyle(.secondary)
                        Text(entry.event.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)

                        Spacer()

                        DotMatrixText("\(daysLeft)D", dotSize: 4.0, dotSpacing: 1.15, activeColor: accent, glowRadius: 2.0, useSquareDots: entry.config.squareMatrixDots)

                        let pct = Int((Double(stats.day) / Double(stats.total) * 100).rounded())
                        Text("年度 \(pct)%")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 4)

                    // Pure open floating vTimer dot field (no redundant sub-box)
                    DotMatrixProgressGrid(
                        totalDots: 120,
                        activeDots: Int((Double(stats.day) / Double(stats.total) * 120).rounded()),
                        columns: 15,
                        dotSize: 4.6,
                        spacing: 2.8,
                        activeColor: accent
                    )
                }
            }
        }
        .duoWidgetContainerBackground(config: entry.config)
    }
}

public struct VTimerCountdownWidget: Widget {
    public let kind = "com.kiwi.duomatrix.vtimer-countdown"
    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CountdownProvider()) { entry in
            VTimerCountdownWidgetView(entry: entry)
        }
        .configurationDisplayName("vTimer 点阵倒计时")
        .description("极简点阵数字倒计时与浮动式年/月流逝点阵图。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
