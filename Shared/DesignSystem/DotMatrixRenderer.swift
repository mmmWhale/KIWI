import SwiftUI

// MARK: - Precision VTimer 5x7 Circular Dot-Matrix Font & Time-Block Canvas Renderer

public enum DotMatrixGlyphs {
    public static func bitmap(for character: Character) -> [UInt8] {
        let upper = String(character).uppercased().first ?? " "
        return table[upper] ?? table[" "]!
    }

    private static let table: [Character: [UInt8]] = [
        "0": [0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "1": [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "2": [0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111],
        "3": [0b01110, 0b10001, 0b00001, 0b00110, 0b00001, 0b10001, 0b01110],
        "4": [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
        "5": [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
        "6": [0b01110, 0b10000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
        "7": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        "8": [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        "9": [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00001, 0b01110],

        "A": [0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        "B": [0b11110, 0b10001, 0b10001, 0b11110, 0b10001, 0b10001, 0b11110],
        "C": [0b01110, 0b10001, 0b10000, 0b10000, 0b10000, 0b10001, 0b01110],
        "D": [0b11100, 0b10010, 0b10001, 0b10001, 0b10001, 0b10010, 0b11100],
        "E": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b11111],
        "F": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b10000],
        "G": [0b01110, 0b10001, 0b10000, 0b10111, 0b10001, 0b10001, 0b01110],
        "H": [0b10001, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        "I": [0b01110, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "J": [0b00111, 0b00010, 0b00010, 0b00010, 0b10010, 0b10010, 0b01100],
        "K": [0b10001, 0b10010, 0b10100, 0b11000, 0b10100, 0b10010, 0b10001],
        "L": [0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b11111],
        "M": [0b10001, 0b11011, 0b10101, 0b10101, 0b10001, 0b10001, 0b10001],
        "N": [0b10001, 0b11001, 0b10101, 0b10011, 0b10001, 0b10001, 0b10001],
        "O": [0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "P": [0b11110, 0b10001, 0b10001, 0b11110, 0b10000, 0b10000, 0b10000],
        "Q": [0b01110, 0b10001, 0b10001, 0b10001, 0b10101, 0b10010, 0b01101],
        "R": [0b11110, 0b10001, 0b10001, 0b11110, 0b10100, 0b10010, 0b10001],
        "S": [0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110],
        "T": [0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100],
        "U": [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "V": [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01010, 0b00100],
        "W": [0b10001, 0b10001, 0b10001, 0b10101, 0b10101, 0b11011, 0b10001],
        "X": [0b10001, 0b10001, 0b01010, 0b00100, 0b01010, 0b10001, 0b10001],
        "Y": [0b10001, 0b10001, 0b01010, 0b00100, 0b00100, 0b00100, 0b00100],
        "Z": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b10000, 0b11111],

        ":": [0b00000, 0b00000, 0b00100, 0b00000, 0b00100, 0b00000, 0b00000],
        ".": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00100],
        "%": [0b11001, 0b11010, 0b00010, 0b00100, 0b01000, 0b01011, 0b10011],
        "-": [0b00000, 0b00000, 0b00000, 0b11111, 0b00000, 0b00000, 0b00000],
        "+": [0b00000, 0b00100, 0b00100, 0b11111, 0b00100, 0b00100, 0b00000],
        "/": [0b00001, 0b00010, 0b00010, 0b00100, 0b01000, 0b01000, 0b10000],
        "°": [0b00110, 0b01001, 0b01001, 0b00110, 0b00000, 0b00000, 0b00000],
        "$": [0b00100, 0b01111, 0b10100, 0b01110, 0b00101, 0b11110, 0b00100],
        " ": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000]
    ]
}

// MARK: - VTimer Precision Dot-Matrix Text (Crisp White Numerals + Signal Accent Punctuation)

public struct DotMatrixText: View {
    public var text: String
    public var dotSize: CGFloat
    public var dotSpacing: CGFloat
    public var activeColor: Color
    public var accentPunctuationColor: Color?
    public var inactiveOpacity: Double
    public var enabled: Bool
    public var glow: Bool

    public init(
        _ text: String,
        dotSize: CGFloat = 3.4,
        dotSpacing: CGFloat = 1.15,
        activeColor: Color = .white,
        accentPunctuationColor: Color? = nil,
        inactiveOpacity: Double = 0.08,
        enabled: Bool = true,
        glow: Bool = false
    ) {
        self.text = text
        self.dotSize = dotSize
        self.dotSpacing = dotSpacing
        self.activeColor = activeColor
        self.accentPunctuationColor = accentPunctuationColor
        self.inactiveOpacity = inactiveOpacity
        self.enabled = enabled
        self.glow = glow
    }

    private func columns(for char: Character) -> Int {
        switch char {
        case ":", ".": return 3
        case "°": return 4
        case " ": return 3
        default: return 5
        }
    }

    private func colOffset(for char: Character) -> Int {
        switch char {
        case ":", ".": return 1
        case "°": return 1
        default: return 0
        }
    }

    public var body: some View {
        if enabled {
            let chars = Array(text)
            let pitch = dotSize + dotSpacing
            let charGap = dotSize * 0.95
            let totalWidth: CGFloat = chars.enumerated().reduce(0) { acc, item in
                let cols = CGFloat(columns(for: item.element))
                let w = cols * dotSize + max(0, cols - 1) * dotSpacing
                return acc + w + (item.offset < chars.count - 1 ? charGap : 0)
            }
            let totalHeight = 7 * dotSize + 6 * dotSpacing

            Canvas { context, _ in
                var cursorX: CGFloat = 0
                for char in chars {
                    let rows = DotMatrixGlyphs.bitmap(for: char)
                    let cols = columns(for: char)
                    let offset = colOffset(for: char)
                    let isPunct = (char == ":" || char == "." || char == "%")
                    let litColor = (isPunct && accentPunctuationColor != nil) ? accentPunctuationColor! : activeColor

                    for rowIdx in 0..<7 {
                        let mask = rows[rowIdx]
                        for colIdx in 0..<cols {
                            let bitIndex = 4 - (colIdx + offset)
                            let isLit = ((mask >> bitIndex) & 1) == 1
                            let rect = CGRect(
                                x: cursorX + CGFloat(colIdx) * pitch,
                                y: CGFloat(rowIdx) * pitch,
                                width: dotSize,
                                height: dotSize
                            )
                            let path = Circle().path(in: rect)
                            if isLit {
                                context.fill(path, with: .color(litColor))
                            } else if inactiveOpacity > 0.005 {
                                context.fill(path, with: .color(.white.opacity(inactiveOpacity)))
                            }
                        }
                    }
                    cursorX += CGFloat(cols) * dotSize + CGFloat(max(0, cols - 1)) * dotSpacing + charGap
                }
            }
            .frame(width: max(1, totalWidth), height: totalHeight)
            .shadow(color: glow ? activeColor.opacity(0.22) : .clear, radius: glow ? dotSize * 1.1 : 0)
            .accessibilityLabel(text)
        } else {
            Text(text)
                .font(.system(size: dotSize * 6.9, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .tracking(-0.5)
                .foregroundStyle(activeColor)
        }
    }
}

// MARK: - Authentic VTimer Time Perception Dot Grid
// Passed days = Crisp White (0.90), Today = Signal Red/Accent with Halo, Future = Translucent Glass (0.14)

public struct DotMatrixTimeGrid: View {
    public var totalDots: Int
    public var activeDots: Int
    public var columns: Int
    public var accentColor: Color
    public var passedColor: Color

    public init(
        totalDots: Int,
        activeDots: Int,
        columns: Int = 10,
        accentColor: Color,
        passedColor: Color = .white.opacity(0.90)
    ) {
        self.totalDots = max(1, totalDots)
        self.activeDots = min(max(0, activeDots), max(1, totalDots))
        self.columns = max(2, columns)
        self.accentColor = accentColor
        self.passedColor = passedColor
    }

    public var body: some View {
        GeometryReader { geo in
            let rows = Int(ceil(Double(totalDots) / Double(columns)))
            let spacing: CGFloat = totalDots > 60 ? 3.2 : 4.6
            let maxDotW = (geo.size.width - CGFloat(columns - 1) * spacing) / CGFloat(columns)
            let maxDotH = (geo.size.height - CGFloat(max(0, rows - 1)) * spacing) / CGFloat(max(1, rows))
            let dot = max(2.6, min(maxDotW, maxDotH, 8.0))

            Canvas { context, size in
                let gridW = CGFloat(columns) * dot + CGFloat(columns - 1) * spacing
                let gridH = CGFloat(rows) * dot + CGFloat(max(0, rows - 1)) * spacing
                let originX = max(0, (size.width - gridW) * 0.5)
                let originY = max(0, (size.height - gridH) * 0.5)

                for idx in 0..<totalDots {
                    let r = idx / columns
                    let c = idx % columns
                    let rect = CGRect(
                        x: originX + CGFloat(c) * (dot + spacing),
                        y: originY + CGFloat(r) * (dot + spacing),
                        width: dot,
                        height: dot
                    )
                    let path = Circle().path(in: rect)
                    if idx + 1 < activeDots {
                        context.fill(path, with: .color(passedColor))
                    } else if idx + 1 == activeDots {
                        // Subtle halo around Today's active focal dot!
                        let haloRect = rect.insetBy(dx: -dot * 0.38, dy: -dot * 0.38)
                        context.fill(Circle().path(in: haloRect), with: .color(accentColor.opacity(0.28)))
                        context.fill(path, with: .color(accentColor))
                    } else {
                        context.fill(path, with: .color(.white.opacity(0.14)))
                    }
                }
            }
        }
    }
}

// MARK: - VTimer Flip-Clock Mechanical Split Card (Optional Retro Flip Display)

public struct VTimerFlipCard: View {
    public var valueText: String
    public var unitLabel: String
    public var accentColor: Color

    public init(valueText: String, unitLabel: String, accentColor: Color) {
        self.valueText = valueText
        self.unitLabel = unitLabel
        self.accentColor = accentColor
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
                )

            VStack(spacing: 1) {
                Text(valueText)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text(unitLabel)
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(accentColor)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 9)

            // Mechanical split-flap horizontal seam
            Rectangle()
                .fill(Color.black.opacity(0.32))
                .frame(height: 1)
                .offset(y: -3)
        }
    }
}

// MARK: - 11x11 Precision Dot-Matrix Weather Icon (Nothing / VTimer Style)

public struct DotMatrixWeatherGlyph: View {
    public var condition: KIWIWeatherCondition
    public var accentColor: Color
    public var size: CGFloat

    public init(condition: KIWIWeatherCondition, accentColor: Color, size: CGFloat = 36) {
        self.condition = condition
        self.accentColor = accentColor
        self.size = size
    }

    /// 11x11 bitmap where bit=1 is white cloud/moon and bit=2 is accent sun/bolt!
    private var colorGrid: [[Int]] {
        switch condition {
        case .clearDay:
            return [
                [0,0,0,0,0,2,0,0,0,0,0],
                [0,2,0,0,0,2,0,0,0,2,0],
                [0,0,2,0,2,2,2,0,2,0,0],
                [0,0,0,2,2,2,2,2,0,0,0],
                [0,0,2,2,2,2,2,2,2,0,0],
                [2,2,2,2,2,2,2,2,2,2,2],
                [0,0,2,2,2,2,2,2,2,0,0],
                [0,0,0,2,2,2,2,2,0,0,0],
                [0,0,2,0,2,2,2,0,2,0,0],
                [0,2,0,0,0,2,0,0,0,2,0],
                [0,0,0,0,0,2,0,0,0,0,0]
            ]
        case .partlyCloudy:
            return [
                [0,0,0,0,0,0,2,0,2,0,0],
                [0,0,0,0,0,2,2,2,0,0,0],
                [0,0,0,1,1,1,2,2,2,2,0],
                [0,0,1,1,1,1,1,2,2,0,0],
                [0,1,1,1,1,1,1,1,1,0,0],
                [1,1,1,1,1,1,1,1,1,1,0],
                [1,1,1,1,1,1,1,1,1,1,1],
                [0,1,1,1,1,1,1,1,1,1,0],
                [0,0,0,0,0,0,0,0,0,0,0],
                [0,0,0,0,0,0,0,0,0,0,0],
                [0,0,0,0,0,0,0,0,0,0,0]
            ]
        case .rain, .thunderstorm:
            let drop = (condition == .thunderstorm) ? 2 : 1
            return [
                [0,0,0,1,1,1,1,0,0,0,0],
                [0,0,1,1,1,1,1,1,1,0,0],
                [0,1,1,1,1,1,1,1,1,1,0],
                [1,1,1,1,1,1,1,1,1,1,1],
                [0,1,1,1,1,1,1,1,1,1,0],
                [0,0,0,0,0,0,0,0,0,0,0],
                [0,0,drop,0,0,drop,0,0,drop,0,0],
                [0,drop,0,0,drop,0,0,drop,0,0,0],
                [0,0,0,drop,0,0,drop,0,0,0,0],
                [0,0,drop,0,0,drop,0,0,0,0,0],
                [0,0,0,0,0,0,0,0,0,0,0]
            ]
        default:
            return [
                [0,0,0,0,1,1,1,0,0,0,0],
                [0,0,1,1,1,1,1,1,0,0,0],
                [0,1,1,1,1,1,1,1,1,0,0],
                [1,1,1,1,1,1,1,1,1,1,0],
                [1,1,1,1,1,1,1,1,1,1,1],
                [0,1,1,1,1,1,1,1,1,1,0],
                [0,0,0,0,0,0,0,0,0,0,0],
                [0,0,1,1,1,1,1,1,1,0,0],
                [0,0,0,0,0,0,0,0,0,0,0],
                [0,0,0,1,1,1,1,1,0,0,0],
                [0,0,0,0,0,0,0,0,0,0,0]
            ]
        }
    }

    public var body: some View {
        let matrix = colorGrid
        let spacing: CGFloat = max(1.0, size * 0.032)
        let dot = (size - 10 * spacing) / 11.0

        Canvas { context, _ in
            for r in 0..<11 {
                for c in 0..<11 {
                    let cell = matrix[r][c]
                    let rect = CGRect(
                        x: CGFloat(c) * (dot + spacing),
                        y: CGFloat(r) * (dot + spacing),
                        width: dot,
                        height: dot
                    )
                    let circle = Circle().path(in: rect)
                    if cell == 2 {
                        context.fill(circle, with: .color(accentColor))
                    } else if cell == 1 {
                        context.fill(circle, with: .color(.white.opacity(0.95)))
                    } else {
                        context.fill(circle, with: .color(.white.opacity(0.06)))
                    }
                }
            }
        }
        .frame(width: size, height: size)
    }
}
