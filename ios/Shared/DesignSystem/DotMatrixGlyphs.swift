import SwiftUI

// MARK: - vTimer-Inspired 5x7 LED Dot-Matrix Typography & Grid Engine
// Renders crisp 5x7 dot-matrix glyphs with active phosphor bloom and subtle inactive matrix dots.

public struct DotMatrixGlyphLibrary: Sendable {
    /// Each character is represented as 7 rows of 5-bit UInt8 bitmasks (MSB = leftmost column, 0b10000 = 16).
    public static let glyphs5x7: [Character: [UInt8]] = [
        "0": [0b01110, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b01110],
        "1": [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "2": [0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111],
        "3": [0b11110, 0b00001, 0b00001, 0b01110, 0b00001, 0b00001, 0b11110],
        "4": [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
        "5": [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
        "6": [0b00110, 0b01000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
        "7": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        "8": [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        "9": [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100],
        ":": [0b00000, 0b00100, 0b00100, 0b00000, 0b00100, 0b00100, 0b00000],
        ".": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00110, 0b00110],
        "%": [0b11001, 0b11010, 0b00010, 0b00100, 0b01000, 0b01011, 0b10011],
        "$": [0b00100, 0b01111, 0b10100, 0b01110, 0b00101, 0b11110, 0b00100],
        "¥": [0b10001, 0b01010, 0b00100, 0b11111, 0b00100, 0b11111, 0b00100],
        "/": [0b00001, 0b00010, 0b00010, 0b00100, 0b01000, 0b01000, 0b10000],
        "-": [0b00000, 0b00000, 0b00000, 0b11111, 0b00000, 0b00000, 0b00000],
        "+": [0b00000, 0b00100, 0b00100, 0b11111, 0b00100, 0b00100, 0b00000],
        "°": [0b01100, 0b10010, 0b10010, 0b01100, 0b00000, 0b00000, 0b00000],
        " ": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000],
        "A": [0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        "B": [0b11110, 0b10001, 0b10001, 0b11110, 0b10001, 0b10001, 0b11110],
        "C": [0b01110, 0b10001, 0b10000, 0b10000, 0b10000, 0b10001, 0b01110],
        "D": [0b11100, 0b10010, 0b10001, 0b10001, 0b10001, 0b10010, 0b11100],
        "E": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b11111],
        "F": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b10000],
        "G": [0b01110, 0b10001, 0b10000, 0b10111, 0b10001, 0b10001, 0b01110],
        "H": [0b10001, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        "I": [0b01110, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "K": [0b10001, 0b10010, 0b10100, 0b11000, 0b10100, 0b10010, 0b10001],
        "L": [0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b11111],
        "M": [0b10001, 0b11011, 0b10101, 0b10101, 0b10001, 0b10001, 0b10001],
        "N": [0b10001, 0b11001, 0b10101, 0b10011, 0b10001, 0b10001, 0b10001],
        "O": [0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "P": [0b11110, 0b10001, 0b10001, 0b11110, 0b10000, 0b10000, 0b10000],
        "R": [0b11110, 0b10001, 0b10001, 0b11110, 0b10100, 0b10010, 0b10001],
        "S": [0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110],
        "T": [0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100],
        "U": [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "V": [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01010, 0b00100],
        "W": [0b10001, 0b10001, 0b10001, 0b10101, 0b10101, 0b11011, 0b10001],
        "X": [0b10001, 0b10001, 0b01010, 0b00100, 0b01010, 0b10001, 0b10001],
        "Y": [0b10001, 0b10001, 0b01010, 0b00100, 0b00100, 0b00100, 0b00100]
    ]

    public static func bitmap(for char: Character) -> [UInt8] {
        let upper = Character(String(char).uppercased())
        return glyphs5x7[upper] ?? glyphs5x7[" "]!
    }
}

// MARK: - DotMatrixText SwiftUI Canvas View
public struct DotMatrixText: View {
    public let text: String
    public var dotSize: CGFloat
    public var dotSpacing: CGFloat
    public var charSpacing: CGFloat
    public var activeColor: Color
    public var inactiveOpacity: Double
    public var glowRadius: CGFloat
    public var useSquareDots: Bool

    public init(
        _ text: String,
        dotSize: CGFloat = 3.2,
        dotSpacing: CGFloat = 1.1,
        charSpacing: CGFloat = 4.0,
        activeColor: Color = Color(red: 1.0, green: 0.42, blue: 0.17),
        inactiveOpacity: Double = 0.12,
        glowRadius: CGFloat = 3.0,
        useSquareDots: Bool = false
    ) {
        self.text = text
        self.dotSize = dotSize
        self.dotSpacing = dotSpacing
        self.charSpacing = charSpacing
        self.activeColor = activeColor
        self.inactiveOpacity = inactiveOpacity
        self.glowRadius = glowRadius
        self.useSquareDots = useSquareDots
    }

    private var characters: [Character] {
        Array(text)
    }

    private func columnCount(for char: Character) -> Int {
        (char == ":" || char == ".") ? 3 : 5
    }

    private var totalWidth: CGFloat {
        guard !characters.isEmpty else { return 0 }
        let pitch = dotSize + dotSpacing
        var width: CGFloat = 0
        for (index, ch) in characters.enumerated() {
            let cols = CGFloat(columnCount(for: ch))
            width += cols * pitch - dotSpacing
            if index < characters.count - 1 {
                width += charSpacing
            }
        }
        return width
    }

    private var totalHeight: CGFloat {
        let pitch = dotSize + dotSpacing
        return 7 * pitch - dotSpacing
    }

    public var body: some View {
        Canvas { context, _ in
            let pitch = dotSize + dotSpacing
            var cursorX: CGFloat = 0

            for ch in characters {
                let rows = DotMatrixGlyphLibrary.bitmap(for: ch)
                let isNarrow = (ch == ":" || ch == ".")
                let colStart = isNarrow ? 1 : 0
                let colEnd = isNarrow ? 3 : 4

                for row in 0..<7 {
                    let rowBits = rows[row]
                    for col in colStart...colEnd {
                        let bitIndex = 4 - col
                        let isLit = ((rowBits >> bitIndex) & 1) == 1
                        let localCol = CGFloat(col - colStart)
                        let x = cursorX + localCol * pitch
                        let y = CGFloat(row) * pitch
                        let rect = CGRect(x: x, y: y, width: dotSize, height: dotSize)
                        let path = useSquareDots
                            ? Path(roundedRect: rect, cornerRadius: dotSize * 0.22)
                            : Path(ellipseIn: rect)

                        if isLit {
                            if glowRadius > 0 {
                                var glowCtx = context
                                glowCtx.addFilter(.shadow(color: activeColor.opacity(0.65), radius: glowRadius, x: 0, y: 0))
                                glowCtx.fill(path, with: .color(activeColor))
                            } else {
                                context.fill(path, with: .color(activeColor))
                            }
                        } else if inactiveOpacity > 0 {
                            context.fill(path, with: .color(.primary.opacity(inactiveOpacity)))
                        }
                    }
                }
                let renderedCols = CGFloat(colEnd - colStart + 1)
                cursorX += renderedCols * pitch - dotSpacing + charSpacing
            }
        }
        .frame(width: totalWidth, height: totalHeight)
        .accessibilityLabel(text)
    }
}

// MARK: - vTimer Dot-Matrix Progress Grid (Time Progress / Quota Matrix Bar)
public struct DotMatrixProgressGrid: View {
    public let totalDots: Int
    public let activeDots: Int
    public let columns: Int
    public var dotSize: CGFloat = 4.5
    public var spacing: CGFloat = 2.5
    public var activeColor: Color
    public var highlightCurrentDot: Bool = true

    public init(
        totalDots: Int,
        activeDots: Int,
        columns: Int,
        dotSize: CGFloat = 4.5,
        spacing: CGFloat = 2.5,
        activeColor: Color,
        highlightCurrentDot: Bool = true
    ) {
        self.totalDots = max(1, totalDots)
        self.activeDots = min(max(0, activeDots), totalDots)
        self.columns = max(1, columns)
        self.dotSize = dotSize
        self.spacing = spacing
        self.activeColor = activeColor
        self.highlightCurrentDot = highlightCurrentDot
    }

    public var body: some View {
        let rows = Int(ceil(Double(totalDots) / Double(columns)))
        let pitch = dotSize + spacing
        let width = CGFloat(columns) * pitch - spacing
        let height = CGFloat(rows) * pitch - spacing

        Canvas { context, _ in
            for idx in 0..<totalDots {
                let r = idx / columns
                let c = idx % columns
                let rect = CGRect(x: CGFloat(c) * pitch, y: CGFloat(r) * pitch, width: dotSize, height: dotSize)
                let circle = Path(ellipseIn: rect)

                if idx < activeDots - 1 || (!highlightCurrentDot && idx < activeDots) {
                    context.fill(circle, with: .color(activeColor))
                } else if highlightCurrentDot && idx == activeDots - 1 {
                    var pulseCtx = context
                    pulseCtx.addFilter(.shadow(color: activeColor, radius: 4))
                    pulseCtx.fill(circle, with: .color(.white))
                    pulseCtx.stroke(circle, with: .color(activeColor), lineWidth: 1.2)
                } else {
                    context.fill(circle, with: .color(.primary.opacity(0.14)))
                }
            }
        }
        .frame(width: width, height: height)
    }
}
