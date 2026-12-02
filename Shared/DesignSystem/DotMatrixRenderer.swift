import SwiftUI
#if canImport(CoreText)
import CoreText
#endif

public enum KIWIDotFontRegistrar {
    private static let registered: Bool = {
        #if canImport(CoreText)
        if let url = Bundle.main.url(forResource: "KIWIDotMatrix", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        #endif
        return true
    }()

    public static func ensureRegistered() {
        _ = registered
    }

    public static func font(size: CGFloat, useDotMatrix: Bool = true) -> Font {
        ensureRegistered()
        if useDotMatrix {
            return .custom("KIWIDotMatrix", size: size)
        }
        return .system(size: size * 0.82, weight: .bold, design: .monospaced)
    }
}

// MARK: - KIWI 5x7 Luminous Phosphor Dot-Matrix Renderer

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
        "_": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b11111],
        "+": [0b00000, 0b00100, 0b00100, 0b11111, 0b00100, 0b00100, 0b00000],
        "=": [0b00000, 0b00000, 0b11111, 0b00000, 0b11111, 0b00000, 0b00000],
        "/": [0b00001, 0b00010, 0b00010, 0b00100, 0b01000, 0b01000, 0b10000],
        "!": [0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00000, 0b00100],
        "?": [0b01110, 0b10001, 0b00001, 0b00110, 0b00100, 0b00000, 0b00100],
        "#": [0b01010, 0b11111, 0b01010, 0b01010, 0b11111, 0b01010, 0b00000],
        "*": [0b00100, 0b10101, 0b01110, 0b11111, 0b01110, 0b10101, 0b00100],
        "@": [0b01110, 0b10001, 0b10111, 0b10101, 0b10110, 0b10000, 0b01110],
        "&": [0b01100, 0b10010, 0b10100, 0b01000, 0b10101, 0b10010, 0b01101],
        "<": [0b00010, 0b00100, 0b01000, 0b10000, 0b01000, 0b00100, 0b00010],
        ">": [0b01000, 0b00100, 0b00010, 0b00001, 0b00010, 0b00100, 0b01000],
        "(": [0b00010, 0b00100, 0b01000, 0b01000, 0b01000, 0b00100, 0b00010],
        ")": [0b01000, 0b00100, 0b00010, 0b00010, 0b00010, 0b00100, 0b01000],
        "♥": [0b01010, 0b11111, 0b11111, 0b11111, 0b01110, 0b00100, 0b00000],
        "°": [0b00110, 0b01001, 0b01001, 0b00110, 0b00000, 0b00000, 0b00000],
        "$": [0b00100, 0b01111, 0b10100, 0b01110, 0b00101, 0b11110, 0b00100],
        "¥": [0b10001, 0b01010, 0b00100, 0b11111, 0b00100, 0b11111, 0b00100],
        " ": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000]
    ]
}

// MARK: - Single Shared Pixel Renderer (Guarantees 1:1 Identical Dot Size & Optical Glow Between Left Digits & Right Matrix!)

public enum DotMatrixPixel {
    /// Renders one LED dot at its EXACT geometric diameter (`rect.width`) with a subtle non-inflating diffuse halo.
    /// Both `DotMatrixText` and `FullSpanWeeklyDotMatrix` call this exact method so circles are pixel-for-pixel identical!
    public static func draw(
        in context: inout GraphicsContext,
        rect: CGRect,
        isLit: Bool,
        activeColor: Color,
        glowColor: Color,
        glowIntensity: Double,
        inactiveOpacity: Double
    ) {
        let dotSize = rect.width
        let coreCircle = Circle().path(in: rect)

        if isLit {
            if glowIntensity > 0.02 {
                // Soft diffuse ambient bloom only (never an opaque expanded ring that inflates apparent dot diameter!)
                let bloomRect = rect.insetBy(dx: -dotSize * 0.48, dy: -dotSize * 0.48)
                context.fill(
                    Circle().path(in: bloomRect),
                    with: .color(glowColor.opacity(0.16 * glowIntensity))
                )
            }
            // Exact geometric LED circle (identical radius = dotSize / 2 on both sides!)
            context.fill(coreCircle, with: .color(activeColor))
        } else if inactiveOpacity > 0.005 {
            context.fill(coreCircle, with: .color(.white.opacity(inactiveOpacity)))
        }
    }
}

