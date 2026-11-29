import SwiftUI
import WidgetKit

// MARK: - Minimal Hairline-Split A20 Pro CPU & Unified Memory Widget
struct HardwareEntry: TimelineEntry {
    let date: Date
    let metrics: SystemMetricsSnapshot
    let config: LiquidGlassConfig
}

struct HardwareProvider: TimelineProvider {
    func placeholder(in context: Context) -> HardwareEntry {
        HardwareEntry(date: Date(), metrics: SystemMetricsSnapshot(), config: LiquidGlassConfig())
    }

    @MainActor
    func getSnapshot(in context: Context, completion: @escaping (HardwareEntry) -> Void) {
        let store = AppGroupStore.shared
        completion(HardwareEntry(date: Date(), metrics: SystemMetricsMonitor.sampleCurrentMetrics(), config: store.glassConfig))
    }

    @MainActor
    func getTimeline(in context: Context, completion: @escaping (Timeline<HardwareEntry>) -> Void) {
        let store = AppGroupStore.shared
        let now = Date()
        let entry = HardwareEntry(date: now, metrics: SystemMetricsMonitor.sampleCurrentMetrics(), config: store.glassConfig)
        let next = Calendar.current.date(byAdding: .minute, value: 5, to: now) ?? now.addingTimeInterval(300)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct SystemHardwareWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HardwareEntry

    private var accent: Color { entry.config.palette.primaryColor }

    var body: some View {
        let m = entry.metrics

        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("A20 PRO")
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(m.thermalCelsius)°C")
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }

                    DotMatrixText("\(m.cpuUsagePercent)%", dotSize: 3.5, dotSpacing: 1.0, activeColor: accent, glowRadius: 2.0, useSquareDots: entry.config.squareMatrixDots)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(format: "RAM %.1fG", m.memoryUsedGB))
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.secondary)
                        DotMatrixProgressGrid(
                            totalDots: 14,
                            activeDots: Int((Double(m.memoryPressurePercent) / 100.0 * 14).rounded()),
                            columns: 14,
                            dotSize: 4.5,
                            spacing: 2.4,
                            activeColor: entry.config.palette.secondaryTint,
                            highlightCurrentDot: false
                        )
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("A20 PRO")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(1.0)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(m.thermalCelsius)°C")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("CPU").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(.secondary)
                            HStack(alignment: .bottom) {
                                DotMatrixText("\(m.cpuUsagePercent)%", dotSize: 3.3, dotSpacing: 1.0, activeColor: accent, glowRadius: 2.0, useSquareDots: entry.config.squareMatrixDots)
                                Spacer()
                                HStack(spacing: 4) {
                                    ForEach(Array(m.performanceCoreLoad.enumerated()), id: \.offset) { _, load in
                                        DotMatrixProgressGrid(
                                            totalDots: 6,
                                            activeDots: max(1, Int((load * 6).rounded())),
                                            columns: 1,
                                            dotSize: 4.0,
                                            spacing: 1.8,
                                            activeColor: accent,
                                            highlightCurrentDot: false
                                        )
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Rectangle()
                            .fill(.primary.opacity(0.10))
                            .frame(width: 0.75)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("RAM").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%.1fG", m.memoryUsedGB)).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(.secondary)
                            }
                            DotMatrixText("\(m.memoryPressurePercent)%", dotSize: 3.3, dotSpacing: 1.0, activeColor: entry.config.palette.secondaryTint, glowRadius: 2.0, useSquareDots: entry.config.squareMatrixDots)
                            DotMatrixProgressGrid(
                                totalDots: 12,
                                activeDots: Int((Double(m.memoryPressurePercent) / 100.0 * 12).rounded()),
                                columns: 12,
                                dotSize: 4.2,
                                spacing: 2.2,
                                activeColor: entry.config.palette.secondaryTint,
                                highlightCurrentDot: false
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .duoWidgetContainerBackground(config: entry.config)
    }
}

public struct SystemHardwareWidget: Widget {
    public let kind = "com.kiwi.duomatrix.system-hardware"
    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HardwareProvider()) { entry in
            SystemHardwareWidgetView(entry: entry)
        }
        .configurationDisplayName("极简硬件点阵监控")
        .description("以细分割线呈现 CPU 核心点阵柱与统一内存占用。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
