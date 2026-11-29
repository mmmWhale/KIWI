import AppIntents
import Foundation

// MARK: - Per-Widget Long-Press Style & Chart Mode Configuration (iOS 17+ AppIntents)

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
        .frostedBlur: "高斯模糊毛玻璃",
        .materialYou: "Google MD3 动态色",
        .dotMatrixPure: "VTimer 纯粹点阵"
    ]
}

public enum WidgetChartOverride: String, AppEnum {
    case followApp = "followApp"
    case ring = "ring"
    case progressBar = "progressBar"
    case hybrid = "hybrid"

    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "图表形态"

    public static var caseDisplayRepresentations: [WidgetChartOverride: DisplayRepresentation] = [
        .followApp: "跟随 KIWI 主应用",
        .ring: "环形 UI (Ring)",
        .progressBar: "进度条 UI (Bar)",
        .hybrid: "环 + 进度条混合"
    ]
}

public struct KIWIWidgetStyleIntent: WidgetConfigurationIntent {
    public static var title: LocalizedStringResource = "配置 KIWI 小组件风格"
    public static var description = IntentDescription("可单独为该小组件指定 Liquid Glass、毛玻璃、Google MD3 风格与环形/进度条模式")

    @Parameter(title: "UI 风格", default: .followApp)
    public var styleOverride: WidgetStyleOverride

    @Parameter(title: "进度展示", default: .followApp)
    public var chartOverride: WidgetChartOverride

    @Parameter(title: "文件夹/倒计时序号 (1-3)", default: 1)
    public var slotIndex: Int

    public init() {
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
        case .ring: copy.chartMode = .ring
        case .progressBar: copy.chartMode = .progressBar
        case .hybrid: copy.chartMode = .hybrid
        }
        return copy
    }
}
