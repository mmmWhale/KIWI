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
    /// Sticky completion overrides keyed by TODO item ID so in-flight EventKit refreshes NEVER revert a user's check-off!
    public var todoCompletionOverrides: [String: Bool]
    /// Current interactive page index for the Home Screen TODO widget when items exceed single-page capacity
    public var todoWidgetPage: Int
    public var nowPlaying: NowPlayingSnapshot
    public var aiPricing: AIPricingMarketSnapshot
    public var deskHUD: DuoDeskHUDConfig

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
        dotBanner: DotTextBannerConfig = DotTextBannerConfig(),
        todoCompletionOverrides: [String: Bool] = [:],
        todoWidgetPage: Int = 0,
        nowPlaying: NowPlayingSnapshot = NowPlayingSnapshot(),
        aiPricing: AIPricingMarketSnapshot = AIPricingMarketSnapshot(),
        deskHUD: DuoDeskHUDConfig = DuoDeskHUDConfig()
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
        self.todoCompletionOverrides = todoCompletionOverrides
        self.todoWidgetPage = max(0, todoWidgetPage)
        self.nowPlaying = nowPlaying
        self.aiPricing = aiPricing
        self.deskHUD = deskHUD
    }

    private enum CodingKeys: String, CodingKey {
        case theme, quotaAccounts, quotaBridgeURL, countdowns
        case telemetry, weather, calendarEvents, folders
        case workTimer, dotBanner, todoCompletionOverrides, todoWidgetPage
        case nowPlaying, aiPricing, deskHUD
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var lazyFallback: KIWIDashboardSnapshot? = nil
        func fallback() -> KIWIDashboardSnapshot {
            if let existing = lazyFallback { return existing }
            let created = KIWIStore.defaultSnapshot()
            lazyFallback = created
            return created
        }
        theme = try c.decodeIfPresent(KIWIThemeConfiguration.self, forKey: .theme) ?? fallback().theme
        quotaAccounts = try c.decodeIfPresent([AIQuotaAccount].self, forKey: .quotaAccounts) ?? fallback().quotaAccounts
        quotaBridgeURL = try c.decodeIfPresent(String.self, forKey: .quotaBridgeURL) ?? ""
        countdowns = try c.decodeIfPresent([CountdownEvent].self, forKey: .countdowns) ?? fallback().countdowns
        telemetry = try c.decodeIfPresent(TelemetrySnapshot.self, forKey: .telemetry) ?? fallback().telemetry
        weather = try c.decodeIfPresent(WeatherSnapshot.self, forKey: .weather) ?? fallback().weather
        calendarEvents = try c.decodeIfPresent([CalendarEventSummary].self, forKey: .calendarEvents) ?? []
        folders = try c.decodeIfPresent([LauncherFolder].self, forKey: .folders) ?? fallback().folders
        workTimer = try c.decodeIfPresent(WorkTimerState.self, forKey: .workTimer) ?? WorkTimerState()
        dotBanner = try c.decodeIfPresent(DotTextBannerConfig.self, forKey: .dotBanner) ?? DotTextBannerConfig()
        todoCompletionOverrides = try c.decodeIfPresent([String: Bool].self, forKey: .todoCompletionOverrides) ?? [:]
        todoWidgetPage = max(0, try c.decodeIfPresent(Int.self, forKey: .todoWidgetPage) ?? 0)
        nowPlaying = try c.decodeIfPresent(NowPlayingSnapshot.self, forKey: .nowPlaying) ?? NowPlayingSnapshot()
        aiPricing = try c.decodeIfPresent(AIPricingMarketSnapshot.self, forKey: .aiPricing) ?? AIPricingMarketSnapshot()
        deskHUD = try c.decodeIfPresent(DuoDeskHUDConfig.self, forKey: .deskHUD) ?? DuoDeskHUDConfig()
    }
}

// MARK: - Shared Persistence Store (Cross-Process NSFileCoordinator + Atomic Field-Level Runtime Merge)

@MainActor
public final class KIWIStore: ObservableObject {
    nonisolated private static let appGroupResolveLock = NSLock()
    nonisolated(unsafe) private static var didResolveAppGroup: Bool = false
    nonisolated(unsafe) private static var cachedResolvedAppGroupID: String = "group.com.eatsomekiwis.app.widgets"
    nonisolated(unsafe) private static var cachedResolvedContainerURL: URL? = nil

    nonisolated private static let knownAppGroupFallbacks: [String] = [
        "group.com.eatsomekiwis.app.widgets",
        "group.com.eat5kiwis.app.widgets",
        "group.com.eatyourkiwis.app.widgets",
        "group.com.eat3kiwis.app.widgets",
        "group.com.kiwi.app.widgets"
    ]

    nonisolated private static func ensureAppGroupResolvedLocked() {
        guard !didResolveAppGroup else { return }
        didResolveAppGroup = true

        var candidates: [String] = []
        func appendCandidate(_ id: String) {
            let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.contains("$("), !candidates.contains(trimmed) else { return }
            candidates.append(trimmed)
        }

        if let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty {
            let baseID: String
            if bundleID.hasSuffix(".widgets") {
                baseID = String(bundleID.dropLast(".widgets".count))
            } else {
                let parts = bundleID.split(separator: ".")
                if parts.count >= 4 {
                    baseID = parts.dropLast().joined(separator: ".")
                } else {
                    baseID = bundleID
                }
            }
            appendCandidate("group.\(baseID).widgets")
            appendCandidate("group.\(baseID)")
            if bundleID != baseID {
                appendCandidate("group.\(bundleID)")
            }
        }
        if let configured = Bundle.main.object(forInfoDictionaryKey: "KIWIAppGroupID") as? String {
            appendCandidate(configured)
        }
        for known in knownAppGroupFallbacks {
            appendCandidate(known)
        }

        for candidate in candidates {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: candidate) {
                cachedResolvedAppGroupID = candidate
                cachedResolvedContainerURL = url
                return
            }
        }

        cachedResolvedAppGroupID = candidates.first ?? "group.com.eatsomekiwis.app.widgets"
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
    nonisolated private static let syncedShortcutsFileName = "kiwi_synced_shortcuts_v1.json"
    nonisolated private static let snapshotLock = NSLock()
    nonisolated private static let syncedShortcutsLock = NSLock()
    nonisolated private static let ioQueue = DispatchQueue(label: "com.eat5kiwis.store.io", qos: .userInitiated)
    private var reloadDebounceTask: Task<Void, Never>? = nil
    private var hasPendingAllWidgetReload: Bool = false
    private var pendingTargetedWidgetKinds: Set<String> = []
    private var widgetShortcutSyncTask: Task<Void, Never>? = nil
    private var lastAutoWidgetShortcutReloadAt: Date = .distantPast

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
    @Published public var todoCompletionOverrides: [String: Bool]
    @Published public var todoWidgetPage: Int
    @Published public var nowPlaying: NowPlayingSnapshot
    @Published public var aiPricing: AIPricingMarketSnapshot
    @Published public var deskHUD: DuoDeskHUDConfig
    /// Cross-process mirror of iOS 27 `RunSystemShortcutIntent` items configured in Home Screen `KIWILargeFolderWidget`
    /// keyed by `folder.id.uuidString`, synced atomically via `kiwi_synced_shortcuts_v1.json` inside the App Group container.
    @Published public var syncedFolderShortcuts: [String: SyncedFolderShortcutState] = [:]
    @Published public var isSyncingWidgetShortcuts: Bool = false
    @Published public var isPresentingDeskHUD: Bool = false
    @Published public var pendingDeepLinkTab: String? = nil
    @Published public var pendingQuickAction: String? = nil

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
        self.folders = initial.folders.map { folder in
            var copy = folder
            for idx in copy.apps.indices {
                if copy.apps[idx].bundleIdentifier == "com.apple.mobileslideshow" && copy.apps[idx].name == "相册" {
                    copy.apps[idx].name = "照片"
                }
            }
            return copy
        }
        self.workTimer = initial.workTimer
        self.dotBanner = initial.dotBanner
        self.todoCompletionOverrides = initial.todoCompletionOverrides
        self.todoWidgetPage = initial.todoWidgetPage
        self.nowPlaying = initial.nowPlaying
        var upgradedPricing = initial.aiPricing
        let legacyCuratedIDs: Set<String> = [
            "x-openai-codex-reset",
            "x-gemini-agy-quota",
            "x-gemini-mohansolo-reset",
            "x-codex-tibo-reset",
            "x-claude-reset-window",
            "x-cursor-quota-cycle",
            "x-regional-fx-alert",
            "v2-gemini-mohansolo-reset",
            "v2-codex-tibo-reset",
            "v2-claude-reset-window",
            "v2-cursor-quota-cycle",
            "v2-news-reset-digest"
        ]
        let hasV3Curated = upgradedPricing.newsItems.contains(where: { $0.id == "v3-gemini-mohansolo-reset" })
            && upgradedPricing.newsItems.contains(where: { $0.id == "v3-codex-tibo-reset" })
        let hasLegacyJumpCopy = upgradedPricing.newsItems.contains(where: {
            legacyCuratedIDs.contains($0.id) || $0.summary.contains("点按直达") || $0.summary.contains("直达 Gemini") || $0.summary.contains("点按查看原文")
        })
        if !hasV3Curated || hasLegacyJumpCopy {
            let freshCurated = AIPricingMarketSnapshot.defaultCuratedXNews()
            let freshIDs = Set(freshCurated.map(\.id))
            let keptLive = upgradedPricing.newsItems.compactMap { item -> AIMarketNewsItem? in
                guard !legacyCuratedIDs.contains(item.id), !freshIDs.contains(item.id) else { return nil }
                var cleaned = item
                if cleaned.summary.contains("点按查看原文") || cleaned.summary.contains("点按阅读原文") {
                    cleaned.summary = cleaned.summary
                        .replacingOccurrences(of: "，点按查看原文。", with: "。")
                        .replacingOccurrences(of: "，点按阅读原文或前往 X 核对。", with: "。")
                }
                return cleaned
            }
            upgradedPricing.newsItems = Array((keptLive + freshCurated).prefix(12))
        }
        self.aiPricing = upgradedPricing
        self.deskHUD = initial.deskHUD
        #if !KIWI_WIDGET_EXTENSION
        mirrorFastRelayHintsToLocalDefaults()
        Self.registerSyncedShortcutsDarwinObserverIfNeeded()
        reloadSyncedFolderShortcutsAsync()
        #endif

