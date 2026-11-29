import SwiftUI

// MARK: - 4 Signature Design Languages (VTimer × iOS 26 Liquid Glass × Frosted × Google MD3)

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
            return "vTimer 经典点阵"
        }
    }

    public var shortName: String {
        switch self {
        case .liquidGlass: return "Liquid Glass"
        case .frostedBlur: return "高斯毛玻璃"
        case .materialYou: return "Google MD3"
        case .dotMatrixPure: return "vTimer 点阵"
        }
    }

    public var subtitle: String {
        switch self {
        case .liquidGlass:
            return "iOS 26 光学折射透镜 · 135° 非对称高光边缘 · 极低底色透出壁纸"
        case .frostedBlur:
            return "高饱和度高斯模糊柔光层 · 温润磨砂质感与细腻内发光"
        case .materialYou:
            return "Material You Expressive 动态色板 · 胶囊断点轨道 · 柔和圆角容器"
        case .dotMatrixPure:
            return "致敬 vTimer / Braun 极简工业美学 · 哑光炭黑底色与朱砂红焦点"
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

// MARK: - VTimer Time-Block Geometry (Capsules / Slashes / Dots)

public enum KIWITimeBlockShape: String, Codable, CaseIterable, Identifiable, Sendable {
    case capsule = "capsule"
    case dotMatrix = "dotMatrix"
    case slash = "slash"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .capsule: return "竖向胶囊块"
        case .dotMatrix: return "圆点矩阵"
        case .slash: return "斜线时间块"
        }
    }
}

// MARK: - Metric Visualization Mode (Chronograph Ring vs Time-Block Bar)

public enum KIWIMetricChartMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case ring = "ring"
    case progressBar = "progressBar"
    case hybrid = "hybrid"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .ring: return "精密刻度环"
        case .progressBar: return "胶囊进度块"
        case .hybrid: return "环 + 条组合"
        }
    }

    public var iconName: String {
        switch self {
        case .ring: return "circle.dotted.circle"
        case .progressBar: return "chart.bar.xaxis"
        case .hybrid: return "gauge.with.dots.needle.67percent"
        }
    }
}

// MARK: - Restrained Editorial Accent Palettes (vTimer / Braun / Nothing / Apple / MD3)

public enum KIWIAccentPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case kiwiNeon = "kiwiNeon"             // Mapped to vTimer Signal Vermilion (#FF453A) as hero default!
    case pureMonochrome = "pureMonochrome" // Optical Ice White (#FFFFFF + #70D7FF)
    case vtimerAmber = "vtimerAmber"       // Braun Retro Amber (#FF9F0A)
    case cyberCyan = "cyberCyan"           // Glacier Sky (#38BDF8)
    case googleIris = "googleIris"         // Material You Lavender (#D0BCFF)
    case coralPulse = "coralPulse"         // Calm Sage Mint (#34D399)

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .kiwiNeon: return "朱砂信号红"
        case .pureMonochrome: return "光学纯净白"
        case .vtimerAmber: return "复古翻页琥珀"
        case .cyberCyan: return "冰川透亮青"
        case .googleIris: return "MD3 薰衣草紫"
        case .coralPulse: return "原野鼠尾草绿"
        }
    }

    /// Focal highlight color (used with restraint on active today dot, progress head, badges)
    public var primaryColor: Color {
        switch self {
        case .kiwiNeon: return Color(red: 1.00, green: 0.27, blue: 0.23)       // #FF453A Signal Red-Orange
        case .pureMonochrome: return Color(red: 0.98, green: 0.99, blue: 1.00) // #FAFCFF Optical White
        case .vtimerAmber: return Color(red: 1.00, green: 0.62, blue: 0.04)    // #FF9F0A Braun Amber
        case .cyberCyan: return Color(red: 0.22, green: 0.74, blue: 0.97)      // #38BDF8 Glacier Cyan
        case .googleIris: return Color(red: 0.82, green: 0.74, blue: 1.00)     // #D0BCFF MD3 Primary
        case .coralPulse: return Color(red: 0.20, green: 0.83, blue: 0.60)     // #34D399 Sage Mint
        }
    }

    public var secondaryColor: Color {
        switch self {
        case .kiwiNeon: return Color(red: 0.96, green: 0.97, blue: 0.98)
        case .pureMonochrome: return Color(red: 0.56, green: 0.78, blue: 0.98)
        case .vtimerAmber: return Color(red: 1.00, green: 0.84, blue: 0.45)
        case .cyberCyan: return Color(red: 0.65, green: 0.92, blue: 1.00)
        case .googleIris: return Color(red: 0.91, green: 0.87, blue: 0.98)
        case .coralPulse: return Color(red: 0.65, green: 0.95, blue: 0.82)
        }
    }

    /// Material Design 3 Tonal Surface Container
    public var md3SurfaceContainer: Color {
        switch self {
        case .googleIris: return Color(red: 0.13, green: 0.12, blue: 0.16)     // #211F28
        case .kiwiNeon: return Color(red: 0.15, green: 0.12, blue: 0.12)       // Warm Espresso
        case .vtimerAmber: return Color(red: 0.15, green: 0.13, blue: 0.10)    // Warm Umber
        case .cyberCyan: return Color(red: 0.10, green: 0.14, blue: 0.17)      // Slate Ocean
        case .coralPulse: return Color(red: 0.10, green: 0.15, blue: 0.13)     // Deep Sage
        case .pureMonochrome: return Color(red: 0.13, green: 0.13, blue: 0.15) // Neutral Graphite
        }
    }

    public var md3SecondaryContainer: Color {
        switch self {
        case .googleIris: return Color(red: 0.29, green: 0.24, blue: 0.41)     // #4A3E68
        case .kiwiNeon: return Color(red: 0.34, green: 0.19, blue: 0.18)
        case .vtimerAmber: return Color(red: 0.33, green: 0.25, blue: 0.14)
        case .cyberCyan: return Color(red: 0.17, green: 0.28, blue: 0.36)
        case .coralPulse: return Color(red: 0.16, green: 0.29, blue: 0.24)
        case .pureMonochrome: return Color(red: 0.24, green: 0.25, blue: 0.28)
        }
    }
}

