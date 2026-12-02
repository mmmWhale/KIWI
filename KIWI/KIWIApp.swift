import SwiftUI
import Combine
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
        guard !candidates.isEmpty else {
            isRelaying = false
            return true
        }

        openFirstAvailable(candidates, index: 0)
        return true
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
            case "clock":
                return [
                    URL(string: "clock-alarm://"),
                    URL(string: "clock-worldclock://"),
                    URL(string: "clock-timer://"),
                    URL(string: "clock-stopwatch://")
                ].compactMap { $0 }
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

    private func openFirstAvailable(_ candidates: [URL], index: Int) {
        #if canImport(UIKit)
        guard index < candidates.count else {
            isRelaying = false
            return
        }
        let target = candidates[index]
        UIApplication.shared.open(target, options: [:]) { [weak self] success in
            Task { @MainActor in
                guard let self else { return }
                if !success {
                    self.openFirstAvailable(candidates, index: index + 1)
                }
            }
        }
        #else
        isRelaying = false
        #endif
    }
}

#if canImport(UIKit)
final class KIWISceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        if let windowScene = scene as? UIWindowScene {
            let darkBg = UIColor(red: 0.020, green: 0.027, blue: 0.043, alpha: 1.0)
            for window in windowScene.windows {
                window.backgroundColor = darkBg
            }
        }
        if let launchURL = connectionOptions.urlContexts.first?.url {
            MainActor.assumeIsolated {
                _ = KIWILaunchRelayCoordinator.shared.interceptIfNeeded(launchURL)
            }
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let incomingURL = URLContexts.first?.url else { return }
        MainActor.assumeIsolated {
            if !KIWILaunchRelayCoordinator.shared.interceptIfNeeded(incomingURL) {
                KIWIStore.shared.handleIncomingURL(incomingURL)
            }
        }
    }
}

final class KIWIAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if let launchURL = options.urlContexts.first?.url {
            MainActor.assumeIsolated {
                _ = KIWILaunchRelayCoordinator.shared.interceptIfNeeded(launchURL)
            }
        }
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = KIWISceneDelegate.self
        return config
    }
}
#endif

@main
struct KIWIApp: App {
    #if canImport(UIKit)
    @UIApplicationDelegateAdaptor(KIWIAppDelegate.self) private var appDelegate
    #endif
    @StateObject private var store = KIWIStore.shared
    @StateObject private var relayCoordinator = KIWILaunchRelayCoordinator.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var lastForegroundWeatherSyncAt: Date = .distantPast
    @State private var lastForegroundQuotaSyncAt: Date = .distantPast
    @State private var isQuotaSyncInFlight: Bool = false
    @State private var telemetryTickCount: Int = 0
    @State private var didPerformInitialSync: Bool = false

    private let telemetryTimer = Timer.publish(every: 2.5, on: .main, in: .common).autoconnect()
    private let quotaPollTimer = Timer.publish(every: 30.0, on: .main, in: .common).autoconnect()

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color(red: 0.020, green: 0.027, blue: 0.043)
                    .ignoresSafeArea()

                if !relayCoordinator.isRelaying {
                    MainTabView()
                        .environmentObject(store)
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
                let latest = SystemTelemetryService.shared.sampleNow()
                store.telemetry = latest
                telemetryTickCount += 1
                // Mirror live in-app telemetry into the shared App Group snapshot and keep desktop CPU/RAM fresh
                if telemetryTickCount % 3 == 0 {
                    KIWIStore.mergeAndPersistRuntimeDataAsync(telemetry: latest)
                }
                if telemetryTickCount % 6 == 0 {
                    #if canImport(WidgetKit)
                    WidgetCenter.shared.reloadTimelines(ofKind: "KIWISystemWidget")
                    WidgetCenter.shared.reloadTimelines(ofKind: "KIWIBatteryWidget")
                    #endif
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
                guard !relayCoordinator.isRelaying else { return }
                didPerformInitialSync = true
                let now = Date()
                lastForegroundQuotaSyncAt = now
                lastForegroundWeatherSyncAt = now
                await refreshAllDataDecoupled()
            }
            .onChange(of: scenePhase) { _, newPhase in
                relayCoordinator.completeOrRecoverIfNeeded(for: newPhase)
                guard !relayCoordinator.isRelaying else { return }

                if newPhase == .inactive {
                    var exactCurrent = store.telemetry
                    exactCurrent.sampledAt = Date()
                    store.telemetry = exactCurrent
                    KIWIStore.mergeAndPersistRuntimeDataAsync(telemetry: exactCurrent)
                    #if canImport(WidgetKit)
                    WidgetCenter.shared.reloadTimelines(ofKind: "KIWISystemWidget")
                    WidgetCenter.shared.reloadTimelines(ofKind: "KIWIBatteryWidget")
                    #endif
                } else if newPhase == .background {
                    var exactCurrent = store.telemetry
                    exactCurrent.sampledAt = Date()
                    store.telemetry = exactCurrent
                    store.saveAndReloadWidgets()
                } else if newPhase == .active {
                    Task.detached(priority: .utility) {
                        let snap = KIWIStore.loadSnapshot()
                        await MainActor.run {
                            store.applyRuntimeFields(from: snap)
                        }
                    }
                    let now = Date()
                    if !didPerformInitialSync {
                        didPerformInitialSync = true
                        lastForegroundQuotaSyncAt = now
                        lastForegroundWeatherSyncAt = now
                        Task { @MainActor in
                            await refreshAllDataDecoupled()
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
                            await refreshWeatherAndCalendarNow()
                        }
                    }
                }
            }
        }
    }

    @MainActor
    private func refreshAllDataDecoupled() async {
        let telemetry = await SystemTelemetryService.shared.sampleLiveAsync()
        store.telemetry = telemetry
        KIWIStore.mergeAndPersistRuntimeDataAsync(telemetry: telemetry)

        async let qDone: Void = refreshQuotasNow()
        async let wcDone: Void = refreshWeatherAndCalendarNow()
        _ = await (qDone, wcDone)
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
    private func refreshWeatherAndCalendarNow() async {
        let initialWeather = store.weather
        let initialEvents = store.calendarEvents

        async let weatherTask = WeatherService.fetchWeather(
            cityName: initialWeather.cityName,
            latitude: initialWeather.latitude,
            longitude: initialWeather.longitude,
            fallback: initialWeather
        )
        async let eventsTask = CalendarService.fetchUpcomingSystemEvents(fallback: initialEvents)

        let events = await eventsTask
        store.applyRefreshedRuntimeData(calendarEvents: events)

        let weather = await weatherTask
        store.applyRefreshedRuntimeData(
            weather: weather,
            weatherRequestedCity: initialWeather.cityName
        )
    }
}
