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

// MARK: - Ultra-Fast Host Relay Coordinator (Line-1 Direct Open · Guaranteed Main UI Recovery · Zero Black Background Card)

@MainActor
final class KIWILaunchRelayCoordinator: ObservableObject {
    static let shared = KIWILaunchRelayCoordinator()

    /// True only during the brief outgoing `kiwi://launch?...` handoff (~150–300ms).
    @Published var isRelaying: Bool = false
    /// Once true, keeps `KIWIMainRootContainerView` (`MainTabView`) permanently mounted so KIWI's
    /// App Switcher snapshot is always real UI and reopening KIWI is instant and 100% reliable.
    @Published var hasMountedMainUI: Bool = false

    private(set) var relayStartedAt: Date = .distantPast
    private var lastHandledKey: String = ""
    private var lastHandledAt: Date = .distantPast
    private var didConfirmTargetOpen: Bool = false
    private var didEnterBackgroundDuringRelay: Bool = false
    private var safetyRecoveryWorkItem: DispatchWorkItem? = nil
    private var fastRetryWorkItem: DispatchWorkItem? = nil
    private var pendingInactiveRetry: (candidates: [URL], fallbackTab: String?, createdAt: Date)? = nil

    func isLaunchRelayURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "kiwi" && url.host?.lowercased() == "launch"
    }

    func mountMainUIImmediate() {
        guard !hasMountedMainUI else { return }
        var tx = Transaction(animation: nil)
        tx.disablesAnimations = true
        withTransaction(tx) {
            hasMountedMainUI = true
        }
    }

    private func setRelayingImmediate(_ active: Bool) {
        if !active {
            safetyRecoveryWorkItem?.cancel()
            safetyRecoveryWorkItem = nil
            fastRetryWorkItem?.cancel()
            fastRetryWorkItem = nil
            pendingInactiveRetry = nil
            didConfirmTargetOpen = false
            didEnterBackgroundDuringRelay = false
        }
        guard isRelaying != active else { return }
        var tx = Transaction(animation: nil)
        tx.disablesAnimations = true
        withTransaction(tx) {
            isRelaying = active
        }
    }

    /// Arms pitch-black relay mode at cold-launch `configurationForConnecting` (Frame 0) WITHOUT calling
    /// `UIApplication.shared.open` while the scene is still unattached and WITHOUT poisoning `lastHandledKey`.
    func prepareColdRelayBackdrop() {
        didEnterBackgroundDuringRelay = false
        setRelayingImmediate(true)
        armSafetyRecovery(after: 1.15)
    }

    private func armSafetyRecovery(after delay: TimeInterval = 0.95) {
        safetyRecoveryWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isRelaying, !self.didEnterBackgroundDuringRelay else { return }
            #if canImport(UIKit)
            // If iOS is currently presenting a first-time "Open in <App>?" system confirmation alert
            // (`applicationState == .inactive`), keep camouflage steady until the user taps Open or Cancel!
            if UIApplication.shared.applicationState == .inactive,
               Date().timeIntervalSince(self.relayStartedAt) < 12.0 {
                self.armSafetyRecovery(after: 0.45)
                return
            }
            if UIApplication.shared.applicationState == .background {
                return
            }
            #endif
            self.setRelayingImmediate(false)
            self.mountMainUIImmediate()
        }
        safetyRecoveryWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    @discardableResult
    func interceptIfNeeded(_ url: URL) -> Bool {
        guard isLaunchRelayURL(url) else { return false }

        let now = Date()
        let key = url.absoluteString
        if key == lastHandledKey && now.timeIntervalSince(lastHandledAt) < 0.55 {
            return true
        }
        lastHandledKey = key
        lastHandledAt = now
        relayStartedAt = now
        didConfirmTargetOpen = false
        didEnterBackgroundDuringRelay = false
        fastRetryWorkItem?.cancel()
        fastRetryWorkItem = nil
        pendingInactiveRetry = nil

        let candidates = resolveTargetCandidates(from: url)
        let fallbackTab = resolveFallbackTab(from: url)
        guard !candidates.isEmpty else {
            setRelayingImmediate(false)
            mountMainUIImmediate()
            KIWIStore.shared.pendingDeepLinkTab = fallbackTab ?? "folders"
            return true
        }

        // LINE 1: Dispatch `UIApplication.shared.open` SYNCHRONOUSLY FIRST (0ms before state mutation)
        // so SpringBoard aborts KIWI's zoom transition immediately!
        openFirstAvailable(candidates, index: 0, fallbackTab: fallbackTab)
        setRelayingImmediate(true)
        armSafetyRecovery(after: 1.05)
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

    /// Reads the optional Clock shortcut name from process-local `UserDefaults.standard` (<0.01ms)
    /// so cold widget relays never need to initialize `KIWIStore.shared`.
    func clockLaunchCandidates() -> [URL] {
        var urls: [URL] = []
        let shortcutName = (UserDefaults.standard.string(forKey: "kiwi.fast.clockShortcutName") ?? "")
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

    func handleScenePhaseChange(_ phase: ScenePhase) {
        if phase == .background {
            safetyRecoveryWorkItem?.cancel()
            safetyRecoveryWorkItem = nil
            fastRetryWorkItem?.cancel()
            fastRetryWorkItem = nil
            pendingInactiveRetry = nil
            if isRelaying {
                // Keep `#000000` pitch-black camouflage in `.background` (NEVER pre-mount ocean-blue `MainTabView`!)
                // so subsequent warm folder relays have a pure OLED-off snapshot with ZERO blue screen flash!
                didEnterBackgroundDuringRelay = true
            }
        } else if phase == .active {
            if isRelaying && didEnterBackgroundDuringRelay {
                // User tapped KIWI icon directly (or returned via App Switcher) after a previous relay:
                // verify across 1 frame (~20ms) that no new `kiwi://launch` URL arrived, then reveal MainTabView!
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
                    guard let self, self.isRelaying, self.didEnterBackgroundDuringRelay else { return }
                    self.setRelayingImmediate(false)
                    self.mountMainUIImmediate()
                }
                return
            }

            if let retry = pendingInactiveRetry {
                pendingInactiveRetry = nil
                fastRetryWorkItem?.cancel()
                fastRetryWorkItem = nil
                if Date().timeIntervalSince(retry.createdAt) < 0.90 {
                    openFirstAvailable(
                        retry.candidates,
                        index: 0,
                        fallbackTab: retry.fallbackTab,
                        allowInactiveRetry: false
                    )
                    armSafetyRecovery(after: 0.90)
                    return
                }
            }

            if isRelaying {
                let elapsed = Date().timeIntervalSince(relayStartedAt)
                if elapsed >= 0.78 {
                    setRelayingImmediate(false)
                    mountMainUIImmediate()
                } else {
                    armSafetyRecovery(after: max(0.35, 0.90 - elapsed))
                }
            } else {
                mountMainUIImmediate()
            }
        }
    }

    private func resolveTargetCandidates(from url: URL) -> [URL] {
        // Ultra-fast string path for standard folder launches (`kiwi://launch?target=<encoded>`)
        // Avoids URLComponents overhead and never touches KIWIStore on the critical frame!
        if let query = url.query,
           query.hasPrefix("target="),
           !query.contains("&") {
            let rawValue = String(query.dropFirst("target=".count))
            if let decoded = rawValue.removingPercentEncoding?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !decoded.isEmpty,
               let directURL = URL(string: decoded),
               directURL.scheme?.lowercased() != "kiwi" {
                return [directURL]
            }
        }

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
        allowInactiveRetry: Bool = true,
        completion: ((Bool) -> Void)? = nil
    ) {
        #if canImport(UIKit)
        guard index < candidates.count else {
            if isRelaySession {
                if allowInactiveRetry,
                   UIApplication.shared.applicationState != .active,
                   Date().timeIntervalSince(relayStartedAt) < 0.70 {
                    // Cold-start scene is mid-attach: retry again in 35ms instead of stalling 400ms until `.active`!
                    pendingInactiveRetry = (candidates, fallbackTab, Date())
                    fastRetryWorkItem?.cancel()
                    let retryWork = DispatchWorkItem { [weak self] in
                        guard let self, self.isRelaying, !self.didConfirmTargetOpen else { return }
                        self.openFirstAvailable(
                            candidates,
                            index: 0,
                            fallbackTab: fallbackTab,
                            isRelaySession: true,
                            allowInactiveRetry: true,
                            completion: completion
                        )
                    }
                    fastRetryWorkItem = retryWork
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.035, execute: retryWork)
                    return
                }
                setRelayingImmediate(false)
                mountMainUIImmediate()
                KIWIStore.shared.pendingDeepLinkTab = fallbackTab ?? "folders"
            } else if let fallbackTab {
                KIWIStore.shared.pendingDeepLinkTab = fallbackTab
            }
            completion?(false)
            return
        }

        let target = candidates[index]
        UIApplication.shared.open(target, options: [:]) { [weak self] success in
            if success {
                Task { @MainActor in
                    guard let self else { return }
                    if isRelaySession {
                        self.fastRetryWorkItem?.cancel()
                        self.fastRetryWorkItem = nil
                        self.pendingInactiveRetry = nil
                        self.didConfirmTargetOpen = true
                        self.armSafetyRecovery(after: 0.95)
                    }
                    completion?(true)
                }
                return
            }
            Task { @MainActor in
                guard let self else { return }
                self.openFirstAvailable(
                    candidates,
                    index: index + 1,
                    fallbackTab: fallbackTab,
                    isRelaySession: isRelaySession,
                    allowInactiveRetry: allowInactiveRetry,
                    completion: completion
                )
            }
        }
        #else
        if isRelaySession {
            setRelayingImmediate(false)
            mountMainUIImmediate()
        }
        completion?(false)
        #endif
    }
}

