import Foundation
import Combine
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Unified Widget Data Snapshot

public struct KIWIDashboardSnapshot: Codable, Sendable {
    public var theme: KIWIThemeConfiguration
    public var quotaAccounts: [AIQuotaAccount]
    public var quotaBridgeURL: String
    public var countdowns: [CountdownEvent]
    public var telemetry: TelemetrySnapshot
    public var weather: WeatherSnapshot
    public var calendarEvents: [CalendarEventSummary]
    public var folders: [LauncherFolder]
    public var workTimer: WorkTimerState
    public var dotBanner: DotTextBannerConfig

    public init(
        theme: KIWIThemeConfiguration,
        quotaAccounts: [AIQuotaAccount],
        quotaBridgeURL: String,
        countdowns: [CountdownEvent],
        telemetry: TelemetrySnapshot,
        weather: WeatherSnapshot,
        calendarEvents: [CalendarEventSummary],
        folders: [LauncherFolder],
        workTimer: WorkTimerState = WorkTimerState(),
        dotBanner: DotTextBannerConfig = DotTextBannerConfig()
    ) {
        self.theme = theme
        self.quotaAccounts = quotaAccounts
        self.quotaBridgeURL = quotaBridgeURL
        self.countdowns = countdowns
        self.telemetry = telemetry
        self.weather = weather
        self.calendarEvents = calendarEvents
        self.folders = folders
        self.workTimer = workTimer
        self.dotBanner = dotBanner
    }

    private enum CodingKeys: String, CodingKey {
        case theme, quotaAccounts, quotaBridgeURL, countdowns
        case telemetry, weather, calendarEvents, folders
        case workTimer, dotBanner
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = KIWIStore.defaultSnapshot()
        theme = try c.decodeIfPresent(KIWIThemeConfiguration.self, forKey: .theme) ?? fallback.theme
        quotaAccounts = try c.decodeIfPresent([AIQuotaAccount].self, forKey: .quotaAccounts) ?? fallback.quotaAccounts
        quotaBridgeURL = try c.decodeIfPresent(String.self, forKey: .quotaBridgeURL) ?? ""
        countdowns = try c.decodeIfPresent([CountdownEvent].self, forKey: .countdowns) ?? fallback.countdowns
        telemetry = try c.decodeIfPresent(TelemetrySnapshot.self, forKey: .telemetry) ?? fallback.telemetry
        weather = try c.decodeIfPresent(WeatherSnapshot.self, forKey: .weather) ?? fallback.weather
        calendarEvents = try c.decodeIfPresent([CalendarEventSummary].self, forKey: .calendarEvents) ?? []
        folders = try c.decodeIfPresent([LauncherFolder].self, forKey: .folders) ?? fallback.folders
        workTimer = try c.decodeIfPresent(WorkTimerState.self, forKey: .workTimer) ?? WorkTimerState()
        dotBanner = try c.decodeIfPresent(DotTextBannerConfig.self, forKey: .dotBanner) ?? DotTextBannerConfig()
    }
}

// MARK: - Shared Persistence Store (Cross-Process NSFileCoordinator + Atomic Field-Level Runtime Merge)

@MainActor
public final class KIWIStore: ObservableObject {
    nonisolated private static let appGroupResolveLock = NSLock()
    nonisolated(unsafe) private static var didResolveAppGroup: Bool = false
    nonisolated(unsafe) private static var cachedResolvedAppGroupID: String = "group.com.eat5kiwis.app.widgets"
    nonisolated(unsafe) private static var cachedResolvedContainerURL: URL? = nil

    nonisolated private static func ensureAppGroupResolvedLocked() {
        guard !didResolveAppGroup else { return }
        didResolveAppGroup = true

        var candidates: [String] = []
        if let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty {
            let baseID = bundleID.hasSuffix(".widgets")
                ? String(bundleID.dropLast(".widgets".count))
                : bundleID
            candidates.append("group.\(baseID).widgets")
            candidates.append("group.\(baseID).wigets")
        }

        if let configured = Bundle.main.object(forInfoDictionaryKey: "KIWIAppGroupID") as? String,
           !configured.isEmpty,
           !configured.contains("$(") {
            candidates.append(configured)
        }

        candidates.append(contentsOf: [
            "group.com.eat5kiwis.app.widgets",
            "group.com.eat3kiwis.app.wigets",
            "group.com.eat3kiwis.app.widgets",
            "group.com.kiwi.widgets"
        ])

        var seen = Set<String>()
        let uniqueCandidates = candidates.filter { seen.insert($0).inserted }

        for candidate in uniqueCandidates {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: candidate) {
                cachedResolvedAppGroupID = candidate
                cachedResolvedContainerURL = url
                return
            }
        }

