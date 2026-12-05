import SwiftUI
import Combine
#if canImport(AVFoundation)
import AVFoundation
#endif
#if canImport(UIKit)
import UIKit
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Zero-Flash Widget Launch Relay Coordinator & Scene/App Delegates

@MainActor
final class KIWILaunchRelayCoordinator: ObservableObject {
    static let shared = KIWILaunchRelayCoordinator()

    /// True while KIWI is acting purely as a fast invisible/minimal bridge to a system or folder app.
    /// Suppresses `MainTabView` construction & startup network work so secondary jump happens immediately.
    @Published var isRelaying: Bool = false
    private(set) var relayStartedAt: Date = .distantPast
    private var lastHandledKey: String = ""
    private var lastHandledAt: Date = .distantPast

    func isLaunchRelayURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "kiwi" && url.host?.lowercased() == "launch"
    }

    @discardableResult
    func interceptIfNeeded(_ url: URL) -> Bool {
        guard isLaunchRelayURL(url) else { return false }

        let now = Date()
        let key = url.absoluteString
        if key == lastHandledKey && now.timeIntervalSince(lastHandledAt) < 0.65 {
            return true
        }
        lastHandledKey = key
        lastHandledAt = now
        relayStartedAt = now
        isRelaying = true

        let candidates = resolveTargetCandidates(from: url)
        let fallbackTab = resolveFallbackTab(from: url)
        guard !candidates.isEmpty else {
            isRelaying = false
            if let fallbackTab {
                KIWIStore.shared.pendingDeepLinkTab = fallbackTab
            }
            return true
        }

        openFirstAvailable(candidates, index: 0, fallbackTab: fallbackTab)
        return true
    }

    /// Launches Apple's native Clock app (trying configured Apple Shortcut first if present,
    /// then all known Clock URL schemes) and optionally falls back to the Countdown tab if iOS blocks private schemes.
    func openSystemClock(fallbackToCountdown: Bool = true, completion: ((Bool) -> Void)? = nil) {
        let candidates = clockLaunchCandidates()
        openFirstAvailable(
            candidates,
            index: 0,
            fallbackTab: fallbackToCountdown ? "tools" : nil,
            isRelaySession: false,
            completion: completion
        )
    }

    func clockLaunchCandidates() -> [URL] {
        var urls: [URL] = []
        let shortcutName = KIWIStore.shared.theme.clockShortcutName
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !shortcutName.isEmpty,
           let encoded = shortcutName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let shortcutURL = URL(string: "shortcuts://run-shortcut?name=\(encoded)") {
            urls.append(shortcutURL)
        }
        let directSchemes = [
            "clock-alarm://",
            "clock-worldclock://",
            "clock-timer://",
            "clock-stopwatch://",
            "clock-sleep-alarm://",
            "mobiletimer://",
            "clock://"
        ]
        urls.append(contentsOf: directSchemes.compactMap { URL(string: $0) })
        return urls
    }

    private func resolveFallbackTab(from url: URL) -> String? {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let systemTarget = comps.queryItems?.first(where: { $0.name == "system" })?.value?.lowercased() else {
            return nil
        }
        switch systemTarget {
        case "clock": return "tools"
        case "weather", "calendar", "reminders": return "studio"
        default: return nil
        }
    }

    func completeOrRecoverIfNeeded(for phase: ScenePhase) {
        guard isRelaying else { return }
        if phase == .background {
            // Once KIWI is safely off-screen behind the target app, restore normal UI state for next direct open
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.isRelaying = false
            }
        } else if phase == .active {
            // If user returned to KIWI (or stayed active > 0.85s), immediately reveal MainTabView
            let elapsed = Date().timeIntervalSince(relayStartedAt)
            if elapsed > 0.85 {
                isRelaying = false
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) { [weak self] in
                    guard let self, self.isRelaying else { return }
                    if Date().timeIntervalSince(self.relayStartedAt) >= 0.85 {
                        self.isRelaying = false
                    }
                }
            }
        }
    }

    private func resolveTargetCandidates(from url: URL) -> [URL] {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = comps.queryItems else {
            return []
        }

        if let systemTarget = items.first(where: { $0.name == "system" })?.value?.lowercased() {
            switch systemTarget {
            case "calendar":
                let refSecs = Int(Date().timeIntervalSinceReferenceDate)
                return [
                    URL(string: "calshow:\(refSecs)"),
                    URL(string: "calshow://")
                ].compactMap { $0 }
            case "weather":
                return [
                    URL(string: "weather://")
                ].compactMap { $0 }
            case "reminders":
                return [
                    URL(string: "x-apple-reminderkit://")
                ].compactMap { $0 }
            case "clock":
                return clockLaunchCandidates()
            default:
                break
            }
        }

        if let rawTarget = items.first(where: { $0.name == "target" })?.value?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !rawTarget.isEmpty {
            if let directURL = URL(string: rawTarget),
               directURL.scheme?.lowercased() != "kiwi" {
                return [directURL]
            }
            if let decoded = rawTarget.removingPercentEncoding,
               let fallbackURL = URL(string: decoded),
               fallbackURL.scheme?.lowercased() != "kiwi" {
                return [fallbackURL]
            }
        }

        return []
    }

    private func openFirstAvailable(
        _ candidates: [URL],
        index: Int,
        fallbackTab: String? = nil,
        isRelaySession: Bool = true,
        completion: ((Bool) -> Void)? = nil
    ) {
        #if canImport(UIKit)
        guard index < candidates.count else {
            if isRelaySession {
                isRelaying = false
            }
            if let fallbackTab {
                KIWIStore.shared.pendingDeepLinkTab = fallbackTab
            }
            completion?(false)
            return
        }
        let target = candidates[index]
        UIApplication.shared.open(target, options: [:]) { [weak self] success in
            Task { @MainActor in
                guard let self else { return }
                if success {
                    completion?(true)
                } else {
                    self.openFirstAvailable(
                        candidates,
                        index: index + 1,
                        fallbackTab: fallbackTab,
                        isRelaySession: isRelaySession,
                        completion: completion
                    )
                }
            }
        }
        #else
        if isRelaySession {
            isRelaying = false
        }
        completion?(false)
        #endif
    }
}

