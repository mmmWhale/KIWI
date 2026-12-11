import AppIntents
import Foundation

// MARK: - Per-Widget Configuration Enums (Swift 6 Strict Concurrency Safe `static let`)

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

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "右侧图表形态")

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

public enum WidgetClockTicksOverride: String, AppEnum {
    case followApp = "followApp"
    case show = "show"
    case hide = "hide"

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "1–12点表盘刻度")

    public static let caseDisplayRepresentations: [WidgetClockTicksOverride: DisplayRepresentation] = [
        .followApp: "跟随 KIWI 主应用",
        .show: "显示 1–12 点数字刻度",
        .hide: "隐藏 1–12 点刻度"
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

public enum WidgetNowPlayingDeckOverride: String, AppEnum {
    case followApp = "followApp"
    case dualReelCassette = "dualReelCassette"
    case spectrumColumns = "spectrumColumns"

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "磁带机视觉样式")

    public static let caseDisplayRepresentations: [WidgetNowPlayingDeckOverride: DisplayRepresentation] = [
        .followApp: "跟随 KIWI 主应用",
        .dualReelCassette: "双转轮点阵磁带",
        .spectrumColumns: "7 行频谱柱矩阵"
    ]

    public var toDeckStyle: NowPlayingDeckStyle? {
        switch self {
        case .followApp: return nil
        case .dualReelCassette: return .dualReelCassette
        case .spectrumColumns: return .spectrumColumns
        }
    }
}

public enum WidgetMusicPlatformOverride: String, AppEnum {
    case followApp = "followApp"
    case appleMusic = "appleMusic"
    case qqMusic = "qqMusic"
    case netease = "netease"
    case sodaMusic = "sodaMusic"
    case spotify = "spotify"
    case kugou = "kugou"
    case cosmos = "cosmos"
    case youtubeMusic = "youtubeMusic"

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "音乐平台")

    public static let caseDisplayRepresentations: [WidgetMusicPlatformOverride: DisplayRepresentation] = [
        .followApp: "跟随 KIWI 主应用",
        .appleMusic: "Apple Music",
        .qqMusic: "QQ音乐",
        .netease: "网易云音乐",
        .sodaMusic: "汽水音乐",
        .spotify: "Spotify",
        .kugou: "酷狗音乐",
        .cosmos: "小宇宙",
        .youtubeMusic: "YouTube Music"
    ]

    public var toMusicPlatform: ThirdPartyMusicPlatform? {
        switch self {
        case .followApp: return nil
        case .appleMusic: return .appleMusic
        case .qqMusic: return .qqMusic
        case .netease: return .netease
        case .sodaMusic: return .sodaMusic
        case .spotify: return .spotify
        case .kugou: return .kugou
        case .cosmos: return .cosmos
        case .youtubeMusic: return .youtubeMusic
        }
    }
}

public enum WidgetAIPricingModeOverride: String, AppEnum {
    case followApp = "followApp"
    case officialTiers = "officialTiers"
    case quotaNews = "quotaNews"
    case tokenMarket = "tokenMarket"
    case mySubscriptions = "mySubscriptions"

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "价格行情模式")

    public static let caseDisplayRepresentations: [WidgetAIPricingModeOverride: DisplayRepresentation] = [
        .followApp: "跟随 KIWI 主应用",
        .officialTiers: "各区 AI 订阅行情",
        .quotaNews: "X 额度重置与快讯",
        .tokenMarket: "全球模型 API 实时单价",
        .mySubscriptions: "我的 AI 月度订阅账本"
    ]

    public var toPricingMode: AIPricingDisplayMode? {
        switch self {
        case .followApp: return nil
        case .officialTiers: return .officialTiers
        case .quotaNews: return .quotaNews
        case .tokenMarket: return .tokenMarket
        case .mySubscriptions: return .mySubscriptions
        }
    }
}

// MARK: - Dynamic Folder Name Entity (Fixes Stepper Stuck-at-6 Bug · Picks Any Folder by Real Name!)

public struct KIWIFolderWidgetEntity: AppEntity, Sendable {
    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "文件夹名称")
    public static let defaultQuery = KIWIFolderWidgetEntityQuery()

    public let id: String
    public let title: String
    public let subtitle: String

    public init(id: String, title: String, subtitle: String) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
    }

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(subtitle)"
        )
    }
}

public struct KIWIFolderWidgetEntityQuery: EntityQuery, Sendable {
    public init() {}

