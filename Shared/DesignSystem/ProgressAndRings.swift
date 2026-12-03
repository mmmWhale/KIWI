import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - 2D Multi-Row Dot-Matrix & Capsule Progress Indicator
// When blockShape == .dotMatrix, renders a TRUE multi-row 2D LED Matrix (3xN grid of dots),
// never a single flat 1D dotted line!

public struct KIWIProgressBar: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var progress: Double
    public var theme: KIWIThemeConfiguration
    public var tint: Color?
    public var height: CGFloat
    public var segments: Int
    public var matrixRows: Int

    public init(
        progress: Double,
        theme: KIWIThemeConfiguration,
        tint: Color? = nil,
        height: CGFloat = 12,
        segments: Int = 18,
        matrixRows: Int = 3
    ) {
        self.progress = min(max(progress, 0.0), 1.0)
        self.theme = theme
        self.tint = tint
        self.height = height
        self.segments = max(8, segments)
        self.matrixRows = max(2, matrixRows)
    }

    private var focalAccent: Color {
        tint ?? theme.resolvedAccentColor
    }

    /// Automatically expands vertical height when rendering a true multi-row 2D Dot Matrix!
    private var resolvedHeight: CGFloat {
        if theme.style != .materialYou && theme.blockShape == .dotMatrix {
            return max(height, CGFloat(matrixRows) * 5.2 + CGFloat(matrixRows - 1) * 3.0)
        }
        return height
    }

    public var body: some View {
        GeometryReader { geo in
            switch theme.style {
            case .materialYou:
                md3ExpressiveBar(size: geo.size)
            case .frostedBlur:
                if theme.useDotMatrixDigits {
                    blockOrMatrixTrack(size: geo.size)
                } else {
                    smoothOpticalBar(size: geo.size)
                }
            case .liquidGlass, .dotMatrixPure:
                blockOrMatrixTrack(size: geo.size)
            }
        }
        .frame(height: resolvedHeight)
    }

    // MARK: - True 2D Multi-Row Dot Matrix vs Capsule / Slash Track

    @ViewBuilder
    private func blockOrMatrixTrack(size: CGSize) -> some View {
        if theme.blockShape == .dotMatrix {
            twoDimensionalDotMatrix(size: size)
        } else {
            airyCapsuleOrSlashTrack(size: size)
        }
    }

    /// Renders a genuine `matrixRows × cols` 2D grid of circular LEDs filling column-by-column!
    @ViewBuilder
    private func twoDimensionalDotMatrix(size: CGSize) -> some View {
        let rows = matrixRows
        let gap: CGFloat = 3.4
        let dotDiameter = max(3.6, (size.height - CGFloat(rows - 1) * gap) / CGFloat(rows))
        let cols = max(10, Int((size.width + gap) / (dotDiameter + gap)))
        let totalDots = rows * cols
        let litDots = Int((progress * Double(totalDots)).rounded())

        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor {
            let img = KIWIWidgetBitmapRenderer.renderMultiRowDotBar(
                size: CGSize(width: max(20, size.width), height: max(8, size.height)),
                rows: rows,
                progress: progress,
                dotColor: theme.resolvedDotColor.opacity(0.94),
                focalAccent: focalAccent,
                glowColor: theme.resolvedDotGlowColor,
                glowIntensity: theme.resolvedGlowMultiplier,
                inactiveOpacity: theme.style == .dotMatrixPure ? 0.18 : 0.13
            )
            Image(uiImage: img)
                .resizable()
                .interpolation(.high)
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: size.width, height: size.height)
        } else {
            multiRowDotCanvas(cols: cols, rows: rows, dotDiameter: dotDiameter, gap: gap, litDots: litDots)
        }
        #else
        multiRowDotCanvas(cols: cols, rows: rows, dotDiameter: dotDiameter, gap: gap, litDots: litDots)
        #endif
    }

    private func multiRowDotCanvas(cols: Int, rows: Int, dotDiameter: CGFloat, gap: CGFloat, litDots: Int) -> some View {
        let bleedPad: CGFloat = theme.resolvedGlowMultiplier > 0.03 ? max(5.0, dotDiameter * 1.5) : 0
        return Canvas { context, canvasSize in
            let innerW = max(1, canvasSize.width - bleedPad * 2)
            let gridW = CGFloat(cols) * dotDiameter + CGFloat(cols - 1) * gap
            let originX = bleedPad + max(0, (innerW - gridW) * 0.5)

            var dimPath = Path()
            var mainPath = Path()
            var frontierPath = Path()

            for c in 0..<cols {
                for r in 0..<rows {
                    let linearIndex = c * rows + r
                    let rect = CGRect(
                        x: originX + CGFloat(c) * (dotDiameter + gap),
                        y: bleedPad + CGFloat(r) * (dotDiameter + gap),
                        width: dotDiameter,
                        height: dotDiameter
                    )
                    if linearIndex < litDots {
                        if linearIndex >= litDots - rows {
                            frontierPath.addEllipse(in: rect)
                        } else {
                            mainPath.addEllipse(in: rect)
                        }
                    } else {
                        dimPath.addEllipse(in: rect)
                    }
                }
            }

            if !dimPath.isEmpty {
                context.fill(dimPath, with: .color(.white.opacity(theme.style == .dotMatrixPure ? 0.18 : 0.13)))
            }
            DotMatrixPixel.drawPhosphorPath(
                in: &context,
                litPath: mainPath,
                activeColor: theme.resolvedDotColor.opacity(0.95),
                glowColor: theme.resolvedDotGlowColor,
                glowIntensity: theme.resolvedGlowMultiplier,
                dotSize: dotDiameter
            )
            DotMatrixPixel.drawPhosphorPath(
                in: &context,
                litPath: frontierPath,
                activeColor: focalAccent,
                glowColor: focalAccent,
                glowIntensity: theme.resolvedGlowMultiplier,
                dotSize: dotDiameter
            )
        }
        .padding(-bleedPad)
    }

    @ViewBuilder
    private func airyCapsuleOrSlashTrack(size: CGSize) -> some View {
        let count = max(10, min(segments, Int(size.width / 9.2)))
        let activeCount = Int((progress * Double(count)).rounded())

        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor {
            let img = KIWIWidgetBitmapRenderer.renderSegmentedTrack(
                size: CGSize(width: max(20, size.width), height: max(6, size.height)),
                segments: segments,
                progress: progress,
                isCapsule: theme.blockShape == .capsule,
                activeColor: theme.resolvedDotColor.opacity(0.92),
                focalAccent: focalAccent
            )
            Image(uiImage: img)
                .resizable()
                .interpolation(.high)
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: size.width, height: size.height)
        } else {
            Canvas { context, canvasSize in
                let gap: CGFloat = 4.2
                let itemW = max(3.0, (canvasSize.width - CGFloat(count - 1) * gap) / CGFloat(count))
                let h = canvasSize.height

                for i in 0..<count {
                    let x = CGFloat(i) * (itemW + gap)
                    let isPassed = i + 1 < activeCount
                    let isCurrentHead = (i + 1 == activeCount)
                    let color: Color = isCurrentHead ? focalAccent : (isPassed ? theme.resolvedDotColor.opacity(0.90) : Color.white.opacity(0.13))

                    if theme.blockShape == .capsule {
                        let rect = CGRect(x: x, y: 0, width: itemW, height: h)
                        let pill = RoundedRectangle(cornerRadius: itemW * 0.5, style: .continuous).path(in: rect)
                        context.fill(pill, with: .color(color))
                    } else {
                        var path = Path()
                        let slant: CGFloat = min(3.4, h * 0.30)
                        path.move(to: CGPoint(x: x + slant, y: 0))
                        path.addLine(to: CGPoint(x: x + itemW + slant, y: 0))
                        path.addLine(to: CGPoint(x: x + itemW, y: h))
                        path.addLine(to: CGPoint(x: x, y: h))
                        path.closeSubpath()
                        context.fill(path, with: .color(color))
                    }
                }
            }
        }
        #else
        Canvas { context, canvasSize in
            let gap: CGFloat = 4.2
            let itemW = max(3.0, (canvasSize.width - CGFloat(count - 1) * gap) / CGFloat(count))
            let h = canvasSize.height

            for i in 0..<count {
                let x = CGFloat(i) * (itemW + gap)
                let isPassed = i + 1 < activeCount
                let isCurrentHead = (i + 1 == activeCount)
                let color: Color = isCurrentHead ? focalAccent : (isPassed ? theme.resolvedDotColor.opacity(0.90) : Color.white.opacity(0.13))

                if theme.blockShape == .capsule {
                    let rect = CGRect(x: x, y: 0, width: itemW, height: h)
                    let pill = RoundedRectangle(cornerRadius: itemW * 0.5, style: .continuous).path(in: rect)
                    context.fill(pill, with: .color(color))
                } else {
                    var path = Path()
                    let slant: CGFloat = min(3.4, h * 0.30)
                    path.move(to: CGPoint(x: x + slant, y: 0))
                    path.addLine(to: CGPoint(x: x + itemW + slant, y: 0))
                    path.addLine(to: CGPoint(x: x + itemW, y: h))
                    path.addLine(to: CGPoint(x: x, y: h))
                    path.closeSubpath()
                    context.fill(path, with: .color(color))
                }
            }
        }
        #endif
    }

    @ViewBuilder
    private func smoothOpticalBar(size: CGSize) -> some View {
        let barH = min(height, 7.0)
        let fillW = max(barH, size.width * progress)
        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor {
            let img = KIWIWidgetBitmapRenderer.renderCapsuleProgress(
                width: max(12, size.width),
                height: barH,
                fraction: progress,
                activeColor: focalAccent,
                trackColor: Color.white.opacity(0.14),
                showGapAndEndDot: false
            )
            Image(uiImage: img)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: size.width, height: barH)
                .frame(maxHeight: .infinity)
        } else {
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.12))
                    .frame(height: barH)

                if progress > 0.005 {
                    Capsule()
                        .fill(theme.resolvedDotColor.opacity(0.92))
                        .frame(width: min(size.width, fillW), height: barH)
                        .overlay(alignment: .trailing) {
                            Circle()
                                .fill(focalAccent)
                                .frame(width: barH - 1.5, height: barH - 1.5)
                                .padding(.trailing, 1)
                        }
                        .shadow(color: focalAccent.opacity(0.45), radius: 5)
                }
            }
            .frame(maxHeight: .infinity)
        }
        #else
        ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.white.opacity(0.12))
                .frame(height: barH)

            if progress > 0.005 {
                Capsule()
                    .fill(theme.resolvedDotColor.opacity(0.92))
                    .frame(width: min(size.width, fillW), height: barH)
                    .overlay(alignment: .trailing) {
                        Circle()
                            .fill(focalAccent)
                            .frame(width: barH - 1.5, height: barH - 1.5)
                            .padding(.trailing, 1)
                    }
                    .shadow(color: focalAccent.opacity(0.45), radius: 5)
            }
        }
        .frame(maxHeight: .infinity)
        #endif
    }

    @ViewBuilder
    private func md3ExpressiveBar(size: CGSize) -> some View {
        let barH = min(height, 10.0)
        let gap: CGFloat = 5.0
        let activeW = max(0, (size.width - gap) * progress)
        let remainW = max(0, size.width - activeW - (progress > 0.02 && progress < 0.98 ? gap : 0))
        let fillCol = theme.resolvedDotColor

        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor {
            let img = KIWIWidgetBitmapRenderer.renderCapsuleProgress(
                width: max(12, size.width),
                height: barH,
                fraction: progress,
                activeColor: fillCol,
                trackColor: theme.resolvedMD3Secondary,
                showGapAndEndDot: true
            )
            Image(uiImage: img)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: size.width, height: barH)
                .frame(maxHeight: .infinity)
        } else {
            HStack(spacing: progress > 0.02 && progress < 0.98 ? gap : 0) {
                if activeW > 1 {
                    Capsule()
                        .fill(fillCol)
                        .frame(width: activeW, height: barH)
                }
                if remainW > 1 {
                    ZStack(alignment: .trailing) {
                        Capsule()
                            .fill(theme.resolvedMD3Secondary)
                            .frame(width: remainW, height: barH)

                        Circle()
                            .fill(fillCol)
                            .frame(width: 4.5, height: 4.5)
                            .padding(.trailing, 3)
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
        #else
        HStack(spacing: progress > 0.02 && progress < 0.98 ? gap : 0) {
            if activeW > 1 {
                Capsule()
                    .fill(fillCol)
                    .frame(width: activeW, height: barH)
            }
            if remainW > 1 {
                ZStack(alignment: .trailing) {
                    Capsule()
                        .fill(theme.resolvedMD3Secondary)
                        .frame(width: remainW, height: barH)

                    Circle()
                        .fill(fillCol)
                        .frame(width: 4.5, height: 4.5)
                        .padding(.trailing, 3)
                }
            }
        }
        .frame(maxHeight: .infinity)
        #endif
    }
}

// MARK: - Luminous Radial Ring Gauge

public struct KIWIRingGauge: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var progress: Double
    public var theme: KIWIThemeConfiguration
    public var tint: Color?
    public var size: CGFloat
    public var lineWidth: CGFloat
    public var centerText: String?
    public var subtitleText: String?

    public init(
        progress: Double,
        theme: KIWIThemeConfiguration,
        tint: Color? = nil,
        size: CGFloat = 68,
        lineWidth: CGFloat = 5.5,
        centerText: String? = nil,
        subtitleText: String? = nil
    ) {
        self.progress = min(max(progress, 0.0), 1.0)
        self.theme = theme
        self.tint = tint
        self.size = size
        self.lineWidth = lineWidth
        self.centerText = centerText
        self.subtitleText = subtitleText
    }

    private var focalAccent: Color {
        tint ?? theme.resolvedAccentColor
    }

    public var body: some View {
        ZStack {
            #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
            if widgetRenderingMode != .fullColor {
                let img = KIWIWidgetBitmapRenderer.renderRingGauge(
                    size: size,
                    lineWidth: lineWidth,
                    progress: progress,
                    isMD3: theme.style == .materialYou,
                    focalColor: focalAccent,
                    trackColor: theme.style == .materialYou ? theme.resolvedMD3Secondary : Color.white.opacity(0.16)
                )
                Image(uiImage: img)
                    .resizable()
                    .interpolation(.high)
                    .widgetAccentedRenderingMode(.fullColor)
                    .frame(width: size, height: size)
            } else if theme.style == .materialYou {
                md3ArcRing
            } else {
                chronographTickRing
            }
            #else
            if theme.style == .materialYou {
                md3ArcRing
            } else {
                chronographTickRing
            }
            #endif

            VStack(spacing: 2) {
                if let centerText {
                    KIWIWidgetTintedText(
                        centerText,
                        size: size * 0.21,
                        weight: .semibold,
                        design: .rounded,
                        color: theme.resolvedWidgetPrimaryText,
                        glowColor: focalAccent.opacity(0.45 * theme.resolvedGlowMultiplier),
                        glowRadius: 5,
                        monospacedDigits: true,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                }
                if let subtitleText {
                    KIWIWidgetTintedText(
                        subtitleText,
                        size: max(8.0, size * 0.12),
                        weight: .medium,
                        design: .rounded,
                        color: theme.resolvedWidgetMutedText,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                }
            }
        }
        .frame(width: size, height: size)
    }

    private var chronographTickRing: some View {
        let tickCount = 24
        let activeTicks = Int((progress * Double(tickCount)).rounded())

        return Canvas { context, canvasSize in
            let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
            let outerR = min(canvasSize.width, canvasSize.height) * 0.5 - 1.5
            let innerR = outerR - max(5.0, lineWidth * 0.95)

            for i in 0..<tickCount {
                let angle = -Double.pi * 0.5 + (Double(i) / Double(tickCount)) * Double.pi * 2.0
                let cosA = CGFloat(cos(angle))
                let sinA = CGFloat(sin(angle))

                var tick = Path()
                tick.move(to: CGPoint(x: center.x + cosA * innerR, y: center.y + sinA * innerR))
                tick.addLine(to: CGPoint(x: center.x + cosA * outerR, y: center.y + sinA * outerR))

                let isHead = (i + 1 == activeTicks)
                let isLit = (i + 1 < activeTicks)
                let strokeColor: Color = isHead ? focalAccent : (isLit ? theme.resolvedDotColor.opacity(0.92) : Color.white.opacity(0.14))
                let strokeW: CGFloat = isHead ? 2.5 : 1.75

                context.stroke(tick, with: .color(strokeColor), style: StrokeStyle(lineWidth: strokeW, lineCap: .round))
            }
        }
    }

    private var md3ArcRing: some View {
        let gap: Double = 0.05
        return ZStack {
            Circle()
                .trim(from: CGFloat(min(1.0, progress + gap)), to: 1.0)
                .stroke(
                    theme.resolvedMD3Secondary,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            Circle()
                .trim(from: 0.0, to: CGFloat(progress))
                .stroke(
                    focalAccent,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth * 0.5)
    }
}

// MARK: - Concentric Dual/Triple Ring Gauge

public struct KIWIConcentricRings: View {
    public struct RingLayer: Identifiable {
        public let id: String
        public let progress: Double
        public let color: Color

        public init(id: String, progress: Double, color: Color) {
            self.id = id
            self.progress = min(max(progress, 0.0), 1.0)
            self.color = color
        }
    }

    public var layers: [RingLayer]
    public var size: CGFloat
    public var ringWidth: CGFloat
    public var ringSpacing: CGFloat

    public init(layers: [RingLayer], size: CGFloat = 78, ringWidth: CGFloat = 5.5, ringSpacing: CGFloat = 5.5) {
        self.layers = layers
        self.size = size
        self.ringWidth = ringWidth
        self.ringSpacing = ringSpacing
    }

    public var body: some View {
        ZStack {
            ForEach(Array(layers.enumerated()), id: \.element.id) { index, layer in
                let inset = CGFloat(index) * (ringWidth + ringSpacing) + ringWidth * 0.5
                ZStack {
                    Circle()
                        .inset(by: inset)
                        .stroke(Color.white.opacity(0.11), lineWidth: ringWidth)

                    Circle()
                        .inset(by: inset)
                        .trim(from: 0, to: CGFloat(layer.progress))
                        .stroke(
                            index == 0 ? layer.color : Color.white.opacity(index == 1 ? 0.90 : 0.58),
                            style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .shadow(color: index == 0 ? layer.color.opacity(0.35) : .clear, radius: 4)
                }
            }
        }
        .frame(width: size, height: size)
    }
}