/// Pure `#000000` OLED pixel-off placeholder matching `LaunchBackground.colorset` (`#000000`),
/// or synced blurred Home Screen wallpaper if enabled by the user.
/// Eliminates both daytime white flash AND dark-navy blue screen (`#060A14`) during outgoing relays!
private struct KIWIRelayCamouflagePlaceholderView: View {
    static let baseColor = Color.black
    #if canImport(UIKit)
    static let baseUIColor = UIColor.black
    #endif

    var body: some View {
        ZStack {
            Self.baseColor
                .ignoresSafeArea()

            #if canImport(UIKit)
            if let cachedBlur = KIWIDeviceWallpaperManager.currentRelayBackdropImage() {
                GeometryReader { geo in
                    Image(uiImage: cachedBlur)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .overlay(Color.black.opacity(0.18))
                }
                .ignoresSafeArea()
            }
            #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }
}

#if canImport(UIKit)
/// Standard read-only `UIApplicationDelegate` that inspects incoming cold-launch `UIScene.ConnectionOptions`
/// BEFORE SwiftUI evaluates Frame 1 — NEVER replaces `UISceneDelegate` (100% safe for iOS 27 Liquid Glass Vertical Rail).
/// - Cold widget URL relay (`kiwi://launch?...`): dispatches `UIApplication.shared.open` at 0ms before view graph setup!
/// - Normal direct KIWI launch: sets `hasMountedMainUI = true` synchronously so Frame 1 renders `MainTabView` with zero delay!
final class KIWIHostLaunchAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let coordinator = KIWILaunchRelayCoordinator.shared
        var handledRelayURL = false

        for context in options.urlContexts {
            if coordinator.isLaunchRelayURL(context.url) {
                coordinator.prepareColdRelayBackdrop()
                handledRelayURL = true
                break
            }
        }

        if !handledRelayURL && !coordinator.isRelaying {
            let hasDebugSimRelay: Bool = {
                #if DEBUG
                return ProcessInfo.processInfo.arguments.contains("-kiwiSimulateRelay")
                #else
                return false
                #endif
            }()
            let originatedFromWidgetExtension = (options.sourceApplication?.hasSuffix(".widgets") == true)
            let hasPendingActivity = !options.userActivities.isEmpty || options.handoffUserActivityType != nil

            if !options.urlContexts.isEmpty || (!originatedFromWidgetExtension && !hasPendingActivity && !hasDebugSimRelay) {
                coordinator.mountMainUIImmediate()
            }
        }

        // Return standard default scene configuration untouched (NEVER set custom `delegateClass`!).
        return UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
    }
}
#endif

