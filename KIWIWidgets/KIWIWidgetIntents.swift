import AppIntents
import Foundation

// MARK: - Per-Widget Style & AI Platform Selection (iOS 17 - iOS 27 AppIntents)

public enum WidgetStyleOverride: String, AppEnum {
    case followApp = "followApp"
    case liquidGlass = "liquidGlass"
    case frostedBlur = "frostedBlur"
    case materialYou = "materialYou"
    case dotMatrixPure = "dotMatrixPure"

    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "视觉风格"

    public static var caseDisplayRepresentations: [WidgetStyleOverride: DisplayRepresentation] = [
        .followApp: "跟随 KIWI 主应用",
        .liquidGlass: "Liquid Glass 极透明",
        .frostedBlur: "高斯磨砂毛玻璃",
        .materialYou: "Google MD3 动态色",
        .dotMatrixPure: "纯粹点阵极简"
    ]
}

public enum WidgetChartOverride: String, AppEnum {
    case followApp = "followApp"
    case progressBar = "progressBar"
    case ring = "ring"

    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "右侧周用形态"

    public static var caseDisplayRepresentations: [WidgetChartOverride: DisplayRepresentation] = [
        .followApp: "圆点矩形点阵 (默认)",
        .progressBar: "圆点矩形点阵",
        .ring: "精密刻度圆环"
    ]
}

public enum WidgetAIPlatformOption: String, AppEnum {
    case antigravity = "antigravity"
    case codex = "codex"
    case claudeCode = "claudeCode"
    case cursor = "cursor"
    case openRouter = "openRouter"
    case deepSeek = "deepSeek"

    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "AI 平台"

    public static var caseDisplayRepresentations: [WidgetAIPlatformOption: DisplayRepresentation] = [
        .antigravity: "Antigravity",
        .codex: "OpenAI Codex",
        .claudeCode: "Claude Code",
        .cursor: "Cursor Pro",
        .openRouter: "OpenRouter",
        .deepSeek: "DeepSeek API"
    ]

    public var toModelPlatform: AIQuotaPlatform {
        AIQuotaPlatform(rawValue: rawValue) ?? .antigravity
    }
}

public enum WidgetQuotaLayoutMode: String, AppEnum {
    case multiPlatform = "multiPlatform"
    case singlePlatform = "singlePlatform"

    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "平台展示模式"

    public static var caseDisplayRepresentations: [WidgetQuotaLayoutMode: DisplayRepresentation] = [
        .multiPlatform: "多平台同屏显示",
        .singlePlatform: "仅显示单个平台"
    ]
}

public struct KIWIWidgetStyleIntent: WidgetConfigurationIntent {
    public static var title: LocalizedStringResource = "配置 KIWI 小组件"
    public static var description = IntentDescription("可选择单平台独立显示或多平台同屏聚合，并自定义玻璃材质风格")

    @Parameter(title: "展示模式", default: .multiPlatform)
    public var quotaLayoutMode: WidgetQuotaLayoutMode

    @Parameter(title: "AI 平台 (单平台模式)", default: .antigravity)
    public var platformOption: WidgetAIPlatformOption

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "右侧图表形态", default: .followApp)
    public var chartOverride: WidgetChartOverride

    @Parameter(title: "文件夹/倒计时序号 (1-3)", default: 1)
    public var slotIndex: Int

    public init() {
        self.quotaLayoutMode = .multiPlatform
        self.platformOption = .antigravity
        self.styleOverride = .followApp
        self.chartOverride = .followApp
        self.slotIndex = 1
    }

    public func resolvedTheme(from base: KIWIThemeConfiguration) -> KIWIThemeConfiguration {
        var copy = base
        switch styleOverride {
        case .followApp: break
        case .liquidGlass: copy.style = .liquidGlass
        case .frostedBlur: copy.style = .frostedBlur
        case .materialYou: copy.style = .materialYou
        case .dotMatrixPure: copy.style = .dotMatrixPure
        }
        switch chartOverride {
        case .followApp: break
        case .progressBar: copy.chartMode = .progressBar
        case .ring: copy.chartMode = .ring
        }
        return copy
    }
}