@main
struct KIWIApp: App {
    @StateObject private var store = KIWIStore.shared
    @StateObject private var relayCoordinator = KIWILaunchRelayCoordinator.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var lastForegroundWeatherSyncAt: Date = .distantPast
    @State private var lastForegroundQuotaSyncAt: Date = .distantPast
    @State private var isQuotaSyncInFlight: Bool = false
    @State private var telemetryTickCount: Int = 0
    @State private var hasUnsavedTelemetryForWidgets: Bool = false
    @State private var didPerformInitialSync: Bool = false
    @State private var hasLeftForegroundOnce: Bool = false

    // Run on `.default` (NOT `.common`) at a gentle 6s cadence so periodic telemetry sampling
    // pauses during scrolling and never causes root TabView re-render storms on launch!
    private let telemetryTimer = Timer.publish(every: 6.0, on: .main, in: .default).autoconnect()
    private let quotaPollTimer = Timer.publish(every: 30.0, on: .main, in: .default).autoconnect()

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color(red: 0.020, green: 0.027, blue: 0.043)
                    .ignoresSafeArea()

                if !relayCoordinator.isRelaying {
                    MainTabView(
                        accentPreset: store.theme.accent,
                        pendingDeepLinkTab: store.pendingDeepLinkTab
                    ) {
                        store.pendingDeepLinkTab = nil
                    }
                    .environmentObject(store)
                    .fullScreenCover(isPresented: $store.isPresentingDeskHUD) {
                        DuoDeskHUDView()
                            .environmentObject(store)
                    }
                    .transition(.opacity)
                }
            }
            .preferredColorScheme(.dark)
            .onOpenURL { url in
                Task { @MainActor in
                    if !relayCoordinator.interceptIfNeeded(url) {
                        store.handleIncomingURL(url)
                    }
                }
            }
            .onReceive(telemetryTimer) { _ in
                guard scenePhase == .active, !relayCoordinator.isRelaying else { return }
                let previous = store.telemetry
                telemetryTickCount += 1
                let currentTick = telemetryTickCount
                Task(priority: .utility) {
                    let latest = await SystemTelemetryService.shared.sampleLiveAsync()
                    await MainActor.run {
                        let cpuChanged = Int((latest.cpuUsage * 100).rounded()) != Int((previous.cpuUsage * 100).rounded())
                        let ramChanged = Int((latest.memoryUsage * 100).rounded()) != Int((previous.memoryUsage * 100).rounded())
                        let batChanged = Int((latest.batteryLevel * 100).rounded()) != Int((previous.batteryLevel * 100).rounded())
                            || latest.isCharging != previous.isCharging
                        if cpuChanged || ramChanged || batChanged {
                            store.telemetry = latest
                            hasUnsavedTelemetryForWidgets = true
                        }
                        if hasUnsavedTelemetryForWidgets && currentTick % 3 == 0 {
                            KIWIStore.mergeAndPersistRuntimeDataAsync(telemetry: store.telemetry)
                        }
                        if hasUnsavedTelemetryForWidgets && currentTick % 6 == 0 {
                            let snapshotToSync = store.telemetry
                            hasUnsavedTelemetryForWidgets = false
                            KIWIStore.mergeAndPersistRuntimeDataAsync(telemetry: snapshotToSync)
                            #if canImport(WidgetKit)
                            Task(priority: .utility) {
                                let active = await KIWIInstalledWidgetsCache.activeKinds(
                                    among: KIWIInstalledWidgetsCache.telemetryKinds
                                )
                                for kind in active {
                                    WidgetCenter.shared.reloadTimelines(ofKind: kind)
                                }
                            }
                            #endif
                        }
                    }
                }
            }
            .onReceive(quotaPollTimer) { _ in
                guard scenePhase == .active, !relayCoordinator.isRelaying else { return }
                let hasRelayOrLive = !store.quotaBridgeURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || store.quotaAccounts.contains(where: { $0.isEnabled && $0.connectionMode != .manualOrPush })
                guard hasRelayOrLive else { return }
                Task { @MainActor in
                    await refreshQuotasNow()
                }
            }
            .task {
                guard !relayCoordinator.isRelaying, !didPerformInitialSync else { return }
                didPerformInitialSync = true
                let now = Date()
                lastForegroundQuotaSyncAt = now
                lastForegroundWeatherSyncAt = now
                // Yield until the first Liquid Glass frame & Xcode debugger attach settle cleanly so launch never stalls!
                try? await Task.sleep(nanoseconds: 650_000_000)
                guard !Task.isCancelled, !relayCoordinator.isRelaying else { return }
                await refreshAllDataDecoupled(requestCalendarAuth: false)
            }
            .onChange(of: scenePhase) { _, newPhase in
                relayCoordinator.completeOrRecoverIfNeeded(for: newPhase)
                guard !relayCoordinator.isRelaying else { return }

                if newPhase == .inactive {
                    hasLeftForegroundOnce = true
                    if hasUnsavedTelemetryForWidgets {
                        hasUnsavedTelemetryForWidgets = false
                        var exactCurrent = store.telemetry
                        exactCurrent.sampledAt = Date()
                        store.telemetry = exactCurrent
                        KIWIStore.mergeAndPersistRuntimeDataAsync(telemetry: exactCurrent)
                        #if canImport(WidgetKit)
                        Task(priority: .utility) {
                            let active = await KIWIInstalledWidgetsCache.activeKinds(
                                among: KIWIInstalledWidgetsCache.telemetryKinds
                            )
                            for kind in active {
                                WidgetCenter.shared.reloadTimelines(ofKind: kind)
                            }
                        }
                        #endif
                    }
                } else if newPhase == .background {
                    hasLeftForegroundOnce = true
                    if hasUnsavedTelemetryForWidgets {
                        hasUnsavedTelemetryForWidgets = false
                        var exactCurrent = store.telemetry
                        exactCurrent.sampledAt = Date()
                        store.telemetry = exactCurrent
                        KIWIStore.mergeAndPersistRuntimeDataAsync(telemetry: exactCurrent)
                        #if canImport(WidgetKit)
                        Task(priority: .utility) {
                            let active = await KIWIInstalledWidgetsCache.activeKinds(
                                among: KIWIInstalledWidgetsCache.telemetryKinds
                            )
                            for kind in active {
                                WidgetCenter.shared.reloadTimelines(ofKind: kind)
                            }
                        }
                        #endif
                    }
                    store.flushPendingWidgetReloadsIfNeeded()
                } else if newPhase == .active {
                    if hasLeftForegroundOnce {
                        #if canImport(WidgetKit)
                        KIWIInstalledWidgetsCache.invalidate()
                        #endif
                        Task.detached(priority: .utility) {
                            let snap = KIWIStore.loadSnapshot()
                            await MainActor.run {
                                store.applyRuntimeFields(from: snap)
                            }
                        }
                    }
                    let now = Date()
                    if !didPerformInitialSync {
                        didPerformInitialSync = true
                        lastForegroundQuotaSyncAt = now
                        lastForegroundWeatherSyncAt = now
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 650_000_000)
                            guard !relayCoordinator.isRelaying else { return }
                            await refreshAllDataDecoupled(requestCalendarAuth: false)
                        }
                        return
                    }
                    if now.timeIntervalSince(lastForegroundQuotaSyncAt) > 5 {
                        lastForegroundQuotaSyncAt = now
                        Task { @MainActor in
                            await refreshQuotasNow()
                        }
                    }
                    let weatherStale = !store.weather.hasValidReading
                        || now.timeIntervalSince(store.weather.updatedAt) > 120
                    if weatherStale && now.timeIntervalSince(lastForegroundWeatherSyncAt) > 25 {
                        lastForegroundWeatherSyncAt = now
                        Task { @MainActor in
                            await refreshWeatherAndCalendarNow(requestCalendarAuth: false)
                        }
                    }
                }
            }
        }
    }

    @MainActor
    private func refreshAllDataDecoupled(requestCalendarAuth: Bool = false) async {
        let initialAccounts = store.quotaAccounts
        let bridgeURL = store.quotaBridgeURL
        let initialWeather = store.weather
        let initialEvents = store.calendarEvents

        async let telemetryTask = SystemTelemetryService.shared.sampleLiveAsync()
        async let quotasTask = QuotaMonitorService.refreshAccounts(
            existing: initialAccounts,
            bridgeURLString: bridgeURL
        )
        async let weatherTask = WeatherService.fetchWeather(
            cityName: initialWeather.cityName,
            latitude: initialWeather.latitude,
            longitude: initialWeather.longitude,
            fallback: initialWeather
        )
        async let eventsTask = CalendarService.fetchUpcomingSystemEvents(
            fallback: initialEvents,
            requestAuthorizationIfNeeded: requestCalendarAuth
        )

        let (telemetry, refreshedQuotas, weather, events) = await (
            telemetryTask,
            quotasTask,
            weatherTask,
            eventsTask
        )

        // Single coalesced runtime merge + debounced widget reload (zero multi-pass UI/XPC storm!)
        store.applyRefreshedRuntimeData(
            telemetry: telemetry,
            refreshedQuotas: refreshedQuotas,
            requestedBridgeURL: bridgeURL,
            weather: weather,
            weatherRequestedCity: initialWeather.cityName,
            calendarEvents: events
        )
    }

    @MainActor
    private func refreshQuotasNow() async {
        guard !isQuotaSyncInFlight else { return }
        isQuotaSyncInFlight = true
        defer { isQuotaSyncInFlight = false }

        let initialAccounts = store.quotaAccounts
        let bridgeURL = store.quotaBridgeURL
        let refreshed = await QuotaMonitorService.refreshAccounts(
            existing: initialAccounts,
            bridgeURLString: bridgeURL
        )
        store.applyRefreshedRuntimeData(
            refreshedQuotas: refreshed,
            requestedBridgeURL: bridgeURL
        )
    }

    @MainActor
    private func refreshWeatherAndCalendarNow(requestCalendarAuth: Bool = false) async {
        let initialWeather = store.weather
        let initialEvents = store.calendarEvents

        async let weatherTask = WeatherService.fetchWeather(
            cityName: initialWeather.cityName,
            latitude: initialWeather.latitude,
            longitude: initialWeather.longitude,
            fallback: initialWeather
        )
        async let eventsTask = CalendarService.fetchUpcomingSystemEvents(
            fallback: initialEvents,
            requestAuthorizationIfNeeded: requestCalendarAuth
        )

        let (events, weather) = await (eventsTask, weatherTask)
        store.applyRefreshedRuntimeData(
            weather: weather,
            weatherRequestedCity: initialWeather.cityName,
            calendarEvents: events
        )
    }
}
