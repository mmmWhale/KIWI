import AppIntents
import Foundation

// MARK: - Per-Widget Style & AI Platform Selection (Swift 6 Strict Concurrency Safe `static let`)

public enum WidgetStyleOverride: String, AppEnum {
    case followApp = "followApp"
    case liquidGlass = "liquidGlass"
    case frostedBlur = "frostedBlur"
    case materialYou = "materialYou"
    case dotMatrixPure = "dotMatrixPure"

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "视觉风格")

    public static let caseDisplayRepresentations: [WidgetStyleOverride: DisplayRepresentation] = [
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

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "右侧周用形态")

    public static let caseDisplayRepresentations: [WidgetChartOverride: DisplayRepresentation] = [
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

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "AI 平台")

    public static let caseDisplayRepresentations: [WidgetAIPlatformOption: DisplayRepresentation] = [
        .antigravity: "Antigravity",
        .codex: "Codex",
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

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "平台展示模式")

    public static let caseDisplayRepresentations: [WidgetQuotaLayoutMode: DisplayRepresentation] = [
        .multiPlatform: "多平台同屏显示",
        .singlePlatform: "仅显示单个平台"
    ]
}

public enum WidgetResetTimeOverride: String, AppEnum {
    case followApp = "followApp"
    case show = "show"
    case hide = "hide"

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "额度重置时间")

    public static let caseDisplayRepresentations: [WidgetResetTimeOverride: DisplayRepresentation] = [
        .followApp: "跟随 KIWI 主应用",
        .show: "显示重置时间",
        .hide: "隐藏重置时间"
    ]
}

public enum WidgetDotColorOverride: String, AppEnum {
    case followApp = "followApp"
    case pureWhite = "pureWhite"
    case cyberCyan = "cyberCyan"
    case kiwiNeon = "kiwiNeon"
    case warmAmber = "warmAmber"
    case coralPulse = "coralPulse"
    case googleIris = "googleIris"
    case rosePink = "rosePink"
    case mintLime = "mintLime"

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "点阵颜色")

    public static let caseDisplayRepresentations: [WidgetDotColorOverride: DisplayRepresentation] = [
        .followApp: "跟随 KIWI 主应用",
        .pureWhite: "钻石纯白",
        .cyberCyan: "冰晶青",
        .kiwiNeon: "朱砂红",
        .warmAmber: "琥珀金",
        .coralPulse: "薄荷绿",
        .googleIris: "薰衣草紫",
        .rosePink: "樱花粉",
        .mintLime: "奇异果绿"
    ]
}

public enum WidgetCalendarTodoOverride: String, AppEnum {
    case followApp = "followApp"
    case show = "show"
    case hide = "hide"

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "日历待办提醒")

    public static let caseDisplayRepresentations: [WidgetCalendarTodoOverride: DisplayRepresentation] = [
        .followApp: "跟随 KIWI 主应用",
        .show: "中间显示待办提醒",
        .hide: "仅显示极简日历"
    ]
}

public enum WidgetSecondsOverride: String, AppEnum {
    case followApp = "followApp"
    case show = "show"
    case hide = "hide"

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "时间显示秒数")

    public static let caseDisplayRepresentations: [WidgetSecondsOverride: DisplayRepresentation] = [
        .followApp: "跟随 KIWI 主应用",
        .show: "显示秒数 (HH:mm:ss)",
        .hide: "隐藏秒数 (HH:mm)"
    ]
}

public enum WidgetQuotaValueOverride: String, AppEnum {
    case followAccount = "followAccount"
    case percentage = "percentage"
    case apiRemainingAmount = "apiRemain"
    case apiUsedAmount = "apiUsed"

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "额度数值方式")

    public static let caseDisplayRepresentations: [WidgetQuotaValueOverride: DisplayRepresentation] = [
        .followAccount: "跟随主应用账号设置",
        .percentage: "百分比 (%)",
        .apiRemainingAmount: "API 剩余金额 ($ / ¥)",
        .apiUsedAmount: "API 已用金额 ($ / ¥)"
    ]
}