// MARK: - Unified Phosphor Glow Dot-Matrix Text

public struct DotMatrixText: View {
    public var text: String
    public var dotSize: CGFloat
    public var dotSpacing: CGFloat
    public var activeColor: Color
    public var accentPunctuationColor: Color?
    public var glowColor: Color?
    public var glowIntensity: Double
    public var inactiveOpacity: Double
    public var enabled: Bool
    public var glow: Bool

    public init(
        _ text: String,
        dotSize: CGFloat = KIWIDesignTokens.stdDotSize,
        dotSpacing: CGFloat = KIWIDesignTokens.stdDotGap,
        activeColor: Color = .white,
        accentPunctuationColor: Color? = nil,
        glowColor: Color? = nil,
        glowIntensity: Double = 0.72,
        inactiveOpacity: Double = 0.075,
        enabled: Bool = true,
        glow: Bool = true
    ) {
        self.text = text
        self.dotSize = dotSize
        self.dotSpacing = dotSpacing
        self.activeColor = activeColor
        self.accentPunctuationColor = accentPunctuationColor
        self.glowColor = glowColor
        self.glowIntensity = min(max(glowIntensity, 0.0), 1.0)
        self.inactiveOpacity = inactiveOpacity
        self.enabled = enabled
        self.glow = glow
    }

    private func columns(for char: Character) -> Int {
        switch char {
        case ":", ".", "!": return 3
        case "°": return 4
        case " ": return 3
        default: return 5
        }
    }

    private func colOffset(for char: Character) -> Int {
        switch char {
        case ":", ".", "!": return 1
        case "°": return 1
        default: return 0
        }
    }

