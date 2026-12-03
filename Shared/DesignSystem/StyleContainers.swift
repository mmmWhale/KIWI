import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - iOS 27 Optical Crystal Liquid Glass & Multi-Style Surface Engine
// Designed specifically for iPhone Duo's nano-texture 7.6" inner display & 5.4" outer Super Retina XDR display.

private struct KIWIInsideDeviceStageKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

public extension EnvironmentValues {
    var kiwiInsideDeviceStage: Bool {
        get { self[KIWIInsideDeviceStageKey.self] }
        set { self[KIWIInsideDeviceStageKey.self] = newValue }
    }
}

public struct KIWISurfaceCard<Content: View>: View {
    @Environment(\.kiwiInsideDeviceStage) private var insideDeviceStage
    public var theme: KIWIThemeConfiguration
    public var cornerRadius: CGFloat
    public var padding: CGFloat
    @ViewBuilder public var content: () -> Content

    public init(
        theme: KIWIThemeConfiguration,
        cornerRadius: CGFloat = 28,
        padding: CGFloat = 18,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.theme = theme
        self.cornerRadius = cornerRadius * CGFloat(theme.cornerRadiusScale)
        self.padding = padding
        self.content = content
    }

    private var effectiveRadius: CGFloat {
        switch theme.style {
        case .materialYou: return cornerRadius * 1.18
        case .dotMatrixPure: return cornerRadius * 0.78
        case .liquidGlass, .frostedBlur: return cornerRadius
        }
    }

    public var body: some View {
        baseCard
            .kiwiSystemLiquidGlass(
                isLiquidGlass: theme.style == .liquidGlass && !insideDeviceStage,
                cornerRadius: effectiveRadius
            )
    }

    private var baseCard: some View {
        let shape = RoundedRectangle(cornerRadius: effectiveRadius, style: .continuous)
        let shadowColor = Color.black.opacity(
            insideDeviceStage
                ? (theme.style == .dotMatrixPure ? 0.24 : 0.16)
                : (theme.style == .dotMatrixPure ? 0.32 : (theme.style == .liquidGlass ? 0.18 : 0.22))
        )
        let shadowRadius: CGFloat = insideDeviceStage
            ? 8
            : (theme.style == .liquidGlass ? 22 : (theme.style == .frostedBlur ? 18 : 14))
        let shadowY: CGFloat = insideDeviceStage ? 4 : (theme.style == .dotMatrixPure ? 8 : 12)

        return content()
            .padding(padding)
            .background { surfaceBackground }
            .overlay { surfaceRimOverlay }
            .clipShape(shape)
            .background {
                // Analytical shadow on a pure RoundedRectangle behind the clipped card:
                // avoids CoreAnimation rasterizing child Canvas subtrees into offscreen alpha masks on every scroll frame!
                shape
                    .fill(Color.black.opacity(0.01))
                    .shadow(color: shadowColor, radius: shadowRadius, x: 0, y: shadowY)
            }
    }