        // Defer one-time legacy Keychain migration and initial snapshot promotion well past first-frame render
        // so cold launch never contends on `securityd` or disk I/O!
        Self.ioQueue.asyncAfter(deadline: .now() + 2.5) {
            KeychainVault.migrateAllLegacySecrets(knownAccountKeys: knownKeys)
            #if !KIWI_WIDGET_EXTENSION
            if let fileURL = Self.sharedSnapshotFileURL {
                if !FileManager.default.fileExists(atPath: fileURL.path) {
                    Self.persistSnapshot(initial)
                }
                // Once the App Group atomic JSON snapshot exists on disk, purge redundant multi-hundred-KB
                // Base64 icon blobs from process-local `UserDefaults.standard` to keep `cfprefsd` tiny on cold launch!
                if FileManager.default.fileExists(atPath: fileURL.path),
                   UserDefaults.standard.object(forKey: Self.snapshotKey) != nil {
                    UserDefaults.standard.removeObject(forKey: Self.snapshotKey)
                }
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

    nonisolated private static var sharedSyncedShortcutsFileURL: URL? {
        sharedContainerURL?.appendingPathComponent(syncedShortcutsFileName, isDirectory: false)
    }

    nonisolated private static var syncedShortcutsDarwinNotificationName: String {
        "\(appGroupID).syncedFolderShortcutsDidChange"
    }

    nonisolated private static func postSyncedShortcutsDarwinNotification() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(rawValue: syncedShortcutsDarwinNotificationName as CFString),
            nil,
            nil,
            true
        )
    }

    #if !KIWI_WIDGET_EXTENSION
    private final class DarwinObserverToken: Sendable {}
    nonisolated private static let darwinObserverToken = DarwinObserverToken()
    nonisolated(unsafe) private static var didRegisterSyncedShortcutsDarwinObserver: Bool = false

    nonisolated private static func registerSyncedShortcutsDarwinObserverIfNeeded() {
        syncedShortcutsLock.lock()
        let shouldRegister = !didRegisterSyncedShortcutsDarwinObserver
        didRegisterSyncedShortcutsDarwinObserver = true
        syncedShortcutsLock.unlock()
        guard shouldRegister else { return }

        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let observer = Unmanaged.passUnretained(darwinObserverToken).toOpaque()
        let callback: CFNotificationCallback = { _, _, _, _, _ in
            Task { @MainActor in
                KIWIStore.shared.handleSyncedShortcutsDarwinNotification()
            }
        }
        CFNotificationCenterAddObserver(
            center,
            observer,
            callback,
            syncedShortcutsDarwinNotificationName as CFString,
            nil,
            .deliverImmediately
        )
    }
    #endif

    nonisolated private static func syncedShortcutsSemanticallyEqual(
        _ lhs: [String: SyncedFolderShortcutState],
        _ rhs: [String: SyncedFolderShortcutState]
    ) -> Bool {
        guard lhs.count == rhs.count else { return false }
        for (key, lVal) in lhs {
            guard let rVal = rhs[key],
                  lVal.folderID == rVal.folderID,
                  lVal.modeRawValue == rVal.modeRawValue,
                  lVal.items == rVal.items else {
                return false
            }
        }
        return true
    }

