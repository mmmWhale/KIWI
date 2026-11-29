import SwiftUI

// MARK: - Dot-Matrix Digits & String Renderer

public struct DotMatrixTextView: View {
    public var text: String
    public var dotSize: CGFloat
    public var dotSpacing: CGFloat
    public var charSpacing: CGFloat
    public var style: DotPixelStyle
    public var activeColor: Color
    public var inactiveColor: Color
    public var showGhostDots: Bool

    public init(
        _ text: String,
        dotSize: CGFloat = 3.5,
        dotSpacing: CGFloat = 1.2,
        charSpacing: CGFloat = 3.5,
        style: DotPixelStyle = .nothingCircle,
        activeColor: Color,
        inactiveColor: Color = .white.opacity(0.08),
        showGhostDots: Bool = true
    ) {
        self.text = text
        self.dotSize = dotSize
        self.dotSpacing = dotSpacing
        self.charSpacing = charSpacing
        self.style = style
        self.activeColor = activeColor
        self.inactiveColor = inactiveColor
        self.showGhostDots = showGhostDots
    }

    private var characters: [Character] { Array(text) }

    private var glyphWidth: CGFloat {
        CGFloat(DotMatrixFont.columns) * dotSize + CGFloat(DotMatrixFont.columns - 1) * dotSpacing
    }

    private var glyphHeight: CGFloat {
        CGFloat(DotMatrixFont.rows) * dotSize + CGFloat(DotMatrixFont.rows - 1) * dotSpacing
    }

    private var totalWidth: CGFloat {
        guard !characters.isEmpty else { return 0 }
        return CGFloat(characters.count) * glyphWidth + CGFloat(max(0, characters.count - 1)) * charSpacing
    }

    public var body: some View {
        Canvas { context, _ in
            for (charIndex, char) in characters.enumerated() {
                let bitmap = DotMatrixFont.bitmap(for: char)
                let originX = CGFloat(charIndex) * (glyphWidth + charSpacing)

                for row in 0..<DotMatrixFont.rows {
                    for col in 0..<DotMatrixFont.columns {
                        let lit = DotMatrixFont.isLit(row: row, col: col, in: bitmap)
                        guard lit || showGhostDots else { continue }

                        let x = originX + CGFloat(col) * (dotSize + dotSpacing)
                        let y = CGFloat(row) * (dotSize + dotSpacing)
                        let rect = pixelRect(x: x, y: y, baseSize: dotSize, style: style)
                        let path = pixelPath(in: rect, style: style)

                        context.fill(path, with: .color(lit ? activeColor : inactiveColor))
                    }
                }
            }
        }
        .frame(width: totalWidth, height: glyphHeight)
        .accessibilityLabel(text)
    }
}

// MARK: - vTimer × AI Quota Matrix Progress Grid

/// Renders a 2D dot-matrix grid for 5h / Weekly quota usage, optionally overlaying the window's elapsed time marker.
public struct DotMatrixQuotaGridView: View {
    public var usedPercent: Double
    public var elapsedFraction: Double?
    public var columns: Int
    public var rows: Int
    public var style: DotPixelStyle
    public var activeColor: Color
    public var paceMarkerColor: Color
    public var inactiveColor: Color

    public init(
        usedPercent: Double,
        elapsedFraction: Double? = nil,
        columns: Int = 20,
        rows: Int = 3,
        style: DotPixelStyle = .nothingCircle,
        activeColor: Color,
        paceMarkerColor: Color = .white,
        inactiveColor: Color = .white.opacity(0.09)
    ) {
        self.usedPercent = min(max(usedPercent, 0), 100)
        self.elapsedFraction = elapsedFraction
        self.columns = max(columns, 1)
        self.rows = max(rows, 1)
        self.style = style
        self.activeColor = activeColor
        self.paceMarkerColor = paceMarkerColor
        self.inactiveColor = inactiveColor
    }

    public var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                let totalDots = columns * rows
                let litCount = Int((usedPercent / 100.0 * Double(totalDots)).rounded())
                let paceIndex: Int? = elapsedFraction.map {
                    min(totalDots - 1, max(0, Int(($0 * Double(totalDots)).rounded()) - 1))
                }

