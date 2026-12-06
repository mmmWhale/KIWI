import SwiftUI

// MARK: - 4 Signature Design Languages (iOS 27 Liquid Glass · Frosted Blur · Google MD3 · Pure Dot-Matrix)

public enum KIWIVisualStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case liquidGlass = "liquidGlass"
    case frostedBlur = "frostedBlur"
    case materialYou = "materialYou"
    case dotMatrixPure = "dotMatrixPure"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .liquidGlass:
            return "Liquid Glass 极透明"
        case .frostedBlur:
            return "高斯磨砂毛玻璃"
        case .materialYou:
            return "Google MD3 动态色"
        case .dotMatrixPure:
            return "纯粹点阵极简"
        }
    }

    public var shortName: String {
        switch self {
        case .liquidGlass: return "Liquid Glass"
        case .frostedBlur: return "高斯毛玻璃"
        case .materialYou: return "Google MD3"
        case .dotMatrixPure: return "纯粹点阵"
        }
    }

    public var subtitle: String {
        switch self {
        case .liquidGlass:
            return "iOS 27 光学折射极透玻璃 · 135° 棱镜高光描边 · 全透壁纸景深"
        case .frostedBlur:
            return "高饱和度高斯模糊柔光散射 · 空间磨砂质感与柔和内发光"
        case .materialYou:
            return "Material You Expressive 动态色板 · 胶囊断点轨道 · 圆润色块容器"
        case .dotMatrixPure:
            return "极夜微点矩阵底纹 · 辉光点阵数字与高对比刻度焦点"
        }
    }

    public var iconName: String {
        switch self {
        case .liquidGlass: return "drop.halffull"
        case .frostedBlur: return "rectangle.portrait.on.rectangle.portrait.angled"
        case .materialYou: return "swatchpalette.fill"
        case .dotMatrixPure: return "circle.grid.3x3.fill"
        }
    }
}

// MARK: - Progress Geometry (2D Dot Matrix / Vertical Capsules / Slashes)

public enum KIWITimeBlockShape: String, Codable, CaseIterable, Identifiable, Sendable {
    case dotMatrix = "dotMatrix"
    case capsule = "capsule"
    case slash = "slash"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dotMatrix: return "二维圆点矩阵"
        case .capsule: return "竖向胶囊"
        case .slash: return "斜线刻度"
        }
    }
}

// MARK: - Metric Visualization Mode (Precision Ring vs 2D Matrix/Bar)

public enum KIWIMetricChartMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case progressBar = "progressBar"
    case ring = "ring"
    case hybrid = "hybrid"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .progressBar: return "矩阵 / 进度条"
        case .ring: return "精密圆环"
        case .hybrid: return "环 + 矩阵组合"
        }
    }

    public var iconName: String {
        switch self {
        case .progressBar: return "circle.grid.3x3.fill"
        case .ring: return "circle.dotted.circle"
        case .hybrid: return "gauge.with.dots.needle.67percent"
        }
    }
}

// MARK: - Luminous Accent Palettes (Optimized for Crystal Glass & Phosphor Glow)

