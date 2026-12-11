import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Unified Timeline Entry & Provider

struct KIWITimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: KIWIDashboardSnapshot
    let configuration: KIWIResolvedWidgetConfig
    let gistOverrideAccount: AIQuotaAccount?

    init(
        date: Date,
        snapshot: KIWIDashboardSnapshot,
        configuration: KIWIResolvedWidgetConfig = KIWIResolvedWidgetConfig(),
        gistOverrideAccount: AIQuotaAccount? = nil
    ) {
        self.date = date
        self.snapshot = snapshot
        self.configuration = configuration
        self.gistOverrideAccount = gistOverrideAccount
    }

    var effectiveTheme: KIWIThemeConfiguration {
        configuration.resolvedTheme(from: snapshot.theme)
    }

    var resolvedDotText: String {
        let custom = configuration.customDotText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty {
            return custom
        }
        let global = snapshot.dotBanner.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return global.isEmpty ? "KIWI" : global
    }

    func account(for platform: AIQuotaPlatform) -> AIQuotaAccount {
        if let gistOverrideAccount, gistOverrideAccount.platform == platform {
            return configuration.applyQuotaValueOverride(to: gistOverrideAccount)
        }
        let candidates = snapshot.quotaAccounts.filter { $0.platform == platform }
        let enabledList = candidates.filter(\.isEnabled)
        let pool = enabledList.isEmpty ? candidates : enabledList
        if !pool.isEmpty {
            let clamped = max(0, min(pool.count - 1, configuration.slotIndex - 1))
            if configuration.slotIndex > 1 {
                return configuration.applyQuotaValueOverride(to: pool[clamped])
            }
            if pool.count == 1, let live = pool.first(where: \.hasRealData) {
                return configuration.applyQuotaValueOverride(to: live)
            }
            return configuration.applyQuotaValueOverride(to: pool[0])
        }
        let defaults = KIWIStore.defaultSnapshot(now: date).quotaAccounts
        let fallback = defaults.first(where: { $0.platform == platform })
            ?? AIQuotaAccount(
                platform: platform,
                planLabel: "Pro",
                syncState: .unconfigured
            )
        return configuration.applyQuotaValueOverride(to: fallback)
    }

    var resolvedFolder: LauncherFolder {
        let folders = snapshot.folders
        if folders.isEmpty {
            return KIWIStore.defaultSnapshot(now: date).folders[0]
        }
        if let fid = configuration.selectedFolderID,
           let matched = folders.first(where: { $0.id.uuidString == fid }) {
            return matched
        }
        if let title = configuration.selectedFolderTitle,
           let matched = folders.first(where: { $0.title == title }) {
            return matched
        }
        let idx = max(0, min(folders.count - 1, configuration.slotIndex - 1))
        return folders[idx]
    }

    var resolvedFolderTheme: KIWIThemeConfiguration {
        if configuration.styleOverride != .followApp {
            return effectiveTheme
        }
        var base = resolvedFolder.resolvedTheme(fallback: effectiveTheme)
        if configuration.dotColorOverride != .followApp {
            base.dotColor = effectiveTheme.dotColor
            base.accent = effectiveTheme.accent
        }
        return base
    }
}

enum WidgetRefreshScope: Sendable {
    case folder      // Large Folder widget — single static entry (`policy: .never`), reloaded on-demand to keep WidgetKit archive tiny for 16 native SystemShortcut slots
    case staticLocal // Static local widgets (e.g. Dot-Text) — single static entry (`policy: .never`), zero background telemetry churn
    case localOnly   // Countdowns — lightweight local render from shared App Group snapshot
    case workTimer   // Work Countdown widget — dedicated active-timer timeline ticks + exact end boundary
    case clock       // Dot-Matrix Clock & Pure Time widgets — 60 exact `:00` minute-boundary entries per hour
    case telemetry   // CPU / RAM & Minimal Battery widgets — live two-point Mach delta + budget-optimal cadence
    case weather     // Weather widget — fetches weather only (instant if main app updated < 45s ago)
    case quota       // AI Quota widgets — supports multi-account & per-widget independent Gist override
    case calendar    // Calendar & To-Do widget — EventKit Events + Apple Reminders
    case nowPlaying  // Dot-Matrix Cassette & Focus Soundscape widget — Apple Music + built-in soundscapes
    case aiPricing   // AI Subscription & Live Token Market Pricing widget — FX + OpenRouter live catalog
}

struct KIWITimelineProvider<Intent: KIWIWidgetConfigurableIntent>: AppIntentTimelineProvider {
    let scope: WidgetRefreshScope
    let fixedPlatform: AIQuotaPlatform?

    init(scope: WidgetRefreshScope = .localOnly, fixedPlatform: AIQuotaPlatform? = nil) {
        self.scope = scope
        self.fixedPlatform = fixedPlatform
    }

    func placeholder(in context: Context) -> KIWITimelineEntry {
        KIWITimelineEntry(
            date: Date(),
            snapshot: KIWIStore.defaultSnapshot(),
            configuration: KIWIResolvedWidgetConfig()
        )
    }

    func snapshot(for configuration: Intent, in context: Context) async -> KIWITimelineEntry {
        let now = Date()
        var snap = KIWIStore.loadSnapshot()
        if scope == .telemetry {
            let telemetryAge = now.timeIntervalSince(snap.telemetry.sampledAt)
            if telemetryAge < 0 || telemetryAge > 8.0 {
                snap.telemetry = context.isPreview
                    ? SystemTelemetryService.shared.sampleNow()
                    : await SystemTelemetryService.shared.sampleLiveAsync()
            }
        }
        if scope == .weather,
           !snap.weather.hasValidReading,
           let cached = WeatherService.cachedWeather(
               cityName: snap.weather.cityName,
               latitude: snap.weather.latitude,
               longitude: snap.weather.longitude
           ) {
            snap.weather = cached
        }
        let resolvedConfig = configuration.resolvedConfig
        if #available(iOS 27.0, *), !context.isPreview, configuration is KIWIFolderWidgetIntent,
           !resolvedConfig.systemShortcuts.isEmpty {
            _ = await KIWIFolderShortcutSyncCoordinator.reconcile(
                snapshot: snap,
                currentConfig: resolvedConfig,
                allowClearingCurrentFolder: false,
                notifyEvenIfUnchanged: false
            )
        }
        return KIWITimelineEntry(date: now, snapshot: snap, configuration: resolvedConfig)
    }

    private func isAccountLiveConfigured(_ acc: AIQuotaAccount, trimmedBridgeURL: String) -> Bool {
        switch acc.connectionMode {
        case .lanBridge:
            return !acc.effectiveRelayURL(globalBridgeURL: trimmedBridgeURL).isEmpty
        case .directAPI:
            return KeychainVault.hasToken(for: acc.id) || !trimmedBridgeURL.isEmpty
        case .customEndpoint:
            return !acc.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .manualOrPush:
            return false
        }
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<KIWITimelineEntry> {
        let resolvedConfig = configuration.resolvedConfig
        let now = Date()
        var snap = KIWIStore.loadSnapshot()
        var nextReloadSeconds: TimeInterval = 15 * 60
        var perWidgetOverrideAccount: AIQuotaAccount? = nil

        // Sync Home Screen iOS 27 `RunSystemShortcutIntent` folder items back to the shared App Group
        // across ALL installed `KIWILargeFolderWidget` instances so multi-widget setups never overwrite
        // each other and KIWI's in-app `FolderBuilderView`, `WidgetGalleryView` & folder picker stay live!
        if #available(iOS 27.0, *), !context.isPreview, configuration is KIWIFolderWidgetIntent {
            _ = await KIWIFolderShortcutSyncCoordinator.reconcile(
                snapshot: snap,
                currentConfig: resolvedConfig,
                allowClearingCurrentFolder: true,
                notifyEvenIfUnchanged: true
            )
        }

        // On-demand cross-widget CPU/RAM & Battery piggyback refresh:
        // Only run Mach two-point sampling + disk write + targeted reload when the user actually has
        // `KIWISystemWidget` or `KIWIBatteryWidget` installed, avoiding wasted wakeups otherwise.
        // Skip entirely for `.folder` / `.staticLocal` so large 16-app folder archiving never competes for the 30MB extension budget.
        if scope != .telemetry && scope != .folder && scope != .staticLocal {
            let piggybackAge = now.timeIntervalSince(snap.telemetry.sampledAt)
            if piggybackAge < 0 || piggybackAge > 25.0 {
                if scope == .localOnly || scope == .workTimer {
                    // Never block instant local countdown/timer timeline rendering on 120ms+ Mach sampling!
                    Task.detached(priority: .utility) {
                        let activeTelemetryKinds = await KIWIInstalledWidgetsCache.activeKinds(
                            among: KIWIInstalledWidgetsCache.telemetryKinds
                        )
                        guard !activeTelemetryKinds.isEmpty else { return }
                        let freshTelemetry = await SystemTelemetryService.shared.sampleLiveAsync()
                        _ = KIWIStore.mergeAndPersistRuntimeData(telemetry: freshTelemetry)
                        for kind in activeTelemetryKinds {
                            WidgetCenter.shared.reloadTimelines(ofKind: kind)
                        }
                    }
                } else {
                    let activeTelemetryKinds = await KIWIInstalledWidgetsCache.activeKinds(
                        among: KIWIInstalledWidgetsCache.telemetryKinds
                    )
                    if !activeTelemetryKinds.isEmpty {
                        let freshTelemetry = await SystemTelemetryService.shared.sampleLiveAsync()
                        snap = KIWIStore.mergeAndPersistRuntimeData(telemetry: freshTelemetry)
                        for kind in activeTelemetryKinds {
                            WidgetCenter.shared.reloadTimelines(ofKind: kind)
                        }
                    }
                }
            }
        }

        switch scope {
        case .folder, .staticLocal, .localOnly, .clock:
            break

        case .workTimer:
            if snap.workTimer.isActivelyCounting(at: now),
               let end = snap.workTimer.targetEndDate {
                // Schedule exact refresh right when the work timer completes!
                nextReloadSeconds = min(nextReloadSeconds, max(15, end.timeIntervalSince(now)))
            }

        case .telemetry:
            let telemetryAge = now.timeIntervalSince(snap.telemetry.sampledAt)
            if telemetryAge < 0 || telemetryAge > 8.0 {
                let liveTelemetry = await SystemTelemetryService.shared.sampleLiveAsync()
                snap = KIWIStore.mergeAndPersistRuntimeData(telemetry: liveTelemetry)
            }
            // 180s (3 min) keeps daily reload count well inside WidgetKit's chronod budget so iOS never throttles it to 30m!
            nextReloadSeconds = 180

        case .weather:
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
                    weather: freshWeather,
                    weatherRequestedCity: requestedCity
                )
            }
            if !snap.weather.hasValidReading {
                nextReloadSeconds = 5 * 60
            }