    private func buildEntities(
        from folders: [LauncherFolder],
        syncedMap: [String: SyncedFolderShortcutState]
    ) -> [KIWIFolderWidgetEntity] {
        let source = folders.isEmpty ? KIWIStore.defaultSnapshot().folders : folders
        return source.map { folder in
            let syncedState = syncedMap[folder.id.uuidString]
            let mergedCount = folder.applyingSyncedShortcuts(
                syncedState,
                presetLibrary: KIWIStore.presetAppLibrary
            ).folder.apps.count
            let syncedCount = syncedState?.items.count ?? 0
            let subtitle: String
            if syncedCount > 0 {
                subtitle = "\(folder.gridLayout.shortLabel) · \(mergedCount) 个应用（\(syncedCount) 桌面直达）"
            } else {
                subtitle = "\(folder.gridLayout.shortLabel) · \(mergedCount) 个应用"
            }
            return KIWIFolderWidgetEntity(
                id: folder.id.uuidString,
                title: folder.title,
                subtitle: subtitle
            )
        }
    }

    private func loadAllFolderEntitiesFromDisk() -> [KIWIFolderWidgetEntity] {
        let snap = KIWIStore.loadSnapshot()
        let syncedMap = KIWIStore.loadSyncedFolderShortcuts()
        return buildEntities(from: snap.folders, syncedMap: syncedMap)
    }

    private func loadAllFolderEntitiesReconciled() async -> [KIWIFolderWidgetEntity] {
        let snap = KIWIStore.loadSnapshot()
        let syncedMap: [String: SyncedFolderShortcutState]
        if #available(iOS 27.0, *) {
            syncedMap = await KIWIFolderShortcutSyncCoordinator.reconcile(
                snapshot: snap,
                currentConfig: nil,
                allowClearingCurrentFolder: false,
                notifyEvenIfUnchanged: false
            )
        } else {
            syncedMap = KIWIStore.loadSyncedFolderShortcuts()
        }
        return buildEntities(from: snap.folders, syncedMap: syncedMap)
    }

    public func entities(for identifiers: [String]) async throws -> [KIWIFolderWidgetEntity] {
        let all = loadAllFolderEntitiesFromDisk()
        var results: [KIWIFolderWidgetEntity] = []
        for rawID in identifiers {
            if let exact = all.first(where: { $0.id == rawID }) {
                results.append(exact)
            } else if let byTitle = all.first(where: { $0.title == rawID }) {
                results.append(byTitle)
            } else if rawID == "default", let first = all.first {
                results.append(first)
            }
        }
        return results
    }

    public func suggestedEntities() async throws -> [KIWIFolderWidgetEntity] {
        await loadAllFolderEntitiesReconciled()
    }

    public func defaultResult() async -> KIWIFolderWidgetEntity? {
        loadAllFolderEntitiesFromDisk().first
    }
}

public enum WidgetSystemShortcutMode: String, AppEnum {
    case smartHybrid = "smartHybrid"
    case shortcutsOnly = "shortcutsOnly"

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = TypeDisplayRepresentation(name: "直达槽位模式")

    public static let caseDisplayRepresentations: [WidgetSystemShortcutMode: DisplayRepresentation] = [
        .smartHybrid: "智能混合 (匹配文件夹图标 + 自动补位)",
        .shortcutsOnly: "仅展示所选直达项"
    ]
}

public struct KIWIAnyEquatableSendableBox: Sendable, Equatable {
    public let value: any Sendable
    private let isEqualClosure: @Sendable (any Sendable) -> Bool

    public init<T: Sendable & Equatable>(_ value: T) {
        self.value = value
        self.isEqualClosure = { other in
            guard let typed = other as? T else { return false }
            return value == typed
        }
    }

    public static func == (lhs: KIWIAnyEquatableSendableBox, rhs: KIWIAnyEquatableSendableBox) -> Bool {
        lhs.isEqualClosure(rhs.value)
    }
}

// MARK: - Unified Resolved Configuration Bridge (Shared by All Focused Widget Intents)