public enum KIWIAccentPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case cyberCyan = "cyberCyan"           // Ice Crystal Cyan (#5CE1E6) - Hero transparent glow!
    case kiwiNeon = "kiwiNeon"             // Vermilion Signal (#FF453A)
    case pureMonochrome = "pureMonochrome" // Pure Diamond White (#FFFFFF)
    case warmAmber = "warmAmber"           // Nixie Tube Amber (#FFB340)
    case googleIris = "googleIris"         // Material You Lavender (#D0BCFF)
    case coralPulse = "coralPulse"         // Emerald Mint (#34D399)

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cyberCyan: return "冰晶辉光青"
        case .kiwiNeon: return "朱砂信号红"
        case .pureMonochrome: return "钻石纯白光"
        case .warmAmber: return "辉光管琥珀"
        case .googleIris: return "MD3 薰衣草紫"
        case .coralPulse: return "翡翠薄荷绿"
        }
    }

    public var primaryColor: Color {
        switch self {
        case .cyberCyan: return Color(red: 0.36, green: 0.88, blue: 0.96)      // #5CE1F5
        case .kiwiNeon: return Color(red: 1.00, green: 0.30, blue: 0.25)       // #FF4D40
        case .pureMonochrome: return Color(red: 0.98, green: 0.99, blue: 1.00) // #FAFCFF
        case .warmAmber: return Color(red: 1.00, green: 0.70, blue: 0.25)      // #FFB340
        case .googleIris: return Color(red: 0.82, green: 0.74, blue: 1.00)     // #D0BCFF
        case .coralPulse: return Color(red: 0.22, green: 0.86, blue: 0.62)     // #38DC9E
        }
    }

    public var hexString: String {
        switch self {
        case .cyberCyan: return "#5CE1F5"
        case .kiwiNeon: return "#FF4D40"
        case .pureMonochrome: return "#FAFCFF"
        case .warmAmber: return "#FFB340"
        case .googleIris: return "#D0BCFF"
        case .coralPulse: return "#38DC9E"
        }
    }

    public var secondaryColor: Color {
        switch self {
        case .cyberCyan: return Color(red: 0.68, green: 0.95, blue: 1.00)
        case .kiwiNeon: return Color(red: 1.00, green: 0.65, blue: 0.58)
        case .pureMonochrome: return Color(red: 0.72, green: 0.86, blue: 1.00)
        case .warmAmber: return Color(red: 1.00, green: 0.88, blue: 0.58)
        case .googleIris: return Color(red: 0.92, green: 0.88, blue: 1.00)
        case .coralPulse: return Color(red: 0.68, green: 0.96, blue: 0.84)
        }
    }

    public var md3SurfaceContainer: Color {
        switch self {
        case .googleIris: return Color(red: 0.16, green: 0.14, blue: 0.24)
        case .cyberCyan: return Color(red: 0.08, green: 0.17, blue: 0.23)
        case .kiwiNeon: return Color(red: 0.21, green: 0.12, blue: 0.13)
        case .warmAmber: return Color(red: 0.20, green: 0.16, blue: 0.09)
        case .coralPulse: return Color(red: 0.09, green: 0.19, blue: 0.16)
        case .pureMonochrome: return Color(red: 0.15, green: 0.16, blue: 0.19)
        }
    }

    public var md3SecondaryContainer: Color {
        switch self {
        case .googleIris: return Color(red: 0.34, green: 0.28, blue: 0.52)
        case .cyberCyan: return Color(red: 0.14, green: 0.34, blue: 0.45)
        case .kiwiNeon: return Color(red: 0.42, green: 0.21, blue: 0.21)
        case .warmAmber: return Color(red: 0.41, green: 0.31, blue: 0.14)
        case .coralPulse: return Color(red: 0.15, green: 0.36, blue: 0.29)
        case .pureMonochrome: return Color(red: 0.28, green: 0.29, blue: 0.35)
        }
    }
}

// MARK: - Independent Dot-Matrix LED Color Presets (Global & Per-Widget Customizable)

public enum KIWIDotColorPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto = "auto"
    case pureWhite = "pureWhite"
    case cyberCyan = "cyberCyan"
    case kiwiNeon = "kiwiNeon"
    case warmAmber = "warmAmber"
    case coralPulse = "coralPulse"
    case googleIris = "googleIris"
    case rosePink = "rosePink"
    case mintLime = "mintLime"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "跟随风格"
        case .pureWhite: return "钻石纯白"
        case .cyberCyan: return "冰晶青"
        case .kiwiNeon: return "朱砂红"
        case .warmAmber: return "琥珀金"
        case .coralPulse: return "薄荷绿"
        case .googleIris: return "薰衣草紫"
        case .rosePink: return "樱花粉"
        case .mintLime: return "奇异果绿"
        }
    }

    public var color: Color {
        switch self {
        case .auto, .pureWhite: return Color(red: 0.99, green: 0.995, blue: 1.00)
        case .cyberCyan: return Color(red: 0.36, green: 0.88, blue: 0.96)
        case .kiwiNeon: return Color(red: 1.00, green: 0.32, blue: 0.27)
        case .warmAmber: return Color(red: 1.00, green: 0.72, blue: 0.26)
        case .coralPulse: return Color(red: 0.22, green: 0.88, blue: 0.64)
        case .googleIris: return Color(red: 0.82, green: 0.74, blue: 1.00)
        case .rosePink: return Color(red: 1.00, green: 0.48, blue: 0.72)
        case .mintLime: return Color(red: 0.78, green: 1.00, blue: 0.32)
        }
    }
}