@main
struct KIWIApp: App {
    #if canImport(UIKit)
    @UIApplicationDelegateAdaptor(KIWIHostLaunchAppDelegate.self) private var appDelegate
    #endif

    var body: some Scene {
        WindowGroup {
            KIWIRootSceneView()
        }
    }
}

/// Real SwiftUI root `View` (never `@State` on `App`!) ensuring deterministic `@Environment(\.scenePhase)`
/// and `@StateObject` updates across both cold/warm widget relays and normal app launches.
private struct KIWIRootSceneView: View {
    @StateObject private var relayCoordinator = KIWILaunchRelayCoordinator.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var pendingNonRelayURL: URL? = nil

    var body: some View {
        ZStack {
            KIWIRelayCamouflagePlaceholderView.baseColor
                .ignoresSafeArea()

            if !relayCoordinator.hasMountedMainUI || relayCoordinator.isRelaying {
                KIWIRelayCamouflagePlaceholderView()
            }

            if relayCoordinator.hasMountedMainUI {
                KIWIMainRootContainerView(
                    relayCoordinator: relayCoordinator,
                    pendingNonRelayURL: $pendingNonRelayURL
                )
                .environment(\.colorScheme, .dark)
                .opacity(relayCoordinator.isRelaying ? 0 : 1)
                .allowsHitTesting(!relayCoordinator.isRelaying)
            }
        }
        .onAppear {
            #if canImport(UIKit)
            for scene in UIApplication.shared.connectedScenes {
                if let windowScene = scene as? UIWindowScene {
                    for window in windowScene.windows {
                        window.backgroundColor = KIWIRelayCamouflagePlaceholderView.baseUIColor
                    }
                }
            }
            #endif
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let idx = args.firstIndex(of: "-kiwiSimulateRelay"),
               idx + 1 < args.count,
               let simURL = URL(string: args[idx + 1]) {
                _ = relayCoordinator.interceptIfNeeded(simURL)
            }
            #endif
            KIWIDeviceWallpaperManager.preloadRelayBackdropIfNeeded()
        }
        .transaction { tx in
            if relayCoordinator.isRelaying {
                tx.animation = nil
                tx.disablesAnimations = true
            }
        }
        .onOpenURL { url in
            // Front-of-pipeline synchronous interception: calls `UIApplication.shared.open` on Line 1!
            if !relayCoordinator.interceptIfNeeded(url) {
                pendingNonRelayURL = url
                relayCoordinator.mountMainUIImmediate()
            }
        }
        .task {
            guard !relayCoordinator.hasMountedMainUI else { return }
            // Only reached when launched via a widget AppIntent (`KIWILaunchAppRelayIntent`) or debug relay flag:
            // yield briefly (~8ms) so `perform()` can claim relay mode before falling back to mounting MainTabView.
            await Task.yield()
            try? await Task.sleep(nanoseconds: 8_000_000)
            guard !Task.isCancelled else { return }
            if !relayCoordinator.isRelaying {
                relayCoordinator.mountMainUIImmediate()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            relayCoordinator.handleScenePhaseChange(newPhase)
        }
        .onChange(of: relayCoordinator.isRelaying) { _, stillRelaying in
            if !stillRelaying {
                relayCoordinator.mountMainUIImmediate()
            }
        }
    }
}

/// Full KIWI application workspace mounted lazily ONLY when needed, and kept alive afterward
/// so App Switcher snapshots and subsequent KIWI launches are always immediate and complete.
private struct KIWIMainRootContainerView: View {
    @StateObject private var store = KIWIStore.shared
    @StateObject private var wallpaperManager = KIWIDeviceWallpaperManager.shared
    @ObservedObject var relayCoordinator: KIWILaunchRelayCoordinator
    @Binding var pendingNonRelayURL: URL?
    @Environment(\.scenePhase) private var scenePhase