    public var body: some View {
        let bloomTint = glowColor ?? accentPunctuationColor ?? activeColor
        let bleedPad: CGFloat = glow ? dotSize * 1.1 : 0

        if enabled {
            let chars = Array(text)
            let pitch = dotSize + dotSpacing
            let charGap = dotSize * 1.25
            let coreWidth: CGFloat = chars.enumerated().reduce(0) { acc, item in
                let cols = CGFloat(columns(for: item.element))
                let w = cols * dotSize + max(0, cols - 1) * dotSpacing
                return acc + w + (item.offset < chars.count - 1 ? charGap : 0)
            }
            let coreHeight = 7 * dotSize + 6 * dotSpacing

            Canvas { context, _ in
                var cursorX: CGFloat = bleedPad
                let originY: CGFloat = bleedPad

                for char in chars {
                    let rows = DotMatrixGlyphs.bitmap(for: char)
                    let cols = columns(for: char)
                    let offset = colOffset(for: char)
                    let isPunct = (char == ":" || char == "." || char == "%" || char == "°")
                    let litColor = (isPunct && accentPunctuationColor != nil) ? accentPunctuationColor! : activeColor
                    let haloTint = isPunct ? litColor : bloomTint

                    for rowIdx in 0..<7 {
                        let mask = rows[rowIdx]
                        for colIdx in 0..<cols {
                            let bitIndex = 4 - (colIdx + offset)
                            let isLit = ((mask >> bitIndex) & 1) == 1
                            let rect = CGRect(
                                x: cursorX + CGFloat(colIdx) * pitch,
                                y: originY + CGFloat(rowIdx) * pitch,
                                width: dotSize,
                                height: dotSize
                            )
                            DotMatrixPixel.draw(
                                in: &context,
                                rect: rect,
                                isLit: isLit,
                                activeColor: litColor,
                                glowColor: haloTint,
                                glowIntensity: glow ? glowIntensity : 0,
                                inactiveOpacity: inactiveOpacity
                            )
                        }
                    }
                    cursorX += CGFloat(cols) * dotSize + CGFloat(max(0, cols - 1)) * dotSpacing + charGap
                }
            }
            .frame(width: max(1, coreWidth + bleedPad * 2), height: coreHeight + bleedPad * 2)
            .padding(-bleedPad)
            .shadow(
                color: glow ? bloomTint.opacity(0.32 * glowIntensity) : .clear,
                radius: glow ? dotSize * 1.55 : 0
            )
            .accessibilityLabel(text)
        } else {
            Text(text)
                .font(.system(size: dotSize * 7.0, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .tracking(-0.4)
                .foregroundStyle(activeColor)
                .shadow(
                    color: glow ? bloomTint.opacity(0.30 * glowIntensity) : .clear,
                    radius: glow ? 6 : 0
                )
        }
    }
}

// MARK: - 2D Time & Quota Matrix Grid (True Multi-Row Luminous Bead Matrix)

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
        passedColor: Color = .white.opacity(0.92)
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
            let spacing: CGFloat = totalDots > 60 ? 5.0 : 6.2
            let maxDotW = (geo.size.width - CGFloat(columns - 1) * spacing) / CGFloat(columns)
            let maxDotH = (geo.size.height - CGFloat(max(0, rows - 1)) * spacing) / CGFloat(max(1, rows))
            let dot = max(3.2, min(maxDotW, maxDotH, 7.2))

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
                        let soft = rect.insetBy(dx: -dot * 0.25, dy: -dot * 0.25)
                        context.fill(Circle().path(in: soft), with: .color(passedColor.opacity(0.16)))
                        context.fill(path, with: .color(passedColor))
                    } else if idx + 1 == activeDots {
                        let haloRect = rect.insetBy(dx: -dot * 0.65, dy: -dot * 0.65)
                        context.fill(Circle().path(in: haloRect), with: .color(accentColor.opacity(0.36)))
                        context.fill(path, with: .color(accentColor))
                    } else {
                        context.fill(path, with: .color(.white.opacity(0.13)))
                    }
                }
            }
        }
    }
}

// MARK: - Mechanical Split-Flap Countdown Card

public struct KIWIFlipCard: View {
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
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.85)
                )

            VStack(spacing: 2) {
                Text(valueText)
                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .shadow(color: accentColor.opacity(0.35), radius: 6)
                Text(unitLabel)
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(accentColor)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)

            Rectangle()
                .fill(Color.black.opacity(0.26))
                .frame(height: 1)
                .offset(y: -4)
        }
    }
}

// MARK: - 7x9 Luminous Dot-Matrix Weather Icon (Matches Exact 7-Row Font Dot Pitch!)

public struct DotMatrixWeatherGlyph: View {
    public var condition: KIWIWeatherCondition
    public var accentColor: Color
    public var primaryColor: Color
    public var dotSize: CGFloat
    public var dotSpacing: CGFloat

    public init(
        condition: KIWIWeatherCondition,
        accentColor: Color,
        primaryColor: Color = .white,
        dotSize: CGFloat = KIWIDesignTokens.stdDotSize,
        dotSpacing: CGFloat = KIWIDesignTokens.stdDotGap
    ) {
        self.condition = condition
        self.accentColor = accentColor
        self.primaryColor = primaryColor
        self.dotSize = dotSize
        self.dotSpacing = dotSpacing
    }

    /// Legacy convenience initializer mapping overall size to unified 7-row dotSize/dotSpacing
    public init(condition: KIWIWeatherCondition, accentColor: Color, primaryColor: Color = .white, size: CGFloat) {
        self.condition = condition
        self.accentColor = accentColor
        self.primaryColor = primaryColor
        if size <= 36 {
            self.dotSize = KIWIDesignTokens.compactDotSize
            self.dotSpacing = KIWIDesignTokens.compactDotGap
        } else {
            self.dotSize = KIWIDesignTokens.stdDotSize
            self.dotSpacing = KIWIDesignTokens.stdDotGap
        }
    }

