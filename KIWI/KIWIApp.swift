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
        store.telemetry = SystemTelemetryService.shared.sampleNow()
        let quotas = await QuotaMonitorService.refreshAccounts(
            existing: store.quotaAccounts,
            bridgeURLString: store.quotaBridgeURL
        )
        let weather = await WeatherService.fetchWeather(
            cityName: store.weather.cityName,
            latitude: store.weather.latitude,
            longitude: store.weather.longitude,
            fallback: store.weather
        )
        let events = await CalendarService.fetchUpcomingSystemEvents(fallback: store.calendarEvents)

        store.quotaAccounts = quotas
        store.weather = weather
        store.calendarEvents = events
        store.saveAndReloadWidgets()
    }
}