    @State private var lastForegroundWeatherSyncAt: Date = .distantPast
    @State private var lastForegroundQuotaSyncAt: Date = .distantPast
    @State private var isQuotaSyncInFlight: Bool = false
    @State private var telemetryTickCount: Int = 0
    @State private var hasUnsavedTelemetryForWidgets: Bool = false
    @State private var didPerformInitialSync: Bool = false
    @State private var hasLeftForegroundOnce: Bool = false
    @State private var foregroundActivationTask: Task<Void, Never>? = nil

    // Run on `.default` (NOT `.common`) at a gentle 6s cadence so periodic telemetry sampling
    // pauses during scrolling and never causes root TabView re-render storms on launch!
    private let telemetryTimer = Timer.publish(every: 6.0, on: .main, in: .default).autoconnect()
    private let quotaPollTimer = Timer.publish(every: 30.0, on: .main, in: .default).autoconnect()

    var body: some View {
        ZStack {
            KIWIRelayCamouflagePlaceholderView.baseColor
                .ignoresSafeArea()

            MainTabView(
                accentPreset: store.theme.accent,
                pendingDeepLinkTab: store.pendingDeepLinkTab
            ) {
                store.pendingDeepLinkTab = nil
            }
            .environmentObject(store)
            .environmentObject(wallpaperManager)
            .fullScreenCover(isPresented: $store.isPresentingDeskHUD) {
                DuoDeskHUDView()
                    .environmentObject(store)
            }
        }
        .onChange(of: pendingNonRelayURL, initial: true) { _, incoming in
            guard let incoming else { return }
            pendingNonRelayURL = nil
            store.handleIncomingURL(incoming)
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
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("kiwiSyncWallpaperFromPasteboard"))) { _ in
            Task { @MainActor in
                _ = await wallpaperManager.importFromPasteboard(store: store)
            }
        }
        .task {
            guard !relayCoordinator.isRelaying else { return }
            wallpaperManager.loadCachedIfNeeded()
            guard !didPerformInitialSync else { return }
            didPerformInitialSync = true
            let now = Date()
            lastForegroundQuotaSyncAt = now
            lastForegroundWeatherSyncAt = now
            // Yield until the first Liquid Glass frame settles cleanly so launch never stalls!
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard !Task.isCancelled, !relayCoordinator.isRelaying else { return }
            store.syncWidgetShortcutsIfInstalled(force: false)
            await refreshAllDataDecoupled(requestCalendarAuth: false)
        }
        .onChange(of: relayCoordinator.isRelaying) { _, stillRelaying in
            if stillRelaying {
                foregroundActivationTask?.cancel()
                foregroundActivationTask = nil
            } else if scenePhase == .active {
                wallpaperManager.loadCachedIfNeeded()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .inactive || newPhase == .background {
                foregroundActivationTask?.cancel()
                foregroundActivationTask = nil
                guard !relayCoordinator.isRelaying else { return }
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
                guard !relayCoordinator.isRelaying else { return }
                // Debounce foreground MediaPlayer/Snapshot/Network work by 180ms so warm
                // `kiwi://launch?...` folder taps hand off instantaneously with ZERO @MainActor IPC stall!
                foregroundActivationTask?.cancel()
                foregroundActivationTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 180_000_000)
                    guard !Task.isCancelled, scenePhase == .active, !relayCoordinator.isRelaying else { return }
                    wallpaperManager.loadCachedIfNeeded()

                    let currentAudio = store.nowPlaying
                    let liveAudioSnap = await Task.detached(priority: .utility) {
                        NowPlayingAndSoundService.shared.sampleSystemMusic(existing: currentAudio)
                    }.value
                    guard !Task.isCancelled, scenePhase == .active, !relayCoordinator.isRelaying else { return }
                    if liveAudioSnap.isOtherAppAudioPlaying != store.nowPlaying.isOtherAppAudioPlaying
                        || liveAudioSnap.isSystemPlaying != store.nowPlaying.isSystemPlaying
                        || liveAudioSnap.isThirdPartyPausedByKIWI != store.nowPlaying.isThirdPartyPausedByKIWI
                        || liveAudioSnap.trackTitle != store.nowPlaying.trackTitle {
                        store.nowPlaying = liveAudioSnap
                    }

                    if hasLeftForegroundOnce {
                        #if canImport(WidgetKit)
                        KIWIInstalledWidgetsCache.invalidate()
                        #endif
                        let snap = await Task.detached(priority: .utility) {
                            KIWIStore.loadSnapshot()
                        }.value
                        guard !Task.isCancelled, scenePhase == .active, !relayCoordinator.isRelaying else { return }
                        store.applyRuntimeFields(from: snap)
                        store.syncWidgetShortcutsIfInstalled(force: false)
                    }

                    let now = Date()
                    if !didPerformInitialSync {
                        didPerformInitialSync = true
                        lastForegroundQuotaSyncAt = now
                        lastForegroundWeatherSyncAt = now
                        try? await Task.sleep(nanoseconds: 450_000_000)
                        guard !Task.isCancelled, !relayCoordinator.isRelaying else { return }
                        await refreshAllDataDecoupled(requestCalendarAuth: false)
                        return
                    }
                    if now.timeIntervalSince(lastForegroundQuotaSyncAt) > 5 {
                        lastForegroundQuotaSyncAt = now
                        await refreshQuotasNow()
                    }
                    let weatherStale = !store.weather.hasValidReading
                        || now.timeIntervalSince(store.weather.updatedAt) > 120
                    if weatherStale && now.timeIntervalSince(lastForegroundWeatherSyncAt) > 25 {
                        lastForegroundWeatherSyncAt = now
                        await refreshWeatherAndCalendarNow(requestCalendarAuth: false)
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
