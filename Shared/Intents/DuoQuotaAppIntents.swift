import AppIntents
import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Widget Preset Entity for AppIntentConfiguration

public struct WidgetPresetEntity: AppEntity, Identifiable, Sendable {
    public static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "点阵组件预设")
    public static var defaultQuery = WidgetPresetEntityQuery()

    public var id: String
    public var title: String
    public var subtitle: String

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(subtitle)")
    }

    public init(from preset: WidgetPreset) {
        self.id = preset.id
        self.title = preset.title
        self.subtitle = "\(preset.primaryProvider.displayName) · \(preset.pixelStyle.title)"
    }
}

public struct WidgetPresetEntityQuery: EntityQuery {
    public init() {}

    public func entities(for identifiers: [WidgetPresetEntity.ID]) async throws -> [WidgetPresetEntity] {
        let all = SharedQuotaStore.shared.loadPresets()
        return all.filter { identifiers.contains($0.id) }.map(WidgetPresetEntity.init(from:))
    }

    public func suggestedEntities() async throws -> [WidgetPresetEntity] {
        SharedQuotaStore.shared.loadPresets().map(WidgetPresetEntity.init(from:))
    }

    public func defaultResult() async -> WidgetPresetEntity? {
        SharedQuotaStore.shared.loadPresets().first.map(WidgetPresetEntity.init(from:))
    }
}

public struct SelectQuotaPresetIntent: WidgetConfigurationIntent {
    public static var title: LocalizedStringResource = "配置点阵额度组件"
    public static var description = IntentDescription("选择要在小组件展示的 Codex / Gemini 点阵样式与时间流逝模板。")

    @Parameter(title: "组件样式预设")
    public var preset: WidgetPresetEntity?

    public init() {}
}

// MARK: - Interactive Home Screen Refresh Intent (iOS 17–27)

public struct RefreshAllQuotasIntent: AppIntent {
    public static var title: LocalizedStringResource = "刷新 AI 5h/周额度"
    public static var description = IntentDescription("立即通过已保存的登录态或 Token 拉取 Codex、Gemini、Claude 最新额度并刷新点阵组件。")

    public init() {}

    public func perform() async throws -> some IntentResult {
        var current = SharedQuotaStore.shared.loadSnapshots()
        for provider in AIProvider.allCases {
            let cred = SharedKeychainStore.loadCredential(for: provider)
            if let snap = try? await QuotaNetworkService.shared.fetchSnapshot(for: provider, credential: cred) {
                current[provider] = snap
            }
        }
        SharedQuotaStore.shared.saveSnapshots(current, reloadWidgets: true)
        return .result()
    }
}