public struct KIWIResolvedWidgetConfig: Sendable, Equatable {
    public var styleOverride: WidgetStyleOverride = .followApp
    public var dotColorOverride: WidgetDotColorOverride = .followApp
    public var secondsOverride: WidgetSecondsOverride = .followApp
    public var ticksOverride: WidgetClockTicksOverride = .followApp
    public var customDotText: String = ""
    public var calendarTodoOverride: WidgetCalendarTodoOverride = .followApp
    public var quotaLayoutMode: WidgetQuotaLayoutMode = .multiPlatform
    public var platformOption: WidgetAIPlatformOption = .antigravity
    public var quotaValueOverride: WidgetQuotaValueOverride = .followAccount
    public var gistOverrideURL: String = ""
    public var resetTimeOverride: WidgetResetTimeOverride = .followApp
    public var chartOverride: WidgetChartOverride = .followApp
    public var slotIndex: Int = 1
    public var selectedFolderID: String? = nil
    public var selectedFolderTitle: String? = nil
    public var systemShortcutMode: WidgetSystemShortcutMode = .smartHybrid
    private var rawSystemShortcutsBox: KIWIAnyEquatableSendableBox? = nil
    private var rawLaunchShortcutBox: KIWIAnyEquatableSendableBox? = nil
    public var nowPlayingDeckOverride: WidgetNowPlayingDeckOverride = .followApp
    public var musicPlatformOverride: WidgetMusicPlatformOverride = .followApp
    public var aiPricingModeOverride: WidgetAIPricingModeOverride = .followApp

    @available(iOS 27.0, *)
    public var systemShortcuts: [SystemShortcut] {
        get { (rawSystemShortcutsBox?.value as? [SystemShortcut]) ?? [] }
        set { rawSystemShortcutsBox = newValue.isEmpty ? nil : KIWIAnyEquatableSendableBox(newValue) }
    }

    @available(iOS 27.0, *)
    public var launchShortcut: SystemShortcut? {
        get { rawLaunchShortcutBox?.value as? SystemShortcut }
        set { rawLaunchShortcutBox = newValue.map { KIWIAnyEquatableSendableBox($0) } }
    }

