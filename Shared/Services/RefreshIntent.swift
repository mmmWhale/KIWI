import AppIntents
import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Interactive Home Screen Widget Refresh Intent (Atomic Field Merge + Main App Sync)

public struct RefreshKIWIWidgetsIntent: AppIntent {
    public static let title: LocalizedStringResource = "刷新 KIWI 小组件状态"
    public static let description = IntentDescription("立即采样 CPU/内存并同步 Codex / Antigravity 额度与实时天气")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let initial = KIWIStore.loadSnapshot()
        let requestedCity = initial.weather.cityName

        let telemetry = SystemTelemetryService.shared.sampleNow()
        let quotas = await QuotaMonitorService.refreshAccounts(
            existing: initial.quotaAccounts,
            bridgeURLString: initial.quotaBridgeURL
        )
        let weather = await WeatherService.fetchWeather(
            cityName: initial.weather.cityName,
            latitude: initial.weather.latitude,
            longitude: initial.weather.longitude,
            fallback: initial.weather
        )
        let events = await CalendarService.fetchUpcomingSystemEvents(fallback: initial.calendarEvents)

        // Atomically merge ONLY sampled runtime fields into the LATEST cross-process coordinated
        // snapshot so user edits made during async network awaits are never overwritten!
        let merged = KIWIStore.mergeAndPersistRuntimeData(
            telemetry: telemetry,
            refreshedQuotas: quotas,
            requestedBridgeURL: initial.quotaBridgeURL,
            weather: weather,
            weatherRequestedCity: requestedCity,
            calendarEvents: events
        )

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.applyRuntimeFields(
                from: merged,
                requestedBridgeURL: initial.quotaBridgeURL,
                weatherRequestedCity: requestedCity
            )
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        return .result()
    }
}
