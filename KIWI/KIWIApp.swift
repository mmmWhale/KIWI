import SwiftUI
import Combine

@main
struct KIWIApp: App {
    @StateObject private var store = KIWIStore.shared
    @Environment(\.scenePhase) private var scenePhase

    private let telemetryTimer = Timer.publish(every: 2.5, on: .main, in: .common).autoconnect()

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    Task { @MainActor in
                        store.handleIncomingURL(url)
                    }
                }
                .onReceive(telemetryTimer) { _ in
                    guard scenePhase == .active else { return }
                    store.telemetry = SystemTelemetryService.shared.sampleNow()
                }
                .task {
                    await refreshAllData()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .background {
                        store.saveAndReloadWidgets()
                    } else if newPhase == .active {
                        store.applyRuntimeFields(from: KIWIStore.loadSnapshot())
                    }
                }
        }
    }

    @MainActor
    private func refreshAllData() async {
        let initialWeather = store.weather
        let initialAccounts = store.quotaAccounts
        let bridgeURL = store.quotaBridgeURL
        let initialEvents = store.calendarEvents

        let telemetry = SystemTelemetryService.shared.sampleNow()
        store.telemetry = telemetry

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
        async let eventsTask = CalendarService.fetchUpcomingSystemEvents(fallback: initialEvents)

        let (quotas, weather, events) = await (quotasTask, weatherTask, eventsTask)

        // Atomically merge freshly sampled runtime metrics into BOTH in-memory store and cross-process
        // App Group snapshot without overwriting any user edits made while requests were in-flight!
        store.applyRefreshedRuntimeData(
            telemetry: telemetry,
            refreshedQuotas: quotas,
            requestedBridgeURL: bridgeURL,
            weather: weather,
            weatherRequestedCity: initialWeather.cityName,
            calendarEvents: events
        )
    }
}