// MARK: - iPhone Duo Foldable Posture Modes (Outer 5.4" · Unfolded 7.6" Book · 90° Tabletop Flex)

public enum iPhoneDuoPosture: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto = "auto"
    case unfoldedInner = "unfoldedInner"   // 7.6-inch Unfolded Dual-Pane Book Canvas
    case foldedOuter = "foldedOuter"       // 5.4-inch Folded Compact Outer Screen
    case tabletopFlex = "tabletopFlex"     // 90°-120° Half-Folded Desk Stand (Upper HUD + Lower Touch Deck)

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "自动感知形态"
        case .unfoldedInner: return "7.6″ 展开双屏"
        case .foldedOuter: return "5.4″ 闭合外屏"
        case .tabletopFlex: return "悬停支架态"
        }
    }

    public var symbolName: String {
        switch self {
        case .auto: return "sparkles.rectangle.stack"
        case .unfoldedInner: return "rectangle.split.2x1.fill"
        case .foldedOuter: return "iphone"
        case .tabletopFlex: return "laptopcomputer"
        }
    }
}

// MARK: - Unified Design Tokens (1:1 Locked Dot-Matrix Pitch & Strict Typography Scale)

public enum KIWIDesignTokens {
    // Standard Card Matrix Grid (7 rows shared 1:1 by Left 5H Font & Right Full-Span Matrix!)
    public static let matrixRows: Int = 7
    public static let stdDotSize: CGFloat = 4.0
    public static let stdDotGap: CGFloat = 1.5
    public static let stdMatrixHeight: CGFloat = CGFloat(matrixRows) * stdDotSize + CGFloat(matrixRows - 1) * stdDotGap // 37.0pt

    // Compact / Multi-Platform Card Matrix Grid (7 rows shared 1:1!)
    public static let compactDotSize: CGFloat = 3.2
    public static let compactDotGap: CGFloat = 1.25
    public static let compactMatrixHeight: CGFloat = CGFloat(matrixRows) * compactDotSize + CGFloat(matrixRows - 1) * compactDotGap // 29.9pt

    // Small Card Matrix Grid (sized cleanly so 3-char left readout stays left of 50% centerline!)
    public static let smallDotSize: CGFloat = 2.6
    public static let smallDotGap: CGFloat = 1.0
    public static let smallMatrixHeight: CGFloat = CGFloat(matrixRows) * smallDotSize + CGFloat(matrixRows - 1) * smallDotGap // 24.2pt

    // Strict Unified Font Sizes Across All Cards & Views
    public static let pageTitleFont: Font = .system(size: 20, weight: .bold, design: .rounded)
    public static let sectionTitleFont: Font = .system(size: 14, weight: .semibold, design: .rounded)
    public static let pillFont: Font = .system(size: 12, weight: .medium, design: .rounded)
    public static let pillActiveFont: Font = .system(size: 12, weight: .semibold, design: .rounded)

    // Inside Every Widget Card:
    public static let cardTitleFont: Font = .system(size: 13, weight: .semibold, design: .rounded)
    public static let cardTrailingLabelFont: Font = .system(size: 12, weight: .medium, design: .rounded)
    public static let cardTrailingValueFont: Font = .system(size: 12, weight: .semibold, design: .monospaced)
    public static let cardCaptionFont: Font = .system(size: 11, weight: .medium, design: .monospaced)
    public static let appLabelFont: Font = .system(size: 11, weight: .medium, design: .rounded)

    public static let cardPadding: CGFloat = 20
    public static let smallCardPadding: CGFloat = 16
    public static let cardCornerRadius: CGFloat = 28
}

// MARK: - Global Theme Configuration

