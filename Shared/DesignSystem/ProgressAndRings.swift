import SwiftUI

// MARK: - Spacious Time-Block Progress Bar
// Uses generous pitch and airy spacing between rounded pills / slashes / dots so bars breathe cleanly.

public struct KIWIProgressBar: View {
    public var progress: Double
    public var theme: KIWIThemeConfiguration
    public var tint: Color?
    public var height: CGFloat
    public var segments: Int

    public init(
        progress: Double,
        theme: KIWIThemeConfiguration,
        tint: Color? = nil,
        height: CGFloat = 11,
        segments: Int = 18
    ) {
        self.progress = min(max(progress, 0.0), 1.0)
        self.theme = theme
        self.tint = tint
        self.height = height
        self.segments = max(8, segments)
    }

    private var focalAccent: Color {
        tint ?? theme.accent.primaryColor
    }

    public var body: some View {
        GeometryReader { geo in
            switch theme.style {
            case .materialYou:
                md3ExpressiveBar(size: geo.size)
            case .frostedBlur:
                if theme.useDotMatrixDigits {
                    airyBlockTrack(size: geo.size)
                } else {
                    smoothOpticalBar(size: geo.size)
                }
            case .liquidGlass, .dotMatrixPure:
                airyBlockTrack(size: geo.size)
            }
        }
        .frame(height: height)
    }

    // MARK: - Airy Capsule / Slash / Dot Time-Block Track

    @ViewBuilder
    private func airyBlockTrack(size: CGSize) -> some View {
        let count = max(10, min(segments, Int(size.width / 9.2)))
        let activeCount = Int((progress * Double(count)).rounded())

        Canvas { context, canvasSize in
            let gap: CGFloat = 4.2
            let itemW = max(3.0, (canvasSize.width - CGFloat(count - 1) * gap) / CGFloat(count))
            let h = canvasSize.height

            for i in 0..<count {
                let x = CGFloat(i) * (itemW + gap)
                let isPassed = i + 1 < activeCount
                let isCurrentHead = (i + 1 == activeCount)

                let color: Color
                if isCurrentHead {
                    color = focalAccent
                } else if isPassed {
                    color = .white.opacity(0.90)
                } else {
                    color = .white.opacity(0.14)
                }

                switch theme.blockShape {
                case .capsule:
                    let rect = CGRect(x: x, y: 0, width: itemW, height: h)
                    let pill = RoundedRectangle(cornerRadius: itemW * 0.5, style: .continuous).path(in: rect)
                    context.fill(pill, with: .color(color))

                case .slash:
                    var path = Path()
                    let slant: CGFloat = min(3.4, h * 0.30)
                    path.move(to: CGPoint(x: x + slant, y: 0))
                    path.addLine(to: CGPoint(x: x + itemW + slant, y: 0))
                    path.addLine(to: CGPoint(x: x + itemW, y: h))
                    path.addLine(to: CGPoint(x: x, y: h))
                    path.closeSubpath()
                    context.fill(path, with: .color(color))

                case .dotMatrix:
                    let d = min(itemW * 1.1, h * 0.85)
                    let rect = CGRect(x: x + (itemW - d) * 0.5, y: (h - d) * 0.5, width: d, height: d)
                    context.fill(Circle().path(in: rect), with: .color(color))
                }
            }
        }
    }

    // MARK: - Smooth Optical Glass Tube

    private func smoothOpticalBar(size: CGSize) -> some View {
        let barH = min(height, 7.0)
        let fillW = max(barH, size.width * progress)
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.white.opacity(0.13))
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
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Google Material Design 3 Expressive Gap Track

    private func md3ExpressiveBar(size: CGSize) -> some View {
        let barH = min(height, 10.0)
        let gap: CGFloat = 5.0
        let activeW = max(0, (size.width - gap) * progress)
        let remainW = max(0, size.width - activeW - (progress > 0.02 && progress < 0.98 ? gap : 0))

        return HStack(spacing: progress > 0.02 && progress < 0.98 ? gap : 0) {
            if activeW > 1 {
                Capsule()
                    .fill(theme.accent.primaryColor)
                    .frame(width: activeW, height: barH)
            }
            if remainW > 1 {
                ZStack(alignment: .trailing) {
                    Capsule()
                        .fill(theme.accent.md3SecondaryContainer)
                        .frame(width: remainW, height: barH)

                    Circle()
                        .fill(theme.accent.primaryColor)
                        .frame(width: 4.5, height: 4.5)
                        .padding(.trailing, 3)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Precision Radial Tick-Mark & Arc Ring Gauge (Clean 24-28 Tick Rhythm)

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
                let strokeColor: Color = isHead ? focalAccent : (isLit ? .white.opacity(0.92) : .white.opacity(0.14))
                let strokeW: CGFloat = isHead ? 2.4 : 1.75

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

// MARK: - Airy Concentric Multi-Ring Gauge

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
                            index == 0 ? layer.color : .white.opacity(index == 1 ? 0.88 : 0.55),
                            style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                }
            }
        }
        .frame(width: size, height: size)
    }
}
