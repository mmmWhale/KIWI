import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - iOS 27 Optical Crystal Liquid Glass & Multi-Style Surface Engine
// Designed specifically for iPhone Duo's nano-texture 7.6" inner display & 5.4" outer Super Retina XDR display.

public struct KIWISurfaceCard<Content: View>: View {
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
        case .materialYou: return cornerRadius * 1.15
        case .dotMatrixPure: return cornerRadius * 0.92
        case .liquidGlass, .frostedBlur: return cornerRadius
        }
    }

    public var body: some View {
        baseCard
            .kiwiSystemLiquidGlass(isLiquidGlass: theme.style == .liquidGlass, cornerRadius: effectiveRadius)
    }

    private var baseCard: some View {
        content()
            .padding(padding)
            .background { surfaceBackground }
            .overlay { surfaceRimOverlay }
            .clipShape(RoundedRectangle(cornerRadius: effectiveRadius, style: .continuous))
            .shadow(
                color: Color.black.opacity(theme.style == .liquidGlass ? 0.18 : 0.16),
                radius: theme.style == .liquidGlass ? 26 : 16,
                x: 0,
                y: 12
            )
    }

    @ViewBuilder
    private var surfaceBackground: some View {
        let shape = RoundedRectangle(cornerRadius: effectiveRadius, style: .continuous)
        switch theme.style {
        case .liquidGlass:
            ZStack {
                // Ultra-transparent crystal lens: lets background aurora & wallpaper colors pass right through!
                shape.fill(Color.white.opacity(max(0.012, theme.glassOpacityLevel * 0.45)))

                // Optical caustic top-left dispersion sheen + subtle bottom curvature
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.16 * theme.specularRimIntensity), location: 0.0),
                            .init(color: theme.accent.primaryColor.opacity(0.035 * theme.specularRimIntensity), location: 0.22),
                            .init(color: .clear, location: 0.58),
                            .init(color: .black.opacity(0.08), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }

        case .frostedBlur:
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(Color.white.opacity(0.04))
            }

        case .materialYou:
            ZStack {
                shape.fill(theme.accent.md3SurfaceContainer)
                shape.fill(
                    LinearGradient(
                        colors: [
                            theme.accent.md3SecondaryContainer.opacity(0.38),
                            theme.accent.md3SurfaceContainer
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }

        case .dotMatrixPure:
            ZStack {
                shape.fill(Color(red: 0.055, green: 0.058, blue: 0.066))
                DotMatrixWallpaperBackdrop(opacity: 0.05)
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
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.34), .white.opacity(0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.9
            )

        case .materialYou:
            shape.strokeBorder(theme.accent.primaryColor.opacity(0.16), lineWidth: 1.0)

        case .dotMatrixPure:
            shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 0.9)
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

    public init(opacity: Double = 0.05) {
        self.opacity = opacity
    }

    public var body: some View {
        Canvas { context, size in
            let step: CGFloat = 12
            let dot: CGFloat = 1.2
            let cols = Int(size.width / step) + 1
            let rows = Int(size.height / step) + 1
            for r in 0..<rows {
                for c in 0..<cols {
                    let rect = CGRect(x: CGFloat(c) * step + 5, y: CGFloat(r) * step + 5, width: dot, height: dot)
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
        self.containerBackground(for: .widget) {
            KIWIWidgetBackgroundView(theme: theme)
        }
        #else
        self
        #endif
    }
}

public struct KIWIWidgetBackgroundView: View {
    public var theme: KIWIThemeConfiguration

    public init(theme: KIWIThemeConfiguration) {
        self.theme = theme
    }

    public var body: some View {
        switch theme.style {
        case .liquidGlass:
            ZStack {
                Color.white.opacity(theme.glassOpacityLevel * 0.38)
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.16 * theme.specularRimIntensity), location: 0.0),
                        .init(color: .clear, location: 0.45),
                        .init(color: .black.opacity(0.06), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                ContainerRelativeShape()
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.68 * theme.specularRimIntensity), location: 0.0),
                                .init(color: theme.accent.primaryColor.opacity(0.20 * theme.specularRimIntensity), location: 0.18),
                                .init(color: .white.opacity(0.05), location: 0.52),
                                .init(color: .white.opacity(0.30 * theme.specularRimIntensity), location: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.15
                    )
            }

        case .frostedBlur:
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                ContainerRelativeShape()
                    .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.9)
            }

        case .materialYou:
            ZStack {
                theme.accent.md3SurfaceContainer
                LinearGradient(
                    colors: [
                        theme.accent.md3SecondaryContainer.opacity(0.40),
                        theme.accent.md3SurfaceContainer
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

        case .dotMatrixPure:
            ZStack {
                Color(red: 0.055, green: 0.058, blue: 0.066)
                DotMatrixWallpaperBackdrop(opacity: 0.05)
            }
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
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Circle()
                .fill(dotCol)
                .frame(width: 6, height: 6)
                .shadow(color: dotCol.opacity(0.70), radius: 4)
                .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.bottom] - 2 }

            Text(title)
                .font(KIWIDesignTokens.cardTitleFont)
                .foregroundStyle(.white.opacity(0.90))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .truncationMode(.tail)

            Spacer(minLength: 6)

            if trailingLabel != nil || trailingText != nil {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let trailingLabel {
                        Text(trailingLabel)
                            .font(KIWIDesignTokens.cardTrailingLabelFont)
                            .foregroundStyle(.white.opacity(0.54))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    if let trailingText {
                        Text(trailingText)
                            .font(KIWIDesignTokens.cardTrailingValueFont)
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
        }
    }
}
