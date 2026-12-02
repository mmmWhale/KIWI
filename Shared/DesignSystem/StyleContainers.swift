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
        content()
            .padding(padding)
            .background { surfaceBackground }
            .overlay { surfaceRimOverlay }
            .clipShape(RoundedRectangle(cornerRadius: effectiveRadius, style: .continuous))
            .shadow(
                color: Color.black.opacity(theme.style == .dotMatrixPure ? 0.32 : (theme.style == .liquidGlass ? 0.18 : 0.22)),
                radius: theme.style == .liquidGlass ? 26 : (theme.style == .frostedBlur ? 20 : 14),
                x: 0,
                y: theme.style == .dotMatrixPure ? 8 : 12
            )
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
                // Smoked dark Gaussian frosted glass: guarantees crisp contrast in both Light & Dark system modes!
                shape.fill(Color(red: 0.065, green: 0.085, blue: 0.135).opacity(0.68))
                shape.fill(.ultraThinMaterial)
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.12), location: 0.0),
                            .init(color: theme.accent.primaryColor.opacity(0.08), location: 0.38),
                            .init(color: Color(red: 0.04, green: 0.05, blue: 0.09).opacity(0.32), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }

        case .materialYou:
            ZStack {
                // Rich Google Material You Expressive tonal surface container
                shape.fill(theme.accent.md3SurfaceContainer)
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: theme.accent.md3SecondaryContainer.opacity(0.72), location: 0.0),
                            .init(color: theme.accent.md3SurfaceContainer.opacity(0.95), location: 0.62),
                            .init(color: theme.accent.md3SecondaryContainer.opacity(0.32), location: 1.0)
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
                        theme.accent.primaryColor.opacity(0.48),
                        theme.accent.primaryColor.opacity(0.22)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.5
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
        // - When the user enables iOS's system-wide "Clear / 透明" Home Screen mode, SpringBoard automatically
        //   strips `.containerBackground(for: .widget)` and renders live wallpaper Liquid Glass behind the widget.
        // - When the user is in iOS's default NON-TRANSPARENT Home Screen mode (Light or Dark), SpringBoard keeps
        //   `.containerBackground(for: .widget)` over an opaque system platter (pure #FFFFFF white in Light Mode!).
        // Therefore, every branch below MUST begin with a 100% opaque (`alpha = 1.0`) rich dark base layer (never a
        // near-zero alpha color or Light-Mode-sensitive `Material`), guaranteeing razor-sharp contrast in ALL modes!
        switch theme.style {
        case .liquidGlass:
            ZStack {
                Rectangle().fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.068, green: 0.090, blue: 0.148),
                            Color(red: 0.042, green: 0.056, blue: 0.096),
                            Color(red: 0.026, green: 0.034, blue: 0.060)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.13 * theme.specularRimIntensity), location: 0.0),
                        .init(color: theme.accent.primaryColor.opacity(0.08 * theme.specularRimIntensity), location: 0.26),
                        .init(color: .clear, location: 0.60),
                        .init(color: .black.opacity(0.22), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                ContainerRelativeShape()
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.58 * theme.specularRimIntensity), location: 0.0),
                                .init(color: theme.accent.primaryColor.opacity(0.24 * theme.specularRimIntensity), location: 0.20),
                                .init(color: .white.opacity(0.06), location: 0.54),
                                .init(color: .white.opacity(0.24 * theme.specularRimIntensity), location: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.15
                    )
            }
            .ignoresSafeArea()

        case .frostedBlur:
            ZStack {
                Rectangle().fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.135, green: 0.162, blue: 0.228),
                            Color(red: 0.092, green: 0.112, blue: 0.165),
                            Color(red: 0.065, green: 0.080, blue: 0.120)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                RadialGradient(
                    colors: [
                        Color.white.opacity(0.14),
                        theme.accent.primaryColor.opacity(0.09),
                        Color.clear
                    ],
                    center: .topLeading,
                    startRadius: 4,
                    endRadius: 220
                )
                ContainerRelativeShape()
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.42), .white.opacity(0.14)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.15
                    )
            }
            .ignoresSafeArea()

        case .materialYou:
            ZStack {
                Rectangle().fill(theme.accent.md3SurfaceContainer)
                LinearGradient(
                    stops: [
                        .init(color: theme.accent.md3SecondaryContainer.opacity(0.78), location: 0.0),
                        .init(color: theme.accent.md3SurfaceContainer.opacity(0.96), location: 0.62),
                        .init(color: theme.accent.md3SecondaryContainer.opacity(0.36), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                ContainerRelativeShape()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                theme.accent.primaryColor.opacity(0.50),
                                theme.accent.primaryColor.opacity(0.24)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.5
                    )
            }
            .ignoresSafeArea()

        case .dotMatrixPure:
            ZStack {
                Rectangle().fill(Color(red: 0.035, green: 0.038, blue: 0.045))
                DotMatrixWallpaperBackdrop(opacity: 0.14, step: 9.5, dotSize: 1.45)
                ContainerRelativeShape()
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1.0)
                ContainerRelativeShape()
                    .inset(by: 3.0)
                    .strokeBorder(
                        Color.white.opacity(0.08),
                        style: StrokeStyle(lineWidth: 0.7, dash: [2.5, 3.5])
                    )
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - Unified Minimalist Card Header (Identical Typography Across Every Card)

public struct KIWIHeaderBadge: View {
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
        let dotCol = dotColorOverride ?? theme.accent.primaryColor
        let titleFont: Font = theme.style == .dotMatrixPure
            ? .system(size: 12.5, weight: .bold, design: .monospaced)
            : KIWIDesignTokens.cardTitleFont

        HStack(alignment: .center, spacing: 7) {
            if theme.style == .materialYou {
                Capsule()
                    .fill(dotCol)
                    .frame(width: 10, height: 5)
            } else {
                Circle()
                    .fill(dotCol)
                    .frame(width: 6, height: 6)
                    .shadow(color: dotCol.opacity(0.70), radius: theme.style == .dotMatrixPure ? 2 : 4)
            }

            Text(title)
                .font(titleFont)
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .truncationMode(.tail)

            Spacer(minLength: 6)

            if trailingLabel != nil || trailingText != nil {
                HStack(alignment: .center, spacing: 4) {
                    if let trailingLabel {
                        Text(trailingLabel)
                            .font(KIWIDesignTokens.cardTrailingLabelFont)
                            .foregroundStyle(.white.opacity(theme.style == .materialYou ? 0.74 : 0.54))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    if let trailingText {
                        Text(trailingText)
                            .font(KIWIDesignTokens.cardTrailingValueFont)
                            .foregroundStyle(theme.style == .materialYou ? theme.accent.secondaryColor : .white.opacity(0.92))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal, theme.style == .materialYou ? 7 : 0)
                .padding(.vertical, theme.style == .materialYou ? 2.5 : 0)
                .background {
                    if theme.style == .materialYou {
                        Capsule().fill(theme.accent.md3SecondaryContainer.opacity(0.90))
                    }
                }
            }
        }
    }
}