    public init(
        styleOverride: WidgetStyleOverride = .followApp,
        dotColorOverride: WidgetDotColorOverride = .followApp,
        secondsOverride: WidgetSecondsOverride = .followApp,
        ticksOverride: WidgetClockTicksOverride = .followApp,
        customDotText: String = "",
        calendarTodoOverride: WidgetCalendarTodoOverride = .followApp,
        quotaLayoutMode: WidgetQuotaLayoutMode = .multiPlatform,
        platformOption: WidgetAIPlatformOption = .antigravity,
        quotaValueOverride: WidgetQuotaValueOverride = .followAccount,
        gistOverrideURL: String = "",
        resetTimeOverride: WidgetResetTimeOverride = .followApp,
        chartOverride: WidgetChartOverride = .followApp,
        slotIndex: Int = 1,
        selectedFolderID: String? = nil,
        selectedFolderTitle: String? = nil,
        systemShortcutMode: WidgetSystemShortcutMode = .smartHybrid,
        nowPlayingDeckOverride: WidgetNowPlayingDeckOverride = .followApp,
        musicPlatformOverride: WidgetMusicPlatformOverride = .followApp,
        aiPricingModeOverride: WidgetAIPricingModeOverride = .followApp
    ) {
        self.styleOverride = styleOverride
        self.dotColorOverride = dotColorOverride
        self.secondsOverride = secondsOverride
        self.ticksOverride = ticksOverride
        self.customDotText = customDotText
        self.calendarTodoOverride = calendarTodoOverride
        self.quotaLayoutMode = quotaLayoutMode
        self.platformOption = platformOption
        self.quotaValueOverride = quotaValueOverride
        self.gistOverrideURL = gistOverrideURL
        self.resetTimeOverride = resetTimeOverride
        self.chartOverride = chartOverride
        self.slotIndex = max(1, slotIndex)
        self.selectedFolderID = selectedFolderID
        self.selectedFolderTitle = selectedFolderTitle
        self.systemShortcutMode = systemShortcutMode
        self.nowPlayingDeckOverride = nowPlayingDeckOverride
        self.musicPlatformOverride = musicPlatformOverride
        self.aiPricingModeOverride = aiPricingModeOverride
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
        switch dotColorOverride {
        case .followApp:
            break
        case .pureWhite:
            copy.dotColor = .pureWhite
            copy.accent = .pureMonochrome
        case .cyberCyan:
            copy.dotColor = .cyberCyan
            copy.accent = .cyberCyan
        case .kiwiNeon:
            copy.dotColor = .kiwiNeon
            copy.accent = .kiwiNeon
        case .warmAmber:
            copy.dotColor = .warmAmber
            copy.accent = .warmAmber
        case .coralPulse:
            copy.dotColor = .coralPulse
            copy.accent = .coralPulse
        case .googleIris:
            copy.dotColor = .googleIris
            copy.accent = .googleIris
        case .rosePink:
            copy.dotColor = .rosePink
        case .mintLime:
            copy.dotColor = .mintLime
        }
        switch secondsOverride {
        case .followApp: break
        case .show: copy.showClockSeconds = true
        case .hide: copy.showClockSeconds = false
        }
        switch ticksOverride {
        case .followApp: break
        case .show: copy.showClockTicks = true
        case .hide: copy.showClockTicks = false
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

public protocol KIWIWidgetConfigurableIntent: WidgetConfigurationIntent {
    var resolvedConfig: KIWIResolvedWidgetConfig { get }
}

// MARK: - 1. Appearance & Default-App Launch Intents (CPU/RAM · Minimal Battery · 9H Work Timer · Weather · Month/Day Calendar · TODO)

@available(iOS 27.0, *)
public struct KIWIAppearanceWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "组件外观与直达设置"
    public static let description = IntentDescription("自定义当前小组件的点击直达应用、UI 风格与点阵颜色")

    @Parameter(
        title: "点击直达应用 (默认: KIWI)",
        description: "可选：通过系统选择器绑定任意 App 或快捷指令，点击组件时通过 RunSystemShortcutIntent 零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

@available(iOS 27.0, *)
public struct KIWIWeatherWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "天气组件设置"
    public static let description = IntentDescription("默认点击打开系统天气，支持修改为任意天气应用或快捷指令，并自定义 UI 风格与点阵颜色")

    @Parameter(
        title: "点击直达应用 (默认: 天气)",
        description: "留空则默认打开系统「天气」；可修改绑定任意天气 App 或快捷指令实现零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

@available(iOS 27.0, *)
public struct KIWICalendarAppearanceWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "月历 / 当日日历设置"
    public static let description = IntentDescription("默认点击打开系统日历，支持修改为任意日历应用或快捷指令，并自定义 UI 风格与点阵颜色")

    @Parameter(
        title: "点击直达应用 (默认: 日历)",
        description: "留空则默认打开系统「日历」；可修改绑定任意日历 App 或快捷指令实现零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

@available(iOS 27.0, *)
public struct KIWITodoWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "TODO 待办组件设置"
    public static let description = IntentDescription("默认点击空白处打开系统提醒事项，支持修改为任意待办应用或快捷指令，并自定义 UI 风格与点阵颜色")

    @Parameter(
        title: "点击直达应用 (默认: 提醒事项)",
        description: "留空则默认打开系统「提醒事项」；可修改绑定任意待办 App 或快捷指令实现零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

// MARK: - 2. Clock & Pure Time Widget Intent

@available(iOS 27.0, *)
public struct KIWIClockWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "时钟组件设置"
    public static let description = IntentDescription("默认点击打开系统时钟，支持修改为任意应用或快捷指令，自定义表盘刻度、秒数显示、UI 风格与点阵颜色")

    @Parameter(
        title: "点击直达应用 (默认: 时钟)",
        description: "留空则默认打开系统「时钟」；可绑定系统时钟或任意闹钟/时间 App 实现零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "显示表盘刻度", default: .followApp)
    public var ticksOverride: WidgetClockTicksOverride

    @Parameter(title: "时间显示秒数", default: .followApp)
    public var secondsOverride: WidgetSecondsOverride

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride,
            secondsOverride: secondsOverride,
            ticksOverride: ticksOverride
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

// MARK: - 3. Dot-Matrix Text Widget Intent (Optional String prevents empty-field commit failures!)

@available(iOS 27.0, *)
public struct KIWIDotTextWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "点阵文字设置"
    public static let description = IntentDescription("自定义当前点阵文字内容、点击直达应用、UI 风格与点阵颜色")

    @Parameter(title: "点阵文字内容")
    public var customDotText: String?

    @Parameter(
        title: "点击直达应用 (默认: KIWI)",
        description: "可选：修改绑定任意 App 或快捷指令，点击点阵文字时直接零闪打开。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride,
            customDotText: customDotText ?? ""
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

// MARK: - 4. Calendar & To-Do Widget Intent

@available(iOS 27.0, *)
public struct KIWICalendarWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "日历组件设置"
    public static let description = IntentDescription("默认点击打开系统日历，支持修改为任意应用或快捷指令，自定义日历待办提醒开关、UI 风格与点阵颜色")

    @Parameter(
        title: "点击直达应用 (默认: 日历)",
        description: "留空则默认打开系统「日历」；可绑定系统日历或第三方日程 App 实现零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "中间显示待办提醒", default: .followApp)
    public var calendarTodoOverride: WidgetCalendarTodoOverride

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride,
            calendarTodoOverride: calendarTodoOverride
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

// MARK: - 5. Countdown Widget Intent

@available(iOS 27.0, *)
public struct KIWICountdownWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "倒计时组件设置"
    public static let description = IntentDescription("选择要展示的倒计时序号，支持修改点击直达应用，并自定义 UI 风格与点阵颜色")

    @Parameter(title: "倒计时序号", default: 1, controlStyle: .stepper, inclusiveRange: (1, 6))
    public var slotIndex: Int

    @Parameter(
        title: "点击直达应用 (默认: KIWI 倒计时)",
        description: "留空则默认打开 KIWI 倒计时页；可修改绑定任意 App 或快捷指令实现零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride,
            slotIndex: slotIndex
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

// MARK: - 6. Large Folder Widget Intent (Dynamic Folder Name Picker + iOS 27 Native Zero-Flash SystemShortcut Slots!)

@available(iOS 27.0, *)
public struct KIWIFolderWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "大文件夹设置"
    public static let description = IntentDescription("按文件夹名称选择要展示的大文件夹，支持绑定 iOS 27 原生零闪直达应用/快捷指令、UI 风格与图标主题色")

    @Parameter(title: "文件夹名称")
    public var folder: KIWIFolderWidgetEntity?

    @Parameter(
        title: "零闪直达应用 / 快捷指令",
        description: "可选：添加系统「打开 App」或快捷指令，微信/小红书/抖音/支付宝等均可 100% 免唤醒零闪直跳；未绑定项自动沿用文件夹配置。",
        size: IntentCollectionSize(min: 0, max: 16)
    )
    public var systemShortcuts: [SystemShortcut]?

    @Parameter(title: "直达槽位模式", default: .smartHybrid)
    public var systemShortcutMode: WidgetSystemShortcutMode

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "图标主题色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride,
            selectedFolderID: folder?.id,
            selectedFolderTitle: folder?.title,
            systemShortcutMode: systemShortcutMode
        )
        if let shortcuts = systemShortcuts, !shortcuts.isEmpty {
            config.systemShortcuts = shortcuts
        }
        return config
    }
}

// MARK: - 7. Dedicated Single-Platform AI Quota Intent (Antigravity / Codex / Claude Code)

@available(iOS 27.0, *)
public struct KIWISinglePlatformQuotaIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "AI 平台额度设置"
    public static let description = IntentDescription("选择同平台账号序号、额度数值方式、独立 Gist 地址、点击直达应用以及 UI 风格与点阵颜色")

    @Parameter(
        title: "点击直达应用 (默认: KIWI 额度)",
        description: "留空则默认打开 KIWI 额度页；可修改绑定 ChatGPT / Claude / 任意 App 实现零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "同平台账号序号", default: 1, controlStyle: .stepper, inclusiveRange: (1, 6))
    public var slotIndex: Int

    @Parameter(title: "额度数值方式", default: .followAccount)
    public var quotaValueOverride: WidgetQuotaValueOverride

    @Parameter(title: "显示额度重置时间", default: .followApp)
    public var resetTimeOverride: WidgetResetTimeOverride

    @Parameter(title: "右侧图表形态", default: .followApp)
    public var chartOverride: WidgetChartOverride

    @Parameter(title: "独立 Gist 地址 (可选)")
    public var gistOverrideURL: String?

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride,
            quotaLayoutMode: .singlePlatform,
            quotaValueOverride: quotaValueOverride,
            gistOverrideURL: gistOverrideURL ?? "",
            resetTimeOverride: resetTimeOverride,
            chartOverride: chartOverride,
            slotIndex: slotIndex
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

// MARK: - 8. Multi-Platform Combined AI Quota Intent

@available(iOS 27.0, *)
public struct KIWIMultiPlatformQuotaIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "多平台额度聚合设置"
    public static let description = IntentDescription("自定义点击直达应用、额度数值方式、重置时间、图表形态以及 UI 风格与点阵颜色")

    @Parameter(
        title: "点击直达应用 (默认: KIWI 额度)",
        description: "留空则默认打开 KIWI 额度页；可修改绑定任意 AI App 或快捷指令实现零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "额度数值方式", default: .followAccount)
    public var quotaValueOverride: WidgetQuotaValueOverride

    @Parameter(title: "显示额度重置时间", default: .followApp)
    public var resetTimeOverride: WidgetResetTimeOverride

    @Parameter(title: "右侧图表形态", default: .followApp)
    public var chartOverride: WidgetChartOverride

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride,
            quotaLayoutMode: .multiPlatform,
            quotaValueOverride: quotaValueOverride,
            resetTimeOverride: resetTimeOverride,
            chartOverride: chartOverride
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

// MARK: - 9. Flexible Single/Multi-Platform AI Quota Intent

@available(iOS 27.0, *)
public struct KIWIFlexQuotaWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "AI 额度灵活控件设置"
    public static let description = IntentDescription("切换多平台同屏或指定单个 AI 平台账号，支持修改点击直达应用、数值方式、UI 风格与点阵颜色")

    @Parameter(
        title: "点击直达应用 (默认: KIWI 额度)",
        description: "留空则默认打开 KIWI 额度页；可修改绑定任意 AI App 或快捷指令实现零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "展示模式", default: .multiPlatform)
    public var quotaLayoutMode: WidgetQuotaLayoutMode

    @Parameter(title: "AI 平台 (单平台模式)", default: .antigravity)
    public var platformOption: WidgetAIPlatformOption

    @Parameter(title: "同平台账号序号", default: 1, controlStyle: .stepper, inclusiveRange: (1, 6))
    public var slotIndex: Int

    @Parameter(title: "额度数值方式", default: .followAccount)
    public var quotaValueOverride: WidgetQuotaValueOverride

    @Parameter(title: "显示额度重置时间", default: .followApp)
    public var resetTimeOverride: WidgetResetTimeOverride

    @Parameter(title: "右侧图表形态", default: .followApp)
    public var chartOverride: WidgetChartOverride

    @Parameter(title: "独立 Gist 地址 (可选)")
    public var gistOverrideURL: String?

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride,
            quotaLayoutMode: quotaLayoutMode,
            platformOption: platformOption,
            quotaValueOverride: quotaValueOverride,
            gistOverrideURL: gistOverrideURL ?? "",
            resetTimeOverride: resetTimeOverride,
            chartOverride: chartOverride,
            slotIndex: slotIndex
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

// MARK: - 10. Now Playing & Focus Soundscape Tape Deck Widget Intent

@available(iOS 27.0, *)
public struct KIWINowPlayingWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "点阵磁带与专注声景设置"
    public static let description = IntentDescription("自动适配当前系统与第三方音乐播放暂停，支持修改点击直达音乐应用、磁带样式、UI 风格与点阵颜色")

    @Parameter(
        title: "点击直达应用 (默认: Apple Music / 音乐)",
        description: "留空则默认按当前声源跳转音乐页/Apple Music；可修改绑定 QQ音乐 / 网易云 / Spotify 等实现零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "磁带机样式", default: .followApp)
    public var deckOverride: WidgetNowPlayingDeckOverride

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride,
            nowPlayingDeckOverride: deckOverride
        )
        config.launchShortcut = launchShortcut
        return config
    }
}

// MARK: - 11. AI Subscription & Live Token Market Pricing Widget Intent

@available(iOS 27.0, *)
public struct KIWIAIPricingWidgetIntent: KIWIWidgetConfigurableIntent {
    public static let title: LocalizedStringResource = "AI 订阅价格行情设置"
    public static let description = IntentDescription("选择主流订阅行情、全球模型 API 单价或个人月供账本，支持修改点击直达应用、UI 风格与点阵颜色")

    @Parameter(
        title: "点击直达应用 (默认: KIWI 行情)",
        description: "留空则默认打开 KIWI 价格行情页；可修改绑定任意 App 或快捷指令实现零闪直跳。"
    )
    public var launchShortcut: SystemShortcut?

    @Parameter(title: "行情模式", default: .followApp)
    public var pricingModeOverride: WidgetAIPricingModeOverride

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "点阵颜色", default: .followApp)
    public var dotColorOverride: WidgetDotColorOverride

    public init() {}

    public var resolvedConfig: KIWIResolvedWidgetConfig {
        var config = KIWIResolvedWidgetConfig(
            styleOverride: styleOverride,
            dotColorOverride: dotColorOverride,
            aiPricingModeOverride: pricingModeOverride
        )
        config.launchShortcut = launchShortcut
        return config
    }
}
