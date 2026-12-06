import AppIntents
import Foundation
#if canImport(AVFoundation)
import AVFoundation
#endif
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
            KIWIStore.shared.nowPlaying = merged.nowPlaying
            #if canImport(AVFoundation)
            KIWIFocusSoundEngine.shared.syncWithSnapshot(merged.nowPlaying)
            #endif
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWIWorkTimerWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWINowPlayingMatrixWidget")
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
            KIWIStore.shared.nowPlaying = merged.nowPlaying
            #if canImport(AVFoundation)
            KIWIFocusSoundEngine.shared.syncWithSnapshot(merged.nowPlaying)
            #endif
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWIWorkTimerWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWINowPlayingMatrixWidget")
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
            KIWIStore.shared.nowPlaying = merged.nowPlaying
            #if canImport(AVFoundation)
            KIWIFocusSoundEngine.shared.syncWithSnapshot(merged.nowPlaying)
            #endif
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWIWorkTimerWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWINowPlayingMatrixWidget")
        ControlCenter.shared.reloadAllControls()
        #endif
        return .result()
    }
}

// MARK: - Interactive Home Screen TODO Checklist Intents

public struct ToggleTodoItemIntent: AppIntent {
    public static let title: LocalizedStringResource = "勾选/取消待办事项"
    public static let description = IntentDescription("在桌面小组件上直接勾选完成或恢复待办事项")

    @Parameter(title: "待办 ID")
    public var todoID: String

    public init() {}

    public init(todoID: String) {
        self.todoID = todoID
    }

    public func perform() async throws -> some IntentResult {
        let updated = KIWIStore.toggleTodoItem(id: todoID)

        // Synchronize completion status directly back to Apple's System Reminders app via EventKit!
        if let toggledItem = updated.calendarEvents.first(where: { $0.id == todoID }),
           todoID.hasPrefix("rem-") {
            _ = await CalendarService.setSystemReminderCompletion(
                itemID: todoID,
                isCompleted: toggledItem.isCompleted
            )
        }

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.calendarEvents = updated.calendarEvents
            KIWIStore.shared.todoCompletionOverrides = updated.todoCompletionOverrides
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWITodoWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWICalendarWidget")
        #endif
        return .result()
    }
}

public struct PageTodoWidgetIntent: AppIntent {
    public static let title: LocalizedStringResource = "翻页查看待办事项"
    public static let description = IntentDescription("在桌面 TODO 小组件中切换上一页或下一页待办清单")

    @Parameter(title: "翻页步长")
    public var delta: Int

    @Parameter(title: "总页数")
    public var totalPages: Int

    public init() {}

    public init(delta: Int, totalPages: Int) {
        self.delta = delta
        self.totalPages = totalPages
    }

    public func perform() async throws -> some IntentResult {
        let updated = KIWIStore.pageTodoWidget(delta: delta, totalPages: totalPages)

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.todoWidgetPage = updated.todoWidgetPage
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWITodoWidget")
        #endif
        return .result()
    }
}

public struct ClearCompletedTodosIntent: AppIntent {
    public static let title: LocalizedStringResource = "清理已完成待办"
    public static let description = IntentDescription("一键移除所有已勾选完成的待办事项")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let updated = KIWIStore.clearCompletedTodos()

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.calendarEvents = updated.calendarEvents
            KIWIStore.shared.todoCompletionOverrides = updated.todoCompletionOverrides
            KIWIStore.shared.todoWidgetPage = updated.todoWidgetPage
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWITodoWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWICalendarWidget")
        #endif
        return .result()
    }
}

public struct RefreshTodoWidgetIntent: AppIntent {
    public static let title: LocalizedStringResource = "同步待办清单"
    public static let description = IntentDescription("立即与系统「提醒事项」同步最新待办并刷新桌面待办小组件")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let initial = KIWIStore.loadSnapshot()
        let events = await CalendarService.fetchUpcomingSystemEvents(
            fallback: initial.calendarEvents,
            requestAuthorizationIfNeeded: true
        )
        let merged = KIWIStore.mergeAndPersistRuntimeData(calendarEvents: events)

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.applyRuntimeFields(from: merged)
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWITodoWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWICalendarWidget")
        #endif
        return .result()
    }
}

// MARK: - Immediate Foreground Host Relay Intent (Enables Independent Per-Icon Launch on `.systemSmall` Folders!)

public struct KIWILaunchAppRelayIntent: AppIntent {
    public static let title: LocalizedStringResource = "极速打开文件夹应用"
    public static let description = IntentDescription("从桌面小号文件夹独立点击并极速拉起目标 URL Scheme 或快捷指令应用")
    public static let openAppWhenRun: Bool = true
    @available(iOS 26.0, *)
    public static var supportedModes: IntentModes { [.foreground(.immediate)] }
    public static let isDiscoverable: Bool = false

    @Parameter(title: "中转跳转地址")
    public var relayURLString: String

    public init() {
        self.relayURLString = ""
    }

    public init(relayURLString: String) {
        self.relayURLString = relayURLString
    }

    public func perform() async throws -> some IntentResult {
        #if !KIWI_WIDGET_EXTENSION
        let trimmed = relayURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        await MainActor.run {
            guard let url = URL(string: trimmed) else { return }
            if !KIWILaunchRelayCoordinator.shared.interceptIfNeeded(url) {
                KIWILaunchRelayCoordinator.shared.mountMainUIImmediate()
                KIWIStore.shared.handleIncomingURL(url)
            }
        }
        #endif
        return .result()
    }
}

// MARK: - Zero-Host-Wakeup Direct Universal Link Launch Intent (Dual-Target Registered!)
// IMPORTANT:
// 1. MUST be compiled into BOTH `KIWI` and `KIWIWidgets` (never `#if KIWI_WIDGET_EXTENSION`) so `KIWI.app/Metadata.appintents`
//    registers the intent for `appintentsd` / `chronod`!
// 2. Keep `openAppWhenRun = false` WITHOUT restricting `supportedModes = [.background]` so `KIWIWidgets` runs `perform()`
//    in-extension without waking `KIWI`, while `OpensIntent` (`OpenURLIntent(url)`) transitions directly into the target app!

public struct KIWILaunchUniversalLinkIntent: AppIntent {
    public static let title: LocalizedStringResource = "免唤醒直达应用"
    public static let description = IntentDescription("通过 Universal Link 在桌面小组件直接打开支持直跳的目标应用，无需唤醒宿主 KIWI")
    public static let openAppWhenRun: Bool = false
    public static let isDiscoverable: Bool = false

    @Parameter(title: "Universal Link")
    public var urlString: String

    public init() {
        self.urlString = ""
    }

    public init(urlString: String) {
        self.urlString = urlString
    }

    public func perform() async throws -> some IntentResult & OpensIntent {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           (scheme == "https" || scheme == "http") {
            return .result(opensIntent: OpenURLIntent(url))
        }
        return .result(opensIntent: OpenURLIntent(URL(string: "https://apps.apple.com/")!))
    }
}