// MARK: - Global Theme Configuration

public struct KIWIThemeConfiguration: Codable, Equatable, Sendable {
    public var style: KIWIVisualStyle
    public var accent: KIWIAccentPreset
    public var chartMode: KIWIMetricChartMode
    public var blockShape: KIWITimeBlockShape
    public var useDotMatrixDigits: Bool
    public var glassOpacityLevel: Double
    public var specularRimIntensity: Double
    public var showInactiveMatrixDots: Bool
    public var cornerRadiusScale: Double

    public init(
        style: KIWIVisualStyle = .liquidGlass,
        accent: KIWIAccentPreset = .kiwiNeon,
        chartMode: KIWIMetricChartMode = .progressBar,
        blockShape: KIWITimeBlockShape = .capsule,
        useDotMatrixDigits: Bool = true,
        glassOpacityLevel: Double = 0.06,
        specularRimIntensity: Double = 0.88,
        showInactiveMatrixDots: Bool = true,
        cornerRadiusScale: Double = 1.0
    ) {
        self.style = style
        self.accent = accent
        self.chartMode = chartMode
        self.blockShape = blockShape
        self.useDotMatrixDigits = useDotMatrixDigits
        self.glassOpacityLevel = glassOpacityLevel
        self.specularRimIntensity = specularRimIntensity
        self.showInactiveMatrixDots = showInactiveMatrixDots
        self.cornerRadiusScale = cornerRadiusScale
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        style = try c.decodeIfPresent(KIWIVisualStyle.self, forKey: .style) ?? .liquidGlass
        accent = try c.decodeIfPresent(KIWIAccentPreset.self, forKey: .accent) ?? .kiwiNeon
        chartMode = try c.decodeIfPresent(KIWIMetricChartMode.self, forKey: .chartMode) ?? .progressBar
        blockShape = try c.decodeIfPresent(KIWITimeBlockShape.self, forKey: .blockShape) ?? .capsule
        useDotMatrixDigits = try c.decodeIfPresent(Bool.self, forKey: .useDotMatrixDigits) ?? true
        glassOpacityLevel = try c.decodeIfPresent(Double.self, forKey: .glassOpacityLevel) ?? 0.06
        specularRimIntensity = try c.decodeIfPresent(Double.self, forKey: .specularRimIntensity) ?? 0.88
        showInactiveMatrixDots = try c.decodeIfPresent(Bool.self, forKey: .showInactiveMatrixDots) ?? true
        cornerRadiusScale = try c.decodeIfPresent(Double.self, forKey: .cornerRadiusScale) ?? 1.0
    }
}
