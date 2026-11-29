import SwiftUI
import WidgetKit

// MARK: - Minimal vTimer LED Dot-Matrix Color Palettes
public enum MatrixPalette: String, Codable, CaseIterable, Identifiable, Sendable {
    case vTimerAmber = "amber"
    case glacierWhite = "glacier"
    case matrixGreen = "green"
    case cyberCyan = "cyan"
    case nebulaViolet = "violet"
    case crimsonPulse = "crimson"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .vTimerAmber: return "琥珀橙"
        case .glacierWhite: return "冰川白"
        case .matrixGreen: return "矩阵绿"
        case .cyberCyan: return "电光青"
        case .nebulaViolet: return "星云紫"
        case .crimsonPulse: return "脉动红"
        }
    }

    public var primaryColor: Color {
        switch self {
        case .vTimerAmber: return Color(red: 1.00, green: 0.42, blue: 0.17)
        case .glacierWhite: return Color(red: 0.97, green: 0.98, blue: 1.00)
        case .matrixGreen: return Color(red: 0.20, green: 0.83, blue: 0.60)
        case .cyberCyan: return Color(red: 0.13, green: 0.83, blue: 0.93)
        case .nebulaViolet: return Color(red: 0.65, green: 0.55, blue: 0.98)
        case .crimsonPulse: return Color(red: 0.98, green: 0.44, blue: 0.52)
        }
    }

    public var secondaryTint: Color {
        switch self {
        case .vTimerAmber: return Color(red: 1.00, green: 0.67, blue: 0.33)
        case .glacierWhite: return Color(red: 0.58, green: 0.77, blue: 0.99)
        case .matrixGreen: return Color(red: 0.06, green: 0.73, blue: 0.51)
        case .cyberCyan: return Color(red: 0.38, green: 0.65, blue: 0.98)
        case .nebulaViolet: return Color(red: 0.91, green: 0.47, blue: 0.98)
        case .crimsonPulse: return Color(red: 0.98, green: 0.57, blue: 0.24)
        }
    }
}

public enum LiquidGlassStyleMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case adaptive = "adaptive"
    case obsidianDark = "obsidian"
    case crystalClear = "crystal"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .adaptive: return "壁纸自适应"
        case .obsidianDark: return "暗调磨砂"
        case .crystalClear: return "清透浅色"
        }
    }
}

public struct LiquidGlassConfig: Codable, Equatable, Sendable {
    public var mode: LiquidGlassStyleMode
    public var palette: MatrixPalette
    public var frostIntensity: Double
    public var refractionRim: Double
    public var tintStrength: Double
    public var squareMatrixDots: Bool

    public init(
        mode: LiquidGlassStyleMode = .adaptive,
        palette: MatrixPalette = .vTimerAmber,
        frostIntensity: Double = 0.48,
        refractionRim: Double = 0.70,
        tintStrength: Double = 0.0,
        squareMatrixDots: Bool = false
    ) {
        self.mode = mode
        self.palette = palette
        self.frostIntensity = frostIntensity
        self.refractionRim = refractionRim
        self.tintStrength = tintStrength
        self.squareMatrixDots = squareMatrixDots
    }
}

// MARK: - Pure Minimal Liquid Glass Modifier (iOS 26 / 27 HIG Compliant)
public struct LiquidGlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    public let config: LiquidGlassConfig
    public let cornerRadius: CGFloat
    public let isSubCard: Bool

    public init(config: LiquidGlassConfig, cornerRadius: CGFloat = 24, isSubCard: Bool = false) {
        self.config = config
        self.cornerRadius = cornerRadius
        self.isSubCard = isSubCard
    }

    private var effectiveDark: Bool {
        switch config.mode {
        case .adaptive: return colorScheme == .dark
        case .obsidianDark: return true
        case .crystalClear: return false
        }
    }

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        if renderingMode == .accented || renderingMode == .vibrant {
            content
                .background(shape.fill(.ultraThinMaterial.opacity(0.30)))
                .overlay(shape.strokeBorder(.white.opacity(0.24), lineWidth: 0.75))
        } else {
            content
                .background {
                    ZStack {
                        shape.fill(
                            effectiveDark
                                ? Color(red: 0.05, green: 0.06, blue: 0.09).opacity(isSubCard ? 0.18 : 0.34 * config.frostIntensity + 0.14)
                                : Color.white.opacity(isSubCard ? 0.24 : 0.36 * config.frostIntensity + 0.16)
                        )

                        shape.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(effectiveDark ? 0.14 : 0.45), location: 0.0),
                                    .init(color: .clear, location: 0.36)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                    .modifier(NativeLiquidGlassBridge(cornerRadius: cornerRadius, enabled: isSubCard))
                }
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(0.55 * config.refractionRim),
                                .white.opacity(0.14 * config.refractionRim),
                                .white.opacity(0.24 * config.refractionRim)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.85
                    )
                }
        }
    }
}

public struct NativeLiquidGlassBridge: ViewModifier {
    public let cornerRadius: CGFloat
    public let enabled: Bool

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), enabled {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
        }
        #else
        content.background(.ultraThinMaterial, in: shape)
        #endif
    }
}

public extension View {
    func liquidGlassCard(
        config: LiquidGlassConfig,
        cornerRadius: CGFloat = 24,
        isSubCard: Bool = false
    ) -> some View {
        modifier(LiquidGlassCardModifier(config: config, cornerRadius: cornerRadius, isSubCard: isSubCard))
    }

    func duoWidgetContainerBackground(config: LiquidGlassConfig) -> some View {
        self.containerBackground(for: .widget) {
            Color.clear
                .liquidGlassCard(config: config, cornerRadius: 26, isSubCard: false)
        }
    }
}