                let spacing: CGFloat = 2.2
                let cellW = max(2, (size.width - CGFloat(columns - 1) * spacing) / CGFloat(columns))
                let cellH = max(2, (size.height - CGFloat(rows - 1) * spacing) / CGFloat(rows))
                let dotDim = min(cellW, cellH)
                let offsetY = max(0, (size.height - (CGFloat(rows) * dotDim + CGFloat(rows - 1) * spacing)) / 2)

                // Fill column-first so horizontal progress reads left-to-right like a hardware meter
                for col in 0..<columns {
                    for row in 0..<rows {
                        let linearIndex = col * rows + row
                        let x = CGFloat(col) * (cellW + spacing) + (cellW - dotDim) / 2
                        let y = offsetY + CGFloat(row) * (dotDim + spacing)
                        let rect = pixelRect(x: x, y: y, baseSize: dotDim, style: style)
                        let path = pixelPath(in: rect, style: style)

                        let color: Color
                        if paceIndex == linearIndex {
                            color = paceMarkerColor
                        } else if linearIndex < litCount {
                            color = activeColor
                        } else {
                            color = inactiveColor
                        }
                        context.fill(path, with: .color(color))
                    }
                }
            }
        }
    }
}

// MARK: - vTimer Time-Passage Matrix (Today 24h / Week 7d)

public struct VTimerDayPassageMatrixView: View {
    public var date: Date
    public var style: DotPixelStyle
    public var theme: DotColorTheme

    public init(date: Date = .now, style: DotPixelStyle, theme: DotColorTheme) {
        self.date = date
        self.style = style
        self.theme = theme
    }

    private var dayProgressPercent: Double {
        let cal = Calendar.current
        let start = cal.startOfDay(for: date)
        let elapsed = date.timeIntervalSince(start)
        return min(max(elapsed / 86_400.0 * 100.0, 0), 100)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                DotMatrixTextView(
                    "DAY PASSAGE",
                    dotSize: 1.8,
                    dotSpacing: 0.7,
                    charSpacing: 2.2,
                    style: style,
                    activeColor: theme.primaryTextColor.opacity(0.75),
                    inactiveColor: .clear,
                    showGhostDots: false
                )
                Spacer()
                DotMatrixTextView(
                    String(format: "%02d%%", Int(dayProgressPercent.rounded())),
                    dotSize: 2.2,
                    dotSpacing: 0.8,
                    charSpacing: 2.4,
                    style: style,
                    activeColor: theme.secondaryAccent,
                    inactiveColor: theme.inactiveDotColor,
                    showGhostDots: true
                )
            }
            // 24 columns x 2 rows = 48 half-hour blocks of today
            DotMatrixQuotaGridView(
                usedPercent: dayProgressPercent,
                columns: 24,
                rows: 2,
                style: style,
                activeColor: theme.secondaryAccent.opacity(0.85),
                paceMarkerColor: theme.activeColor,
                inactiveColor: theme.inactiveDotColor
            )
            .frame(height: 14)
        }
    }
}

// MARK: - Shared Pixel Geometry Helpers

private func pixelRect(x: CGFloat, y: CGFloat, baseSize: CGFloat, style: DotPixelStyle) -> CGRect {
    switch style {
    case .nothingCircle, .retroSquare:
        return CGRect(x: x, y: y, width: baseSize, height: baseSize)
    case .capsuleLED:
        let h = max(1.6, baseSize * 0.72)
        return CGRect(x: x, y: y + (baseSize - h) / 2, width: baseSize * 1.08, height: h)
    }
}

private func pixelPath(in rect: CGRect, style: DotPixelStyle) -> Path {
    switch style {
    case .nothingCircle:
        return Path(ellipseIn: rect)
    case .retroSquare:
        return Path(roundedRect: rect, cornerRadius: max(0.5, rect.width * 0.14))
    case .capsuleLED:
        return Path(roundedRect: rect, cornerRadius: rect.height / 2)
    }
}