public struct KIWIThemeConfiguration: Codable, Equatable, Sendable {
    public var style: KIWIVisualStyle
    public var accent: KIWIAccentPreset
    /// Dot-matrix LED foreground color (defaults to `.auto`: white on glass/frosted/pure, accent on MD3; customizable globally or per widget)
    public var dotColor: KIWIDotColorPreset
    public var chartMode: KIWIMetricChartMode
    public var blockShape: KIWITimeBlockShape
    public var useDotMatrixDigits: Bool
    /// Intensity of LED phosphor bloom on dot-matrix digits (0.0 ... 1.0)
    public var dotGlowIntensity: Double
    /// 0.01 = invisible ultra-clear crystal glass, 0.35 = deeper tint
    public var glassOpacityLevel: Double
    /// Prismatic Fresnel rim light intensity (0.0 ... 1.0)
    public var specularRimIntensity: Double
    public var showInactiveMatrixDots: Bool
    public var cornerRadiusScale: Double
    public var duoPosture: iPhoneDuoPosture
    /// When true, displays multiple enabled AI platforms stacked cleanly inside ONE single widget card
    public var combinePlatformsInOneCard: Bool
    /// When true, displays 5H / Weekly quota reset time on AI quota widgets and cards
    public var showQuotaResetTime: Bool
    /// When true, displays upcoming reminders & to-do items in the middle section of the Calendar widget
    public var showCalendarTodos: Bool
    /// When true, displays live seconds (`HH:mm:ss` / second hand) on Clock, Pure Time & Circular Clock widgets/cards
    public var showClockSeconds: Bool
    /// When true, displays the 60-dot outer tick scale & cardinal markers on the Circular Dot-Matrix Clock
    public var showClockTicks: Bool
    /// Optional Apple Shortcut name used as a reliable iOS bridge to open Apple's native Clock app (e.g. "打开时钟")
    public var clockShortcutName: String
    /// When true and a synced device wallpaper exists, Duo model interior renders crisp system wallpaper while exterior renders Gaussian blur
    public var useDeviceWallpaper: Bool
    /// Selected built-in optical wallpaper preset index (`0...3`)
    public var wallpaperPresetIndex: Int
    /// Incremented whenever the user imports or clears a device wallpaper so cached views refresh cleanly
    public var wallpaperRevision: Int

    public init(
        style: KIWIVisualStyle = .liquidGlass,
        accent: KIWIAccentPreset = .cyberCyan,
        dotColor: KIWIDotColorPreset = .auto,
        chartMode: KIWIMetricChartMode = .progressBar,
        blockShape: KIWITimeBlockShape = .dotMatrix,
        useDotMatrixDigits: Bool = true,
        dotGlowIntensity: Double = 0.72,
        glassOpacityLevel: Double = 0.04,
        specularRimIntensity: Double = 0.92,
        showInactiveMatrixDots: Bool = true,
        cornerRadiusScale: Double = 1.0,
        duoPosture: iPhoneDuoPosture = .auto,
        combinePlatformsInOneCard: Bool = false,
        showQuotaResetTime: Bool = false,
        showCalendarTodos: Bool = false,
        showClockSeconds: Bool = false,
        showClockTicks: Bool = true,
        clockShortcutName: String = "",
        useDeviceWallpaper: Bool = false,
        wallpaperPresetIndex: Int = 0,
        wallpaperRevision: Int = 0
    ) {
        self.style = style
        self.accent = accent
        self.dotColor = dotColor
        self.chartMode = chartMode
        self.blockShape = blockShape
        self.useDotMatrixDigits = useDotMatrixDigits
        self.dotGlowIntensity = dotGlowIntensity
        self.glassOpacityLevel = glassOpacityLevel
        self.specularRimIntensity = specularRimIntensity
        self.showInactiveMatrixDots = showInactiveMatrixDots
        self.cornerRadiusScale = cornerRadiusScale
        self.duoPosture = duoPosture
        self.combinePlatformsInOneCard = combinePlatformsInOneCard
        self.showQuotaResetTime = showQuotaResetTime
        self.showCalendarTodos = showCalendarTodos
        self.showClockSeconds = showClockSeconds
        self.showClockTicks = showClockTicks
        self.clockShortcutName = clockShortcutName
        self.useDeviceWallpaper = useDeviceWallpaper
        self.wallpaperPresetIndex = max(0, wallpaperPresetIndex)
        self.wallpaperRevision = max(0, wallpaperRevision)
    }

