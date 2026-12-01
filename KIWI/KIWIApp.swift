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

        let quotas = await QuotaMonitorService.refreshAccounts(
            existing: initialAccounts,
            bridgeURLString: bridgeURL
        )
        let weather = await WeatherService.fetchWeather(
            cityName: initialWeather.cityName,
            latitude: initialWeather.latitude,
            longitude: initialWeather.longitude,
            fallback: initialWeather
        )
        let events = await CalendarService.fetchUpcomingSystemEvents(fallback: initialEvents)

        // Persist latest user state first, then merge freshly sampled runtime metrics without clobbering edits!
        KIWIStore.persistSnapshot(store.currentSnapshot())
        let merged = KIWIStore.mergeAndPersistRuntimeData(
            telemetry: telemetry,
            refreshedQuotas: quotas,
            weather: weather,
            weatherRequestedCity: initialWeather.cityName,
            calendarEvents: events
        )
        store.applySnapshotFromDisk(merged)
        store.saveAndReloadWidgets()
    }
}
