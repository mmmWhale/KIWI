import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Minimal Borderless AI Quota Matrix Widget
struct AIQuotaEntry: TimelineEntry {
    let date: Date
    let quotas: [AIPlatformQuota]
    let config: LiquidGlassConfig
}

struct AIQuotaProvider: TimelineProvider {
    func placeholder(in context: Context) -> AIQuotaEntry {
        AIQuotaEntry(date: Date(), quotas: AIPlatformQuota.sampleDefaults, config: LiquidGlassConfig())
    }

    @MainActor
    func getSnapshot(in context: Context, completion: @escaping (AIQuotaEntry) -> Void) {
        let store = AppGroupStore.shared
        completion(AIQuotaEntry(date: Date(), quotas: store.aiQuotas, config: store.glassConfig))
    }

    @MainActor
    func getTimeline(in context: Context, completion: @escaping (Timeline<AIQuotaEntry>) -> Void) {
        let store = AppGroupStore.shared
        let now = Date()
        let entry = AIQuotaEntry(date: now, quotas: store.aiQuotas, config: store.glassConfig)
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: now) ?? now.addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct AIQuotaMatrixWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AIQuotaEntry

    private var accent: Color { entry.config.palette.primaryColor }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallView
            case .systemMedium:
                gridMatrixView(columns: 2, maxItems: 2)
            case .systemLarge:
                gridMatrixView(columns: 2, maxItems: 4)
            case .systemExtraLarge:
                gridMatrixView(columns: 3, maxItems: 6)
            case .accessoryCircular:
                lockCircularView
            case .accessoryRectangular:
                lockRectangularView
            default:
                smallView
            }
        }
        .duoWidgetContainerBackground(config: entry.config)
    }

    private var smallView: some View {
        let item = entry.quotas.first(where: \.isPinnedToCover) ?? entry.quotas.first ?? AIPlatformQuota.sampleDefaults[0]
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle().fill(item.provider.brandColor).frame(width: 6, height: 6)
                Text(item.customTitle)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Button(intent: RefreshAIQuotaIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            DotMatrixText(
                item.matrixValueText,
                dotSize: 3.8,
                dotSpacing: 1.1,
                activeColor: statusColor(for: item),
                glowRadius: 2.0,
                useSquareDots: entry.config.squareMatrixDots
            )

            DotMatrixProgressGrid(
                totalDots: 16,
                activeDots: Int((item.remainingRatio * 16).rounded()),
                columns: 16,
                dotSize: 4.8,
                spacing: 2.6,
                activeColor: statusColor(for: item),
                highlightCurrentDot: false
            )

            HStack {
                Text(item.planLabel)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if let reset = item.resetCountdownString(from: entry.date) {
                    Text(reset)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func gridMatrixView(columns: Int, maxItems: Int) -> some View {
        let items = Array(entry.quotas.prefix(maxItems))
        let gridCols = Array(repeating: GridItem(.flexible(), spacing: 18), count: columns)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("AI QUOTA")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(intent: RefreshAIQuotaIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            LazyVGrid(columns: gridCols, spacing: 14) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        Divider().opacity(0.22)

                        HStack(spacing: 5) {
                            Circle().fill(item.provider.brandColor).frame(width: 5.5, height: 5.5)
                            Text(item.customTitle)
                                .font(.system(size: 11.5, weight: .semibold))
                                .lineLimit(1)
                            Spacer()
                            if let reset = item.resetCountdownString(from: entry.date) {
                                Text(reset)
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        DotMatrixText(
                            item.matrixValueText,
                            dotSize: columns == 3 ? 3.0 : 2.8,
                            dotSpacing: 0.95,
                            activeColor: statusColor(for: item),
                            glowRadius: 2.0,
                            useSquareDots: entry.config.squareMatrixDots
                        )

                        DotMatrixProgressGrid(
                            totalDots: columns == 3 ? 16 : 14,
                            activeDots: Int((item.remainingRatio * Double(columns == 3 ? 16 : 14)).rounded()),
                            columns: columns == 3 ? 16 : 14,
                            dotSize: 4.2,
                            spacing: 2.2,
                            activeColor: statusColor(for: item),
                            highlightCurrentDot: false
                        )
                    }
                }
            }
        }
    }

    private var lockCircularView: some View {
        let top = entry.quotas.first ?? AIPlatformQuota.sampleDefaults[0]
        return Gauge(value: top.remainingRatio) {
            Text(top.provider.shortCode).font(.system(size: 8, weight: .semibold, design: .monospaced))
        } currentValueLabel: {
            Text("\(top.remainingPercentInt)").font(.system(size: 12, weight: .bold, design: .monospaced))
        }
        .gaugeStyle(.accessoryCircular)
    }

    private var lockRectangularView: some View {
        let top = entry.quotas.first ?? AIPlatformQuota.sampleDefaults[0]
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(top.customTitle).font(.caption2.weight(.semibold))
                Spacer()
                Text(top.matrixValueText).font(.caption2.monospacedDigit())
            }
            ProgressView(value: top.remainingRatio)
        }
    }

    private func statusColor(for item: AIPlatformQuota) -> Color {
        switch item.healthState {
        case .healthy: return accent
        case .warning: return Color(red: 0.98, green: 0.75, blue: 0.14)
        case .critical: return Color(red: 0.98, green: 0.44, blue: 0.52)
        }
    }
}

public struct AIQuotaMatrixWidget: Widget {
    public let kind = "com.kiwi.duomatrix.ai-quota"
    public init() {}

    public var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AIQuotaProvider()) { entry in
            AIQuotaMatrixWidgetView(entry: entry)
        }
        .configurationDisplayName("AI 额度点阵")
        .description("极简无边框液态玻璃与 vTimer 点阵数字，实时呈现主流 AI 平台剩余额度。")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
            .accessoryCircular, .accessoryRectangular
        ])
    }
}