        case .quota:
            let trimmedBridge = snap.quotaBridgeURL.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedSinglePlatform: AIQuotaPlatform? = fixedPlatform
                ?? (resolvedConfig.quotaLayoutMode == .singlePlatform ? resolvedConfig.platformOption.toModelPlatform : nil)
            let trimmedWidgetGistOverride = resolvedConfig.gistOverrideURL.trimmingCharacters(in: .whitespacesAndNewlines)

            if !trimmedWidgetGistOverride.isEmpty, let targetPlatform = resolvedSinglePlatform {
                let platformMatches = snap.quotaAccounts.filter { $0.platform == targetPlatform }
                let overrideGistID = QuotaMonitorService.extractGistID(from: trimmedWidgetGistOverride)
                let matchedByURL = platformMatches.first { cand in
                    let ownURL = cand.customRelayURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !ownURL.isEmpty else { return false }
                    if let og = overrideGistID, let cg = QuotaMonitorService.extractGistID(from: ownURL) {
                        return og.caseInsensitiveCompare(cg) == .orderedSame
                    }
                    return ownURL == trimmedWidgetGistOverride
                }
                let slotIdx = min(max(0, resolvedConfig.slotIndex - 1), max(0, platformMatches.count - 1))
                let slotMatch = platformMatches.isEmpty ? nil : platformMatches[slotIdx]
                let baseAcc = matchedByURL
                    ?? slotMatch
                    ?? AIQuotaAccount(platform: targetPlatform, planLabel: "Gist Sync", connectionMode: .lanBridge)
                perWidgetOverrideAccount = await QuotaMonitorService.fetchWidgetGistOverride(
                    baseAccount: baseAcc,
                    overrideURLString: trimmedWidgetGistOverride
                )
                nextReloadSeconds = 5 * 60
            } else {
                let relevantAccounts: [AIQuotaAccount] = {
                    if let targetPlatform = resolvedSinglePlatform {
                        let matched = snap.quotaAccounts.filter { $0.platform == targetPlatform }
                        return matched.isEmpty ? snap.quotaAccounts.filter(\.isEnabled) : matched
                    }
                    return snap.quotaAccounts.filter(\.isEnabled)
                }()

                let configuredRelevant = relevantAccounts.filter {
                    isAccountLiveConfigured($0, trimmedBridgeURL: trimmedBridge)
                }
                let needsQuotaRefresh = configuredRelevant.contains { acc in
                    !acc.hasAnyDisplayData
                        || acc.syncState == .error
                        || acc.syncState == .unconfigured
                        || now.timeIntervalSince(acc.lastSyncedAt) > 12
                } || (!trimmedBridge.isEmpty && relevantAccounts.isEmpty)

                if needsQuotaRefresh {
                    let quotas = await QuotaMonitorService.refreshAccounts(
                        existing: snap.quotaAccounts,
                        bridgeURLString: snap.quotaBridgeURL,
                        forceIncludePlatform: resolvedSinglePlatform
                    )
                    snap = KIWIStore.mergeAndPersistRuntimeData(
                        refreshedQuotas: quotas,
                        requestedBridgeURL: snap.quotaBridgeURL
                    )
                }

                let postSyncRelevant: [AIQuotaAccount] = {
                    if let targetPlatform = resolvedSinglePlatform {
                        return snap.quotaAccounts.filter { $0.platform == targetPlatform }
                    }
                    return snap.quotaAccounts.filter(\.isEnabled)
                }()
                let hasAnyRelay = !trimmedBridge.isEmpty || postSyncRelevant.contains(where: {
                    $0.connectionMode == .lanBridge && !$0.customRelayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                })
                if postSyncRelevant.contains(where: { $0.syncState == .error }) || hasAnyRelay {
                    nextReloadSeconds = 5 * 60
                }
            }

        case .calendar:
            let events = await CalendarService.fetchUpcomingSystemEvents(fallback: snap.calendarEvents)
            snap = KIWIStore.mergeAndPersistRuntimeData(
                calendarEvents: events
            )

        case .nowPlaying:
            // If an interactive AudioPlaybackIntent or host-app control just wrote the authoritative state (< 5s ago),
            // NEVER let the separate Widget Extension process overwrite it (avoids cross-process AVAudioSession inversion!).
            let audioAge = abs(now.timeIntervalSince(snap.nowPlaying.sampledAt))
            if audioAge >= 5.0 {
                var sampled = NowPlayingAndSoundService.shared.sampleSystemMusic(existing: snap.nowPlaying)
                if sampled.hasSystemTrack && !sampled.hasResolvedLyrics {
                    if let withLyrics = await NowPlayingAndSoundService.shared.resolveLyricsIfNeeded(
                        for: sampled,
                        timeoutSeconds: 2.2,
                        allowSearchFallback: false
                    ) {
                        sampled = withLyrics
                    }
                }
                if sampled != snap.nowPlaying {
                    snap = KIWIStore.updateNowPlaying { state in
                        state.trackTitle = sampled.trackTitle
                        state.artistName = sampled.artistName
                        state.albumTitle = sampled.albumTitle
                        state.isSystemPlaying = sampled.isSystemPlaying
                        state.isOtherAppAudioPlaying = sampled.isOtherAppAudioPlaying
                        state.isThirdPartyPausedByKIWI = sampled.isThirdPartyPausedByKIWI
                        state.elapsedSeconds = sampled.elapsedSeconds
                        state.durationSeconds = sampled.durationSeconds
                        state.currentLyricLine = sampled.currentLyricLine
                        state.timedLyrics = sampled.timedLyrics
                        state.lyricsLines = sampled.lyricsLines
                        state.lyricsTrackKey = sampled.lyricsTrackKey
                        state.sampledAt = sampled.sampledAt
                    }
                }
            }
            nextReloadSeconds = snap.nowPlaying.effectiveIsPlaying ? 180 : 15 * 60