public struct KIWIWidgetStyleIntent: WidgetConfigurationIntent {
    public static let title: LocalizedStringResource = "配置 KIWI 小组件"
    public static let description = IntentDescription("支持自定义点阵颜色、UI 视觉风格、时间秒数、点阵文字、同平台多账号序号及独立 Gist 地址")

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    @Parameter(title: "时间显示秒数", default: .followApp)
    public var secondsOverride: WidgetSecondsOverride

    @Parameter(title: "点阵文字内容 (点阵文字组件)", default: "")
    public var customDotText: String

    @Parameter(title: "日历中间显示待办提醒", default: .followApp)
    public var calendarTodoOverride: WidgetCalendarTodoOverride

    @Parameter(title: "展示模式", default: .multiPlatform)
    public var quotaLayoutMode: WidgetQuotaLayoutMode

    @Parameter(title: "AI 平台 (单平台模式)", default: .antigravity)
    public var platformOption: WidgetAIPlatformOption

    @Parameter(title: "额度数值方式 (% / API金额)", default: .followAccount)
    public var quotaValueOverride: WidgetQuotaValueOverride

    @Parameter(title: "独立 Gist 地址 (可选覆盖)", default: "")
    public var gistOverrideURL: String

    @Parameter(title: "显示额度重置时间", default: .followApp)
    public var resetTimeOverride: WidgetResetTimeOverride

    @Parameter(title: "右侧图表形态", default: .followApp)
    public var chartOverride: WidgetChartOverride

    @Parameter(title: "同平台账号/文件夹/倒计时序号 (1-6)", default: 1)
    public var slotIndex: Int

    public init() {}

    public func resolvedTheme(from base: KIWIThemeConfiguration) -> KIWIThemeConfiguration {
        var copy = base
        switch styleOverride {
        case .followApp: break
        case .liquidGlass: copy.style = .liquidGlass
        case .frostedBlur: copy.style = .frostedBlur
        case .materialYou: copy.style = .materialYou
        case .dotMatrixPure: copy.style = .dotMatrixPure
        }
        switch dotColorOverride {
        case .followApp: break
        case .pureWhite: copy.dotColor = .pureWhite
        case .cyberCyan: copy.dotColor = .cyberCyan
        case .kiwiNeon: copy.dotColor = .kiwiNeon
        case .warmAmber: copy.dotColor = .warmAmber
        case .coralPulse: copy.dotColor = .coralPulse
        case .googleIris: copy.dotColor = .googleIris
        case .rosePink: copy.dotColor = .rosePink
        case .mintLime: copy.dotColor = .mintLime
        }
        switch secondsOverride {
        case .followApp: break
        case .show: copy.showClockSeconds = true
        case .hide: copy.showClockSeconds = false
        }
        switch calendarTodoOverride {
        case .followApp: break
        case .show: copy.showCalendarTodos = true
        case .hide: copy.showCalendarTodos = false
        }
        switch chartOverride {
        case .followApp: break
        case .progressBar: copy.chartMode = .progressBar
        case .ring: copy.chartMode = .ring
        }
        switch resetTimeOverride {
        case .followApp: break
        case .show: copy.showQuotaResetTime = true
        case .hide: copy.showQuotaResetTime = false
        }
        return copy
    }

    public func applyQuotaValueOverride(to account: AIQuotaAccount) -> AIQuotaAccount {
        var copy = account
        switch quotaValueOverride {
        case .followAccount:
            break
        case .percentage:
            copy.valueDisplayMode = .percentage
        case .apiRemainingAmount:
            copy.valueDisplayMode = .apiRemainingAmount
        case .apiUsedAmount:
            copy.valueDisplayMode = .apiUsedAmount
        }
        return copy
    }
}