        cachedResolvedAppGroupID = uniqueCandidates.first ?? "group.com.eat5kiwis.app.widgets"
        cachedResolvedContainerURL = nil
    }

    /// Dynamically resolves the live entitled App Group container across both `KIWI` and `KIWIWidgets`
    /// once per process and caches both the identifier and container URL to avoid repeated IPC stalls.
    nonisolated public static var appGroupID: String {
        appGroupResolveLock.lock()
        defer { appGroupResolveLock.unlock() }
        ensureAppGroupResolvedLocked()
        return cachedResolvedAppGroupID
    }

    nonisolated public static var sharedContainerURL: URL? {
        appGroupResolveLock.lock()
        defer { appGroupResolveLock.unlock() }
        ensureAppGroupResolvedLocked()
        return cachedResolvedContainerURL
    }

    nonisolated public static var isAppGroupContainerAvailable: Bool {
        sharedContainerURL != nil
    }

    /// Reads the legacy App Group preferences plist directly from disk (zero `cfprefsd` XPC!)
    /// for one-time migration without triggering `CFPrefsPlistSource ... detaching from cfprefsd`.
    nonisolated public static func loadLegacyAppGroupPreferencesPlist() -> [String: Any]? {
        guard let container = sharedContainerURL else { return nil }
        let plistURL = container
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Preferences", isDirectory: true)
            .appendingPathComponent("\(appGroupID).plist", isDirectory: false)
        guard FileManager.default.fileExists(atPath: plistURL.path),
              let dict = NSDictionary(contentsOf: plistURL) as? [String: Any] else {
            return nil
        }
        return dict
    }
    // Bumped to v2 so legacy hardcoded fake demo numbers are cleanly replaced with honest unconfigured/live states
    nonisolated private static let snapshotKey = "kiwi.dashboard.snapshot.v2"
    nonisolated private static let snapshotFileName = "kiwi_dashboard_snapshot_v2.json"
    nonisolated private static let snapshotLock = NSLock()
    nonisolated private static let ioQueue = DispatchQueue(label: "com.eat5kiwis.store.io", qos: .userInitiated)
    private var reloadDebounceTask: Task<Void, Never>? = nil

    @Published public var theme: KIWIThemeConfiguration
    @Published public var quotaAccounts: [AIQuotaAccount]
    @Published public var quotaBridgeURL: String
    @Published public var countdowns: [CountdownEvent]
    @Published public var telemetry: TelemetrySnapshot
    @Published public var weather: WeatherSnapshot
    @Published public var calendarEvents: [CalendarEventSummary]
    @Published public var folders: [LauncherFolder]
    @Published public var workTimer: WorkTimerState
    @Published public var dotBanner: DotTextBannerConfig
    @Published public var pendingDeepLinkTab: String? = nil

    public static let shared = KIWIStore()

    public init() {
        let initial = Self.loadSnapshot()
        let knownKeys = initial.quotaAccounts.flatMap {
            [$0.id.uuidString, "custom." + $0.id.uuidString, "e2e." + $0.id.uuidString]
        }
        self.theme = initial.theme
        self.quotaAccounts = initial.quotaAccounts
        self.quotaBridgeURL = initial.quotaBridgeURL
        self.countdowns = initial.countdowns
        self.telemetry = initial.telemetry
        self.weather = initial.weather
        self.calendarEvents = initial.calendarEvents
        self.folders = initial.folders
        self.workTimer = initial.workTimer
        self.dotBanner = initial.dotBanner

        // Defer Keychain migration and initial snapshot promotion off @MainActor so cold launch never stalls!
        Self.ioQueue.async {
            KeychainVault.migrateAllLegacySecrets(knownAccountKeys: knownKeys)
            #if !KIWI_WIDGET_EXTENSION
            if let fileURL = Self.sharedSnapshotFileURL, !FileManager.default.fileExists(atPath: fileURL.path) {
                Self.persistSnapshot(initial)
            }
            #endif
        }
    }

    nonisolated private static let suiteDefaultsCacheLock = NSLock()
    nonisolated(unsafe) private static var didResolveSuiteDefaults: Bool = false
    nonisolated(unsafe) private static var _cachedSuiteDefaults: UserDefaults? = nil

    nonisolated private static var cachedSuiteDefaults: UserDefaults? {
        suiteDefaultsCacheLock.lock()
        defer { suiteDefaultsCacheLock.unlock() }
        if didResolveSuiteDefaults {
            return _cachedSuiteDefaults
        }
        didResolveSuiteDefaults = true
        _cachedSuiteDefaults = isAppGroupContainerAvailable ? UserDefaults(suiteName: appGroupID) : nil
        return _cachedSuiteDefaults
    }

    nonisolated public static var sharedDefaults: UserDefaults {
        cachedSuiteDefaults ?? .standard
    }

    nonisolated private static var sharedSnapshotFileURL: URL? {
        sharedContainerURL?.appendingPathComponent(snapshotFileName, isDirectory: false)
    }

    /// Serializes intra-process threads (`NSLock`) while relying on POSIX `.atomic` write-and-rename
    /// for lock-free, zero-XPC-stall cross-process safety between `KIWI` and `KIWIWidgets`.
    nonisolated private static func withCrossProcessSnapshotLock<T>(
        forWriting: Bool,
        _ body: (URL?) -> T
    ) -> T {
        _ = forWriting
        snapshotLock.lock()
        defer { snapshotLock.unlock() }
        return body(sharedSnapshotFileURL)
    }

    nonisolated public static func loadSnapshot() -> KIWIDashboardSnapshot {
        withCrossProcessSnapshotLock(forWriting: false) { coordinatedURL in
            loadSnapshotLocked(coordinatedURL: coordinatedURL)
        }
    }

    nonisolated private static func loadSnapshotLocked(coordinatedURL: URL?) -> KIWIDashboardSnapshot {
        if let coordinatedURL,
           let data = try? Data(contentsOf: coordinatedURL),
           let decoded = try? JSONDecoder().decode(KIWIDashboardSnapshot.self, from: data) {
            return decoded
        }
        if let stdData = UserDefaults.standard.data(forKey: snapshotKey),
           let decoded = try? JSONDecoder().decode(KIWIDashboardSnapshot.self, from: stdData) {
            return decoded
        }
        // One-time legacy fallback reading the App Group plist directly from disk (zero cfprefsd XPC!)
        if let plist = loadLegacyAppGroupPreferencesPlist(),
           let data = plist[snapshotKey] as? Data,
           let decoded = try? JSONDecoder().decode(KIWIDashboardSnapshot.self, from: data) {
            return decoded
        }
        return defaultSnapshot()
    }

    public func currentSnapshot() -> KIWIDashboardSnapshot {
        KIWIDashboardSnapshot(
            theme: theme,
            quotaAccounts: quotaAccounts,
            quotaBridgeURL: quotaBridgeURL,
            countdowns: countdowns,
            telemetry: telemetry,
            weather: weather,
            calendarEvents: calendarEvents,
            folders: folders,
            workTimer: workTimer,
            dotBanner: dotBanner
        )
    }

    /// Applies ONLY runtime metrics from a newly merged snapshot into the main-app in-memory store
    /// without overwriting concurrent user-edited configuration fields (theme, folders, added accounts, modes).
    public func applyRuntimeFields(
        from merged: KIWIDashboardSnapshot,
        requestedBridgeURL: String? = nil,
        weatherRequestedCity: String? = nil
    ) {
        var inMemory = currentSnapshot()
        Self.applyRuntimeMerge(
            into: &inMemory,
            telemetry: merged.telemetry,
            refreshedQuotas: merged.quotaAccounts,
            requestedBridgeURL: requestedBridgeURL,
            weather: merged.weather,
            weatherRequestedCity: weatherRequestedCity,
            calendarEvents: merged.calendarEvents
        )
        self.telemetry = inMemory.telemetry
        self.quotaAccounts = inMemory.quotaAccounts
        self.weather = inMemory.weather
        self.calendarEvents = inMemory.calendarEvents
        self.workTimer = merged.workTimer
    }

    /// Safely merges freshly sampled runtime metrics (quotas, telemetry, weather, calendar) into BOTH
    /// the main-app in-memory state AND the cross-process coordinated App Group snapshot, NEVER clobbering
    /// concurrent user edits made while async network requests were in-flight!
    public func applyRefreshedRuntimeData(
        telemetry: TelemetrySnapshot? = nil,
        refreshedQuotas: [AIQuotaAccount]? = nil,
        requestedBridgeURL: String? = nil,
        weather: WeatherSnapshot? = nil,
        weatherRequestedCity: String? = nil,
        calendarEvents: [CalendarEventSummary]? = nil
    ) {
        var inMemory = currentSnapshot()
        Self.applyRuntimeMerge(
            into: &inMemory,
            telemetry: telemetry,
            refreshedQuotas: refreshedQuotas,
            requestedBridgeURL: requestedBridgeURL,
            weather: weather,
            weatherRequestedCity: weatherRequestedCity,
            calendarEvents: calendarEvents
        )
        self.telemetry = inMemory.telemetry
        self.quotaAccounts = inMemory.quotaAccounts
        self.weather = inMemory.weather
        self.calendarEvents = inMemory.calendarEvents

        Self.ioQueue.async {
            _ = Self.mergeAndPersistRuntimeData(
                telemetry: telemetry,
                refreshedQuotas: refreshedQuotas,
                requestedBridgeURL: requestedBridgeURL,
                weather: weather,
                weatherRequestedCity: weatherRequestedCity,
                calendarEvents: calendarEvents
            )
            #if canImport(WidgetKit)
            Task { @MainActor in
                WidgetCenter.shared.reloadAllTimelines()
            }
            #endif
        }
    }

    public func applyGlobalStyle(_ style: KIWIVisualStyle) {
        theme.style = style
        // Migrate legacy untouched default folders (`useIndependentStyle == true` from earlier builds)
        // so switching between Liquid Glass / Frosted Blur / MD3 / Pure Dot-Matrix updates folders too!
        for idx in folders.indices {
            let s = folders[idx].styleSettings
            if s.useIndependentStyle,
               s.customStyle == .liquidGlass,
               s.customAccent == .cyberCyan,
               abs(s.backgroundOpacity - 0.03) < 0.001,
               abs(s.iconCornerRatio - 0.28) < 0.001 {
                folders[idx].styleSettings.useIndependentStyle = false
            }
        }
        saveAndReloadWidgets()
    }

    public func saveAndReloadWidgets() {
        let snap = currentSnapshot()
        #if KIWI_WIDGET_EXTENSION
        Self.persistSnapshot(snap)
        WidgetCenter.shared.reloadAllTimelines()
        #else
        Self.ioQueue.async {
            Self.persistSnapshot(snap)
        }
        scheduleDebouncedWidgetReload()
        #endif
    }

    public func saveHostPreferencesAsync() {
        let snap = currentSnapshot()
        Self.ioQueue.async {
            Self.persistSnapshot(snap)
        }
    }

    private func scheduleDebouncedWidgetReload() {
        reloadDebounceTask?.cancel()
        reloadDebounceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    }

    nonisolated public static func mergeAndPersistRuntimeDataAsync(
        telemetry: TelemetrySnapshot? = nil,
        refreshedQuotas: [AIQuotaAccount]? = nil,
        requestedBridgeURL: String? = nil,
        weather: WeatherSnapshot? = nil,
        weatherRequestedCity: String? = nil,
        calendarEvents: [CalendarEventSummary]? = nil
    ) {
        ioQueue.async {
            _ = mergeAndPersistRuntimeData(
                telemetry: telemetry,
                refreshedQuotas: refreshedQuotas,
                requestedBridgeURL: requestedBridgeURL,
                weather: weather,
                weatherRequestedCity: weatherRequestedCity,
                calendarEvents: calendarEvents
            )
        }
    }

    nonisolated public static func persistSnapshot(_ snapshot: KIWIDashboardSnapshot) {
        withCrossProcessSnapshotLock(forWriting: true) { coordinatedURL in
            persistSnapshotLocked(snapshot, coordinatedURL: coordinatedURL)
        }
    }

    nonisolated private static func persistSnapshotLocked(
        _ snapshot: KIWIDashboardSnapshot,
        coordinatedURL: URL?
    ) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        if let coordinatedURL {
            try? data.write(to: coordinatedURL, options: .atomic)
        }
        UserDefaults.standard.set(data, forKey: snapshotKey)
    }

    /// Pure field-level runtime merge helper: updates ONLY runtime metrics for accounts whose
    /// configuration (`connectionMode`, `endpointURL`, `apiKeyHint`, `quotaBridgeURL`) did NOT change
    /// mid-flight, preserving all added/removed accounts and user settings.
    nonisolated public static func applyRuntimeMerge(
        into target: inout KIWIDashboardSnapshot,
        telemetry: TelemetrySnapshot? = nil,
        refreshedQuotas: [AIQuotaAccount]? = nil,
        requestedBridgeURL: String? = nil,
        weather: WeatherSnapshot? = nil,
        weatherRequestedCity: String? = nil,
        calendarEvents: [CalendarEventSummary]? = nil
    ) {
        if let telemetry {
            target.telemetry = telemetry
        }

        if let refreshedQuotas {
            let refreshedByID = Dictionary(refreshedQuotas.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
            let normalizedCurrentBridge = target.quotaBridgeURL.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedRequestedBridge = requestedBridgeURL?.trimmingCharacters(in: .whitespacesAndNewlines)

            for idx in target.quotaAccounts.indices {
                let current = target.quotaAccounts[idx]
                // Never clobber manual calibration or an account whose connectionMode changed mid-flight!
                guard current.connectionMode != .manualOrPush,
                      let fresh = refreshedByID[current.id],
                      fresh.connectionMode == current.connectionMode else {
                    continue
                }
                // Guard against mid-flight config changes on the same account:
                if current.connectionMode == .customEndpoint &&
                    fresh.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines) !=
                    current.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines) {
                    continue
                }
                if current.connectionMode == .directAPI && fresh.apiKeyHint != current.apiKeyHint {
                    continue
                }
                if current.connectionMode == .lanBridge {
                    if current.customRelayURL.trimmingCharacters(in: .whitespacesAndNewlines) !=
                        fresh.customRelayURL.trimmingCharacters(in: .whitespacesAndNewlines) {
                        continue
                    }
                    if current.customRelayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       let reqBridge = normalizedRequestedBridge,
                       reqBridge != normalizedCurrentBridge {
                        continue
                    }
                }

                target.quotaAccounts[idx].planLabel = fresh.planLabel
                target.quotaAccounts[idx].usedValue = fresh.usedValue
                target.quotaAccounts[idx].totalLimit = fresh.totalLimit
                target.quotaAccounts[idx].unit = fresh.unit
                target.quotaAccounts[idx].resetDate = fresh.resetDate
                target.quotaAccounts[idx].weeklyUsedValue = fresh.weeklyUsedValue
                target.quotaAccounts[idx].weeklyTotalLimit = fresh.weeklyTotalLimit
                target.quotaAccounts[idx].weeklyResetDate = fresh.weeklyResetDate
                target.quotaAccounts[idx].hasFiveHourData = fresh.hasFiveHourData
                target.quotaAccounts[idx].hasWeeklyData = fresh.hasWeeklyData
                target.quotaAccounts[idx].hasFiveHourReset = fresh.hasFiveHourReset
                target.quotaAccounts[idx].hasWeeklyReset = fresh.hasWeeklyReset
                target.quotaAccounts[idx].metricKind = fresh.metricKind
                if fresh.unit == "$" || fresh.unit == "¥" {
                    target.quotaAccounts[idx].currencySymbol = fresh.unit
                }
                target.quotaAccounts[idx].syncState = fresh.syncState
                target.quotaAccounts[idx].lastSyncMessage = fresh.lastSyncMessage
                target.quotaAccounts[idx].secondaryLabel = fresh.secondaryLabel
                target.quotaAccounts[idx].lastSyncedAt = fresh.lastSyncedAt
            }

            // If relay returned a newly auto-discovered platform account missing from `target.quotaAccounts`, append it cleanly!
            let existingPlatforms = Set(target.quotaAccounts.map(\.platform))
            for fresh in refreshedQuotas where !existingPlatforms.contains(fresh.platform) && fresh.hasAnyDisplayData {
                target.quotaAccounts.append(fresh)
            }
        }

        if let weather {
            // Only apply weather if user did not switch to a different city while the fetch was in-flight
            if weatherRequestedCity == nil || target.weather.cityName == weatherRequestedCity {
                target.weather = weather
            }
        }

        if let calendarEvents {
            // Preserve user-created manual to-do items (`isManualTodo == true`) alongside freshly synced EventKit items!
            let manualTodos = target.calendarEvents.filter(\.isManualTodo)
            let syncedItems = calendarEvents.filter { !$0.isManualTodo }
            target.calendarEvents = manualTodos + syncedItems
        }
    }

    @discardableResult
    nonisolated public static func updateWorkTimer(_ newState: WorkTimerState) -> KIWIDashboardSnapshot {
        withCrossProcessSnapshotLock(forWriting: true) { coordinatedURL in
            var latest = loadSnapshotLocked(coordinatedURL: coordinatedURL)
            latest.workTimer = newState
            persistSnapshotLocked(latest, coordinatedURL: coordinatedURL)
            return latest
        }
    }

    /// Atomically re-reads the latest user-configured snapshot under the cross-process `NSFileCoordinator`
    /// lock and merges ONLY freshly sampled runtime fields so widget/intent/app refreshes NEVER overwrite
    /// concurrent user edits to theme, folders, countdowns, added accounts, or connection settings!
    @discardableResult
    nonisolated public static func mergeAndPersistRuntimeData(
        telemetry: TelemetrySnapshot? = nil,
        refreshedQuotas: [AIQuotaAccount]? = nil,
        requestedBridgeURL: String? = nil,
        weather: WeatherSnapshot? = nil,
        weatherRequestedCity: String? = nil,
        calendarEvents: [CalendarEventSummary]? = nil
    ) -> KIWIDashboardSnapshot {
        withCrossProcessSnapshotLock(forWriting: true) { coordinatedURL in
            var latest = loadSnapshotLocked(coordinatedURL: coordinatedURL)
            applyRuntimeMerge(
                into: &latest,
                telemetry: telemetry,
                refreshedQuotas: refreshedQuotas,
                requestedBridgeURL: requestedBridgeURL,
                weather: weather,
                weatherRequestedCity: weatherRequestedCity,
                calendarEvents: calendarEvents
            )
            persistSnapshotLocked(latest, coordinatedURL: coordinatedURL)
            return latest
        }
    }

    /// Supports real external quota updates via iOS Shortcuts / CLI URL scheme:
    /// Example: `kiwi://update-quota?platform=antigravity&fiveHourRemaining=78&weeklyRemaining=81`
    @MainActor
    public func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "kiwi" else { return }
        let host = url.host?.lowercased() ?? ""

        if host == "open" {
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let tabVal = comps.queryItems?.first(where: { $0.name == "tab" })?.value,
               !tabVal.isEmpty {
                pendingDeepLinkTab = tabVal
            } else {
                pendingDeepLinkTab = "gallery"
            }
            return
        }

        guard host == "update-quota",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = comps.queryItems else {
            return
        }

        let dict = Dictionary(items.compactMap { item -> (String, String)? in
            guard let val = item.value else { return nil }
            return (item.name, val)
        }, uniquingKeysWith: { _, last in last })

        guard let rawPlatform = dict["platform"],
              let platform = AIQuotaPlatform(rawValue: rawPlatform) else {
            return
        }

        let rem5H = Double(dict["fiveHourRemaining"] ?? "")
        let remWK = Double(dict["weeklyRemaining"] ?? "")
        let used5H = Double(dict["fiveHourUsed"] ?? "")
        let usedWK = Double(dict["weeklyUsed"] ?? "")
        let balanceVal = Double(dict["balance"] ?? dict["remainingAmount"] ?? "")
        let spendVal = Double(dict["spend"] ?? dict["cost"] ?? dict["usedAmount"] ?? "")
        let limitVal = Double(dict["limit"] ?? dict["budget"] ?? "")
        let rawCurrency = (dict["currency"] ?? dict["unit"] ?? "").uppercased()

        if let idx = quotaAccounts.firstIndex(where: { $0.platform == platform }) {
            if let balanceVal {
                let cap = max(balanceVal, limitVal ?? max(quotaAccounts[idx].weeklyTotalLimit, balanceVal))
                quotaAccounts[idx].hasFiveHourData = false
                quotaAccounts[idx].hasWeeklyData = true
                quotaAccounts[idx].weeklyTotalLimit = max(0.01, cap)
                quotaAccounts[idx].weeklyUsedValue = max(0, cap - balanceVal)
                quotaAccounts[idx].metricKind = .accountBalance
                let sym = (rawCurrency == "CNY" || rawCurrency == "RMB" || rawCurrency == "¥") ? "¥" : "$"
                quotaAccounts[idx].unit = sym
                quotaAccounts[idx].currencySymbol = sym
            } else if let spendVal {
                let cap = max(spendVal, limitVal ?? max(quotaAccounts[idx].weeklyTotalLimit, 50.0))
                quotaAccounts[idx].hasFiveHourData = false
                quotaAccounts[idx].hasWeeklyData = true
                quotaAccounts[idx].weeklyTotalLimit = max(0.01, cap)
                quotaAccounts[idx].weeklyUsedValue = max(0, spendVal)
                quotaAccounts[idx].metricKind = .billingSpend
                let sym = (rawCurrency == "CNY" || rawCurrency == "RMB" || rawCurrency == "¥") ? "¥" : "$"
                quotaAccounts[idx].unit = sym
                quotaAccounts[idx].currencySymbol = sym
            } else {
                if let r5 = rem5H {
                    quotaAccounts[idx].totalLimit = 100
                    quotaAccounts[idx].usedValue = max(0, min(100, 100 - r5))
                    quotaAccounts[idx].hasFiveHourData = true
                } else if let u5 = used5H {
                    quotaAccounts[idx].usedValue = u5
                    quotaAccounts[idx].hasFiveHourData = true
                }
                if let rw = remWK {
                    quotaAccounts[idx].weeklyTotalLimit = 100
                    quotaAccounts[idx].weeklyUsedValue = max(0, min(100, 100 - rw))
                    quotaAccounts[idx].hasWeeklyData = true
                } else if let uw = usedWK {
                    quotaAccounts[idx].weeklyUsedValue = uw
                    quotaAccounts[idx].hasWeeklyData = true
                }
                quotaAccounts[idx].metricKind = .rollingWindow
            }
            quotaAccounts[idx].syncState = .live
            quotaAccounts[idx].lastSyncedAt = Date()
            quotaAccounts[idx].lastSyncMessage = "已通过 URL Scheme 实时推送更新"
            saveAndReloadWidgets()
        }
    }

    // MARK: - Honest Default Snapshot (Zero Fake Quota Numbers!)

    nonisolated public static func defaultSnapshot(now: Date = Date()) -> KIWIDashboardSnapshot {
        let cal = Calendar.current
        let nextYear = cal.component(.year, from: now) + 1
        let newYearDate = cal.date(from: DateComponents(year: nextYear, month: 1, day: 1)) ?? now.addingTimeInterval(86400 * 32)
        let yearStart = cal.date(from: DateComponents(year: cal.component(.year, from: now), month: 1, day: 1)) ?? now.addingTimeInterval(-86400 * 300)

        // All AI quota accounts start honestly in `.unconfigured` (`--%`) until real API Token or Bridge connects!
        let quotas: [AIQuotaAccount] = [
            AIQuotaAccount(
                platform: .antigravity,
                planLabel: "Bridge / API",
                connectionMode: .lanBridge,
                syncState: .unconfigured,
                lastSyncMessage: "待接入电脑端 Bridge 或自定义接口"
            ),
            AIQuotaAccount(
                platform: .codex,
                planLabel: "OAuth / Org API",
                connectionMode: .directAPI,
                syncState: .unconfigured,
                lastSyncMessage: "待配置 Codex OAuth Token 或 Admin Key"
            ),
            AIQuotaAccount(
                platform: .claudeCode,
                planLabel: "OAuth API",
                connectionMode: .directAPI,
                syncState: .unconfigured,
                lastSyncMessage: "待配置 Claude OAuth Token"
            )
        ]

        let countdowns: [CountdownEvent] = [
            CountdownEvent(
                title: "\(nextYear) 跨年倒计时",
                startDate: yearStart,
                targetDate: newYearDate,
                iconName: "sparkles",
                accentHex: "#5CE1F5",
                isPinned: true,
                showHoursMinutes: true
            )
        ]

        let folders: [LauncherFolder] = [
            LauncherFolder(
                title: "本机常用应用",
                subtitle: "LOCAL APPS",
                iconName: "square.grid.3x3.fill",
                gridLayout: .grid3x3,
                showAppLabels: true,
                apps: Array(presetAppLibrary.prefix(9))
            ),
            LauncherFolder(
                title: "AI 与效率工具",
                subtitle: "WORKFLOW",
                iconName: "cpu.fill",
                gridLayout: .grid3x4,
                showAppLabels: true,
                apps: Array(presetAppLibrary.dropFirst(9).prefix(12))
            )
        ]

        return KIWIDashboardSnapshot(
            theme: KIWIThemeConfiguration(),
            quotaAccounts: quotas,
            quotaBridgeURL: "",
            countdowns: countdowns,
            telemetry: TelemetrySnapshot(sampledAt: now),
            weather: WeatherSnapshot(hasValidReading: false, updatedAt: .distantPast),
            calendarEvents: [],
            folders: folders
        )
    }

    // MARK: - 48 Local iOS App Schemes (Matched with Info.plist LSApplicationQueriesSchemes for On-Device Install Detection!)

    nonisolated public static let presetAppLibrary: [LauncherAppItem] = [
        // 系统原生
        LauncherAppItem(name: "微信", urlScheme: "weixin://", bundleIdentifier: "com.tencent.xin", symbolName: "message.fill", tintHex: "#22C55E", category: "社交生活"),
        LauncherAppItem(name: "支付宝", urlScheme: "alipay://", bundleIdentifier: "com.alipay.iphoneclient", symbolName: "creditcard.fill", tintHex: "#3B82F6", category: "社交生活"),
        LauncherAppItem(name: "扫一扫", urlScheme: "alipayqr://platformapi/startapp?saId=10000007", bundleIdentifier: "com.alipay.iphoneclient", symbolName: "qrcode.viewfinder", tintHex: "#38BDF8", category: "社交生活"),
        LauncherAppItem(name: "相机", urlScheme: "camera://", bundleIdentifier: "com.apple.camera", symbolName: "camera.fill", tintHex: "#94A3B8", category: "系统原生"),
        LauncherAppItem(name: "相册", urlScheme: "photos-redirect://", bundleIdentifier: "com.apple.mobileslideshow", symbolName: "photo.on.rectangle.angled", tintHex: "#C084FC", category: "系统原生"),
        LauncherAppItem(name: "系统设置", urlScheme: "App-Prefs://", bundleIdentifier: "com.apple.Preferences", symbolName: "gearshape.fill", tintHex: "#94A3B8", category: "系统原生"),
        LauncherAppItem(name: "快捷指令", urlScheme: "shortcuts://", bundleIdentifier: "com.apple.shortcuts", symbolName: "square.stack.3d.up.fill", tintHex: "#60A5FA", category: "系统原生"),
        LauncherAppItem(name: "备忘录", urlScheme: "mobilenotes://", bundleIdentifier: "com.apple.mobilenotes", symbolName: "note.text", tintHex: "#FBBF24", category: "系统原生"),
        LauncherAppItem(name: "日历", urlScheme: "calshow://", bundleIdentifier: "com.apple.mobilecal", symbolName: "calendar", tintHex: "#FB7185", category: "系统原生"),

        // AI 与开发
        LauncherAppItem(name: "ChatGPT", urlScheme: "chatgpt://", bundleIdentifier: "com.openai.chat", symbolName: "bubble.left.and.text.bubble.right.fill", tintHex: "#10B981", category: "AI与开发"),
        LauncherAppItem(name: "Claude", urlScheme: "claude://", bundleIdentifier: "com.anthropic.claude", symbolName: "sparkles", tintHex: "#F97316", category: "AI与开发"),
        LauncherAppItem(name: "DeepSeek", urlScheme: "deepseek://", bundleIdentifier: "com.deepseek.chat", symbolName: "waveform.path.ecg", tintHex: "#3B82F6", category: "AI与开发"),
        LauncherAppItem(name: "豆包", urlScheme: "doubao://", bundleIdentifier: "com.larus.nova", symbolName: "sparkles.rectangle.stack.fill", tintHex: "#38BDF8", category: "AI与开发"),
        LauncherAppItem(name: "Kimi", urlScheme: "kimi://", bundleIdentifier: "com.moonshot.kimichat", symbolName: "moon.stars.fill", tintHex: "#818CF8", category: "AI与开发"),
        LauncherAppItem(name: "GitHub", urlScheme: "github://", bundleIdentifier: "com.github.stormbreaker", symbolName: "chevron.left.forwardslash.chevron.right", tintHex: "#F8FAFC", category: "AI与开发"),
        LauncherAppItem(name: "Termius", urlScheme: "termius://", bundleIdentifier: "com.termius.ios", symbolName: "terminal.fill", tintHex: "#A3E635", category: "AI与开发"),
        LauncherAppItem(name: "Working Copy", urlScheme: "working-copy://", bundleIdentifier: "com.appliedphasor.working-copy", symbolName: "arrow.triangle.branch", tintHex: "#60A5FA", category: "AI与开发"),
        LauncherAppItem(name: "Notion", urlScheme: "notion://", bundleIdentifier: "notion.id", symbolName: "doc.text.fill", tintHex: "#E2E8F0", category: "效率办公"),

        // 效率办公与高频本地应用
        LauncherAppItem(name: "飞书", urlScheme: "feishu://", bundleIdentifier: "com.bytedance.ee.lark", symbolName: "paperplane.circle.fill", tintHex: "#38BDF8", category: "效率办公"),
        LauncherAppItem(name: "钉钉", urlScheme: "dingtalk://", bundleIdentifier: "com.laiwang.DingTalk", symbolName: "bolt.horizontal.circle.fill", tintHex: "#2563EB", category: "效率办公"),
        LauncherAppItem(name: "企业微信", urlScheme: "wxwork://", bundleIdentifier: "com.tencent.ww", symbolName: "building.2.fill", tintHex: "#3B82F6", category: "效率办公"),
        LauncherAppItem(name: "小红书", urlScheme: "xhsdiscover://", bundleIdentifier: "com.xingin.discover", symbolName: "book.closed.fill", tintHex: "#F43F5E", category: "社交生活"),
        LauncherAppItem(name: "抖音", urlScheme: "snssdk1128://", bundleIdentifier: "com.ss.iphone.ugc.Aweme", symbolName: "music.quarternote.3", tintHex: "#F43F5E", category: "影音娱乐"),
        LauncherAppItem(name: "哔哩哔哩", urlScheme: "bilibili://", bundleIdentifier: "tv.danmaku.bilianime", symbolName: "play.tv.fill", tintHex: "#EC4899", category: "影音娱乐"),
        LauncherAppItem(name: "美团", urlScheme: "imeituan://", bundleIdentifier: "com.meituan.imeituan", symbolName: "bag.fill", tintHex: "#FACC15", category: "社交生活"),
        LauncherAppItem(name: "淘宝", urlScheme: "taobao://", bundleIdentifier: "com.taobao.taobao4iphone", symbolName: "cart.fill", tintHex: "#FB923C", category: "社交生活"),
        LauncherAppItem(name: "京东", urlScheme: "openapp.jdmobile://", bundleIdentifier: "com.360buy.jdmobile", symbolName: "shippingbox.fill", tintHex: "#EF4444", category: "社交生活"),
        LauncherAppItem(name: "拼多多", urlScheme: "pinduoduo://", bundleIdentifier: "com.xunmeng.pinduoduo", symbolName: "tag.fill", tintHex: "#F87171", category: "社交生活"),
        LauncherAppItem(name: "高德地图", urlScheme: "iosamap://", bundleIdentifier: "com.autonavi.amap", symbolName: "location.north.line.fill", tintHex: "#38BDF8", category: "出行导航"),
        LauncherAppItem(name: "百度地图", urlScheme: "baidumap://", bundleIdentifier: "com.baidu.map", symbolName: "map.fill", tintHex: "#60A5FA", category: "出行导航"),
        LauncherAppItem(name: "Apple 地图", urlScheme: "maps://", bundleIdentifier: "com.apple.Maps", symbolName: "location.fill", tintHex: "#34D399", category: "出行导航"),
        LauncherAppItem(name: "网易云音乐", urlScheme: "orpheus://", bundleIdentifier: "com.netease.cloudmusic", symbolName: "headphones", tintHex: "#EF4444", category: "影音娱乐"),
        LauncherAppItem(name: "QQ音乐", urlScheme: "qqmusic://", bundleIdentifier: "com.tencent.QQMusic", symbolName: "music.note.list", tintHex: "#22C55E", category: "影音娱乐"),
        LauncherAppItem(name: "Apple Music", urlScheme: "music://", bundleIdentifier: "com.apple.Music", symbolName: "music.note", tintHex: "#FB7185", category: "影音娱乐"),
        LauncherAppItem(name: "Spotify", urlScheme: "spotify://", bundleIdentifier: "com.spotify.client", symbolName: "waveform.circle.fill", tintHex: "#22C55E", category: "影音娱乐"),
        LauncherAppItem(name: "YouTube", urlScheme: "youtube://", bundleIdentifier: "com.google.ios.youtube", symbolName: "play.rectangle.fill", tintHex: "#EF4444", category: "影音娱乐"),
        LauncherAppItem(name: "QQ", urlScheme: "mqq://", bundleIdentifier: "com.tencent.mqq", symbolName: "bubble.right.fill", tintHex: "#38BDF8", category: "社交生活"),
        LauncherAppItem(name: "微博", urlScheme: "sinaweibo://", bundleIdentifier: "com.sina.weibo", symbolName: "flame.fill", tintHex: "#F97316", category: "社交生活"),
        LauncherAppItem(name: "知乎", urlScheme: "zhihu://", bundleIdentifier: "com.zhihu.ios", symbolName: "questionmark.bubble.fill", tintHex: "#3B82F6", category: "社交生活"),
        LauncherAppItem(name: "Telegram", urlScheme: "tg://", bundleIdentifier: "ph.telegra.Telegraph", symbolName: "paperplane.fill", tintHex: "#38BDF8", category: "社交生活"),
        LauncherAppItem(name: "X", urlScheme: "twitter://", bundleIdentifier: "com.atebits.Tweetie2", symbolName: "at", tintHex: "#E2E8F0", category: "社交生活"),
        LauncherAppItem(name: "电话", urlScheme: "tel://", bundleIdentifier: "com.apple.mobilephone", symbolName: "phone.fill", tintHex: "#22C55E", category: "系统原生"),
        LauncherAppItem(name: "信息", urlScheme: "sms://", bundleIdentifier: "com.apple.MobileSMS", symbolName: "message.badge.filled.fill", tintHex: "#4ADE80", category: "系统原生"),
        LauncherAppItem(name: "邮件", urlScheme: "mailto://", bundleIdentifier: "com.apple.mobilemail", symbolName: "envelope.fill", tintHex: "#38BDF8", category: "系统原生"),
        LauncherAppItem(name: "提醒事项", urlScheme: "x-apple-reminderkit://", bundleIdentifier: "com.apple.reminders", symbolName: "checklist", tintHex: "#F97316", category: "系统原生"),
        LauncherAppItem(name: "文件", urlScheme: "shareddocuments://", bundleIdentifier: "com.apple.DocumentsApp", symbolName: "folder.fill", tintHex: "#60A5FA", category: "系统原生"),
        LauncherAppItem(name: "播客", urlScheme: "podcasts://", bundleIdentifier: "com.apple.podcasts", symbolName: "mic.fill", tintHex: "#A855F7", category: "系统原生"),
        LauncherAppItem(name: "图书", urlScheme: "ibooks://", bundleIdentifier: "com.apple.iBooks", symbolName: "book.fill", tintHex: "#FB923C", category: "系统原生")
    ]
}