        case .aiPricing:
            let marketAge = now.timeIntervalSince(snap.aiPricing.lastSyncedAt)
            if snap.aiPricing.marketQuotes.isEmpty || !snap.aiPricing.hasLiveFX || marketAge > 30 * 60 {
                let live = await AIPricingMarketService.fetchLiveMarketData(existing: snap.aiPricing)
                snap = KIWIStore.mergeAIPricingRuntime(
                    quotes: live.quotes,
                    popularQuotes: live.popularQuotes,
                    usdToCnyRate: live.usdToCnyRate,
                    fxRatesFromUSD: live.fxRatesFromUSD,
                    historicalFxRatesFromUSD: live.historicalFxRatesFromUSD,
                    newsItems: live.newsItems,
                    fxSourceDate: live.fxDate,
                    errorMessage: live.errorMessage
                )
            }
            nextReloadSeconds = 30 * 60
        }

        let refreshedNow = Date()
        switch scope {
        case .clock:
            var clockEntries: [KIWITimelineEntry] = [
                KIWITimelineEntry(date: refreshedNow, snapshot: snap, configuration: resolvedConfig)
            ]
            let cal = Calendar.current
            let currentMinuteFloor = cal.dateInterval(of: .minute, for: refreshedNow)?.start ?? refreshedNow
            for step in 1...60 {
                let tickDate = currentMinuteFloor.addingTimeInterval(TimeInterval(step * 60))
                if tickDate > refreshedNow {
                    clockEntries.append(KIWITimelineEntry(date: tickDate, snapshot: snap, configuration: resolvedConfig))
                }
            }
            let nextBatchDate = currentMinuteFloor.addingTimeInterval(60 * 60)
            return Timeline(entries: clockEntries, policy: .after(nextBatchDate))

        case .quota:
            let cal = Calendar.current
            let currentMinuteFloor = cal.dateInterval(of: .minute, for: refreshedNow)?.start ?? refreshedNow
            let tickCount = max(1, min(15, Int(nextReloadSeconds / 60)))
            var quotaEntries: [KIWITimelineEntry] = [
                KIWITimelineEntry(
                    date: refreshedNow,
                    snapshot: snap,
                    configuration: resolvedConfig,
                    gistOverrideAccount: perWidgetOverrideAccount
                )
            ]
            for step in 1..<tickCount {
                let tickDate = currentMinuteFloor.addingTimeInterval(TimeInterval(step * 60))
                if tickDate > refreshedNow {
                    quotaEntries.append(
                        KIWITimelineEntry(
                            date: tickDate,
                            snapshot: snap,
                            configuration: resolvedConfig,
                            gistOverrideAccount: perWidgetOverrideAccount
                        )
                    )
                }
            }
            return Timeline(entries: quotaEntries, policy: .after(refreshedNow.addingTimeInterval(nextReloadSeconds)))

        case .folder, .staticLocal:
            // Static folder / dot-text widgets have zero time-based UI changes.
            // Emitting a single entry with `.never` prevents chronod from serializing 4x–48x duplicate copies
            // of heavy iOS 27 `RunSystemShortcutIntent` (`SystemShortcut`) payloads and rasterized icon bitmaps!
            let entry = KIWITimelineEntry(date: refreshedNow, snapshot: snap, configuration: resolvedConfig)
            return Timeline(entries: [entry], policy: .never)

        case .weather, .telemetry, .nowPlaying, .aiPricing:
            let entry = KIWITimelineEntry(date: refreshedNow, snapshot: snap, configuration: resolvedConfig)
            return Timeline(entries: [entry], policy: .after(refreshedNow.addingTimeInterval(nextReloadSeconds)))

        case .workTimer:
            var entries: [KIWITimelineEntry] = [
                KIWITimelineEntry(date: refreshedNow, snapshot: snap, configuration: resolvedConfig)
            ]
            if snap.workTimer.isActivelyCounting(at: refreshedNow),
               let end = snap.workTimer.targetEndDate {
                // Emit smooth intermediate ticks + guaranteed exact `end` boundary entry so Lock Screen & Home Screen
                // progress gauges hit 100% at the exact second the timer finishes without waiting for chronod!
                let remaining = max(1, end.timeIntervalSince(refreshedNow))
                let stepSeconds = max(30.0, min(300.0, remaining / 40.0))
                var cursor = refreshedNow.addingTimeInterval(stepSeconds)
                var count = 0
                while cursor < end && count < 45 {
                    entries.append(KIWITimelineEntry(date: cursor, snapshot: snap, configuration: resolvedConfig))
                    cursor = cursor.addingTimeInterval(stepSeconds)
                    count += 1
                }
                entries.append(KIWITimelineEntry(date: end, snapshot: snap, configuration: resolvedConfig))
                entries.append(KIWITimelineEntry(date: end.addingTimeInterval(1.0), snapshot: snap, configuration: resolvedConfig))
            }
            return Timeline(entries: entries, policy: .after(refreshedNow.addingTimeInterval(nextReloadSeconds)))

        case .localOnly, .calendar:
            var entries: [KIWITimelineEntry] = [
                KIWITimelineEntry(date: refreshedNow, snapshot: snap, configuration: resolvedConfig)
            ]
            // Schedule exact midnight boundary entry so day counters and calendar dates flip cleanly at 00:00
            if let nextMidnight = Calendar.current.nextDate(
                after: refreshedNow,
                matching: DateComponents(hour: 0, minute: 0, second: 1),
                matchingPolicy: .nextTime
            ),
               nextMidnight.timeIntervalSince(refreshedNow) < 3600 {
                entries.append(KIWITimelineEntry(date: nextMidnight, snapshot: snap, configuration: resolvedConfig))
            }
            return Timeline(entries: entries, policy: .after(refreshedNow.addingTimeInterval(nextReloadSeconds)))
        }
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

private extension View {
    /// Unified iOS 27 `RunSystemShortcutIntent` widget launch trigger:
    /// - When the user binds/modifies a `SystemShortcut` in "Edit Widget", runs `RunSystemShortcutIntent` natively
    ///   with zero host-app wakeup and zero flash (layering behind interactive controls when `hasInnerButtons == true`).
    /// - Otherwise falls back seamlessly to each widget's pre-configured default target app (`fallbackURL`).
    @ViewBuilder
    func kiwiWidgetLaunchTrigger(
        entry: KIWITimelineEntry,
        fallbackURL: URL?,
        hasInnerButtons: Bool = false
    ) -> some View {
        if #available(iOS 27.0, *), let launchShortcut = entry.configuration.launchShortcut {
            if hasInnerButtons {
                self
                    .background {
                        Button(intent: RunSystemShortcutIntent(shortcut: launchShortcut)) {
                            Color.clear
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .widgetURL(nil)
            } else {
                Button(intent: RunSystemShortcutIntent(shortcut: launchShortcut)) {
                    self
                }
                .buttonStyle(.plain)
                .widgetURL(nil)
            }
        } else {
            self.widgetURL(fallbackURL)
        }
    }
}

// MARK: - Reusable Single-Platform Widget Entry View (Home Screen + Full Lock Screen Families)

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
        let headerPair = acc.trailingHeaderDisplay
        switch family {
        case .accessoryInline:
            Text("\(acc.platform.shortCode) \(acc.primaryDisplayString) · \(headerPair.code) \(headerPair.value)")

        case .accessoryCircular:
            Gauge(value: acc.primaryRemainingFraction) {
                Text(acc.platform.shortCode)
            } currentValueLabel: {
                Text(acc.primaryDisplayString)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .minimumScaleFactor(0.7)
            }
            .gaugeStyle(.accessoryCircular)

        case .accessoryRectangular:
            let effectiveTheme = entry.effectiveTheme
            let resetTag = effectiveTheme.showQuotaResetTime ? acc.compactInlineResetBadge(now: entry.date) : nil
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(acc.displayTitle)
                        .font(.caption.bold())
                        .lineLimit(1)
                    Spacer()
                    if let resetTag {
                        Text(resetTag)
                            .font(.caption2.monospacedDigit())
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    Text("\(headerPair.code) \(headerPair.value)")
                        .font(.caption2.monospacedDigit())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                HStack(spacing: 6) {
                    Text(acc.primaryDisplayString)
                        .font(.caption.bold().monospacedDigit())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    ProgressView(value: acc.hasValidWeekly ? acc.weeklyRemainingFraction : acc.primaryRemainingFraction)
                }
            }

        default:
            SinglePlatformQuotaView(
                account: acc,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                now: entry.date
            )
        }
    }
}

// MARK: - 1A. Dedicated Antigravity Standalone Widget