    /// 7 rows × 9 cols so every weather pixel has the EXACT SAME diameter & pitch as 5x7 DotMatrixText!
    private var colorGrid: [[Int]] {
        switch condition {
        case .clearDay:
            return [
                [0,0,2,0,2,0,2,0,0],
                [0,0,0,2,2,2,0,0,0],
                [2,0,2,2,2,2,2,0,2],
                [0,2,2,2,2,2,2,2,0],
                [2,0,2,2,2,2,2,0,2],
                [0,0,0,2,2,2,0,0,0],
                [0,0,2,0,2,0,2,0,0]
            ]
        case .partlyCloudy:
            return [
                [0,0,0,0,0,2,0,2,0],
                [0,0,1,1,0,2,2,2,0],
                [0,1,1,1,1,1,2,2,0],
                [1,1,1,1,1,1,1,0,0],
                [1,1,1,1,1,1,1,1,0],
                [0,1,1,1,1,1,1,0,0],
                [0,0,0,0,0,0,0,0,0]
            ]
        case .rain, .thunderstorm:
            let d = (condition == .thunderstorm) ? 2 : 1
            return [
                [0,0,1,1,1,1,0,0,0],
                [0,1,1,1,1,1,1,0,0],
                [1,1,1,1,1,1,1,1,0],
                [0,1,1,1,1,1,1,0,0],
                [0,0,0,0,0,0,0,0,0],
                [0,d,0,0,d,0,0,d,0],
                [d,0,0,d,0,0,d,0,0]
            ]
        default:
            return [
                [0,0,0,1,1,1,0,0,0],
                [0,0,1,1,1,1,1,0,0],
                [0,1,1,1,1,1,1,1,0],
                [1,1,1,1,1,1,1,1,1],
                [0,1,1,1,1,1,1,1,0],
                [0,0,0,0,0,0,0,0,0],
                [0,0,1,1,1,1,1,0,0]
            ]
        }
    }

    public var body: some View {
        let matrix = colorGrid
        let rows = 7
        let cols = 9
        let pitch = dotSize + dotSpacing
        let totalW = CGFloat(cols) * dotSize + CGFloat(cols - 1) * dotSpacing
        let totalH = CGFloat(rows) * dotSize + CGFloat(rows - 1) * dotSpacing
        let bleedPad: CGFloat = dotSize * 1.1

        Canvas { context, _ in
            for r in 0..<rows {
                for c in 0..<cols {
                    let cell = matrix[r][c]
                    let rect = CGRect(
                        x: bleedPad + CGFloat(c) * pitch,
                        y: bleedPad + CGFloat(r) * pitch,
                        width: dotSize,
                        height: dotSize
                    )
                    if cell == 2 {
                        DotMatrixPixel.draw(
                            in: &context,
                            rect: rect,
                            isLit: true,
                            activeColor: accentColor,
                            glowColor: accentColor,
                            glowIntensity: 0.72,
                            inactiveOpacity: 0.08
                        )
                    } else if cell == 1 {
                        DotMatrixPixel.draw(
                            in: &context,
                            rect: rect,
                            isLit: true,
                            activeColor: primaryColor,
                            glowColor: accentColor,
                            glowIntensity: 0.72,
                            inactiveOpacity: 0.08
                        )
                    } else {
                        DotMatrixPixel.draw(
                            in: &context,
                            rect: rect,
                            isLit: false,
                            activeColor: .white,
                            glowColor: accentColor,
                            glowIntensity: 0,
                            inactiveOpacity: 0.08
                        )
                    }
                }
            }
        }
        .frame(width: totalW + bleedPad * 2, height: totalH + bleedPad * 2)
        .padding(-bleedPad)
        .shadow(color: accentColor.opacity(0.24), radius: dotSize * 1.55)
    }
}
