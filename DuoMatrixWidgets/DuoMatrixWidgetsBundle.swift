import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Timeline Entry & Provider

struct DuoQuotaEntry: TimelineEntry {
    let date: Date
    let preset: WidgetPreset
    let snapshots: [AIProvider: ProviderQuotaSnapshot]
}

struct DuoQuotaTimelineProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> DuoQuotaEntry {
        DuoQuotaEntry(
            date: .now,
            preset: WidgetPreset.defaults[0],
            snapshots: SharedQuotaStore.shared.loadSnapshots()
        )
    }

    func snapshot(for configuration: SelectQuotaPresetIntent, in context: Context) async -> DuoQuotaEntry {
        let preset = resolvePreset(from: configuration)
        return DuoQuotaEntry(
            date: .now,
            preset: preset,
            snapshots: SharedQuotaStore.shared.loadSnapshots()
        )
    }

    func timeline(for configuration: SelectQuotaPresetIntent, in context: Context) async -> Timeline<DuoQuotaEntry> {
        let preset = resolvePreset(from: configuration)
        var snapshots = SharedQuotaStore.shared.loadSnapshots()

        // Direct background fetch using shared Keychain credentials
        for provider in Set([preset.primaryProvider, preset.secondaryProvider]) {
            let cred = SharedKeychainStore.loadCredential(for: provider)
            if cred.mode != .demo,
               let fresh = try? await QuotaNetworkService.shared.fetchSnapshot(for: provider, credential: cred) {
                snapshots[provider] = fresh
            }
        }
        SharedQuotaStore.shared.saveSnapshots(snapshots, reloadWidgets: false)

        // Generate 5-minute stepped entries over 30 minutes so countdown & vTimer day-passage dots advance smoothly
        let now = Date()
        let entries: [DuoQuotaEntry] = (0..<6).map { idx in
            let entryDate = now.addingTimeInterval(TimeInterval(idx * 300))
            return DuoQuotaEntry(date: entryDate, preset: preset, snapshots: snapshots)
        }

        let nextRefresh = now.addingTimeInterval(900) // Re-poll API every 15 min
        return Timeline(entries: entries, policy: .after(nextRefresh))
    }

    private func resolvePreset(from intent: SelectQuotaPresetIntent) -> WidgetPreset {
        let all = SharedQuotaStore.shared.loadPresets()
        if let selectedID = intent.preset?.id,
           let matched = all.first(where: { $0.id == selectedID }) {
            return matched
        }
        return all.first ?? WidgetPreset.defaults[0]
    }
}

// MARK: - Adaptive Widget Entry View (Outer 5.4", Inner 7.6", Lock Screen & Cover Rail)

struct DuoQuotaWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: DuoQuotaEntry

    private var primarySnap: ProviderQuotaSnapshot {
        entry.snapshots[entry.preset.primaryProvider] ?? .sample(for: entry.preset.primaryProvider, now: entry.date)
    }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                QuotaDotMatrixCardView(preset: entry.preset, snapshots: entry.snapshots, scale: .compactSmall, now: entry.date)
            case .systemMedium:
                overlayWithInteractiveRefresh {
                    QuotaDotMatrixCardView(preset: entry.preset, snapshots: entry.snapshots, scale: .mediumHorizontal, now: entry.date)
                }
            case .systemLarge, .systemExtraLargePortrait:
                overlayWithInteractiveRefresh {
                    QuotaDotMatrixCardView(preset: entry.preset, snapshots: entry.snapshots, scale: .largeDashboard, now: entry.date)
                }
            case .systemExtraLarge:
                // Optimized for iPhone Duo's 7.6-inch unfolded Home Screen with center-crease gutter
                overlayWithInteractiveRefresh {
                    QuotaDotMatrixCardView(preset: entry.preset, snapshots: entry.snapshots, scale: .duoExtraLargeSplit, now: entry.date)
                }
            case .accessoryCircular:
                accessoryCircularView
            case .accessoryRectangular:
                accessoryRectangularView
            case .accessoryInline:
                Text("\(primarySnap.provider.displayName) 5H \(Int((primarySnap.fiveHour?.usedPercent ?? 0).rounded()))% · WK \(Int((primarySnap.weekly?.usedPercent ?? 0).rounded()))%")
            @unknown default:
                QuotaDotMatrixCardView(preset: entry.preset, snapshots: entry.snapshots, scale: .mediumHorizontal, now: entry.date)
            }
        }
        .containerBackground(for: .widget) {
            entry.preset.theme.cardBackground
        }
    }

    private func overlayWithInteractiveRefresh<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ZStack(alignment: .bottomTrailing) {
            content()
            Button(intent: RefreshAllQuotasIntent()) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(entry.preset.theme.primaryTextColor.opacity(0.65))
                    .padding(5)
                    .background(entry.preset.theme.inactiveDotColor, in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private var accessoryCircularView: some View {
        let pct = (primarySnap.fiveHour?.usedPercent ?? 0) / 100.0
        return Gauge(value: pct) {
            Text(String(primarySnap.provider.displayName.prefix(3)))
                .font(.system(size: 8, weight: .bold, design: .monospaced))
        } currentValueLabel: {
            Text("\(Int((pct * 100).rounded()))")
                .font(.system(size: 12, weight: .heavy, design: .monospaced))
        }
        .gaugeStyle(.accessoryCircular)
    }

    private var accessoryRectangularView: some View {
        let five = primarySnap.fiveHour
        let wk = primarySnap.weekly
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(primarySnap.provider.displayName) · 5H \(Int((five?.usedPercent ?? 0).rounded()))%")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                Spacer()
                Text(five?.compactResetCountdown(at: entry.date) ?? "--:--")
                    .font(.system(size: 10, design: .monospaced))
            }
            DotMatrixQuotaGridView(
                usedPercent: five?.usedPercent ?? 0,
                columns: 16,
                rows: 2,
                style: .nothingCircle,
                activeColor: .primary,
                paceMarkerColor: .primary,
                inactiveColor: .secondary.opacity(0.25)
            )
            .frame(height: 10)
            Text("WEEKLY \(Int((wk?.usedPercent ?? 0).rounded()))% · RST \(wk?.compactResetCountdown(at: entry.date) ?? "--")")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Widget Declaration & Bundle

struct DuoQuotaMatrixWidget: Widget {
    let kind: String = "DuoQuotaMatrixWidget"

    private var supportedFamiliesList: [WidgetFamily] {
        var list: [WidgetFamily] = [
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .systemExtraLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ]
        if #available(iOS 26.0, *) {
            list.append(.systemExtraLargePortrait)
        }
        return list
    }

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectQuotaPresetIntent.self,
            provider: DuoQuotaTimelineProvider()
        ) { entry in
            DuoQuotaWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Duo 点阵 AI 额度 & 时间")
        .description("为 iPhone Duo 内外双屏打造的点阵数字 Codex / Gemini 5h 与周额度及时间流逝组件。")
        .supportedFamilies(supportedFamiliesList)
    }
}

@main
struct DuoMatrixWidgetsBundle: WidgetBundle {
    var body: some Widget {
        DuoQuotaMatrixWidget()
    }
}