    /// Reads the latest cross-process map of Home Screen `RunSystemShortcutIntent` items per folder ID.
    nonisolated public static func loadSyncedFolderShortcuts() -> [String: SyncedFolderShortcutState] {
        syncedShortcutsLock.lock()
        defer { syncedShortcutsLock.unlock() }
        guard let url = sharedSyncedShortcutsFileURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: SyncedFolderShortcutState].self, from: data) else {
            return [:]
        }
        return decoded
    }

    /// Atomically updates synced iOS 27 `SystemShortcut` metadata for a specific folder from `KIWIWidgets`.
    /// Skips redundant disk writes when the resolved item list & mode are unchanged, and notifies the host app via Darwin notification.
    nonisolated public static func saveSyncedFolderShortcuts(
        folderID: String,
        modeRawValue: String,
        items: [SyncedSystemShortcutItem],
        notifyEvenIfUnchanged: Bool = false
    ) {
        var didWrite = false
        syncedShortcutsLock.lock()
        if let url = sharedSyncedShortcutsFileURL {
            var map: [String: SyncedFolderShortcutState] = {
                guard let data = try? Data(contentsOf: url),
                      let decoded = try? JSONDecoder().decode([String: SyncedFolderShortcutState].self, from: data) else {
                    return [:]
                }
                return decoded
            }()

            var changed = false
            if items.isEmpty {
                if map.removeValue(forKey: folderID) != nil {
                    changed = true
                }
            } else {
                if let existing = map[folderID],
                   existing.modeRawValue == modeRawValue,
                   existing.items == items {
                    changed = false
                } else {
                    map[folderID] = SyncedFolderShortcutState(
                        folderID: folderID,
                        modeRawValue: modeRawValue,
                        items: items,
                        updatedAt: Date()
                    )
                    changed = true
                }
            }

            if changed, let data = try? JSONEncoder().encode(map),
               (try? data.write(to: url, options: .atomic)) != nil {
                didWrite = true
            }
        }
        syncedShortcutsLock.unlock()

        if didWrite || notifyEvenIfUnchanged {
            postSyncedShortcutsDarwinNotification()
        }
    }

    /// Atomically replaces the full reconciled map of synced `SystemShortcut` states across all installed
    /// `KIWILargeFolderWidget` instances, skipping disk writes when semantic contents are unchanged.
    nonisolated public static func replaceSyncedFolderShortcuts(
        _ newMap: [String: SyncedFolderShortcutState],
        notifyEvenIfUnchanged: Bool = false
    ) {
        var didWrite = false
        syncedShortcutsLock.lock()
        if let url = sharedSyncedShortcutsFileURL {
            let existing: [String: SyncedFolderShortcutState] = {
                guard let data = try? Data(contentsOf: url),
                      let decoded = try? JSONDecoder().decode([String: SyncedFolderShortcutState].self, from: data) else {
                    return [:]
                }
                return decoded
            }()

            let cleaned = newMap.filter { !$0.value.items.isEmpty }
            if !syncedShortcutsSemanticallyEqual(existing, cleaned),
               let data = try? JSONEncoder().encode(cleaned),
               (try? data.write(to: url, options: .atomic)) != nil {
                didWrite = true
            }
        }
        syncedShortcutsLock.unlock()

        if didWrite || notifyEvenIfUnchanged {
            postSyncedShortcutsDarwinNotification()
        }
    }

    #if !KIWI_WIDGET_EXTENSION
    @MainActor
    private func handleSyncedShortcutsDarwinNotification() {
        reloadSyncedFolderShortcutsAsync { [weak self] in
            self?.isSyncingWidgetShortcuts = false
        }
    }
    #endif

    @MainActor
    public func removeSyncedFolderShortcuts(for folderID: String) {
        syncedFolderShortcuts.removeValue(forKey: folderID)
        Self.ioQueue.async {
            Self.saveSyncedFolderShortcuts(folderID: folderID, modeRawValue: "smartHybrid", items: [])
        }
    }

    @MainActor
    public func reloadSyncedFolderShortcutsAsync(completion: (@MainActor () -> Void)? = nil) {
        Self.ioQueue.async { [weak self] in
            let loaded = Self.loadSyncedFolderShortcuts()
            Task { @MainActor [weak self] in
                guard let self else { return }
                if !Self.syncedShortcutsSemanticallyEqual(self.syncedFolderShortcuts, loaded) {
                    self.syncedFolderShortcuts = loaded
                }
                completion?()
            }
        }
    }

    /// Synchronizes Home Screen `KIWILargeFolderWidget` `SystemShortcut` bindings into memory.
    /// - Always performs an immediate non-blocking disk read.
    /// - When `force == true` (manual button) or when a `KIWILargeFolderWidget` is installed (throttled),
    ///   triggers `WidgetCenter.shared.reloadTimelines(ofKind: "KIWILargeFolderWidget")` and listens via both
    ///   Darwin notification and multi-stage fallback reads (0.45s / 1.25s / 2.5s) so slow `chronod` wakeups never miss!
    @MainActor
    public func syncWidgetShortcutsIfInstalled(force: Bool = false) {
        reloadSyncedFolderShortcutsAsync()
        guard Self.isAppGroupContainerAvailable else {
            isSyncingWidgetShortcuts = false
            return
        }

        let now = Date()
        if !force, now.timeIntervalSince(lastAutoWidgetShortcutReloadAt) < 4.0 {
            return
        }

        widgetShortcutSyncTask?.cancel()
        if force {
            isSyncingWidgetShortcuts = true
        }

        widgetShortcutSyncTask = Task { @MainActor [weak self] in
            guard let self else { return }
            #if canImport(WidgetKit)
            if !force {
                let active = await KIWIInstalledWidgetsCache.activeKinds(
                    among: KIWIInstalledWidgetsCache.folderKinds,
                    forceRefresh: false
                )
                guard !Task.isCancelled else { return }
                if active.isEmpty {
                    return
                }
            }
            self.lastAutoWidgetShortcutReloadAt = Date()
            WidgetCenter.shared.reloadTimelines(ofKind: "KIWILargeFolderWidget")
            #endif

            let delaysNanoseconds: [UInt64] = [450_000_000, 800_000_000, 1_250_000_000]
            for delay in delaysNanoseconds {
                try? await Task.sleep(nanoseconds: delay)
                guard !Task.isCancelled else { return }
                self.reloadSyncedFolderShortcutsAsync()
            }
            if !Task.isCancelled {
                self.isSyncingWidgetShortcuts = false
            }
        }
    }

    @MainActor
    public func requestWidgetShortcutSync() {
        syncWidgetShortcutsIfInstalled(force: true)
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
            dotBanner: dotBanner,
            todoCompletionOverrides: todoCompletionOverrides,
            todoWidgetPage: todoWidgetPage,
            nowPlaying: nowPlaying,
            aiPricing: aiPricing,
            deskHUD: deskHUD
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
        // Absorb any cross-process widget check-offs (from ToggleTodoItemIntent / PageTodoWidgetIntent)
        for (id, val) in merged.todoCompletionOverrides {
            inMemory.todoCompletionOverrides[id] = val
        }
        inMemory.todoWidgetPage = merged.todoWidgetPage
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
        self.todoCompletionOverrides = inMemory.todoCompletionOverrides
        self.todoWidgetPage = inMemory.todoWidgetPage
        self.workTimer = merged.workTimer
        self.nowPlaying = merged.nowPlaying
        if merged.aiPricing.lastSyncedAt > self.aiPricing.lastSyncedAt {
            self.aiPricing.marketQuotes = merged.aiPricing.marketQuotes
            self.aiPricing.usdToCnyRate = merged.aiPricing.usdToCnyRate
            if !merged.aiPricing.fxRatesFromUSD.isEmpty {
                self.aiPricing.fxRatesFromUSD = merged.aiPricing.fxRatesFromUSD
            }
            if !merged.aiPricing.historicalFxRatesFromUSD.isEmpty {
                self.aiPricing.historicalFxRatesFromUSD = merged.aiPricing.historicalFxRatesFromUSD
            }
            if !merged.aiPricing.newsItems.isEmpty {
                self.aiPricing.newsItems = merged.aiPricing.newsItems
            }
            self.aiPricing.fxSourceDate = merged.aiPricing.fxSourceDate
            self.aiPricing.lastSyncedAt = merged.aiPricing.lastSyncedAt
            self.aiPricing.lastSyncError = merged.aiPricing.lastSyncError
        }
    }

    private static func telemetryDisplayChanged(_ old: TelemetrySnapshot, _ new: TelemetrySnapshot) -> Bool {
        Int((old.cpuUsage * 100).rounded()) != Int((new.cpuUsage * 100).rounded())
            || Int((old.memoryUsage * 100).rounded()) != Int((new.memoryUsage * 100).rounded())
            || Int((old.batteryLevel * 100).rounded()) != Int((new.batteryLevel * 100).rounded())
            || old.isCharging != new.isCharging
            || old.thermalLabel != new.thermalLabel
            || Int((old.storageUsage * 100).rounded()) != Int((new.storageUsage * 100).rounded())
    }

    private static func quotaDisplayChanged(_ old: [AIQuotaAccount], _ new: [AIQuotaAccount]) -> Bool {
        guard old.count == new.count else { return true }
        for (a, b) in zip(old, new) {
            if a.id != b.id
                || a.platform != b.platform
                || a.planLabel != b.planLabel
                || a.accountAlias != b.accountAlias
                || a.isEnabled != b.isEnabled
                || a.syncState != b.syncState
                || a.secondaryLabel != b.secondaryLabel
                || a.hasFiveHourData != b.hasFiveHourData
                || a.hasWeeklyData != b.hasWeeklyData
                || a.hasFiveHourReset != b.hasFiveHourReset
                || a.hasWeeklyReset != b.hasWeeklyReset
                || a.metricKind != b.metricKind
                || a.valueDisplayMode != b.valueDisplayMode
                || a.currencySymbol != b.currencySymbol
                || a.unit != b.unit
                || abs(a.usedValue - b.usedValue) > 0.001
                || abs(a.totalLimit - b.totalLimit) > 0.001
                || abs(a.weeklyUsedValue - b.weeklyUsedValue) > 0.001
                || abs(a.weeklyTotalLimit - b.weeklyTotalLimit) > 0.001
                || abs(a.resetDate.timeIntervalSince(b.resetDate)) > 30
                || abs(a.weeklyResetDate.timeIntervalSince(b.weeklyResetDate)) > 30 {
                return true
            }
        }
        return false
    }

    private static func weatherDisplayChanged(_ old: WeatherSnapshot, _ new: WeatherSnapshot) -> Bool {
        old.cityName != new.cityName
            || old.temperature != new.temperature
            || old.highTemp != new.highTemp
            || old.lowTemp != new.lowTemp
            || old.feelsLike != new.feelsLike
            || old.humidity != new.humidity
            || old.uvIndex != new.uvIndex
            || old.aqi != new.aqi
            || old.precipitationProbability != new.precipitationProbability
            || old.condition != new.condition
            || old.hasValidReading != new.hasValidReading
            || old.hourly != new.hourly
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
        let prevTelemetry = self.telemetry
        let prevQuotas = self.quotaAccounts
        let prevWeather = self.weather
        let prevEvents = self.calendarEvents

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
        self.todoCompletionOverrides = inMemory.todoCompletionOverrides

        Self.ioQueue.async {
            _ = Self.mergeAndPersistRuntimeData(
                telemetry: telemetry,
                refreshedQuotas: refreshedQuotas,
                requestedBridgeURL: requestedBridgeURL,
                weather: weather,
                weatherRequestedCity: weatherRequestedCity,
                calendarEvents: calendarEvents
            )
        }

        #if canImport(WidgetKit)
        var changedKinds: [String] = []
        if telemetry != nil && Self.telemetryDisplayChanged(prevTelemetry, inMemory.telemetry) {
            changedKinds.append(contentsOf: KIWIInstalledWidgetsCache.telemetryKinds)
        }
        if refreshedQuotas != nil && Self.quotaDisplayChanged(prevQuotas, inMemory.quotaAccounts) {
            changedKinds.append(contentsOf: KIWIInstalledWidgetsCache.quotaKinds)
        }
        if weather != nil && Self.weatherDisplayChanged(prevWeather, inMemory.weather) {
            changedKinds.append("KIWIWeatherWidget")
        }
        if calendarEvents != nil && prevEvents != inMemory.calendarEvents {
            changedKinds.append(contentsOf: KIWIInstalledWidgetsCache.calendarKinds)
        }
        if !changedKinds.isEmpty {
            scheduleDebouncedWidgetReload(kinds: changedKinds)
        }
        #endif
    }

    public func applyGlobalStyle(_ style: KIWIVisualStyle) {
        theme.style = style
        // Switching the global visual style always applies cleanly to all folders (both in-app Home preview
        // and Home Screen KIWILargeFolderWidget); users can still override a single folder afterward in FolderBuilderView.
        for idx in folders.indices {
            folders[idx].styleSettings.useIndependentStyle = false
            folders[idx].styleSettings.customStyle = style
        }
        saveAndReloadWidgets()
        #if canImport(WidgetKit) && !KIWI_WIDGET_EXTENSION
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWILargeFolderWidget")
        #endif
    }

    #if !KIWI_WIDGET_EXTENSION
    /// Mirrors 2 tiny host-only flags to process-local `UserDefaults.standard` (NEVER App Group `suiteName`)
    /// so cold widget launch relays can check them in <0.01ms without constructing `KIWIStore.shared`.
    private func mirrorFastRelayHintsToLocalDefaults() {
        UserDefaults.standard.set(theme.useDeviceWallpaper, forKey: "kiwi.fast.useDeviceWallpaper")
        UserDefaults.standard.set(theme.clockShortcutName, forKey: "kiwi.fast.clockShortcutName")
    }
    #endif

    public func saveAndReloadWidgets() {
        let snap = currentSnapshot()
        #if KIWI_WIDGET_EXTENSION
        Self.persistSnapshot(snap)
        WidgetCenter.shared.reloadAllTimelines()
        #else
        mirrorFastRelayHintsToLocalDefaults()
        Self.ioQueue.async {
            Self.persistSnapshot(snap)
        }
        scheduleDebouncedWidgetReload()
        #endif
    }

    public func saveHostPreferencesAsync() {
        let snap = currentSnapshot()
        #if !KIWI_WIDGET_EXTENSION
        mirrorFastRelayHintsToLocalDefaults()
        #endif
        Self.ioQueue.async {
            Self.persistSnapshot(snap)
        }
    }

    private func scheduleDebouncedWidgetReload(kinds: [String]? = nil) {
        if let kinds {
            pendingTargetedWidgetKinds.formUnion(kinds)
        } else {
            hasPendingAllWidgetReload = true
        }
        reloadDebounceTask?.cancel()
        reloadDebounceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled else { return }
            await performPendingWidgetReloads()
        }
    }

    /// Flushes any debounced widget reload immediately when the app enters `.background`,
    /// while avoiding unnecessary `reloadAllTimelines()` calls when nothing changed.
    public func flushPendingWidgetReloadsIfNeeded() {
        guard hasPendingAllWidgetReload || !pendingTargetedWidgetKinds.isEmpty else { return }
        reloadDebounceTask?.cancel()
        reloadDebounceTask = nil
        let shouldReloadAll = hasPendingAllWidgetReload
        let targetedKinds = Array(pendingTargetedWidgetKinds)
        hasPendingAllWidgetReload = false
        pendingTargetedWidgetKinds.removeAll()

        #if canImport(WidgetKit)
        // Dispatch after queued disk writes on `ioQueue` so WidgetKit always reads the latest JSON.
        Self.ioQueue.async {
            if shouldReloadAll {
                WidgetCenter.shared.reloadAllTimelines()
            } else if !targetedKinds.isEmpty {
                Task {
                    let active = await KIWIInstalledWidgetsCache.activeKinds(among: targetedKinds)
                    for kind in active {
                        WidgetCenter.shared.reloadTimelines(ofKind: kind)
                    }
                }
            }
        }
        #endif
    }

    private func performPendingWidgetReloads() async {
        let shouldReloadAll = hasPendingAllWidgetReload
        let targetedKinds = Array(pendingTargetedWidgetKinds)
        hasPendingAllWidgetReload = false
        pendingTargetedWidgetKinds.removeAll()

        #if canImport(WidgetKit)
        // Ensure any queued `Self.persistSnapshot(snap)` on serial `ioQueue` has flushed before WidgetKit reads disk!
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            Self.ioQueue.async {
                cont.resume()
            }
        }
        if shouldReloadAll {
            WidgetCenter.shared.reloadAllTimelines()
        } else if !targetedKinds.isEmpty {
            let active = await KIWIInstalledWidgetsCache.activeKinds(among: targetedKinds)
            for kind in active {
                WidgetCenter.shared.reloadTimelines(ofKind: kind)
            }
        }
        #endif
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
        if let coordinatedURL,
           (try? data.write(to: coordinatedURL, options: .atomic)) != nil {
            return
        }
        // Fallback only when App Group container is unavailable (e.g. unsigned simulator preview).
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
            // Preserve user-created manual to-do items (`isManualTodo == true`) AND protect local check-off
            // state (`todoCompletionOverrides`) so stale/in-flight EventKit fetches NEVER revert a completed task!
            let existingByID = Dictionary(target.calendarEvents.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let manualTodos = target.calendarEvents.filter(\.isManualTodo)
            var seenIDs = Set(manualTodos.map(\.id))

            var mergedSynced: [CalendarEventSummary] = []
            for var item in calendarEvents where !item.isManualTodo {
                guard seenIDs.insert(item.id).inserted else { continue }
                if let overrideCompleted = target.todoCompletionOverrides[item.id] {
                    item.isCompleted = overrideCompleted
                } else if let prev = existingByID[item.id], prev.isCompleted {
                    item.isCompleted = true
                }
                mergedSynced.append(item)
            }

            // Keep recently completed system reminders visible (marked done) until user clears or unchecks them
            for prev in target.calendarEvents where !prev.isManualTodo && prev.isCompleted && !seenIDs.contains(prev.id) {
                if target.todoCompletionOverrides[prev.id] == true {
                    seenIDs.insert(prev.id)
                    mergedSynced.append(prev)
                }
            }

            target.calendarEvents = manualTodos + mergedSynced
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

    @discardableResult
    nonisolated public static func updateNowPlaying(
        _ mutate: (inout NowPlayingSnapshot) -> Void
    ) -> KIWIDashboardSnapshot {
        withCrossProcessSnapshotLock(forWriting: true) { coordinatedURL in
            var latest = loadSnapshotLocked(coordinatedURL: coordinatedURL)
            mutate(&latest.nowPlaying)
            persistSnapshotLocked(latest, coordinatedURL: coordinatedURL)
            return latest
        }
    }

    @discardableResult
    nonisolated public static func mergeAIPricingRuntime(
        quotes: [AITokenMarketQuote]?,
        popularQuotes: [AITokenMarketQuote]? = nil,
        usdToCnyRate: Double?,
        fxRatesFromUSD: [String: Double]? = nil,
        historicalFxRatesFromUSD: [String: Double]? = nil,
        newsItems: [AIMarketNewsItem]? = nil,
        fxSourceDate: String?,
        errorMessage: String = ""
    ) -> KIWIDashboardSnapshot {
        withCrossProcessSnapshotLock(forWriting: true) { coordinatedURL in
            var latest = loadSnapshotLocked(coordinatedURL: coordinatedURL)
            if let quotes, !quotes.isEmpty {
                latest.aiPricing.marketQuotes = quotes
            }
            if let popularQuotes, !popularQuotes.isEmpty {
                latest.aiPricing.popularMarketQuotes = popularQuotes
            }
            if let usdToCnyRate, usdToCnyRate > 1.0 {
                latest.aiPricing.usdToCnyRate = usdToCnyRate
            }
            if let fxRatesFromUSD, !fxRatesFromUSD.isEmpty {
                latest.aiPricing.fxRatesFromUSD = fxRatesFromUSD
                if let cny = fxRatesFromUSD["CNY"], cny > 1.0 {
                    latest.aiPricing.usdToCnyRate = cny
                }
            }
            if let historicalFxRatesFromUSD, !historicalFxRatesFromUSD.isEmpty {
                latest.aiPricing.historicalFxRatesFromUSD = historicalFxRatesFromUSD
            }
            if let newsItems, !newsItems.isEmpty {
                latest.aiPricing.newsItems = newsItems.filter { !$0.isLegacyResetRuleItem && $0.category != .resetRule }
                latest.aiPricing.recordResetHistoryFromNews(latest.aiPricing.newsItems)
            }
            if let fxSourceDate, !fxSourceDate.isEmpty {
                latest.aiPricing.fxSourceDate = fxSourceDate
            }
            latest.aiPricing.migrateCatalogAndNewsIfNeeded()
            latest.aiPricing.lastSyncedAt = Date()
            latest.aiPricing.lastSyncError = errorMessage
            persistSnapshotLocked(latest, coordinatedURL: coordinatedURL)
            return latest
        }
    }

    @discardableResult
    nonisolated public static func toggleTodoItem(id: String) -> KIWIDashboardSnapshot {
        withCrossProcessSnapshotLock(forWriting: true) { coordinatedURL in
            var latest = loadSnapshotLocked(coordinatedURL: coordinatedURL)
            if let idx = latest.calendarEvents.firstIndex(where: { $0.id == id }) {
                latest.calendarEvents[idx].isCompleted.toggle()
                latest.todoCompletionOverrides[id] = latest.calendarEvents[idx].isCompleted
            }
            persistSnapshotLocked(latest, coordinatedURL: coordinatedURL)
            return latest
        }
    }

    @discardableResult
    nonisolated public static func pageTodoWidget(delta: Int, totalPages: Int) -> KIWIDashboardSnapshot {
        withCrossProcessSnapshotLock(forWriting: true) { coordinatedURL in
            var latest = loadSnapshotLocked(coordinatedURL: coordinatedURL)
            let safeTotal = max(1, totalPages)
            let next = (latest.todoWidgetPage + delta % safeTotal + safeTotal) % safeTotal
            latest.todoWidgetPage = next
            persistSnapshotLocked(latest, coordinatedURL: coordinatedURL)
            return latest
        }
    }

    @discardableResult
    nonisolated public static func clearCompletedTodos() -> KIWIDashboardSnapshot {
        withCrossProcessSnapshotLock(forWriting: true) { coordinatedURL in
            var latest = loadSnapshotLocked(coordinatedURL: coordinatedURL)
            let removedIDs = Set(latest.calendarEvents.filter(\.isCompleted).map(\.id))
            latest.calendarEvents.removeAll { $0.isCompleted }
            for rid in removedIDs {
                latest.todoCompletionOverrides.removeValue(forKey: rid)
            }
            latest.todoWidgetPage = 0
            persistSnapshotLocked(latest, coordinatedURL: coordinatedURL)
            return latest
        }
    }

    @MainActor
    public func addManualTodo(title: String, tag: String = "待办") {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        let cleanTag = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        let accentHex = theme.accent.hexString
        let tempID = UUID().uuidString
        let optimistic = CalendarEventSummary(
            id: tempID,
            title: cleanTitle,
            timeText: cleanTag.isEmpty ? "待办" : cleanTag,
            colorHex: accentHex,
            isAllDay: false,
            isReminder: true,
            isManualTodo: true,
            isCompleted: false
        )
        calendarEvents.insert(optimistic, at: 0)
        todoWidgetPage = 0
        saveAndReloadWidgets()

        // Immediately sync the newly created task into Apple's System Reminders (EventKit)!
        Task { @MainActor [weak self] in
            guard var synced = await CalendarService.createSystemReminder(
                title: cleanTitle,
                tag: cleanTag.isEmpty ? "待办" : cleanTag,
                colorHex: accentHex
            ), let self else { return }
            if let idx = self.calendarEvents.firstIndex(where: { $0.id == tempID }) {
                // Preserve user check-off if the user tapped complete while EventKit save was still in-flight!
                let wasCompleted = self.calendarEvents[idx].isCompleted || (self.todoCompletionOverrides[tempID] == true)
                synced.isCompleted = wasCompleted
                self.calendarEvents[idx] = synced
                self.todoCompletionOverrides.removeValue(forKey: tempID)
                if wasCompleted {
                    self.todoCompletionOverrides[synced.id] = true
                    Task {
                        _ = await CalendarService.setSystemReminderCompletion(itemID: synced.id, isCompleted: true)
                    }
                }
                self.saveAndReloadWidgets()
            }
        }
    }

    @MainActor
    public func toggleTodoCompletion(id: String) {
        guard let idx = calendarEvents.firstIndex(where: { $0.id == id }) else { return }
        calendarEvents[idx].isCompleted.toggle()
        let newCompleted = calendarEvents[idx].isCompleted
        todoCompletionOverrides[id] = newCompleted
        saveAndReloadWidgets()

        if id.hasPrefix("rem-") {
            Task {
                _ = await CalendarService.setSystemReminderCompletion(itemID: id, isCompleted: newCompleted)
            }
        }
    }

    @MainActor
    public func removeTodoItem(id: String) {
        calendarEvents.removeAll { $0.id == id }
        todoCompletionOverrides.removeValue(forKey: id)
        saveAndReloadWidgets()
        if id.hasPrefix("rem-") {
            Task {
                _ = await CalendarService.deleteSystemReminder(itemID: id)
            }
        }
    }

    @MainActor
    public func removeCompletedManualTodos() {
        let removedIDs = Set(calendarEvents.filter(\.isCompleted).map(\.id))
        calendarEvents.removeAll { $0.isCompleted }
        for rid in removedIDs {
            todoCompletionOverrides.removeValue(forKey: rid)
        }
        todoWidgetPage = 0
        saveAndReloadWidgets()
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

        if host == "sync-wallpaper" {
            NotificationCenter.default.post(name: Notification.Name("kiwiSyncWallpaperFromPasteboard"), object: nil)
            return
        }

        if host == "update-nowplaying" {
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let items = comps.queryItems {
                let dict = Dictionary(items.compactMap { item -> (String, String)? in
                    guard let val = item.value else { return nil }
                    return (item.name.lowercased(), val)
                }, uniquingKeysWith: { _, last in last })
                if let rawPlat = dict["platform"],
                   let matched = ThirdPartyMusicPlatform.allCases.first(where: {
                       $0.rawValue.caseInsensitiveCompare(rawPlat) == .orderedSame || $0.displayName == rawPlat
                   }) {
                    nowPlaying.preferredPlatform = matched
                }
                if let title = dict["title"]?.trimmingCharacters(in: .whitespacesAndNewlines) {
                    nowPlaying.trackTitle = title
                }
                if let artist = dict["artist"]?.trimmingCharacters(in: .whitespacesAndNewlines) {
                    nowPlaying.artistName = artist
                }
                if let album = dict["album"]?.trimmingCharacters(in: .whitespacesAndNewlines) {
                    nowPlaying.albumTitle = album
                }
                if let playingStr = dict["playing"]?.lowercased() {
                    let isPlay = (playingStr == "1" || playingStr == "true" || playingStr == "yes")
                    nowPlaying.isOtherAppAudioPlaying = isPlay
                    nowPlaying.isSystemPlaying = isPlay
                } else if !nowPlaying.trackTitle.isEmpty {
                    nowPlaying.isOtherAppAudioPlaying = true
                }
                nowPlaying.sourceMode = .systemMusic
                nowPlaying.sampledAt = Date()
                saveAndReloadWidgets()
            }
            return
        }

        if host == "open" {
            if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                if let actionVal = comps.queryItems?.first(where: { $0.name == "action" })?.value,
                   !actionVal.isEmpty {
                    if actionVal == "deskHUD" {
                        if let modeRaw = comps.queryItems?.first(where: { $0.name == "posture" })?.value,
                           let parsed = DuoDeskHUDPosture(rawValue: modeRaw) {
                            deskHUD.posture = parsed
                        }
                        isPresentingDeskHUD = true
                        return
                    }
                    pendingQuickAction = actionVal
                }
                if let tabVal = comps.queryItems?.first(where: { $0.name == "tab" })?.value,
                   !tabVal.isEmpty {
                    pendingDeepLinkTab = tabVal
                } else {
                    pendingDeepLinkTab = "gallery"
                }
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
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000101") ?? UUID(),
                title: "本机常用应用",
                subtitle: "LOCAL APPS",
                iconName: "square.grid.3x3.fill",
                gridLayout: .grid3x3,
                showAppLabels: true,
                apps: Array(presetAppLibrary.prefix(9))
            ),
            LauncherFolder(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000102") ?? UUID(),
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

    // MARK: - 68 Local iOS App Presets (50 Top Third-Party Schemes in Info.plist + 17 Built-In System Apps!)

    nonisolated public static let presetAppLibrary: [LauncherAppItem] = [
        // 社交生活与支付高频 (Info.plist 实机秒检)
        LauncherAppItem(name: "微信", urlScheme: "weixin://", bundleIdentifier: "com.tencent.xin", symbolName: "message.fill", tintHex: "#22C55E", category: "社交生活"),
        LauncherAppItem(name: "支付宝", urlScheme: "alipay://", bundleIdentifier: "com.alipay.iphoneclient", symbolName: "creditcard.fill", tintHex: "#3B82F6", category: "社交生活"),
        LauncherAppItem(name: "扫一扫", urlScheme: "alipayqr://platformapi/startapp?saId=10000007", bundleIdentifier: "com.alipay.iphoneclient", symbolName: "qrcode.viewfinder", tintHex: "#38BDF8", category: "社交生活"),
        LauncherAppItem(name: "小红书", urlScheme: "xhsdiscover://", bundleIdentifier: "com.xingin.discover", symbolName: "book.closed.fill", tintHex: "#F43F5E", category: "社交生活"),
        LauncherAppItem(name: "抖音", urlScheme: "snssdk1128://", bundleIdentifier: "com.ss.iphone.ugc.Aweme", symbolName: "music.quarternote.3", tintHex: "#F43F5E", category: "影音娱乐"),
        LauncherAppItem(name: "哔哩哔哩", urlScheme: "bilibili://", bundleIdentifier: "tv.danmaku.bilianime", symbolName: "play.tv.fill", tintHex: "#EC4899", category: "影音娱乐"),
        LauncherAppItem(name: "美团", urlScheme: "imeituan://", bundleIdentifier: "com.meituan.imeituan", symbolName: "bag.fill", tintHex: "#FACC15", category: "社交生活"),
        LauncherAppItem(name: "饿了么", urlScheme: "eleme://", bundleIdentifier: "me.ele.ios.eleme", symbolName: "takeoutbag.and.cup.and.straw.fill", tintHex: "#38BDF8", category: "社交生活"),
        LauncherAppItem(name: "大众点评", urlScheme: "dianping://", bundleIdentifier: "com.dianping.dpscope", symbolName: "star.bubble.fill", tintHex: "#FB923C", category: "社交生活"),
        LauncherAppItem(name: "淘宝", urlScheme: "taobao://", bundleIdentifier: "com.taobao.taobao4iphone", symbolName: "cart.fill", tintHex: "#FB923C", category: "社交生活"),
        LauncherAppItem(name: "闲鱼", urlScheme: "fleamarket://", bundleIdentifier: "com.taobao.fleamarket", symbolName: "fish.fill", tintHex: "#FACC15", category: "社交生活"),
        LauncherAppItem(name: "京东", urlScheme: "openapp.jdmobile://", bundleIdentifier: "com.360buy.jdmobile", symbolName: "shippingbox.fill", tintHex: "#EF4444", category: "社交生活"),
        LauncherAppItem(name: "拼多多", urlScheme: "pinduoduo://", bundleIdentifier: "com.xunmeng.pinduoduo", symbolName: "tag.fill", tintHex: "#F87171", category: "社交生活"),
        LauncherAppItem(name: "招商银行", urlScheme: "cmbmobilebank://", bundleIdentifier: "com.cmbchina.MPBBank", symbolName: "banknote.fill", tintHex: "#EF4444", category: "金融工具"),
        LauncherAppItem(name: "云闪付", urlScheme: "upwallet://", bundleIdentifier: "com.unionpay.chsp", symbolName: "wave.3.right.circle.fill", tintHex: "#EF4444", category: "金融工具"),
        LauncherAppItem(name: "米家", urlScheme: "mihome://", bundleIdentifier: "com.xiaomi.mihome", symbolName: "homekit", tintHex: "#34D399", category: "智能生活"),
        LauncherAppItem(name: "QQ", urlScheme: "mqq://", bundleIdentifier: "com.tencent.mqq", symbolName: "bubble.right.fill", tintHex: "#38BDF8", category: "社交生活"),
        LauncherAppItem(name: "微博", urlScheme: "sinaweibo://", bundleIdentifier: "com.sina.weibo", symbolName: "flame.fill", tintHex: "#F97316", category: "社交生活"),
        LauncherAppItem(name: "知乎", urlScheme: "zhihu://", bundleIdentifier: "com.zhihu.ios", symbolName: "questionmark.bubble.fill", tintHex: "#3B82F6", category: "社交生活"),
        LauncherAppItem(name: "Telegram", urlScheme: "tg://", bundleIdentifier: "ph.telegra.Telegraph", symbolName: "paperplane.fill", tintHex: "#38BDF8", category: "社交生活"),
        LauncherAppItem(name: "X", urlScheme: "twitter://", bundleIdentifier: "com.atebits.Tweetie2", symbolName: "at", tintHex: "#E2E8F0", category: "社交生活"),

        // AI 与开发
        LauncherAppItem(name: "ChatGPT", urlScheme: "chatgpt://", bundleIdentifier: "com.openai.chat", symbolName: "bubble.left.and.text.bubble.right.fill", tintHex: "#10B981", category: "AI与开发"),
        LauncherAppItem(name: "Claude", urlScheme: "claude://", bundleIdentifier: "com.anthropic.claude", symbolName: "sparkles", tintHex: "#F97316", category: "AI与开发"),
        LauncherAppItem(name: "DeepSeek", urlScheme: "deepseek://", bundleIdentifier: "com.deepseek.chat", symbolName: "waveform.path.ecg", tintHex: "#3B82F6", category: "AI与开发"),
        LauncherAppItem(name: "豆包", urlScheme: "doubao://", bundleIdentifier: "com.larus.nova", symbolName: "sparkles.rectangle.stack.fill", tintHex: "#38BDF8", category: "AI与开发"),
        LauncherAppItem(name: "Kimi", urlScheme: "kimi://", bundleIdentifier: "com.moonshot.kimichat", symbolName: "moon.stars.fill", tintHex: "#818CF8", category: "AI与开发"),
        LauncherAppItem(name: "GitHub", urlScheme: "github://", bundleIdentifier: "com.github.stormbreaker", symbolName: "chevron.left.forwardslash.chevron.right", tintHex: "#F8FAFC", category: "AI与开发"),
        LauncherAppItem(name: "Termius", urlScheme: "termius://", bundleIdentifier: "com.termius.ios", symbolName: "terminal.fill", tintHex: "#A3E635", category: "AI与开发"),
        LauncherAppItem(name: "Chrome", urlScheme: "googlechrome://", bundleIdentifier: "com.google.chrome.ios", symbolName: "globe", tintHex: "#60A5FA", category: "AI与开发"),

        // 效率办公
        LauncherAppItem(name: "飞书", urlScheme: "feishu://", bundleIdentifier: "com.bytedance.ee.lark", symbolName: "paperplane.circle.fill", tintHex: "#38BDF8", category: "效率办公"),
        LauncherAppItem(name: "钉钉", urlScheme: "dingtalk://", bundleIdentifier: "com.laiwang.DingTalk", symbolName: "bolt.horizontal.circle.fill", tintHex: "#2563EB", category: "效率办公"),
        LauncherAppItem(name: "企业微信", urlScheme: "wxwork://", bundleIdentifier: "com.tencent.ww", symbolName: "building.2.fill", tintHex: "#3B82F6", category: "效率办公"),
        LauncherAppItem(name: "腾讯会议", urlScheme: "wemeet://", bundleIdentifier: "com.tencent.meeting", symbolName: "video.fill", tintHex: "#3B82F6", category: "效率办公"),
        LauncherAppItem(name: "Notion", urlScheme: "notion://", bundleIdentifier: "notion.id", symbolName: "doc.text.fill", tintHex: "#E2E8F0", category: "效率办公"),
        LauncherAppItem(name: "滴答清单", urlScheme: "ticktick://", bundleIdentifier: "com.TickTick.task", symbolName: "checkmark.circle.fill", tintHex: "#60A5FA", category: "效率办公"),
        LauncherAppItem(name: "WPS Office", urlScheme: "KingsoftOfficeApp://", bundleIdentifier: "com.kingsoft.www.office.wpsoffice", symbolName: "doc.richtext.fill", tintHex: "#FB7185", category: "效率办公"),
        LauncherAppItem(name: "QQ邮箱", urlScheme: "qqmail://", bundleIdentifier: "com.tencent.qqmail", symbolName: "envelope.badge.fill", tintHex: "#38BDF8", category: "效率办公"),
        LauncherAppItem(name: "百度网盘", urlScheme: "baiduyun://", bundleIdentifier: "com.baidu.netdisk", symbolName: "externaldrive.fill.badge.icloud", tintHex: "#3B82F6", category: "效率办公"),
        LauncherAppItem(name: "夸克", urlScheme: "quark://", bundleIdentifier: "com.ucweb.iphone.lowversion", symbolName: "safari.fill", tintHex: "#818CF8", category: "效率办公"),

        // 出行导航
        LauncherAppItem(name: "高德地图", urlScheme: "iosamap://", bundleIdentifier: "com.autonavi.amap", symbolName: "location.north.line.fill", tintHex: "#38BDF8", category: "出行导航"),
        LauncherAppItem(name: "百度地图", urlScheme: "baidumap://", bundleIdentifier: "com.baidu.map", symbolName: "map.fill", tintHex: "#60A5FA", category: "出行导航"),
        LauncherAppItem(name: "滴滴出行", urlScheme: "diditaxi://", bundleIdentifier: "com.xiaojukeji.didi", symbolName: "car.fill", tintHex: "#FB923C", category: "出行导航"),
        LauncherAppItem(name: "铁路12306", urlScheme: "cn12306://", bundleIdentifier: "cn.12306.rails12306", symbolName: "tram.fill", tintHex: "#3B82F6", category: "出行导航"),
        LauncherAppItem(name: "携程旅行", urlScheme: "ctrip://", bundleIdentifier: "ctrip.com", symbolName: "airplane", tintHex: "#38BDF8", category: "出行导航"),

        // 影音与创作
        LauncherAppItem(name: "网易云音乐", urlScheme: "orpheus://", bundleIdentifier: "com.netease.cloudmusic", symbolName: "headphones", tintHex: "#EF4444", category: "影音娱乐"),
        LauncherAppItem(name: "QQ音乐", urlScheme: "qqmusic://", bundleIdentifier: "com.tencent.QQMusic", symbolName: "music.note.list", tintHex: "#22C55E", category: "影音娱乐"),
        LauncherAppItem(name: "酷狗音乐", urlScheme: "kugouURL://", bundleIdentifier: "com.kugou.kugou1002", symbolName: "music.mic", tintHex: "#38BDF8", category: "影音娱乐"),
        LauncherAppItem(name: "汽水音乐", urlScheme: "luna://", bundleIdentifier: "com.luna.music", symbolName: "music.note", tintHex: "#34D399", category: "影音娱乐"),
        LauncherAppItem(name: "小宇宙", urlScheme: "cosmos://", bundleIdentifier: "app.podcast.cosmos", symbolName: "dot.radiowaves.left.and.right", tintHex: "#818CF8", category: "影音娱乐"),
        LauncherAppItem(name: "喜马拉雅", urlScheme: "iting://", bundleIdentifier: "com.gemd.iting", symbolName: "waveform", tintHex: "#F97316", category: "影音娱乐"),
        LauncherAppItem(name: "芒果 TV", urlScheme: "imgotv://", bundleIdentifier: "com.hunantv.imgotv", symbolName: "play.tv.fill", tintHex: "#FB923C", category: "影音娱乐"),
        LauncherAppItem(name: "腾讯视频", urlScheme: "txvideo://", bundleIdentifier: "com.tencent.live4iphone", symbolName: "play.rectangle.fill", tintHex: "#38BDF8", category: "影音娱乐"),
        LauncherAppItem(name: "爱奇艺", urlScheme: "qiyi-iphone://", bundleIdentifier: "com.qiyi.iphone", symbolName: "play.circle.fill", tintHex: "#22C55E", category: "影音娱乐"),
        LauncherAppItem(name: "优酷", urlScheme: "youku://", bundleIdentifier: "com.youku.YouKu", symbolName: "play.fill", tintHex: "#3B82F6", category: "影音娱乐"),
        LauncherAppItem(name: "快手", urlScheme: "kwai://", bundleIdentifier: "com.jiangjia.gif", symbolName: "video.fill", tintHex: "#FB923C", category: "影音娱乐"),
        LauncherAppItem(name: "Netflix", urlScheme: "nflx://", bundleIdentifier: "com.netflix.Netflix", symbolName: "film.fill", tintHex: "#EF4444", category: "影音娱乐"),
        LauncherAppItem(name: "Instagram", urlScheme: "instagram://", bundleIdentifier: "com.burbn.instagram", symbolName: "camera.aperture", tintHex: "#EC4899", category: "社交生活"),
        LauncherAppItem(name: "TikTok", urlScheme: "snssdk1233://", bundleIdentifier: "com.zhiliaoapp.musically", symbolName: "music.quarternote.3", tintHex: "#F43F5E", category: "影音娱乐"),
        LauncherAppItem(name: "Moonlight", urlScheme: "moonlight://", bundleIdentifier: "com.limelight.Moonlight", symbolName: "gamecontroller.fill", tintHex: "#60A5FA", category: "影音娱乐"),
        LauncherAppItem(name: "Movo 视频", urlScheme: "movo://", bundleIdentifier: "com.movo.video", symbolName: "play.square.fill", tintHex: "#38BDF8", category: "影音娱乐"),
        LauncherAppItem(name: "剪映", urlScheme: "lv://", bundleIdentifier: "com.lemon.lv", symbolName: "scissors", tintHex: "#E2E8F0", category: "影音娱乐"),
        LauncherAppItem(name: "Spotify", urlScheme: "spotify://", bundleIdentifier: "com.spotify.client", symbolName: "waveform.circle.fill", tintHex: "#22C55E", category: "影音娱乐"),
        LauncherAppItem(name: "YouTube", urlScheme: "youtube://", bundleIdentifier: "com.google.ios.youtube", symbolName: "play.rectangle.fill", tintHex: "#EF4444", category: "影音娱乐"),
        LauncherAppItem(name: "豆瓣", urlScheme: "douban://", bundleIdentifier: "com.douban.frodo", symbolName: "book.fill", tintHex: "#22C55E", category: "社交生活"),
        LauncherAppItem(name: "Discord", urlScheme: "discord://", bundleIdentifier: "com.hammerandchisel.discord", symbolName: "headphones.circle.fill", tintHex: "#818CF8", category: "社交生活"),
        LauncherAppItem(name: "WhatsApp", urlScheme: "whatsapp://", bundleIdentifier: "net.whatsapp.WhatsApp", symbolName: "phone.bubble.fill", tintHex: "#22C55E", category: "社交生活"),
        LauncherAppItem(name: "Reddit", urlScheme: "reddit://", bundleIdentifier: "com.reddit.Reddit", symbolName: "bubble.left.fill", tintHex: "#F97316", category: "社交生活"),
        LauncherAppItem(name: "Obsidian", urlScheme: "obsidian://", bundleIdentifier: "md.obsidian", symbolName: "diamond.fill", tintHex: "#A855F7", category: "效率办公"),
        LauncherAppItem(name: "阿里云盘", urlScheme: "smartdrive://", bundleIdentifier: "com.alicloud.smartdrive", symbolName: "icloud.fill", tintHex: "#60A5FA", category: "效率办公"),
        LauncherAppItem(name: "Perplexity", urlScheme: "perplexity://", bundleIdentifier: "ai.perplexity.app", symbolName: "sparkle.magnifyingglass", tintHex: "#38BDF8", category: "AI与开发"),
        LauncherAppItem(name: "Grok", urlScheme: "grok://", bundleIdentifier: "ai.x.GrokApp", symbolName: "sparkles", tintHex: "#E2E8F0", category: "AI与开发"),
        LauncherAppItem(name: "Gemini", urlScheme: "googleapp://", bundleIdentifier: "com.google.Gemini", symbolName: "sparkles", tintHex: "#60A5FA", category: "AI与开发"),
        LauncherAppItem(name: "Tailscale", urlScheme: "tailscale://", bundleIdentifier: "com.tailscale.ipn.ios", symbolName: "circle.grid.3x3.fill", tintHex: "#94A3B8", category: "AI与开发"),
        LauncherAppItem(name: "1Password", urlScheme: "onepassword://", bundleIdentifier: "com.1password.1password", symbolName: "key.fill", tintHex: "#3B82F6", category: "效率办公"),
        LauncherAppItem(name: "得物", urlScheme: "dewuapp://", bundleIdentifier: "com.dewu.poison", symbolName: "shoeprints.fill", tintHex: "#38BDF8", category: "社交生活"),
        LauncherAppItem(name: "瑞幸咖啡", urlScheme: "luckincoffee://", bundleIdentifier: "com.luckin.coffee", symbolName: "cup.and.saucer.fill", tintHex: "#3B82F6", category: "社交生活"),
        LauncherAppItem(name: "Steam", urlScheme: "steam://", bundleIdentifier: "com.valvesoftware.Steam", symbolName: "gamecontroller.fill", tintHex: "#60A5FA", category: "影音娱乐"),
        LauncherAppItem(name: "Facebook", urlScheme: "fb://", bundleIdentifier: "com.facebook.Facebook", symbolName: "person.2.fill", tintHex: "#3B82F6", category: "社交生活"),
        LauncherAppItem(name: "Slack", urlScheme: "slack://", bundleIdentifier: "com.tinyspeck.chatlyio", symbolName: "number", tintHex: "#A855F7", category: "效率办公"),
        LauncherAppItem(name: "LINE", urlScheme: "line://", bundleIdentifier: "jp.naver.line", symbolName: "message.circle.fill", tintHex: "#22C55E", category: "社交生活"),
        LauncherAppItem(name: "LinkedIn", urlScheme: "linkedin://", bundleIdentifier: "com.linkedin.LinkedIn", symbolName: "briefcase.fill", tintHex: "#3B82F6", category: "社交生活"),
        LauncherAppItem(name: "Twitch", urlScheme: "twitch://", bundleIdentifier: "tv.twitch", symbolName: "tv.fill", tintHex: "#A855F7", category: "影音娱乐"),
        LauncherAppItem(name: "Google Maps", urlScheme: "comgooglemaps://", bundleIdentifier: "com.google.Maps", symbolName: "map.circle.fill", tintHex: "#34D399", category: "出行导航"),
        LauncherAppItem(name: "Gmail", urlScheme: "googlegmail://", bundleIdentifier: "com.google.Gmail", symbolName: "envelope.fill", tintHex: "#EF4444", category: "效率办公"),
        LauncherAppItem(name: "Google Drive", urlScheme: "googledrive://", bundleIdentifier: "com.google.Drive", symbolName: "externaldrive.fill", tintHex: "#60A5FA", category: "效率办公"),
        LauncherAppItem(name: "Figma", urlScheme: "figma://", bundleIdentifier: "com.figma.Mirror", symbolName: "paintbrush.pointed.fill", tintHex: "#F472B6", category: "效率办公"),
        LauncherAppItem(name: "Amazon", urlScheme: "amazon://", bundleIdentifier: "com.amazon.Amazon", symbolName: "cart.fill", tintHex: "#FB923C", category: "社交生活"),
        LauncherAppItem(name: "Uber", urlScheme: "uber://", bundleIdentifier: "com.ubercab.UberClient", symbolName: "car.fill", tintHex: "#E2E8F0", category: "出行导航"),
        LauncherAppItem(name: "Airbnb", urlScheme: "airbnb://", bundleIdentifier: "com.airbnb.app", symbolName: "house.fill", tintHex: "#FB7185", category: "出行导航"),

        // 系统原生内置应用 (isSystemBuiltIn = true, 不占用 50 项 LSApplicationQueriesSchemes 配额且始终可用!)
        LauncherAppItem(name: "Apple TV", urlScheme: "videos://", bundleIdentifier: "com.apple.tv", symbolName: "appletv.fill", tintHex: "#E2E8F0", category: "影音娱乐", isSystemBuiltIn: true),
        LauncherAppItem(name: "相机", urlScheme: "camera://", bundleIdentifier: "com.apple.camera", symbolName: "camera.fill", tintHex: "#94A3B8", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "照片", urlScheme: "photos-redirect://", bundleIdentifier: "com.apple.mobileslideshow", symbolName: "photo.on.rectangle.angled", tintHex: "#C084FC", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "系统设置", urlScheme: "App-Prefs://", bundleIdentifier: "com.apple.Preferences", symbolName: "gearshape.fill", tintHex: "#94A3B8", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "快捷指令", urlScheme: "shortcuts://", bundleIdentifier: "com.apple.shortcuts", symbolName: "square.stack.3d.up.fill", tintHex: "#60A5FA", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "备忘录", urlScheme: "mobilenotes://", bundleIdentifier: "com.apple.mobilenotes", symbolName: "note.text", tintHex: "#FBBF24", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "日历", urlScheme: "calshow://", bundleIdentifier: "com.apple.mobilecal", symbolName: "calendar", tintHex: "#FB7185", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "提醒事项", urlScheme: "x-apple-reminderkit://", bundleIdentifier: "com.apple.reminders", symbolName: "checklist", tintHex: "#F97316", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "天气", urlScheme: "weather://", bundleIdentifier: "com.apple.weather", symbolName: "cloud.sun.fill", tintHex: "#38BDF8", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "时钟", urlScheme: "clock-alarm://", bundleIdentifier: "com.apple.mobiletimer", symbolName: "alarm.fill", tintHex: "#FB923C", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "电话", urlScheme: "tel://", bundleIdentifier: "com.apple.mobilephone", symbolName: "phone.fill", tintHex: "#22C55E", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "信息", urlScheme: "sms://", bundleIdentifier: "com.apple.MobileSMS", symbolName: "message.badge.filled.fill", tintHex: "#4ADE80", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "邮件", urlScheme: "mailto://", bundleIdentifier: "com.apple.mobilemail", symbolName: "envelope.fill", tintHex: "#38BDF8", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "Apple 地图", urlScheme: "maps://", bundleIdentifier: "com.apple.Maps", symbolName: "location.fill", tintHex: "#34D399", category: "出行导航", isSystemBuiltIn: true),
        LauncherAppItem(name: "Apple Music", urlScheme: "music://", bundleIdentifier: "com.apple.Music", symbolName: "music.note", tintHex: "#FB7185", category: "影音娱乐", isSystemBuiltIn: true),
        LauncherAppItem(name: "文件", urlScheme: "shareddocuments://", bundleIdentifier: "com.apple.DocumentsApp", symbolName: "folder.fill", tintHex: "#60A5FA", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "播客", urlScheme: "podcasts://", bundleIdentifier: "com.apple.podcasts", symbolName: "mic.fill", tintHex: "#A855F7", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "图书", urlScheme: "ibooks://", bundleIdentifier: "com.apple.iBooks", symbolName: "book.fill", tintHex: "#FB923C", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "Safari", urlScheme: "x-web-search://", bundleIdentifier: "com.apple.mobilesafari", symbolName: "safari.fill", tintHex: "#38BDF8", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "App Store", urlScheme: "itms-apps://", bundleIdentifier: "com.apple.AppStore", symbolName: "bag.fill", tintHex: "#3B82F6", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "健康", urlScheme: "x-apple-health://", bundleIdentifier: "com.apple.Health", symbolName: "heart.fill", tintHex: "#FB7185", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "钱包", urlScheme: "shoebox://", bundleIdentifier: "com.apple.Passbook", symbolName: "wallet.pass.fill", tintHex: "#38BDF8", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "计算器", urlScheme: "calc://", bundleIdentifier: "com.apple.calculator", symbolName: "plus.forwardslash.minus", tintHex: "#FB923C", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "翻译", urlScheme: "translate://", bundleIdentifier: "com.apple.translate", symbolName: "character.bubble.fill", tintHex: "#60A5FA", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "无边记", urlScheme: "freeform://", bundleIdentifier: "com.apple.freeform", symbolName: "scribble.variable", tintHex: "#34D399", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "语音备忘录", urlScheme: "voicememos://", bundleIdentifier: "com.apple.VoiceMemos", symbolName: "waveform", tintHex: "#EF4444", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "查找", urlScheme: "findmy://", bundleIdentifier: "com.apple.findmy", symbolName: "location.circle.fill", tintHex: "#34D399", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "家庭", urlScheme: "com.apple.home://", bundleIdentifier: "com.apple.Home", symbolName: "house.fill", tintHex: "#FBBF24", category: "系统原生", isSystemBuiltIn: true),
        LauncherAppItem(name: "FaceTime", urlScheme: "facetime://", bundleIdentifier: "com.apple.facetime", symbolName: "video.fill", tintHex: "#22C55E", category: "系统原生", isSystemBuiltIn: true)
    ]
}

#if canImport(WidgetKit)
// MARK: - Installed Widget Kind Cache (Avoids Waking Uninstalled Widgets & Wasted Piggyback Sampling)

public enum KIWIInstalledWidgetsCache {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cachedKinds: Set<String> = []
    nonisolated(unsafe) private static var cachedAt: Date = .distantPast
    private static let ttl: TimeInterval = 45.0

    public static let telemetryKinds: [String] = [
        "KIWISystemWidget",
        "KIWIBatteryWidget"
    ]

    public static let quotaKinds: [String] = [
        "KIWIAntigravityWidget",
        "KIWICodexWidget",
        "KIWIClaudeWidget",
        "KIWIQuotaWidget",
        "KIWIMultiPlatformWidget"
    ]

    public static let calendarKinds: [String] = [
        "KIWICalendarWidget",
        "KIWIMonthCalendarWidget",
        "KIWIDayCalendarWidget",
        "KIWITodoWidget"
    ]

    public static let nowPlayingKinds: [String] = [
        "KIWINowPlayingMatrixWidget"
    ]

    public static let aiPricingKinds: [String] = [
        "KIWIAIPricingMatrixWidget"
    ]

    public static let folderKinds: [String] = [
        "KIWILargeFolderWidget"
    ]

    private static func readCachedKindsIfFresh(now: Date) -> Set<String>? {
        lock.lock()
        defer { lock.unlock() }
        guard now.timeIntervalSince(cachedAt) < ttl else { return nil }
        return cachedKinds
    }

    private static func storeCachedKinds(_ kinds: Set<String>, now: Date) {
        lock.lock()
        cachedKinds = kinds
        cachedAt = now
        lock.unlock()
    }

    /// Returns the subset of `candidates` currently added by the user on Home Screen / Lock Screen / StandBy.
    /// Caches `WidgetCenter.shared.getCurrentConfigurations` briefly to prevent repeated XPC calls during bursts.
    public static func activeKinds(among candidates: [String], forceRefresh: Bool = false) async -> [String] {
        let now = Date()
        if !forceRefresh, let snapshot = readCachedKindsIfFresh(now: now) {
            return candidates.filter { snapshot.contains($0) }
        }

        let fetched: Set<String>? = await withCheckedContinuation { cont in
            WidgetCenter.shared.getCurrentConfigurations { result in
                switch result {
                case .success(let infos):
                    cont.resume(returning: Set(infos.map(\.kind)))
                case .failure:
                    cont.resume(returning: nil)
                }
            }
        }

        guard let fetched else {
            return []
        }

        storeCachedKinds(fetched, now: Date())
        return candidates.filter { fetched.contains($0) }
    }

    public static func invalidate() {
        lock.lock()
        cachedAt = .distantPast
        lock.unlock()
    }
}
#endif