    public var resolvedDotColor: Color {
        switch dotColor {
        case .auto:
            return style == .materialYou ? accent.primaryColor : .white
        default:
            return dotColor.color
        }
    }

    public var resolvedDotGlowColor: Color {
        switch dotColor {
        case .auto, .pureWhite:
            return accent.primaryColor
        default:
            return dotColor.color
        }
    }

    /// True when the user explicitly selected a chromatic LED color (not auto/white).
    public var hasCustomChromaticDotColor: Bool {
        switch dotColor {
        case .auto, .pureWhite:
            return false
        default:
            return true
        }
    }

    /// Boosted effective phosphor intensity for chromatic LED colors (red, purple, pink, cyan, amber, mint, lime)
    /// whose perceived luminance on dark glass is lower than pure white, giving every color vivid Nixie/LED bloom.
    public var resolvedGlowMultiplier: Double {
        let base = min(max(dotGlowIntensity, 0.0), 1.0)
        guard base > 0.02 else { return 0 }
        switch dotColor {
        case .auto, .pureWhite:
            return base
        case .kiwiNeon, .googleIris, .rosePink:
            return min(1.38, base * 1.35)
        case .cyberCyan, .warmAmber, .coralPulse, .mintLime:
            return min(1.28, base * 1.24)
        }
    }

    /// Synchronized primary widget text color: tracks custom `dotColor` across all widget titles & labels.
    public var resolvedWidgetPrimaryText: Color {
        switch dotColor {
        case .auto:
            return style == .materialYou ? accent.primaryColor : .white
        case .pureWhite:
            return Color(red: 0.99, green: 0.995, blue: 1.00)
        default:
            return dotColor.color
        }
    }

    /// Synchronized secondary widget text color (trailing badges, subtitles, weather conditions, app labels).
    public var resolvedWidgetSecondaryText: Color {
        resolvedWidgetPrimaryText.opacity(hasCustomChromaticDotColor ? 0.78 : 0.62)
    }

    /// Synchronized muted widget metadata text color (reset captions, scales, units).
    public var resolvedWidgetMutedText: Color {
        resolvedWidgetPrimaryText.opacity(hasCustomChromaticDotColor ? 0.60 : 0.46)
    }

    public var resolvedPunctuationColor: Color {
        switch dotColor {
        case .auto:
            return accent.primaryColor
        case .pureWhite:
            return Color(red: 0.99, green: 0.995, blue: 1.00)
        default:
            return dotColor.color
        }
    }

    /// Harmonized accent color that honors explicit per-widget/global `dotColor` overrides
    /// (so indicator dots, badges, progress bars, and MD3 tints always reflect the selected dot color!).
    public var resolvedAccentColor: Color {
        switch dotColor {
        case .auto:
            return accent.primaryColor
        case .pureWhite:
            return Color(red: 0.96, green: 0.98, blue: 1.00)
        default:
            return dotColor.color
        }
    }

    /// Harmonized Google Material You Expressive surface container color.
    public var resolvedMD3Surface: Color {
        switch dotColor {
        case .auto:
            return accent.md3SurfaceContainer
        case .pureWhite:
            return Color(red: 0.16, green: 0.17, blue: 0.21)
        case .cyberCyan:
            return Color(red: 0.08, green: 0.19, blue: 0.26)
        case .kiwiNeon:
            return Color(red: 0.25, green: 0.11, blue: 0.12)
        case .warmAmber:
            return Color(red: 0.24, green: 0.17, blue: 0.08)
        case .coralPulse:
            return Color(red: 0.08, green: 0.22, blue: 0.17)
        case .googleIris:
            return Color(red: 0.18, green: 0.15, blue: 0.29)
        case .rosePink:
            return Color(red: 0.26, green: 0.12, blue: 0.19)
        case .mintLime:
            return Color(red: 0.16, green: 0.23, blue: 0.09)
        }
    }

