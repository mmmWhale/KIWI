import AppIntents
import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Interactive Home Screen Widget Refresh Intent (iOS 17+)

public struct RefreshKIWIWidgetsIntent: AppIntent {
    public static var title: LocalizedStringResource = "刷新 KIWI 小组件状态"
    public static var description = IntentDescription("立即采样 CPU/内存并同步 Codex / Antigravity 额度与实时天气")

    public init() {}

    public func perform() async throws -> some IntentResult {
        var snapshot = KIWIStore.loadSnapshot()
        snapshot.telemetry = SystemTelemetryService.shared.sampleNow()
        snapshot.quotaAccounts = await QuotaMonitorService.refreshAccounts(
            existing: snapshot.quotaAccounts,
            bridgeURLString: snapshot.quotaBridgeURL
        )
        snapshot.weather = await WeatherService.fetchWeather(
            cityName: snapshot.weather.cityName,
            latitude: snapshot.weather.latitude,
            longitude: snapshot.weather.longitude,
            fallback: snapshot.weather
        )
        KIWIStore.persistSnapshot(snapshot)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        return .result()
    }
}
