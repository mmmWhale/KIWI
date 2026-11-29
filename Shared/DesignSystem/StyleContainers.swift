import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Authentic Optical Surface Engine
// 1. Liquid Glass (iOS 26 Refractive Lens: Asymmetric 135° Fresnel Specular Rim + Inner Meniscus + Ultra-Clear Base)
// 2. Frosted Blur (High-Saturation Apple Spatial Gaussian Frosted Glass)
// 3. Google MD3 Expressive (Tonal Pastel/Dark Container + Pill Geometry)
// 4. vTimer Classic Dot-Matrix (Matte Carbon Braun/Nothing Surface + Subtle Grid)

public struct KIWISurfaceCard<Content: View>: View {
    public var theme: KIWIThemeConfiguration
    public var cornerRadius: CGFloat
    public var padding: CGFloat
    @ViewBuilder public var content: () -> Content

    public init(
        theme: KIWIThemeConfiguration,
        cornerRadius: CGFloat = 26,
        padding: CGFloat = 16,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.theme = theme
        self.cornerRadius = cornerRadius * CGFloat(theme.cornerRadiusScale)
        self.padding = padding
        self.content = content
    }

    private var effectiveRadius: CGFloat {
        switch theme.style {
        case .materialYou: return cornerRadius * 1.16
        case .dotMatrixPure: return cornerRadius * 0.92
        case .liquidGlass, .frostedBlur: return cornerRadius
        }
    }

    public var body: some View {
        content()
            .padding(padding)
            .background { surfaceBackground }
            .overlay { surfaceRimOverlay }
            .clipShape(RoundedRectangle(cornerRadius: effectiveRadius, style: .continuous))
            .shadow(
                color: .black.opacity(theme.style == .liquidGlass ? 0.24 : 0.18),
                radius: theme.style == .liquidGlass ? 22 : 14,
                x: 0,
                y: 10
            )
    }

    @ViewBuilder
    private var surfaceBackground: some View {
        let shape = RoundedRectangle(cornerRadius: effectiveRadius, style: .continuous)
        switch theme.style {
        case .liquidGlass:
            ZStack {
                // Optical clear glass base — wallpaper colors refract cleanly underneath
                shape.fill(Color.white.opacity(max(0.03, theme.glassOpacityLevel * 0.65)))

                // Top-left lens refraction sheen + subtle bottom curvature depth
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.20 * theme.specularRimIntensity), location: 0.0),
                            .init(color: .white.opacity(0.03), location: 0.32),
                            .init(color: .clear, location: 0.65),
                            .init(color: .black.opacity(0.14), location: 1.0)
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
                shape.fill(Color(red: 0.065, green: 0.068, blue: 0.075))
                DotMatrixWallpaperBackdrop(opacity: 0.055)
            }
        }
    }

    @ViewBuilder
    private var surfaceRimOverlay: some View {
        let shape = RoundedRectangle(cornerRadius: effectiveRadius, style: .continuous)
        switch theme.style {
        case .liquidGlass:
            ZStack {
                // Asymmetric 135° Fresnel specular edge catch
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.72 * theme.specularRimIntensity), location: 0.0),
                            .init(color: .white.opacity(0.14 * theme.specularRimIntensity), location: 0.28),
                            .init(color: .white.opacity(0.04), location: 0.55),
                            .init(color: .white.opacity(0.32 * theme.specularRimIntensity), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.15
                )

                // Inner top meniscus thickness illusion
                shape
                    .inset(by: 1.0)
                    .strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.28 * theme.specularRimIntensity), .clear],
                            startPoint: .top,
                            endPoint: .center
                        ),
                        lineWidth: 0.6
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
            shape.strokeBorder(Color.white.opacity(0.11), lineWidth: 0.9)
        }
    }
}

// MARK: - Fine Geometric Dot Backdrop

public struct DotMatrixWallpaperBackdrop: View {
    public var opacity: Double

    public init(opacity: Double = 0.06) {
        self.opacity = opacity
    }

    public var body: some View {
        Canvas { context, size in
            let step: CGFloat = 10
            let dot: CGFloat = 1.25
            let cols = Int(size.width / step) + 1
            let rows = Int(size.height / step) + 1
            for r in 0..<rows {
                for c in 0..<cols {
                    let rect = CGRect(x: CGFloat(c) * step + 4, y: CGFloat(r) * step + 4, width: dot, height: dot)
                    context.fill(Circle().path(in: rect), with: .color(.white.opacity(opacity)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - WidgetKit Root Container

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
                Color.white.opacity(theme.glassOpacityLevel * 0.5)
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.18 * theme.specularRimIntensity), location: 0.0),
                        .init(color: .clear, location: 0.45),
                        .init(color: .black.opacity(0.10), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                ContainerRelativeShape()
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0.62 * theme.specularRimIntensity), location: 0.0),
                                .init(color: .white.opacity(0.08), location: 0.5),
                                .init(color: .white.opacity(0.28 * theme.specularRimIntensity), location: 1.0)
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
                    .strokeBorder(Color.white.opacity(0.26), lineWidth: 0.9)
            }

        case .materialYou:
            ZStack {
                theme.accent.md3SurfaceContainer
                LinearGradient(
                    colors: [
                        theme.accent.md3SecondaryContainer.opacity(0.42),
                        theme.accent.md3SurfaceContainer
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

        case .dotMatrixPure:
            ZStack {
                Color(red: 0.06, green: 0.062, blue: 0.07)
                DotMatrixWallpaperBackdrop(opacity: 0.06)
            }
        }
    }
}

// MARK: - Editorial Minimalist Header (vTimer / Braun Style — Clean Dot Indicator + Subtle Label)

public struct KIWIHeaderBadge: View {
    public var title: String
    public var icon: String
    public var theme: KIWIThemeConfiguration
    public var trailingText: String?

    public init(title: String, icon: String, theme: KIWIThemeConfiguration, trailingText: String? = nil) {
        self.title = title
        self.icon = icon
        self.theme = theme
        self.trailingText = trailingText
    }

    public var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(theme.accent.primaryColor)
                .frame(width: 5.5, height: 5.5)

            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .tracking(0.3)
                .foregroundStyle(.white.opacity(0.76))
                .lineLimit(1)

            Spacer(minLength: 4)

            if let trailingText {
                Text(trailingText)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.48))
            }
        }
    }
}