    /// Harmonized Google Material You Expressive secondary tonal container color.
    public var resolvedMD3Secondary: Color {
        switch dotColor {
        case .auto:
            return accent.md3SecondaryContainer
        case .pureWhite:
            return Color(red: 0.30, green: 0.32, blue: 0.38)
        case .cyberCyan:
            return Color(red: 0.14, green: 0.38, blue: 0.50)
        case .kiwiNeon:
            return Color(red: 0.48, green: 0.20, blue: 0.21)
        case .warmAmber:
            return Color(red: 0.46, green: 0.33, blue: 0.13)
        case .coralPulse:
            return Color(red: 0.14, green: 0.41, blue: 0.32)
        case .googleIris:
            return Color(red: 0.37, green: 0.30, blue: 0.58)
        case .rosePink:
            return Color(red: 0.49, green: 0.22, blue: 0.35)
        case .mintLime:
            return Color(red: 0.32, green: 0.44, blue: 0.16)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case style, accent, dotColor, chartMode, blockShape, useDotMatrixDigits
        case dotGlowIntensity, glassOpacityLevel, specularRimIntensity
        case showInactiveMatrixDots, cornerRadiusScale, duoPosture
        case combinePlatformsInOneCard, showQuotaResetTime, showCalendarTodos, showClockSeconds, showClockTicks
        case clockShortcutName, useDeviceWallpaper, wallpaperPresetIndex, wallpaperRevision
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        style = try c.decodeIfPresent(KIWIVisualStyle.self, forKey: .style) ?? .liquidGlass
        accent = try c.decodeIfPresent(KIWIAccentPreset.self, forKey: .accent) ?? .cyberCyan
        dotColor = try c.decodeIfPresent(KIWIDotColorPreset.self, forKey: .dotColor) ?? .auto
        chartMode = try c.decodeIfPresent(KIWIMetricChartMode.self, forKey: .chartMode) ?? .progressBar
        blockShape = try c.decodeIfPresent(KIWITimeBlockShape.self, forKey: .blockShape) ?? .dotMatrix
        useDotMatrixDigits = try c.decodeIfPresent(Bool.self, forKey: .useDotMatrixDigits) ?? true
        dotGlowIntensity = try c.decodeIfPresent(Double.self, forKey: .dotGlowIntensity) ?? 0.72
        glassOpacityLevel = try c.decodeIfPresent(Double.self, forKey: .glassOpacityLevel) ?? 0.04
        specularRimIntensity = try c.decodeIfPresent(Double.self, forKey: .specularRimIntensity) ?? 0.92
        showInactiveMatrixDots = try c.decodeIfPresent(Bool.self, forKey: .showInactiveMatrixDots) ?? true
        cornerRadiusScale = try c.decodeIfPresent(Double.self, forKey: .cornerRadiusScale) ?? 1.0
        duoPosture = try c.decodeIfPresent(iPhoneDuoPosture.self, forKey: .duoPosture) ?? .auto
        combinePlatformsInOneCard = try c.decodeIfPresent(Bool.self, forKey: .combinePlatformsInOneCard) ?? false
        showQuotaResetTime = try c.decodeIfPresent(Bool.self, forKey: .showQuotaResetTime) ?? false
        showCalendarTodos = try c.decodeIfPresent(Bool.self, forKey: .showCalendarTodos) ?? false
        showClockSeconds = try c.decodeIfPresent(Bool.self, forKey: .showClockSeconds) ?? false
        showClockTicks = try c.decodeIfPresent(Bool.self, forKey: .showClockTicks) ?? true
        clockShortcutName = try c.decodeIfPresent(String.self, forKey: .clockShortcutName) ?? ""
        useDeviceWallpaper = try c.decodeIfPresent(Bool.self, forKey: .useDeviceWallpaper) ?? false
        wallpaperPresetIndex = max(0, try c.decodeIfPresent(Int.self, forKey: .wallpaperPresetIndex) ?? 0)
        wallpaperRevision = max(0, try c.decodeIfPresent(Int.self, forKey: .wallpaperRevision) ?? 0)
    }
}