    @ViewBuilder
    private var surfaceBackground: some View {
        let shape = RoundedRectangle(cornerRadius: effectiveRadius, style: .continuous)
        switch theme.style {
        case .liquidGlass:
            ZStack {
                // When glassOpacityLevel is near default (<=0.06), stays ultra-clear crystal lens;
                // when raised into non-transparent range, blends smoked dark obsidian tint so white LED dots stay high-contrast!
                if theme.glassOpacityLevel > 0.06 {
                    shape.fill(
                        Color(red: 0.045, green: 0.062, blue: 0.105)
                            .opacity(min(0.86, (theme.glassOpacityLevel - 0.03) * 2.35))
                    )
                } else {
                    shape.fill(Color.white.opacity(max(0.012, theme.glassOpacityLevel * 0.45)))
                }

                // Optical caustic top-left dispersion sheen + subtle bottom curvature
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.15 * theme.specularRimIntensity), location: 0.0),
                            .init(color: theme.accent.primaryColor.opacity(0.045 * theme.specularRimIntensity), location: 0.24),
                            .init(color: .clear, location: 0.58),
                            .init(color: .black.opacity(0.14), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }

        case .frostedBlur:
            ZStack {
                // Smoked dark Gaussian frosted glass: guarantees crisp contrast in both Light & Dark system modes.
                // Inside the scrolling Duo device stage, uses a GPU-fast frosted gradient instead of 12+ live backdrop blurs!
                if insideDeviceStage {
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.17, green: 0.21, blue: 0.29).opacity(0.76),
                                Color(red: 0.11, green: 0.14, blue: 0.21).opacity(0.80)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                } else {
                    shape.fill(Color(red: 0.065, green: 0.085, blue: 0.135).opacity(0.68))
                    shape.fill(.ultraThinMaterial)
                }
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.16), location: 0.0),
                            .init(color: theme.resolvedAccentColor.opacity(0.08), location: 0.38),
                            .init(color: Color(red: 0.04, green: 0.05, blue: 0.09).opacity(0.28), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }

        case .materialYou:
            ZStack {
                // Rich Google Material You Expressive tonal surface container
                shape.fill(theme.resolvedMD3Surface)
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: theme.resolvedMD3Secondary.opacity(0.76), location: 0.0),
                            .init(color: theme.resolvedMD3Surface.opacity(0.95), location: 0.62),
                            .init(color: theme.resolvedMD3Secondary.opacity(0.36), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }

        case .dotMatrixPure:
            ZStack {
                // Deep matte OLED obsidian with crisp perforated technical dot-matrix grid
                shape.fill(Color(red: 0.035, green: 0.038, blue: 0.045))
                DotMatrixWallpaperBackdrop(opacity: 0.14, step: 9.5, dotSize: 1.45)
            }
        }
    }

    @ViewBuilder
    private var surfaceRimOverlay: some View {
        let shape = RoundedRectangle(cornerRadius: effectiveRadius, style: .continuous)
        switch theme.style {
        case .liquidGlass:
            ZStack {
                // Prismatic 135° Fresnel specular rim (diamond top-left catch + subtle cyan dispersion + secondary reflection)
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.78 * theme.specularRimIntensity), location: 0.0),
                            .init(color: theme.accent.primaryColor.opacity(0.24 * theme.specularRimIntensity), location: 0.16),
                            .init(color: .white.opacity(0.04), location: 0.52),
                            .init(color: .white.opacity(0.34 * theme.specularRimIntensity), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.15
                )

                // Top 1pt inner meniscus reflection for crystal lens thickness
                shape
                    .inset(by: 1.0)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.32 * theme.specularRimIntensity), .clear],
                            startPoint: .top,
                            endPoint: .center
                        ),
                        lineWidth: 0.65
                    )
            }

        case .frostedBlur:
            ZStack {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.46), .white.opacity(0.16)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.15
                )
                shape
                    .inset(by: 1.1)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7)
            }

        case .materialYou:
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        theme.resolvedAccentColor.opacity(0.56),
                        theme.resolvedAccentColor.opacity(0.24)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.6
            )

        case .dotMatrixPure:
            ZStack {
                shape.strokeBorder(Color.white.opacity(0.20), lineWidth: 1.0)
                shape
                    .inset(by: 3.0)
                    .strokeBorder(
                        Color.white.opacity(0.07),
                        style: StrokeStyle(lineWidth: 0.7, dash: [2.5, 3.5])
                    )
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func kiwiSystemLiquidGlass(isLiquidGlass: Bool, cornerRadius: CGFloat) -> some View {
        #if !KIWI_WIDGET_EXTENSION
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if isLiquidGlass {
                self.glassEffect(.clear, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                self
            }
        } else {
            self
        }
        #else
        self
        #endif
        #else
        self
        #endif
    }
}

// MARK: - Subtle Geometric Dot Backdrop

public struct DotMatrixWallpaperBackdrop: View {
    public var opacity: Double
    public var step: CGFloat
    public var dotSize: CGFloat

    public init(opacity: Double = 0.05, step: CGFloat = 12, dotSize: CGFloat = 1.2) {
        self.opacity = opacity
        self.step = step
        self.dotSize = dotSize
    }