@available(iOS 27.0, *)
struct KIWIAntigravityWidget: Widget {
    let kind: String = "KIWIAntigravityWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWISinglePlatformQuotaIntent.self,
            provider: KIWITimelineProvider<KIWISinglePlatformQuotaIntent>(scope: .quota, fixedPlatform: .antigravity)
        ) { entry in
            StandalonePlatformWidgetEntryView(entry: entry, fixedPlatform: .antigravity)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://open?tab=quota"), hasInnerButtons: true)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("Antigravity 独立控件")
        .description("支持添加多个组件分别选择不同账号序号或配置独立 Gist，支持自定义点击直达应用。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 1B. Dedicated Codex Standalone Widget

@available(iOS 27.0, *)
struct KIWICodexWidget: Widget {
    let kind: String = "KIWICodexWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWISinglePlatformQuotaIntent.self,
            provider: KIWITimelineProvider<KIWISinglePlatformQuotaIntent>(scope: .quota, fixedPlatform: .codex)
        ) { entry in
            StandalonePlatformWidgetEntryView(entry: entry, fixedPlatform: .codex)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://open?tab=quota"), hasInnerButtons: true)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("Codex 独立控件")
        .description("支持添加多个组件分别选择不同账号序号或配置独立 Gist，支持自定义点击直达应用。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 1C. Dedicated Claude Code Standalone Widget

@available(iOS 27.0, *)
struct KIWIClaudeWidget: Widget {
    let kind: String = "KIWIClaudeWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWISinglePlatformQuotaIntent.self,
            provider: KIWITimelineProvider<KIWISinglePlatformQuotaIntent>(scope: .quota, fixedPlatform: .claudeCode)
        ) { entry in
            StandalonePlatformWidgetEntryView(entry: entry, fixedPlatform: .claudeCode)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://open?tab=quota"), hasInnerButtons: true)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("Claude Code 独立控件")
        .description("支持添加多个组件分别选择不同账号序号或配置独立 Gist，支持自定义点击直达应用。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 1D. Dedicated Multi-Platform Combined Single Widget

struct KIWIMultiPlatformWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let mapped = entry.snapshot.quotaAccounts.map { entry.configuration.applyQuotaValueOverride(to: $0) }
        MultiPlatformQuotaCardView(
            accounts: mapped,
            theme: entry.effectiveTheme,
            size: mapFamilyToSize(family),
            now: entry.date
        )
    }
}

@available(iOS 27.0, *)
struct KIWIMultiPlatformWidget: Widget {
    let kind: String = "KIWIMultiPlatformWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIMultiPlatformQuotaIntent.self,
            provider: KIWITimelineProvider<KIWIMultiPlatformQuotaIntent>(scope: .quota)
        ) { entry in
            KIWIMultiPlatformWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://open?tab=quota"), hasInnerButtons: true)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("多平台同屏聚合控件")
        .description("在同一个小组件内同时显示多个 AI 平台或同平台多账号，支持自定义点击直达应用。")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

// MARK: - 1E. Configurable AI Platform Widget (Switchable Single / Multi-Platform + Lock Screen)

struct KIWIQuotaWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        switch family {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
            StandalonePlatformWidgetEntryView(entry: entry, fixedPlatform: nil)

        default:
            let size = mapFamilyToSize(family)
            let isMulti = (entry.configuration.quotaLayoutMode == .multiPlatform && size != .small && entry.gistOverrideAccount == nil)
            if let overrideAcc = entry.gistOverrideAccount {
                SinglePlatformQuotaView(
                    account: entry.configuration.applyQuotaValueOverride(to: overrideAcc),
                    theme: entry.effectiveTheme,
                    size: size,
                    now: entry.date
                )
            } else {
                QuotaWidgetContentView(
                    accounts: entry.snapshot.quotaAccounts.map { entry.configuration.applyQuotaValueOverride(to: $0) },
                    theme: entry.effectiveTheme,
                    size: size,
                    selectedPlatform: entry.configuration.platformOption.toModelPlatform,
                    multiPlatform: isMulti,
                    slotIndex: entry.configuration.slotIndex,
                    now: entry.date
                )
            }
        }
    }
}

@available(iOS 27.0, *)
struct KIWIQuotaWidget: Widget {
    let kind: String = "KIWIQuotaWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIFlexQuotaWidgetIntent.self,
            provider: KIWITimelineProvider<KIWIFlexQuotaWidgetIntent>(scope: .quota)
        ) { entry in
            KIWIQuotaWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://open?tab=quota"), hasInnerButtons: true)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("AI 额度灵活控件（单/多平台）")
        .description("支持多平台同屏或指定任一平台账号序号与独立 Gist，支持自定义点击直达应用。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 2A. Luminous Dot-Matrix Clock / Time Widget (Taps Jump Directly to System Clock!)

struct KIWIClockWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let metrics = CalendarService.computeTimeProgress(for: entry.date)
        let showSecs = entry.effectiveTheme.showClockSeconds

        switch family {
        case .accessoryInline:
            Text("\(CalendarService.clockTimeString(for: entry.date)) · \(CalendarService.weekdayCNTitle(for: entry.date))")

        case .accessoryCircular:
            Gauge(value: metrics.dayFraction) {
                Image(systemName: "clock")
            } currentValueLabel: {
                Text(CalendarService.clockTimeString(for: entry.date))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
            }
            .gaugeStyle(.accessoryCircular)

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(CalendarService.fullDateHeaderTitle(for: entry.date, compact: true))
                        .font(.caption2.monospacedDigit())
                    Spacer()
                    Text(CalendarService.weekdayCNTitle(for: entry.date))
                        .font(.caption2)
                }
                if showSecs {
                    KIWILiveDotMatrixClockText.liveClockText(for: entry.date)
                        .font(KIWIDotFontRegistrar.font(size: 19, useDotMatrix: entry.effectiveTheme.useDotMatrixDigits))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                } else {
                    Text(CalendarService.clockTimeString(for: entry.date))
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                }
                ProgressView(value: metrics.dayFraction)
            }

        default:
            ClockMatrixContentView(
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                now: entry.date
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWIClockWidget: Widget {
    let kind: String = "KIWIClockWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIClockWidgetIntent.self,
            provider: KIWITimelineProvider<KIWIClockWidgetIntent>(scope: .clock)
        ) { entry in
            KIWIClockWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://launch?system=clock"), hasInnerButtons: false)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("点阵时钟组件")
        .description("辉光 5×7 点阵实时时间（可开关秒数）、日期星期与今日进度，默认直达系统时钟且支持修改。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 2A-Pure. Pure Minimalist Time-Only Widget (Taps Jump Directly to System Clock!)

struct KIWIPureTimeWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let showSecs = entry.effectiveTheme.showClockSeconds

        switch family {
        case .accessoryInline:
            Text(CalendarService.clockTimeString(for: entry.date))

        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Text(CalendarService.clockTimeString(for: entry.date))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
            }

        case .accessoryRectangular:
            if showSecs {
                KIWILiveDotMatrixClockText.liveClockText(for: entry.date)
                    .font(KIWIDotFontRegistrar.font(size: 24, useDotMatrix: entry.effectiveTheme.useDotMatrixDigits))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            } else {
                Text(CalendarService.clockTimeString(for: entry.date))
                    .font(.system(size: 26, weight: .bold, design: .monospaced))
            }

        default:
            PureTimeMatrixContentView(
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                now: entry.date
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWIPureTimeWidget: Widget {
    let kind: String = "KIWIPureTimeWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIClockWidgetIntent.self,
            provider: KIWITimelineProvider<KIWIClockWidgetIntent>(scope: .clock)
        ) { entry in
            KIWIPureTimeWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://launch?system=clock"), hasInnerButtons: false)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("极简纯时间组件")
        .description("辉光 5×7 点阵时间，支持秒数显示开关，默认直达系统时钟且支持修改。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 2B. Custom Dot-Matrix Text Banner Widget (Item 4)

struct KIWIDotTextWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let text = entry.resolvedDotText
        let sub = entry.configuration.customDotText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? entry.snapshot.dotBanner.subtitle
            : ""

        switch family {
        case .accessoryInline:
            Text("✦ \(text)")

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                if !sub.isEmpty {
                    Text(sub)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(text)
                    .font(.system(size: 18, weight: .heavy, design: .monospaced))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }

        default:
            DotTextMatrixContentView(
                text: text,
                subtitle: sub,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family)
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWIDotTextWidget: Widget {
    let kind: String = "KIWIDotTextWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIDotTextWidgetIntent.self,
            provider: KIWITimelineProvider<KIWIDotTextWidgetIntent>(scope: .staticLocal)
        ) { entry in
            KIWIDotTextWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://open?tab=studio"), hasInnerButtons: false)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("点阵文字组件")
        .description("辉光 5×7 点阵自定义文字标语，支持自定义点击直达应用、文字与点阵颜色。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 2C. Countdown Widget (Supports Empty State + Lock Screen Families)

struct KIWICountdownWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    private var chosenEvent: CountdownEvent? {
        let list = entry.snapshot.countdowns
        guard !list.isEmpty else { return nil }
        let idx = max(0, min(list.count - 1, entry.configuration.slotIndex - 1))
        return list[idx]
    }

    var body: some View {
        let ev = chosenEvent
        switch family {
        case .accessoryInline:
            if let ev {
                Text("\(ev.title) · \(ev.daysRemaining(from: entry.date))D")
            } else {
                Text("暂无倒计时")
            }

        case .accessoryCircular:
            if let ev {
                Gauge(value: max(0.0, 1.0 - ev.progressFraction(at: entry.date))) {
                    Image(systemName: "hourglass")
                } currentValueLabel: {
                    Text("\(ev.daysRemaining(from: entry.date))D")
                        .font(KIWIDotFontRegistrar.font(size: 12, useDotMatrix: true))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                }
                .gaugeStyle(.accessoryCircular)
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "hourglass")
                }
            }

        case .accessoryRectangular:
            if let ev {
                VStack(alignment: .leading, spacing: 3) {
                    Text(ev.title)
                        .font(.caption.bold())
                        .lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("剩余")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                        Text("\(ev.daysRemaining(from: entry.date))")
                            .font(KIWIDotFontRegistrar.font(size: 17, useDotMatrix: true))
                            .monospacedDigit()
                        Text("天")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.70)
                    ProgressView(value: max(0.0, 1.0 - ev.progressFraction(at: entry.date)))
                }
            } else {
                Text("点击添加倒计时")
                    .font(.caption)
            }

        default:
            CountdownMatrixContentView(
                event: ev,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                now: entry.date
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWICountdownWidget: Widget {
    let kind: String = "KIWICountdownWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWICountdownWidgetIntent.self,
            provider: KIWITimelineProvider<KIWICountdownWidgetIntent>()
        ) { entry in
            KIWICountdownWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://open?tab=tools"), hasInnerButtons: false)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("点阵倒计时组件")
        .description("点阵数字倒计时与月度圆点矩形点阵，支持桌面、锁屏与自定义点击直达应用。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 2D. Custom-Duration Work Countdown Widget + Lock Screen Interactive Control

struct KIWIWorkTimerWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let timer = entry.snapshot.workTimer
        let isCounting = timer.isActivelyCounting(at: entry.date)
        let isDone = timer.isFinished(at: entry.date)
        let prog = timer.progressFraction(at: entry.date)
        let pctInt = timer.completionPercentInt(at: entry.date)

        switch family {
        case .accessoryInline:
            if isCounting, let endText = timer.endClockText {
                Text("下班 \(endText) · \(pctInt)%")
            } else if isDone {
                Text("已下班 · 100%")
            } else {
                Text("下班倒计时")
            }

        case .accessoryCircular:
            if isCounting {
                Gauge(value: prog) {
                    Text("工作")
                        .font(.system(size: 8.5, weight: .semibold))
                } currentValueLabel: {
                    Text("\(pctInt)%")
                        .font(KIWIDotFontRegistrar.font(size: 11.5, useDotMatrix: true))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                .gaugeStyle(.accessoryCircular)
            } else if isDone {
                Button(intent: StartWorkTimerIntent()) {
                    Gauge(value: 1.0) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8.5, weight: .bold))
                    } currentValueLabel: {
                        Text("100%")
                            .font(KIWIDotFontRegistrar.font(size: 10.5, useDotMatrix: true))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.62)
                    }
                    .gaugeStyle(.accessoryCircular)
                }
                .buttonStyle(.plain)
            } else {
                Button(intent: StartWorkTimerIntent()) {
                    Gauge(value: 0.0) {
                        Text(timer.durationLabelShort)
                            .font(KIWIDotFontRegistrar.font(size: 8.5, useDotMatrix: true))
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    } currentValueLabel: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .gaugeStyle(.accessoryCircular)
                }
                .buttonStyle(.plain)
            }

        case .accessoryRectangular:
            if isCounting, let endClock = timer.endClockText {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("下班")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                            Text(endClock)
                                .font(KIWIDotFontRegistrar.font(size: 16.5, useDotMatrix: true))
                                .monospacedDigit()
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.70)
                        Spacer(minLength: 4)
                        Text("\(pctInt)%")
                            .font(KIWIDotFontRegistrar.font(size: 12.5, useDotMatrix: true))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    ProgressView(value: prog)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if isDone {
                Button(intent: StartWorkTimerIntent()) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline) {
                            Label("已到下班", systemImage: "checkmark.circle.fill")
                                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text("100%")
                                .font(KIWIDotFontRegistrar.font(size: 12.5, useDotMatrix: true))
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        ProgressView(value: 1.0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            } else {
                Button(intent: StartWorkTimerIntent()) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 13.5, weight: .semibold))
                            Text("下班倒计时")
                                .font(.caption.bold())
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text("0%")
                                .font(KIWIDotFontRegistrar.font(size: 11, useDotMatrix: true))
                                .monospacedDigit()
                        }
                        ProgressView(value: 0.0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }

        default:
            WorkTimerContentView(
                workTimer: timer,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                now: entry.date
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWIWorkTimerWidget: Widget {
    let kind: String = "KIWIWorkTimerWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIAppearanceWidgetIntent.self,
            provider: KIWITimelineProvider<KIWIAppearanceWidgetIntent>(scope: .workTimer)
        ) { entry in
            KIWIWorkTimerWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://open?tab=tools"), hasInnerButtons: true)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("下班倒计时")
        .description("支持自定义工作时长，点击一键开启下班倒计时，桌面实时读秒，支持自定义点击直达应用。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@available(iOS 18.0, *)
struct WorkTimerControlValue: Sendable {
    let isRunning: Bool
    let subtitle: String
}

@available(iOS 18.0, *)
struct KIWIWorkTimerControlProvider: ControlValueProvider {
    var previewValue: WorkTimerControlValue {
        WorkTimerControlValue(isRunning: false, subtitle: "下班倒计时")
    }

    func currentValue() async throws -> WorkTimerControlValue {
        let now = Date()
        let timer = KIWIStore.loadSnapshot().workTimer
        if timer.isActivelyCounting(at: now) {
            let endClock = timer.endClockText ?? timer.formattedHM(at: now)
            return WorkTimerControlValue(isRunning: true, subtitle: "下班 \(endClock)")
        }
        return WorkTimerControlValue(isRunning: false, subtitle: "下班倒计时")
    }
}

@available(iOS 18.0, *)
struct KIWIWorkTimerControl: ControlWidget {
    static let kind: String = "KIWIWorkTimerControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: KIWIWorkTimerControlProvider()) { value in
            ControlWidgetToggle(
                "工作计时",
                isOn: value.isRunning,
                action: ToggleWorkTimerControlIntent()
            ) { isRunning in
                Label(
                    value.subtitle,
                    systemImage: isRunning ? "timer" : "play.circle.fill"
                )
            }
            .tint(.cyan)
        }
        .displayName("下班倒计时")
        .description("添加至锁屏底部快捷控件或控制中心，按自定义时长一键开启下班倒计时。")
    }
}

// MARK: - 3A. System CPU / RAM Telemetry Widget (Fast Budget-Friendly Auto Refresh + Lock Screen)

struct KIWISystemWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let tel = entry.snapshot.telemetry
        let cpuPct = Int((tel.cpuUsage * 100).rounded())
        let ramPct = Int((tel.memoryUsage * 100).rounded())

        switch family {
        case .accessoryInline:
            Text("CPU \(cpuPct)% · RAM \(ramPct)%")

        case .accessoryCircular:
            Gauge(value: min(max(tel.cpuUsage, 0.0), 1.0)) {
                Text("CPU")
            } currentValueLabel: {
                Text("\(cpuPct)%")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
            }
            .gaugeStyle(.accessoryCircular)

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("CPU \(cpuPct)%")
                        .font(.caption.bold().monospacedDigit())
                    Spacer()
                    Text("RAM \(ramPct)%")
                        .font(.caption2.monospacedDigit())
                }
                ProgressView(value: min(max(tel.cpuUsage, 0.0), 1.0))
                ProgressView(value: min(max(tel.memoryUsage, 0.0), 1.0))
            }

        default:
            SystemTelemetryContentView(
                telemetry: tel,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family)
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWISystemWidget: Widget {
    let kind: String = "KIWISystemWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIAppearanceWidgetIntent.self,
            provider: KIWITimelineProvider<KIWIAppearanceWidgetIntent>(scope: .telemetry)
        ) { entry in
            KIWISystemWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://open?tab=studio"), hasInnerButtons: true)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("CPU / 内存性能组件")
        .description("高频自动更新处理器与内存占用，点按右上角 RAM 胶囊即可即时采样，支持自定义直达应用。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 3B. Minimal Battery Widget (Item 5 · Real Device Battery + Lock Screen)

struct KIWIBatteryWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let tel = entry.snapshot.telemetry
        let level = min(max(tel.batteryLevel, 0.0), 1.0)
        let pct = Int((level * 100).rounded())

        switch family {
        case .accessoryInline:
            let sym = tel.isCharging
                ? "bolt.batteryblock.fill"
                : (pct >= 88 ? "battery.100percent" : (pct >= 62 ? "battery.75percent" : (pct >= 38 ? "battery.50percent" : "battery.25percent")))
            Label("\(pct)%", systemImage: sym)

        case .accessoryCircular:
            Gauge(value: level) {
                Image(systemName: tel.isCharging ? "bolt.fill" : "battery.100")
            } currentValueLabel: {
                Text("\(pct)%")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
            }
            .gaugeStyle(.accessoryCircular)

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: tel.isCharging ? "bolt.batteryblock.fill" : "battery.100")
                        .font(.caption)
                    Text(tel.isCharging ? "CHARGING" : "BATTERY")
                        .font(.caption2.bold().monospaced())
                    Spacer()
                    Text("\(pct)%")
                        .font(.caption.bold().monospacedDigit())
                }
                ProgressView(value: level)
            }

        default:
            MinimalBatteryContentView(
                telemetry: tel,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family)
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWIBatteryWidget: Widget {
    let kind: String = "KIWIBatteryWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIAppearanceWidgetIntent.self,
            provider: KIWITimelineProvider<KIWIAppearanceWidgetIntent>(scope: .telemetry)
        ) { entry in
            KIWIBatteryWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://open?tab=studio"), hasInnerButtons: true)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("Minimal Battery 极简电量")
        .description("充电状态、剩余续航预估与 0-50-100 柔光发光电量条，支持自定义点击直达应用。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 4. Weather Matrix Widget (Taps Jump Directly to System Weather!)

struct KIWIWeatherWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let w = entry.snapshot.weather
        switch family {
        case .accessoryInline:
            Text(w.hasValidReading ? "\(w.cityName) \(w.temperature)° \(w.condition.labelCN)" : "\(w.cityName) --°")

        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: w.condition.sfSymbol)
                        .font(.system(size: 12))
                    Text(w.hasValidReading ? "\(w.temperature)°" : "--°")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                }
            }

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Image(systemName: w.condition.sfSymbol)
                    Text(w.cityName)
                        .font(.caption.bold())
                        .lineLimit(1)
                    Spacer()
                    Text(w.hasValidReading ? w.condition.labelCN : "离线")
                        .font(.caption2)
                }
                Text(w.hasValidReading ? "\(w.temperature)°C  H:\(w.highTemp)° L:\(w.lowTemp)°" : "--°C")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
            }

        default:
            WeatherMatrixContentView(
                weather: w,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family)
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWIWeatherWidget: Widget {
    let kind: String = "KIWIWeatherWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIWeatherWidgetIntent.self,
            provider: KIWITimelineProvider<KIWIWeatherWidgetIntent>(scope: .weather)
        ) { entry in
            KIWIWeatherWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://launch?system=weather"), hasInnerButtons: true)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("点阵天气组件")
        .description("辉光点阵温度与点阵天气图标，默认直达系统天气且支持修改为任意天气应用。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 5. Calendar & To-Do Matrix Widget (Taps Jump Directly to System Calendar!)

struct KIWICalendarWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let dayNum = Calendar.current.component(.day, from: entry.date)
        let weekday = CalendarService.weekdayCNTitle(for: entry.date)
        let metrics = CalendarService.computeTimeProgress(for: entry.date)

        switch family {
        case .accessoryInline:
            let nextTitle = entry.snapshot.calendarEvents.first?.title
            if let nextTitle {
                Text("\(weekday) \(dayNum)日 · \(nextTitle)")
            } else {
                Text("\(CalendarService.monthHeaderTitle(for: entry.date)).\(String(format: "%02d", dayNum)) \(weekday)")
            }

        case .accessoryCircular:
            Gauge(value: metrics.monthFraction) {
                Text(weekday)
                    .font(.system(size: 8.5, weight: .semibold))
            } currentValueLabel: {
                Text("\(dayNum)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
            }
            .gaugeStyle(.accessoryCircular)

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("\(CalendarService.monthHeaderTitle(for: entry.date)).\(String(format: "%02d", dayNum))")
                        .font(.caption.bold().monospacedDigit())
                    Spacer()
                    Text(weekday)
                        .font(.caption2)
                }
                if let firstEv = entry.snapshot.calendarEvents.first {
                    Text("\(firstEv.timeText) \(firstEv.title)")
                        .font(.caption2)
                        .lineLimit(1)
                } else {
                    Text("本月进度 \(Int((metrics.monthFraction * 100).rounded()))%")
                        .font(.caption2.monospacedDigit())
                }
                ProgressView(value: metrics.monthFraction)
            }

        default:
            CalendarMatrixContentView(
                events: entry.snapshot.calendarEvents,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                now: entry.date
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWICalendarWidget: Widget {
    let kind: String = "KIWICalendarWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWICalendarWidgetIntent.self,
            provider: KIWITimelineProvider<KIWICalendarWidgetIntent>(scope: .calendar)
        ) { entry in
            KIWICalendarWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://launch?system=calendar"), hasInnerButtons: false)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("点阵日历组件")
        .description("极简点阵日期、待办提醒与月度进度，默认直达系统日历且支持修改。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 6. Independent Large Folder Widget (iOS 27 RunSystemShortcutIntent Zero-Flash + Hybrid Fallback!)

@available(iOS 27.0, *)
enum KIWIFolderShortcutSyncCoordinator {
    private struct InstalledFolderFetchResult: Sendable {
        let totalFolderWidgets: Int
        let decodedConfigs: [KIWIResolvedWidgetConfig]

        var allDecoded: Bool {
            totalFolderWidgets == decodedConfigs.count
        }
    }

    private final class ResumeOnceBox<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Value, Never>?
        private var onFinish: (@Sendable () -> Void)?

        init(_ continuation: CheckedContinuation<Value, Never>, onFinish: (@Sendable () -> Void)? = nil) {
            self.continuation = continuation
            self.onFinish = onFinish
        }

        func resume(returning value: Value) {
            lock.lock()
            let cont = continuation
            let cleanup = onFinish
            continuation = nil
            onFinish = nil
            lock.unlock()
            cleanup?()
            cont?.resume(returning: value)
        }
    }

    private static let fetchStateLock = NSLock()
    nonisolated(unsafe) private static var isFetchingConfigurations: Bool = false

    private static func tryBeginFetch() -> Bool {
        fetchStateLock.withLock {
            guard !isFetchingConfigurations else { return false }
            isFetchingConfigurations = true
            return true
        }
    }

    private static func endFetch() {
        fetchStateLock.withLock {
            isFetchingConfigurations = false
        }
    }

    private static func fetchInstalledFolderConfigs(timeoutSeconds: Double = 0.55) async -> InstalledFolderFetchResult? {
        guard tryBeginFetch() else { return nil }

        return await withCheckedContinuation { cont in
            let box = ResumeOnceBox<InstalledFolderFetchResult?>(cont) {
                endFetch()
            }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + timeoutSeconds) {
                box.resume(returning: nil)
            }
            WidgetCenter.shared.getCurrentConfigurations { result in
                switch result {
                case .success(let infos):
                    let folderInfos = infos.filter { $0.kind == "KIWILargeFolderWidget" }
                    let decoded = folderInfos.compactMap {
                        $0.widgetConfigurationIntent(of: KIWIFolderWidgetIntent.self)?.resolvedConfig
                    }
                    box.resume(returning: InstalledFolderFetchResult(
                        totalFolderWidgets: folderInfos.count,
                        decodedConfigs: decoded
                    ))
                case .failure:
                    box.resume(returning: nil)
                }
            }
        }
    }

    private static func resolveFolderID(
        for config: KIWIResolvedWidgetConfig,
        in folders: [LauncherFolder]
    ) -> String {
        guard !folders.isEmpty else {
            return KIWIStore.defaultSnapshot().folders[0].id.uuidString
        }
        if let fid = config.selectedFolderID,
           let matched = folders.first(where: { $0.id.uuidString == fid }) {
            return matched.id.uuidString
        }
        if let title = config.selectedFolderTitle,
           let matched = folders.first(where: { $0.title == title }) {
            return matched.id.uuidString
        }
        let idx = max(0, min(folders.count - 1, config.slotIndex - 1))
        return folders[idx].id.uuidString
    }

    private static func makeState(
        folderID: String,
        config: KIWIResolvedWidgetConfig
    ) -> SyncedFolderShortcutState? {
        let items = KIWISystemShortcutFolderResolver.syncedItems(from: config.systemShortcuts)
        guard !items.isEmpty else { return nil }
        return SyncedFolderShortcutState(
            folderID: folderID,
            modeRawValue: config.systemShortcutMode.rawValue,
            items: items,
            updatedAt: Date()
        )
    }

    /// Reconciles all installed `KIWILargeFolderWidget` `SystemShortcut` selections with an optional
    /// triggering `currentConfig` from `timeline(for:in:)` / `snapshot(for:in:)` and persists the merged map.
    static func reconcile(
        snapshot: KIWIDashboardSnapshot,
        currentConfig: KIWIResolvedWidgetConfig?,
        allowClearingCurrentFolder: Bool,
        notifyEvenIfUnchanged: Bool
    ) async -> [String: SyncedFolderShortcutState] {
        let folders = snapshot.folders.isEmpty ? KIWIStore.defaultSnapshot().folders : snapshot.folders
        let fetchResult = await fetchInstalledFolderConfigs()

        if let fetchResult, fetchResult.allDecoded {
            // When called from EntityQuery while no folder widget is installed yet (e.g. widget gallery),
            // preserve any existing disk cache without wiping.
            if fetchResult.totalFolderWidgets == 0 && currentConfig == nil {
                return KIWIStore.loadSyncedFolderShortcuts()
            }

            var groupedByFolder: [String: [KIWIResolvedWidgetConfig]] = [:]
            for cfg in fetchResult.decodedConfigs {
                let fid = resolveFolderID(for: cfg, in: folders)
                groupedByFolder[fid, default: []].append(cfg)
            }

            var reconciled: [String: SyncedFolderShortcutState] = [:]
            for (fid, configs) in groupedByFolder {
                let best = configs
                    .filter { !$0.systemShortcuts.isEmpty }
                    .max(by: { $0.systemShortcuts.count < $1.systemShortcuts.count })
                if let best, let state = makeState(folderID: fid, config: best) {
                    reconciled[fid] = state
                }
            }

            if let currentConfig {
                let currentFID = resolveFolderID(for: currentConfig, in: folders)
                if let currentState = makeState(folderID: currentFID, config: currentConfig) {
                    // Always honor the live triggering config when it has bound shortcuts
                    // (even if `getCurrentConfigurations` lags slightly behind a just-saved edit).
                    reconciled[currentFID] = currentState
                } else if allowClearingCurrentFolder {
                    let countForFolder = groupedByFolder[currentFID]?.count ?? 0
                    // Only clear if this is the sole widget bound to `currentFID`; if a sibling widget
                    // on the same folder still has shortcuts, keep the sibling's synced items intact!
                    if countForFolder <= 1 {
                        reconciled.removeValue(forKey: currentFID)
                    }
                }
            }

            KIWIStore.replaceSyncedFolderShortcuts(
                reconciled,
                notifyEvenIfUnchanged: notifyEvenIfUnchanged
            )
            return reconciled
        }

        // Non-destructive fallback when `getCurrentConfigurations` timed out, failed, or partially decoded:
        // preserve existing synced folders and merge any freshly observed non-empty shortcut bindings.
        var merged = KIWIStore.loadSyncedFolderShortcuts()
        if let fetchResult {
            for cfg in fetchResult.decodedConfigs where !cfg.systemShortcuts.isEmpty {
                let fid = resolveFolderID(for: cfg, in: folders)
                if let state = makeState(folderID: fid, config: cfg) {
                    merged[fid] = state
                }
            }
        }
        if let currentConfig {
            let currentFID = resolveFolderID(for: currentConfig, in: folders)
            if let currentState = makeState(folderID: currentFID, config: currentConfig) {
                merged[currentFID] = currentState
            } else if allowClearingCurrentFolder,
                      let fetchResult,
                      fetchResult.totalFolderWidgets <= 1 {
                merged.removeValue(forKey: currentFID)
            }
        }
        KIWIStore.replaceSyncedFolderShortcuts(
            merged,
            notifyEvenIfUnchanged: notifyEvenIfUnchanged
        )
        return merged
    }
}

@available(iOS 27.0, *)
enum KIWISystemShortcutFolderResolver {
    struct ResolvedPresentation {
        let folder: LauncherFolder
        let shortcutsByAppID: [UUID: SystemShortcut]
    }

    private static func extractLabels(from shortcut: SystemShortcut) -> (rawTitle: String, cleaned: String, strippedCN: String?) {
        let rawTitle = String(localized: shortcut.displayRepresentation.title)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rawSubtitle = shortcut.displayRepresentation.subtitle
            .map { String(localized: $0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        let (cleaned, strippedCN) = KIWISystemShortcutNameMatcher.extractLabels(
            rawTitle: rawTitle,
            rawSubtitle: rawSubtitle
        )
        let effectiveRaw = (!rawTitle.isEmpty && !KIWISystemShortcutNameMatcher.isGenericTitle(rawTitle)) ? rawTitle : cleaned
        return (effectiveRaw, cleaned, strippedCN)
    }

    static func syncedItems(from shortcuts: [SystemShortcut]) -> [SyncedSystemShortcutItem] {
        shortcuts.enumerated().map { slotIdx, shortcut in
            let (rawTitle, cleaned, strippedCN) = extractLabels(from: shortcut)
            let candidates = strippedCN.map { [cleaned, $0] } ?? [cleaned]
            if let preset = KIWIStore.presetAppLibrary.first(where: {
                KIWISystemShortcutNameMatcher.matchesApp($0, candidates: candidates)
            }) {
                return SyncedSystemShortcutItem(
                    id: "\(slotIdx)-\(KIWISystemShortcutNameMatcher.normalizeToken(preset.name))",
                    displayName: preset.name,
                    rawTitle: rawTitle,
                    symbolName: preset.symbolName,
                    tintHex: preset.tintHex,
                    slotIndex: slotIdx
                )
            }
            let displayName = strippedCN ?? cleaned
            return SyncedSystemShortcutItem(
                id: "\(slotIdx)-\(KIWISystemShortcutNameMatcher.normalizeToken(displayName))",
                displayName: displayName,
                rawTitle: rawTitle,
                symbolName: "bolt.horizontal.circle.fill",
                tintHex: "#5CE1F5",
                slotIndex: slotIdx
            )
        }
    }

    private static func synthesizeAppItem(slotIndex: Int, shortcut: SystemShortcut) -> LauncherAppItem {
        let (rawTitle, cleaned, strippedCN) = extractLabels(from: shortcut)
        return KIWISystemShortcutNameMatcher.synthesizeAppItem(
            slotIndex: slotIndex,
            displayName: strippedCN ?? cleaned,
            rawTitle: rawTitle,
            presetLibrary: KIWIStore.presetAppLibrary
        )
    }

    static func resolve(
        baseFolder: LauncherFolder,
        config: KIWIResolvedWidgetConfig,
        visibleCapacity: Int? = nil
    ) -> ResolvedPresentation {
        let shortcuts = config.systemShortcuts
        guard !shortcuts.isEmpty else {
            return ResolvedPresentation(folder: baseFolder, shortcutsByAppID: [:])
        }

        switch config.systemShortcutMode {
        case .shortcutsOnly:
            var builtApps: [LauncherAppItem] = []
            var shortcutMap: [UUID: SystemShortcut] = [:]
            var usedFolderIndices: Set<Int> = []

            for (sIdx, shortcut) in shortcuts.enumerated() {
                let (_, cleaned, strippedCN) = extractLabels(from: shortcut)
                let candidates = strippedCN.map { [cleaned, $0] } ?? [cleaned]

                if let matchIdx = baseFolder.apps.indices.first(where: {
                    !usedFolderIndices.contains($0) && KIWISystemShortcutNameMatcher.matchesApp(baseFolder.apps[$0], candidates: candidates)
                }) {
                    usedFolderIndices.insert(matchIdx)
                    var matchedItem = baseFolder.apps[matchIdx]
                    matchedItem.id = KIWISystemShortcutNameMatcher.deterministicUUID(slotIndex: sIdx, label: "\(matchedItem.id.uuidString).\(sIdx)")
                    builtApps.append(matchedItem)
                    shortcutMap[matchedItem.id] = shortcut
                } else {
                    let item = synthesizeAppItem(slotIndex: sIdx, shortcut: shortcut)
                    builtApps.append(item)
                    shortcutMap[item.id] = shortcut
                }
            }

            var updatedFolder = baseFolder
            updatedFolder.apps = builtApps
            return ResolvedPresentation(folder: updatedFolder, shortcutsByAppID: shortcutMap)

        case .smartHybrid:
            var workingApps = baseFolder.apps
            var shortcutMap: [UUID: SystemShortcut] = [:]
            var boundIndices: Set<Int> = []
            var unmatched: [(Int, SystemShortcut)] = []

            for (sIdx, shortcut) in shortcuts.enumerated() {
                let (_, cleaned, strippedCN) = extractLabels(from: shortcut)
                let candidates = strippedCN.map { [cleaned, $0] } ?? [cleaned]

                if let matchIdx = workingApps.indices.first(where: {
                    !boundIndices.contains($0) && KIWISystemShortcutNameMatcher.matchesApp(workingApps[$0], candidates: candidates)
                }) {
                    boundIndices.insert(matchIdx)
                    shortcutMap[workingApps[matchIdx].id] = shortcut
                } else {
                    unmatched.append((sIdx, shortcut))
                }
            }

            if !unmatched.isEmpty {
                let maxVisible = max(1, visibleCapacity ?? baseFolder.gridLayout.maxItems)
                for (sIdx, shortcut) in unmatched {
                    let synthesized = synthesizeAppItem(slotIndex: sIdx, shortcut: shortcut)
                    shortcutMap[synthesized.id] = shortcut

                    if workingApps.count < maxVisible {
                        boundIndices.insert(workingApps.count)
                        workingApps.append(synthesized)
                    } else {
                        let visibleRange = 0..<min(workingApps.count, maxVisible)
                        let preferredReplaceIdx = visibleRange.first(where: { idx in
                            !boundIndices.contains(idx) && workingApps[idx].resolvedUniversalLinkURL == nil
                        }) ?? visibleRange.first(where: { idx in
                            !boundIndices.contains(idx)
                        })

                        if let replaceIdx = preferredReplaceIdx {
                            workingApps[replaceIdx] = synthesized
                            boundIndices.insert(replaceIdx)
                        } else {
                            workingApps.append(synthesized)
                        }
                    }
                }
            }

            var updatedFolder = baseFolder
            updatedFolder.apps = workingApps
            return ResolvedPresentation(folder: updatedFolder, shortcutsByAppID: shortcutMap)
        }
    }
}

@available(iOS 27.0, *)
struct KIWILargeFolderWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    private func visibleSlotCapacity(for layout: FolderGridLayout, size: KIWICardSize) -> Int {
        let cols = max(1, layout.columns)
        let rows = (size == .medium) ? min(layout.rows, 2) : layout.rows
        return max(1, cols * max(1, rows))
    }

    var body: some View {
        let cardSize = mapFamilyToSize(family)
        let baseFolder = entry.resolvedFolder
        let resolvedPresentation = KIWISystemShortcutFolderResolver.resolve(
            baseFolder: baseFolder,
            config: entry.configuration,
            visibleCapacity: visibleSlotCapacity(for: baseFolder.gridLayout, size: cardSize)
        )
        let folder = resolvedPresentation.folder
        let layout = folder.gridLayout
        let isTextOnly = folder.styleSettings.textOnlyDotMatrix
        let pad: CGFloat = (layout == .grid1x1 && !isTextOnly)
            ? 0
            : (layout == .grid1x2 ? 6 : (isTextOnly || layout == .grid4x2 ? 10 : 14))
        let widgetTapURL: URL? = {
            if folder.gridLayout == .grid1x1, let first = folder.apps.first {
                if resolvedPresentation.shortcutsByAppID[first.id] != nil {
                    return nil
                }
                if folder.styleSettings.preferUniversalLinks, first.resolvedUniversalLinkURL != nil {
                    return nil
                }
                return first.widgetRelayLaunchURL
            }
            return URL(string: "kiwi://open?tab=folders")
        }()
        LargeFolderContentView(
            folder: folder,
            theme: entry.resolvedFolderTheme,
            size: cardSize,
            fitContainer: true,
            ignoreFolderStyleOverride: entry.configuration.styleOverride != .followApp,
            forceGlyphTint: entry.configuration.dotColorOverride != .followApp,
            systemShortcutsByAppID: resolvedPresentation.shortcutsByAppID
        )
        .padding(pad)
        .widgetURL(widgetTapURL)
    }
}

@available(iOS 27.0, *)
struct KIWILargeFolderWidget: Widget {
    let kind: String = "KIWILargeFolderWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIFolderWidgetIntent.self,
            provider: KIWITimelineProvider<KIWIFolderWidgetIntent>(scope: .folder)
        ) { entry in
            KIWILargeFolderWidgetEntryView(entry: entry)
                .kiwiWidgetContainer(theme: entry.resolvedFolderTheme)
        }
        .configurationDisplayName("透明大文件夹")
        .description("无边框快捷指令风格自适应文件夹，支持 iOS 27 原生零闪直达任意应用，兼容 1×1、1×2、2×8 等多比例点阵图标。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()
    }
}

// MARK: - 7. Full Month Calendar Widget (System Calendar Style — All Days of Current Month)

struct KIWIMonthCalendarWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        MonthCalendarMatrixContentView(
            events: entry.snapshot.calendarEvents,
            theme: entry.effectiveTheme,
            size: mapFamilyToSize(family),
            now: entry.date
        )
    }
}

@available(iOS 27.0, *)
struct KIWIMonthCalendarWidget: Widget {
    let kind: String = "KIWIMonthCalendarWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWICalendarAppearanceWidgetIntent.self,
            provider: KIWITimelineProvider<KIWICalendarAppearanceWidgetIntent>(scope: .calendar)
        ) { entry in
            KIWIMonthCalendarWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://launch?system=calendar"), hasInnerButtons: false)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("月度日历组件")
        .description("参考系统日历布局完整展示当月全部日期并高亮今日，默认直达系统日历且支持修改。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - 8. Current Day-of-Month Dot-Matrix Calendar Widget (e.g. Dec 5 -> "5")

struct KIWIDayCalendarWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let dayNum = Calendar.current.component(.day, from: entry.date)
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Text("\(Calendar.current.component(.month, from: entry.date))月")
                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    Text("\(dayNum)")
                        .font(KIWIDotFontRegistrar.font(size: 20, useDotMatrix: true))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        default:
            DayNumberCalendarContentView(
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                now: entry.date
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWIDayCalendarWidget: Widget {
    let kind: String = "KIWIDayCalendarWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWICalendarAppearanceWidgetIntent.self,
            provider: KIWITimelineProvider<KIWICalendarAppearanceWidgetIntent>(scope: .calendar)
        ) { entry in
            KIWIDayCalendarWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://launch?system=calendar"), hasInnerButtons: false)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("当日点阵日历")
        .description("点阵字体醒目展示当天的日数字（如 12月5日显示 5），默认直达系统日历且支持修改。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

// MARK: - 9. Interactive TODO Checklist Widget (Home Screen Check-Off + Quick Add)

struct KIWITodoWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        switch family {
        case .accessoryRectangular:
            let pending = entry.snapshot.calendarEvents.filter { !$0.isCompleted }
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("TODO · \(pending.count) 项待办")
                        .font(.caption.bold())
                    Spacer()
                }
                if let first = pending.first {
                    Text("○ \(first.title)")
                        .font(.caption2)
                        .lineLimit(1)
                    if pending.count > 1 {
                        Text("○ \(pending[1].title)")
                            .font(.caption2)
                            .lineLimit(1)
                    }
                } else {
                    Text("全部事项已完成")
                        .font(.caption2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            TodoListMatrixContentView(
                events: entry.snapshot.calendarEvents,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                pageIndex: entry.snapshot.todoWidgetPage
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWITodoWidget: Widget {
    let kind: String = "KIWITodoWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWITodoWidgetIntent.self,
            provider: KIWITimelineProvider<KIWITodoWidgetIntent>(scope: .calendar)
        ) { entry in
            KIWITodoWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://launch?system=reminders"), hasInnerButtons: true)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("TODO 待办事项")
        .description("与系统「提醒事项」双向同步，支持桌面直接勾选完成，默认直达提醒事项且支持修改。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

// MARK: - 10. Circular Radial LED Dot-Matrix Clock Widget (Full Color & Clear/Tinted Sync)

struct KIWICircularClockWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            let comps = Calendar.current.dateComponents([.hour, .minute], from: entry.date)
            let minFrac = Double(comps.minute ?? 0) / 60.0
            Gauge(value: minFrac) {
                Image(systemName: "clock")
                    .font(.system(size: 8.5, weight: .semibold))
            } currentValueLabel: {
                Text(CalendarService.clockTimeString(for: entry.date))
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .minimumScaleFactor(0.72)
            }
            .gaugeStyle(.accessoryCircular)
        default:
            CircularDotMatrixClockView(
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                now: entry.date
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWICircularClockWidget: Widget {
    let kind: String = "KIWICircularClockWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIClockWidgetIntent.self,
            provider: KIWITimelineProvider<KIWIClockWidgetIntent>(scope: .clock)
        ) { entry in
            KIWICircularClockWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://launch?system=clock"), hasInnerButtons: false)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("圆形点阵时钟")
        .description("可自定义表盘刻度与秒针/秒数的环形发光点阵时钟，默认直达系统时钟且支持修改。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

// MARK: - 11. Teenage Engineering / Braun Dot-Matrix Cassette & Focus Soundscape Widget

struct KIWINowPlayingMatrixWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let np = entry.snapshot.nowPlaying
        switch family {
        case .accessoryInline:
            Text("♫ \(np.displayTitle)")

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Image(systemName: np.effectiveShowsSoundscape ? "recordingtape" : "music.note")
                    Text(np.displayTitle)
                        .font(.caption.bold())
                        .lineLimit(1)
                    Spacer()
                    Text(np.formattedTimeBadge)
                        .font(.caption2.monospacedDigit())
                }
                Text(np.hasResolvedLyrics ? np.displayLyricLine(at: entry.date) : np.displaySubtitle)
                    .font(.caption2)
                    .lineLimit(1)
                ProgressView(value: np.progressFraction)
            }

        default:
            NowPlayingMatrixContentView(
                nowPlaying: np,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                deckStyleOverride: entry.configuration.nowPlayingDeckOverride.toDeckStyle,
                platformOverride: entry.configuration.musicPlatformOverride.toMusicPlatform,
                now: entry.date
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWINowPlayingMatrixWidget: Widget {
    let kind: String = "KIWINowPlayingMatrixWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWINowPlayingWidgetIntent.self,
            provider: KIWITimelineProvider<KIWINowPlayingWidgetIntent>(scope: .nowPlaying)
        ) { entry in
            let fallbackMusicURL: URL? = {
                if entry.snapshot.nowPlaying.effectiveShowsSoundscape {
                    return URL(string: "kiwi://open?tab=studio&action=musicCassette")
                }
                return entry.snapshot.nowPlaying.thirdPartyRelayURL(
                    platformOverride: entry.configuration.musicPlatformOverride.toMusicPlatform
                )
            }()
            KIWINowPlayingMatrixWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: fallbackMusicURL, hasInnerButtons: true)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("点阵磁带与专注声景")
        .description("支持 QQ音乐、网易云、Spotify、Apple Music 与内置专注声景，默认直达音乐应用且支持修改。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 12. AI Subscription Pricing Ledger & Global Token Market Widget

struct KIWIAIPricingMatrixWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KIWITimelineEntry

    var body: some View {
        let pricing = entry.snapshot.aiPricing
        let mode = entry.configuration.aiPricingModeOverride.toPricingMode ?? pricing.displayMode
        switch family {
        case .accessoryInline:
            if mode == .mySubscriptions {
                Text("AI订阅 \(pricing.formattedMonthlyBurnHeadline)/月")
            } else if mode == .quotaNews, let firstNews = pricing.curatedQuotaNews.first {
                Text("\(firstNews.resolvedCategory(relativeTo: entry.date).shortWidgetCode) \(firstNews.compactWidgetTimeText(relativeTo: entry.date)) · \(firstNews.title)")
            } else if let lowest = pricing.filteredRegionalItems().first {
                Text("\(lowest.region.flag)\(lowest.region.shortName) \(pricing.formattedUnifiedPrice(for: lowest)) \(pricing.trendDisplay(for: lowest).badge)")
            } else {
                Text("各区 AI 订阅行情")
            }

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(mode.shortLabel)
                        .font(.caption.bold())
                    Spacer()
                    Text(pricing.unifiedCurrency.shortBadge)
                        .font(.caption2.monospacedDigit())
                }
                if mode == .mySubscriptions {
                    Text("\(pricing.formattedMonthlyBurnHeadline)/月 · \(pricing.formattedDailyAmortizedText)")
                        .font(.caption2.monospacedDigit())
                        .lineLimit(1)
                } else if mode == .quotaNews, let firstNews = pricing.curatedQuotaNews.first {
                    Text("[\(firstNews.resolvedCategory(relativeTo: entry.date).shortWidgetCode) \(firstNews.compactWidgetTimeText(relativeTo: entry.date))] \(firstNews.title)")
                        .font(.caption2)
                        .lineLimit(1)
                } else if let topQuote = pricing.marketQuotes.first, mode == .tokenMarket {
                    Text("\(topQuote.shortName) \(topQuote.formattedPairUSD)")
                        .font(.caption2.monospacedDigit())
                        .lineLimit(1)
                } else if let lowest = pricing.filteredRegionalItems().first {
                    let trend = pricing.trendDisplay(for: lowest)
                    Text("\(pricing.selectedRegionalService) \(lowest.region.shortName) \(pricing.formattedUnifiedPrice(for: lowest)) \(trend.badge)")
                        .font(.caption2.monospacedDigit())
                        .lineLimit(1)
                } else {
                    Text("美/土/日/港各区订阅比价")
                        .font(.caption2.monospacedDigit())
                        .lineLimit(1)
                }
            }

        default:
            AIPricingMatrixContentView(
                pricing: pricing,
                theme: entry.effectiveTheme,
                size: mapFamilyToSize(family),
                modeOverride: entry.configuration.aiPricingModeOverride.toPricingMode
            )
        }
    }
}

@available(iOS 27.0, *)
struct KIWIAIPricingMatrixWidget: Widget {
    let kind: String = "KIWIAIPricingMatrixWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: KIWIAIPricingWidgetIntent.self,
            provider: KIWITimelineProvider<KIWIAIPricingWidgetIntent>(scope: .aiPricing)
        ) { entry in
            KIWIAIPricingMatrixWidgetEntryView(entry: entry)
                .kiwiWidgetLaunchTrigger(entry: entry, fallbackURL: URL(string: "kiwi://open?tab=quota&action=pricingMarket"), hasInnerButtons: false)
                .kiwiWidgetContainer(theme: entry.effectiveTheme)
        }
        .configurationDisplayName("AI 订阅价格行情")
        .description("实时追踪主流 AI 编程订阅档位、USD/CNY 实时汇率、全球模型 API 单价与月度账本，支持自定义直达应用。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Widget Bundle Entry Point (Home Screen + Lock Screen + iOS 18 Control Center / Lock Screen Control)

@main
struct KIWIWidgetBundle: WidgetBundle {
    var body: some Widget {
        KIWIWorkTimerControl()
        if #available(iOS 27.0, *) {
            KIWIMultiPlatformWidget()
            KIWIPureTimeWidget()
            KIWIClockWidget()
            KIWICircularClockWidget()
            KIWIDotTextWidget()
            KIWIBatteryWidget()
            KIWIWorkTimerWidget()
            KIWIAntigravityWidget()
            KIWICodexWidget()
            KIWIClaudeWidget()
            KIWIQuotaWidget()
            KIWILargeFolderWidget()
            KIWICountdownWidget()
            KIWISystemWidget()
            KIWIWeatherWidget()
            KIWICalendarWidget()
            KIWIMonthCalendarWidget()
            KIWIDayCalendarWidget()
            KIWITodoWidget()
            KIWINowPlayingMatrixWidget()
            KIWIAIPricingMatrixWidget()
        }
    }
}
