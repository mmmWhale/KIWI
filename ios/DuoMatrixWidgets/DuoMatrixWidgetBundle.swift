import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Interactive AppIntent for One-Tap Home Screen AI Quota Refresh
public struct RefreshAIQuotaIntent: AppIntent {
    public static let title: LocalizedStringResource = "刷新 AI 平台额度"
    public static let description = IntentDescription("立即从配置的 API 平台同步余额并更新滑动窗口配额。")

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        let store = AppGroupStore.shared
        var keys: [UUID: String] = [:]
        for item in store.aiQuotas {
            if let k = store.readAPIKey(for: item.id) {
                keys[item.id] = k
            }
        }
        let updated = await AIQuotaService.shared.refreshAllQuotas(store.aiQuotas, apiKeys: keys)
        store.aiQuotas = updated
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: - DuoMatrix Widget Bundle (6 Desktop + Lock Screen + Inner XL Widgets)
@main
struct DuoMatrixWidgetBundle: WidgetBundle {
    var body: some Widget {
        AIQuotaMatrixWidget()
        VTimerCountdownWidget()
        DotMatrixCalendarWidget()
        SystemHardwareWidget()
        LiquidWeatherWidget()
        LargeFolderWidget()
    }
}