    public var body: some View {
        Canvas { context, size in
            let cols = Int(size.width / step) + 1
            let rows = Int(size.height / step) + 1
            let offset = step * 0.42
            for r in 0..<rows {
                for c in 0..<cols {
                    let rect = CGRect(
                        x: CGFloat(c) * step + offset,
                        y: CGFloat(r) * step + offset,
                        width: dotSize,
                        height: dotSize
                    )
                    context.fill(Circle().path(in: rect), with: .color(.white.opacity(opacity)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - WidgetKit Root Container (Ultra-Clear System Liquid Glass Compatible)

public extension View {
    @ViewBuilder
    func kiwiWidgetContainer(theme: KIWIThemeConfiguration) -> some View {
        #if canImport(WidgetKit)
        self
            .environment(\.colorScheme, .dark)
            .containerBackground(for: .widget) {
                KIWIWidgetBackgroundView(theme: theme)
                    .environment(\.colorScheme, .dark)
            }
        #else
        self.environment(\.colorScheme, .dark)
        #endif
    }
}

public struct KIWIWidgetBackgroundView: View {
    #if canImport(WidgetKit)
    @Environment(\.widgetFamily) private var widgetFamily
    #endif
    public var theme: KIWIThemeConfiguration

    public init(theme: KIWIThemeConfiguration) {
        self.theme = theme
    }

    public var body: some View {
        #if canImport(WidgetKit)
        if widgetFamily == .accessoryCircular
            || widgetFamily == .accessoryRectangular
            || widgetFamily == .accessoryInline {
            Color.clear
        } else {
            homeScreenBackground
        }
        #else
        homeScreenBackground
        #endif
    }

    @ViewBuilder
    private var homeScreenBackground: some View {
        // IMPORTANT WidgetKit Architecture Note:
        // - In iOS's system-wide "Clear / 透明" Home Screen mode, SpringBoard strips `.containerBackground`
        //   and renders live wallpaper Liquid Glass behind the widget.
        // - In Default & Dark Home Screen modes, SpringBoard renders `.containerBackground` over an opaque platter,
        //   so each of our 4 visual styles begins with a 100% opaque base and maintains unmistakable visual contrast!
        let focalAccent = theme.resolvedAccentColor
        switch theme.style {
        case .liquidGlass:
            ZStack {
                Rectangle().fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.055, green: 0.082, blue: 0.145),
                            Color(red: 0.032, green: 0.046, blue: 0.086),
                            Color(red: 0.018, green: 0.025, blue: 0.048)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                // Crisp prismatic 135° lens caustic dispersion sheen
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.20 * theme.specularRimIntensity), location: 0.0),
                        .init(color: focalAccent.opacity(0.14 * theme.specularRimIntensity), location: 0.22),
                        .init(color: .clear, location: 0.54),
                        .init(color: .black.opacity(0.28), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                ContainerRelativeShape()
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.76 * theme.specularRimIntensity), location: 0.0),
                                .init(color: focalAccent.opacity(0.36 * theme.specularRimIntensity), location: 0.22),
                                .init(color: .white.opacity(0.06), location: 0.54),
                                .init(color: .white.opacity(0.32 * theme.specularRimIntensity), location: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.4
                    )
                ContainerRelativeShape()
                    .inset(by: 1.4)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.30 * theme.specularRimIntensity), .clear],
                            startPoint: .top,
                            endPoint: .center
                        ),
                        lineWidth: 0.7
                    )
            }
            .ignoresSafeArea()

        case .frostedBlur:
            ZStack {
                // Distinctly brighter cool silver-frosted matte glass platter (unmistakable vs sleek obsidian Liquid Glass!)
                Rectangle().fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.205, green: 0.240, blue: 0.315),
                            Color(red: 0.155, green: 0.184, blue: 0.248),
                            Color(red: 0.125, green: 0.148, blue: 0.202)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                Rectangle().fill(Color.white.opacity(0.08))
                RadialGradient(
                    colors: [
                        Color.white.opacity(0.24),
                        focalAccent.opacity(0.12),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 4,
                    endRadius: 230
                )
                ContainerRelativeShape()
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.58), .white.opacity(0.24)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.5
                    )
                ContainerRelativeShape()
                    .inset(by: 1.8)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
            }
            .ignoresSafeArea()

        case .materialYou:
            ZStack {
                // Unmistakable Google Material You Expressive saturated tonal surface container!
                Rectangle().fill(theme.resolvedMD3Surface)
                LinearGradient(
                    stops: [
                        .init(color: theme.resolvedMD3Secondary.opacity(0.92), location: 0.0),
                        .init(color: theme.resolvedMD3Surface.opacity(0.96), location: 0.58),
                        .init(color: theme.resolvedMD3Secondary.opacity(0.52), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [focalAccent.opacity(0.22), .clear],
                    center: .topTrailing,
                    startRadius: 4,
                    endRadius: 190
                )
                ContainerRelativeShape()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                focalAccent.opacity(0.70),
                                focalAccent.opacity(0.32)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2.0
                    )
            }
            .ignoresSafeArea()

        case .dotMatrixPure:
            ZStack {
                // Pure pitch-black OLED matte technical dot-matrix surface with crisp double hairline frame
                Rectangle().fill(Color(red: 0.012, green: 0.014, blue: 0.018))
                DotMatrixWallpaperBackdrop(opacity: 0.22, step: 8.5, dotSize: 1.55)
                ContainerRelativeShape()
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 1.0)
                ContainerRelativeShape()
                    .inset(by: 3.5)
                    .strokeBorder(
                        focalAccent.opacity(0.24),
                        style: StrokeStyle(lineWidth: 0.8, dash: [2.5, 3.5])
                    )
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - Unified Minimalist Card Header (Identical Typography Across Every Card)

public struct KIWIHeaderBadge: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var title: String
    public var icon: String
    public var theme: KIWIThemeConfiguration
    public var trailingLabel: String?
    public var trailingText: String?
    public var dotColorOverride: Color?

    public init(
        title: String,
        icon: String = "circle.fill",
        theme: KIWIThemeConfiguration,
        trailingLabel: String? = nil,
        trailingText: String? = nil,
        dotColorOverride: Color? = nil
    ) {
        self.title = title
        self.icon = icon
        self.theme = theme
        self.trailingLabel = trailingLabel
        self.trailingText = trailingText
        self.dotColorOverride = dotColorOverride
    }

    public var body: some View {
        let dotCol = dotColorOverride ?? theme.resolvedAccentColor
        let isPure = (theme.style == .dotMatrixPure)
        let primaryTextCol = theme.resolvedWidgetPrimaryText.opacity(0.94)
        let secondaryTextCol = theme.resolvedWidgetSecondaryText
        let textGlow: Color? = theme.hasCustomChromaticDotColor
            ? theme.resolvedDotGlowColor.opacity(0.32 * theme.dotGlowIntensity)
            : nil

        HStack(alignment: .center, spacing: 7) {
            #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
            if widgetRenderingMode != .fullColor {
                let isCapsule = (theme.style == .materialYou)
                let w: CGFloat = isCapsule ? 10 : 6
                let h: CGFloat = isCapsule ? 5 : 6
                let glowR: CGFloat = isCapsule ? 0 : (theme.style == .dotMatrixPure ? 2 : 3.5)
                let pad: CGFloat = max(2, glowR)
                let rendered = KIWIWidgetBitmapRenderer.renderIndicator(
                    isCapsule: isCapsule,
                    width: w,
                    height: h,
                    color: dotCol,
                    glowRadius: glowR
                )
                Image(uiImage: rendered.image)
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .frame(width: rendered.size.width, height: rendered.size.height)
                    .padding(-pad)
            } else if theme.style == .materialYou {
                Capsule()
                    .fill(dotCol)
                    .frame(width: 10, height: 5)
            } else {
                Circle()
                    .fill(dotCol)
                    .frame(width: 6, height: 6)
                    .shadow(color: dotCol.opacity(0.75), radius: theme.style == .dotMatrixPure ? 2 : 4)
            }
            #else
            if theme.style == .materialYou {
                Capsule()
                    .fill(dotCol)
                    .frame(width: 10, height: 5)
            } else {
                Circle()
                    .fill(dotCol)
                    .frame(width: 6, height: 6)
                    .shadow(color: dotCol.opacity(0.75), radius: theme.style == .dotMatrixPure ? 2 : 4)
            }
            #endif

            KIWIWidgetTintedText(
                title,
                size: isPure ? 12.5 : 13,
                weight: isPure ? .bold : .semibold,
                design: isPure ? .monospaced : .rounded,
                color: primaryTextCol,
                glowColor: textGlow,
                glowRadius: textGlow == nil ? 0 : 3.0,
                minimumScaleFactor: 0.78,
                preserveColorInClearMode: theme.hasCustomChromaticDotColor
            )

            Spacer(minLength: 6)

            if trailingLabel != nil || trailingText != nil {
                HStack(alignment: .center, spacing: 4) {
                    if let trailingLabel {
                        KIWIWidgetTintedText(
                            trailingLabel,
                            size: 12,
                            weight: .medium,
                            design: .rounded,
                            color: theme.style == .materialYou
                                ? theme.resolvedWidgetPrimaryText.opacity(0.78)
                                : secondaryTextCol,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    if let trailingText {
                        KIWIWidgetTintedText(
                            trailingText,
                            size: 12,
                            weight: .semibold,
                            design: .monospaced,
                            color: primaryTextCol,
                            glowColor: textGlow,
                            glowRadius: textGlow == nil ? 0 : 2.5,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, theme.style == .materialYou ? 7 : 0)
                .padding(.vertical, theme.style == .materialYou ? 2.5 : 0)
                .background {
                    if theme.style == .materialYou {
                        Capsule().fill(theme.resolvedMD3Secondary.opacity(0.90))
                    }
                }
            }
        }
    }
}
