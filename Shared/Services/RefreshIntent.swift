import AppIntents
import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Interactive Home Screen Widget Refresh Intents (Parallel Fetch + Atomic Cross-Process Merge)

public struct RefreshKIWIWidgetsIntent: AppIntent {
    public static let title: LocalizedStringResource = "刷新 KIWI 小组件状态"
    public static let description = IntentDescription("立即采样 CPU/内存并并发同步 Codex / Antigravity 额度与实时天气")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let initial = KIWIStore.loadSnapshot()
        let requestedCity = initial.weather.cityName

        async let telemetryTask = SystemTelemetryService.shared.sampleLiveAsync()
        async let quotasTask = QuotaMonitorService.refreshAccounts(
            existing: initial.quotaAccounts,
            bridgeURLString: initial.quotaBridgeURL
        )
        async let weatherTask = WeatherService.fetchWeather(
            cityName: initial.weather.cityName,
            latitude: initial.weather.latitude,
            longitude: initial.weather.longitude,
            fallback: initial.weather
        )
        async let eventsTask = CalendarService.fetchUpcomingSystemEvents(fallback: initial.calendarEvents)

        let (telemetry, quotas, weather, events) = await (telemetryTask, quotasTask, weatherTask, eventsTask)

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

public struct RefreshWeatherWidgetIntent: AppIntent {
    public static let title: LocalizedStringResource = "刷新 KIWI 天气小组件"
    public static let description = IntentDescription("立即拉取当前所选城市的最新实时天气")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let initial = KIWIStore.loadSnapshot()
        let requestedCity = initial.weather.cityName

        let freshWeather = await WeatherService.fetchWeather(
            cityName: initial.weather.cityName,
            latitude: initial.weather.latitude,
            longitude: initial.weather.longitude,
            fallback: initial.weather
        )

        let merged = KIWIStore.mergeAndPersistRuntimeData(
            weather: freshWeather,
            weatherRequestedCity: requestedCity
        )

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.applyRuntimeFields(
                from: merged,
                weatherRequestedCity: requestedCity
            )
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWIWeatherWidget")
        #endif
        return .result()
    }
}

public struct RefreshQuotaWidgetIntent: AppIntent {
    public static let title: LocalizedStringResource = "刷新 KIWI AI 额度小组件"
    public static let description = IntentDescription("立即同步 Codex / Claude / Antigravity 最新配额")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let initial = KIWIStore.loadSnapshot()

        let quotas = await QuotaMonitorService.refreshAccounts(
            existing: initial.quotaAccounts,
            bridgeURLString: initial.quotaBridgeURL
        )

        let merged = KIWIStore.mergeAndPersistRuntimeData(
            refreshedQuotas: quotas,
            requestedBridgeURL: initial.quotaBridgeURL
        )

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.applyRuntimeFields(
                from: merged,
                requestedBridgeURL: initial.quotaBridgeURL
            )
        }
        #endif

        #if canImport(WidgetKit)
        for kind in [
            "KIWICodexWidget",
            "KIWIAntigravityWidget",
            "KIWIClaudeWidget",
            "KIWIQuotaWidget",
            "KIWIMultiPlatformWidget"
        ] {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
        #endif
        return .result()
    }
}

public struct RefreshTelemetryWidgetIntent: AppIntent {
    public static let title: LocalizedStringResource = "刷新 KIWI CPU/内存小组件"
    public static let description = IntentDescription("立即执行 Mach 内核实时两点采样并更新桌面 CPU/RAM 占用")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let liveTelemetry = await SystemTelemetryService.shared.sampleLiveAsync()
        let merged = KIWIStore.mergeAndPersistRuntimeData(telemetry: liveTelemetry)

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.applyRuntimeFields(from: merged)
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWISystemWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWIBatteryWidget")
        #endif
        return .result()
    }
}

// MARK: - Custom-Duration Work Countdown Widget & Lock Screen Control Intents

public struct StartWorkTimerIntent: AppIntent {
    public static let title: LocalizedStringResource = "开始工作倒计时"
    public static let description = IntentDescription("按已设置的时长立即启动工作倒计时并同步更新桌面与锁屏小组件")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let now = Date()
        let savedDuration = max(60, KIWIStore.loadSnapshot().workTimer.durationSeconds)
        let newState = WorkTimerState(
            isRunning: true,
            startDate: now,
            targetEndDate: now.addingTimeInterval(savedDuration),
            durationSeconds: savedDuration
        )
        let merged = KIWIStore.updateWorkTimer(newState)

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.workTimer = merged.workTimer
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWIWorkTimerWidget")
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
        return .result()
    }
}

public struct ResetWorkTimerIntent: AppIntent {
    public static let title: LocalizedStringResource = "重置工作倒计时"
    public static let description = IntentDescription("停止并重置工作倒计时（保留自定义时长）")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let savedDuration = max(60, KIWIStore.loadSnapshot().workTimer.durationSeconds)
        let resetState = WorkTimerState(
            isRunning: false,
            startDate: nil,
            targetEndDate: nil,
            durationSeconds: savedDuration
        )
        let merged = KIWIStore.updateWorkTimer(resetState)

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.workTimer = merged.workTimer
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWIWorkTimerWidget")
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
        return .result()
    }
}

@available(iOS 18.0, *)
public struct ToggleWorkTimerControlIntent: SetValueIntent {
    public static let title: LocalizedStringResource = "工作倒计时开关"
    public static let description = IntentDescription("点击按已设置时长开始工作倒计时，再次点击可结束并重置")

    @Parameter(title: "正在计时")
    public var value: Bool

    public init() {}

    public init(value: Bool) {
        self.value = value
    }

    public func perform() async throws -> some IntentResult {
        let now = Date()
        let savedDuration = max(60, KIWIStore.loadSnapshot().workTimer.durationSeconds)
        let newState: WorkTimerState
        if value {
            newState = WorkTimerState(
                isRunning: true,
                startDate: now,
                targetEndDate: now.addingTimeInterval(savedDuration),
                durationSeconds: savedDuration
            )
        } else {
            newState = WorkTimerState(
                isRunning: false,
                startDate: nil,
                targetEndDate: nil,
                durationSeconds: savedDuration
            )
        }
        let merged = KIWIStore.updateWorkTimer(newState)

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.workTimer = merged.workTimer
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWIWorkTimerWidget")
        ControlCenter.shared.reloadAllControls()
        #endif
        return .result()
    }
}
