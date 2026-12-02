import SwiftUI

// MARK: - 2D Multi-Row Dot-Matrix & Capsule Progress Indicator
// When blockShape == .dotMatrix, renders a TRUE multi-row 2D LED Matrix (3xN grid of dots),
// never a single flat 1D dotted line!

public struct KIWIProgressBar: View {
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
        tint ?? theme.accent.primaryColor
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
    private func twoDimensionalDotMatrix(size: CGSize) -> some View {
        let rows = matrixRows
        let gap: CGFloat = 3.4
        let dotDiameter = max(3.6, (size.height - CGFloat(rows - 1) * gap) / CGFloat(rows))
        let cols = max(10, Int((size.width + gap) / (dotDiameter + gap)))
        let totalDots = rows * cols
        let litDots = Int((progress * Double(totalDots)).rounded())

        return Canvas { context, canvasSize in
            let gridW = CGFloat(cols) * dotDiameter + CGFloat(cols - 1) * gap
            let originX = max(0, (canvasSize.width - gridW) * 0.5)

            for c in 0..<cols {
                for r in 0..<rows {
                    // Column-major index so matrix fills cleanly left-to-right across all rows
                    let linearIndex = c * rows + r
                    let rect = CGRect(
                        x: originX + CGFloat(c) * (dotDiameter + gap),
                        y: CGFloat(r) * (dotDiameter + gap),
                        width: dotDiameter,
                        height: dotDiameter
                    )
                    let circle = Circle().path(in: rect)

                    if linearIndex < litDots {
                        let isFrontierCol = (linearIndex >= litDots - rows)
                        let baseDotCol = theme.resolvedDotColor
                        let dotColor = isFrontierCol ? focalAccent : baseDotCol.opacity(0.94)
                        if theme.dotGlowIntensity > 0.05 {
                            let halo = rect.insetBy(dx: -dotDiameter * 0.38, dy: -dotDiameter * 0.38)
                            context.fill(
                                Circle().path(in: halo),
                                with: .color((isFrontierCol ? focalAccent : theme.resolvedDotGlowColor).opacity(0.22 * theme.dotGlowIntensity))
                            )
                        }
                        context.fill(circle, with: .color(dotColor))
                    } else {
                        context.fill(circle, with: .color(.white.opacity(theme.style == .dotMatrixPure ? 0.18 : 0.13)))
                    }
                }
            }
        }
    }

    private func airyCapsuleOrSlashTrack(size: CGSize) -> some View {
        let count = max(10, min(segments, Int(size.width / 9.2)))
        let activeCount = Int((progress * Double(count)).rounded())

        return Canvas { context, canvasSize in
            let gap: CGFloat = 4.2
            let itemW = max(3.0, (canvasSize.width - CGFloat(count - 1) * gap) / CGFloat(count))
            let h = canvasSize.height

            for i in 0..<count {
                let x = CGFloat(i) * (itemW + gap)
                let isPassed = i + 1 < activeCount
                let isCurrentHead = (i + 1 == activeCount)
                let color: Color = isCurrentHead ? focalAccent : (isPassed ? Color.white.opacity(0.90) : Color.white.opacity(0.13))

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

    private func smoothOpticalBar(size: CGSize) -> some View {
        let barH = min(height, 7.0)
        let fillW = max(barH, size.width * progress)
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.white.opacity(0.12))
                .frame(height: barH)

            if progress > 0.005 {
                Capsule()
                    .fill(Color.white.opacity(0.92))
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

    private func md3ExpressiveBar(size: CGSize) -> some View {
        let barH = min(height, 10.0)
        let gap: CGFloat = 5.0
        let activeW = max(0, (size.width - gap) * progress)
        let remainW = max(0, size.width - activeW - (progress > 0.02 && progress < 0.98 ? gap : 0))
        let fillCol = theme.resolvedDotColor

        return HStack(spacing: progress > 0.02 && progress < 0.98 ? gap : 0) {
            if activeW > 1 {
                Capsule()
                    .fill(fillCol)
                    .frame(width: activeW, height: barH)
            }
            if remainW > 1 {
                ZStack(alignment: .trailing) {
                    Capsule()
                        .fill(theme.accent.md3SecondaryContainer)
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
}

// MARK: - Luminous Radial Ring Gauge

public struct KIWIRingGauge: View {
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
        tint ?? theme.accent.primaryColor
    }

    public var body: some View {
        ZStack {
            if theme.style == .materialYou {
                md3ArcRing
            } else {
                chronographTickRing
            }

            VStack(spacing: 2) {
                if let centerText {
                    Text(centerText)
                        .font(.system(size: size * 0.21, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .shadow(color: focalAccent.opacity(0.35 * theme.dotGlowIntensity), radius: 5)
                }
                if let subtitleText {
                    Text(subtitleText)
                        .font(.system(size: max(8.0, size * 0.12), weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.48))
                        .lineLimit(1)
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
                let strokeColor: Color = isHead ? focalAccent : (isLit ? Color.white.opacity(0.92) : Color.white.opacity(0.14))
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
                    theme.accent.md3SecondaryContainer,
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
