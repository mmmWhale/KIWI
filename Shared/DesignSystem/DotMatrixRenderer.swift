import SwiftUI
#if canImport(CoreText)
import CoreText
#endif
#if canImport(UIKit)
import UIKit
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

public enum KIWIDotFontRegistrar {
    private static let registered: Bool = {
        #if canImport(UIKit)
        if UIFont(name: "KIWIDotMatrix", size: 12) != nil {
            return true
        }
        #endif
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
                let bloomRect = rect.insetBy(dx: -dotSize * 0.28, dy: -dotSize * 0.28)
                context.fill(
                    Circle().path(in: bloomRect),
                    with: .color(glowColor.opacity(min(0.32, 0.20 * glowIntensity)))
                )
            }
            context.fill(coreCircle, with: .color(activeColor))
        } else if inactiveOpacity > 0.005 {
            context.fill(coreCircle, with: .color(.white.opacity(inactiveOpacity)))
        }
    }

    /// Renders a combined LED bead `Path` with vivid phosphor bloom (1 offscreen wide ambient glow +
    /// zero-FBO tight hot-rim stroke + razor-sharp solid LED cores) so 20+ simultaneous widgets scroll & animate at 120fps.
    public static func drawPhosphorPath(
        in context: inout GraphicsContext,
        litPath: Path,
        activeColor: Color,
        glowColor: Color,
        glowIntensity: Double,
        dotSize: CGFloat
    ) {
        guard !litPath.isEmpty else { return }
        let strength = min(max(glowIntensity, 0.0), 1.45)
        if strength > 0.03 {
            let wideRadius = max(2.8, min(6.2, dotSize * 1.35))
            let hotRimWidth = min(1.15, max(0.65, dotSize * 0.24))

            // Pass 1: Wide ambient phosphor bloom (single offscreen shadow pass)
            context.drawLayer { layer in
                layer.addFilter(.shadow(
                    color: glowColor.opacity(min(0.84, 0.56 * strength)),
                    radius: wideRadius,
                    x: 0,
                    y: 0,
                    options: .shadowOnly
                ))
                layer.fill(litPath, with: .color(.white))
            }

            // Pass 2: Tight crisp hot-rim halo directly on main GPU pass (never bleeds across dot gaps!)
            context.stroke(
                litPath,
                with: .color(glowColor.opacity(min(0.60, 0.38 * strength))),
                lineWidth: hotRimWidth
            )
        }
        context.fill(litPath, with: .color(activeColor))
    }
}

// MARK: - Full-Color Bitmap Renderer for iOS Clear / Tinted Widget Mode (`widgetAccentedRenderingMode(.fullColor)`)

#if canImport(UIKit)
public enum KIWIWidgetBitmapRenderer {
    public static func resolvedCGColor(_ color: Color) -> CGColor {
        UIColor(color)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
            .cgColor
    }

    public static func resolvedUIColor(_ color: Color) -> UIColor {
        UIColor(color)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
    }

    private static let renderScale: CGFloat = 3.0

    private static func widgetCompactScale(isCompact: Bool) -> CGFloat {
        #if KIWI_WIDGET_EXTENSION
        return isCompact ? 2.0 : renderScale
        #else
        return renderScale
        #endif
    }

    private static func estimatedBitmapCost(_ image: UIImage) -> Int {
        let pxW = max(1, Int((image.size.width * image.scale).rounded()))
        let pxH = max(1, Int((image.size.height * image.scale).rounded()))
        return pxW * pxH * 4
    }

    public static func snapToPixel(_ value: CGFloat, scale: CGFloat = 3.0) -> CGFloat {
        ceil(max(1.0, value) * scale) / scale
    }

    private static func makeRenderer(size: CGSize, scale: CGFloat = renderScale) -> UIGraphicsImageRenderer {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        let snapped = CGSize(width: snapToPixel(size.width, scale: scale), height: snapToPixel(size.height, scale: scale))
        return UIGraphicsImageRenderer(size: snapped, format: format)
    }

    private static func drawPhosphorPath(
        in cg: CGContext,
        path: CGPath,
        activeColor: CGColor,
        glowColor: CGColor,
        glowIntensity: Double,
        dotSize: CGFloat
    ) {
        let strength = min(max(glowIntensity, 0.0), 1.45)
        if strength > 0.03 {
            let wideBlur = max(2.8, min(6.0, dotSize * 1.30))
            let tightBlur = max(1.0, min(2.2, dotSize * 0.42))
            if let wideCol = glowColor.copy(alpha: CGFloat(min(0.80, 0.50 * strength))) {
                cg.saveGState()
                cg.setShadow(offset: .zero, blur: wideBlur, color: wideCol)
                cg.setFillColor(activeColor)
                cg.addPath(path)
                cg.fillPath()
                cg.restoreGState()
            }
            if let tightCol = glowColor.copy(alpha: CGFloat(min(0.94, 0.72 * strength))) {
                cg.saveGState()
                cg.setShadow(offset: .zero, blur: tightBlur, color: tightCol)
                cg.setFillColor(activeColor)
                cg.addPath(path)
                cg.fillPath()
                cg.restoreGState()
            }
        }
        cg.setFillColor(activeColor)
        cg.addPath(path)
        cg.fillPath()
    }

    private static func drawDot(
        in cg: CGContext,
        rect: CGRect,
        isLit: Bool,
        activeColor: CGColor,
        glowColor: CGColor,
        glowIntensity: Double,
        inactiveOpacity: Double
    ) {
        let dotSize = rect.width
        if isLit {
            let strength = min(max(glowIntensity, 0.0), 1.45)
            if strength > 0.03, let haloCol = glowColor.copy(alpha: CGFloat(min(0.85, 0.58 * strength))) {
                cg.saveGState()
                cg.setShadow(offset: .zero, blur: max(2.2, dotSize * 1.15), color: haloCol)
                cg.setFillColor(activeColor)
                cg.fillEllipse(in: rect)
                cg.restoreGState()
            }
            cg.setFillColor(activeColor)
            cg.fillEllipse(in: rect)
        } else if inactiveOpacity > 0.005 {
            cg.setFillColor(UIColor(white: 1.0, alpha: CGFloat(inactiveOpacity)).cgColor)
            cg.fillEllipse(in: rect)
        }
    }

    private static func columns(for char: Character) -> Int {
        switch char {
        case ":", ".", "!": return 3
        case "°": return 4
        case " ": return 3
        default: return 5
        }
    }

    private static func colOffset(for char: Character) -> Int {
        switch char {
        case ":", ".", "!": return 1
        case "°": return 1
        default: return 0
        }
    }

    public static func renderDotMatrixText(
        _ text: String,
        dotSize: CGFloat,
        dotSpacing: CGFloat,
        activeColor: Color,
        accentPunctuationColor: Color?,
        glowColor: Color,
        glowIntensity: Double,
        inactiveOpacity: Double,
        glow: Bool,
        scale: CGFloat? = nil
    ) -> (image: UIImage, size: CGSize, pad: CGFloat) {
        let effectiveScale = scale ?? renderScale
        let chars = Array(text)
        let pitch = dotSize + dotSpacing
        let charGap = dotSize * 1.25
        let bleedPad: CGFloat = glow ? max(6.0, dotSize * 1.9) : 0
        let coreWidth: CGFloat = chars.enumerated().reduce(0) { acc, item in
            let cols = CGFloat(columns(for: item.element))
            let w = cols * dotSize + max(0, cols - 1) * dotSpacing
            return acc + w + (item.offset < chars.count - 1 ? charGap : 0)
        }
        let coreHeight = 7 * dotSize + 6 * dotSpacing
        let totalSize = CGSize(
            width: snapToPixel(coreWidth + bleedPad * 2, scale: effectiveScale),
            height: snapToPixel(coreHeight + bleedPad * 2, scale: effectiveScale)
        )

        let activeCG = resolvedCGColor(activeColor)
        let punctCG = accentPunctuationColor.map { resolvedCGColor($0) }
        let bloomCG = resolvedCGColor(glowColor)

        let renderer = makeRenderer(size: totalSize, scale: effectiveScale)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            var cursorX: CGFloat = bleedPad
            let originY: CGFloat = bleedPad

            let inactivePath = CGMutablePath()
            let mainLitPath = CGMutablePath()
            let punctLitPath = CGMutablePath()

            for char in chars {
                let rows = DotMatrixGlyphs.bitmap(for: char)
                let cols = columns(for: char)
                let offset = colOffset(for: char)
                let isPunct = (char == ":" || char == "." || char == "%" || char == "°") && punctCG != nil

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
                        if isLit {
                            if isPunct {
                                punctLitPath.addEllipse(in: rect)
                            } else {
                                mainLitPath.addEllipse(in: rect)
                            }
                        } else if inactiveOpacity > 0.005 {
                            inactivePath.addEllipse(in: rect)
                        }
                    }
                }
                cursorX += CGFloat(cols) * dotSize + CGFloat(max(0, cols - 1)) * dotSpacing + charGap
            }

            if !inactivePath.isEmpty {
                cg.setFillColor(UIColor(white: 1.0, alpha: CGFloat(inactiveOpacity)).cgColor)
                cg.addPath(inactivePath)
                cg.fillPath()
            }
            if !mainLitPath.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: mainLitPath,
                    activeColor: activeCG,
                    glowColor: bloomCG,
                    glowIntensity: glow ? glowIntensity : 0,
                    dotSize: dotSize
                )
            }
            if !punctLitPath.isEmpty, let punctCG {
                drawPhosphorPath(
                    in: cg,
                    path: punctLitPath,
                    activeColor: punctCG,
                    glowColor: punctCG,
                    glowIntensity: glow ? glowIntensity : 0,
                    dotSize: dotSize
                )
            }
        }
        return (img, totalSize, bleedPad)
    }

    public static func renderWeeklyMatrix(
        remainingFraction: Double,
        availWidth: CGFloat,
        dotSize: CGFloat,
        dotSpacing: CGFloat,
        activeColor: Color,
        glowColor: Color,
        glowIntensity: Double,
        inactiveOpacity: Double
    ) -> (image: UIImage, size: CGSize, pad: CGFloat) {
        let rows = KIWIDesignTokens.matrixRows
        let exactHeight = CGFloat(rows) * dotSize + CGFloat(rows - 1) * dotSpacing
        let pitch = dotSize + dotSpacing
        let bleedPad: CGFloat = glowIntensity > 0.02 ? max(6.0, dotSize * 1.9) : 0
        let cols = max(4, Int((availWidth + dotSpacing) / pitch))
        let totalDots = rows * cols
        let litDots = Int((min(max(remainingFraction, 0.0), 1.0) * Double(totalDots)).rounded())
        let totalSize = CGSize(
            width: snapToPixel(availWidth + bleedPad * 2),
            height: snapToPixel(exactHeight + bleedPad * 2)
        )

        let activeCG = resolvedCGColor(activeColor)
        let glowCG = resolvedCGColor(glowColor)

        let renderer = makeRenderer(size: totalSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            let litPath = CGMutablePath()
            let dimPath = CGMutablePath()

            for c in 0..<cols {
                for r in 0..<rows {
                    let idx = c * rows + r
                    let rect = CGRect(
                        x: bleedPad + CGFloat(c) * pitch,
                        y: bleedPad + CGFloat(r) * pitch,
                        width: dotSize,
                        height: dotSize
                    )
                    if idx < litDots {
                        litPath.addEllipse(in: rect)
                    } else if inactiveOpacity > 0.005 {
                        dimPath.addEllipse(in: rect)
                    }
                }
            }
            if !dimPath.isEmpty {
                cg.setFillColor(UIColor(white: 1.0, alpha: CGFloat(inactiveOpacity)).cgColor)
                cg.addPath(dimPath)
                cg.fillPath()
            }
            if !litPath.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: litPath,
                    activeColor: activeCG,
                    glowColor: glowCG,
                    glowIntensity: glowIntensity,
                    dotSize: dotSize
                )
            }
        }
        return (img, totalSize, bleedPad)
    }

    public static func renderWeatherGlyph(
        matrix: [[Int]],
        dotSize: CGFloat,
        dotSpacing: CGFloat,
        primaryColor: Color,
        accentColor: Color,
        glowIntensity: Double = 0.85
    ) -> (image: UIImage, size: CGSize, pad: CGFloat) {
        let rows = 7
        let cols = 9
        let pitch = dotSize + dotSpacing
        let totalW = CGFloat(cols) * dotSize + CGFloat(cols - 1) * dotSpacing
        let totalH = CGFloat(rows) * dotSize + CGFloat(rows - 1) * dotSpacing
        let bleedPad: CGFloat = max(6.0, dotSize * 1.9)
        let totalSize = CGSize(
            width: snapToPixel(totalW + bleedPad * 2),
            height: snapToPixel(totalH + bleedPad * 2)
        )

        let primaryCG = resolvedCGColor(primaryColor)
        let accentCG = resolvedCGColor(accentColor)

        let renderer = makeRenderer(size: totalSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            let dimPath = CGMutablePath()
            let primaryPath = CGMutablePath()
            let accentPath = CGMutablePath()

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
                        accentPath.addEllipse(in: rect)
                    } else if cell == 1 {
                        primaryPath.addEllipse(in: rect)
                    } else {
                        dimPath.addEllipse(in: rect)
                    }
                }
            }
            if !dimPath.isEmpty {
                cg.setFillColor(UIColor(white: 1.0, alpha: 0.08).cgColor)
                cg.addPath(dimPath)
                cg.fillPath()
            }
            if !primaryPath.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: primaryPath,
                    activeColor: primaryCG,
                    glowColor: accentCG,
                    glowIntensity: glowIntensity,
                    dotSize: dotSize
                )
            }
            if !accentPath.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: accentPath,
                    activeColor: accentCG,
                    glowColor: accentCG,
                    glowIntensity: glowIntensity,
                    dotSize: dotSize
                )
            }
        }
        return (img, totalSize, bleedPad)
    }

    public static func renderIndicator(
        isCapsule: Bool,
        width: CGFloat,
        height: CGFloat,
        color: Color,
        glowRadius: CGFloat = 3.5
    ) -> (image: UIImage, size: CGSize) {
        let pad: CGFloat = max(2, glowRadius)
        let totalSize = CGSize(width: width + pad * 2, height: height + pad * 2)
        let col = resolvedCGColor(color)
        let renderer = makeRenderer(size: totalSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            let rect = CGRect(x: pad, y: pad, width: width, height: height)
            if glowRadius > 0.5, let glowCol = col.copy(alpha: 0.55) {
                cg.setShadow(offset: .zero, blur: glowRadius, color: glowCol)
            }
            cg.setFillColor(col)
            if isCapsule {
                let path = UIBezierPath(roundedRect: rect, cornerRadius: height * 0.5)
                cg.addPath(path.cgPath)
                cg.fillPath()
            } else {
                cg.fillEllipse(in: rect)
            }
        }
        return (img, totalSize)
    }

    public static func renderCapsuleProgress(
        width: CGFloat,
        height: CGFloat,
        fraction: Double,
        activeColor: Color,
        trackColor: Color,
        showGapAndEndDot: Bool = false
    ) -> UIImage {
        let clamped = min(max(fraction, 0.0), 1.0)
        let size = CGSize(width: max(2, width), height: max(2, height))
        let activeCG = resolvedCGColor(activeColor)
        let trackCG = resolvedCGColor(trackColor)
        let renderer = makeRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            let r = height * 0.5
            if showGapAndEndDot {
                let showGap = clamped > 0.04 && clamped < 0.96
                let gap: CGFloat = showGap ? 4.5 : 0
                let activeW = max(0, (width - gap) * clamped)
                let remainW = max(0, width - activeW - gap)
                if activeW > 1 {
                    let p = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: activeW, height: height), cornerRadius: r)
                    cg.setFillColor(activeCG)
                    cg.addPath(p.cgPath)
                    cg.fillPath()
                }
                if remainW > 1 {
                    let p = UIBezierPath(roundedRect: CGRect(x: activeW + gap, y: 0, width: remainW, height: height), cornerRadius: r)
                    cg.setFillColor(trackCG)
                    cg.addPath(p.cgPath)
                    cg.fillPath()
                    let dotD = max(4, height * 0.34)
                    let dotX = width - max(3, height * 0.25) - dotD
                    let dotY = (height - dotD) * 0.5
                    cg.setFillColor(activeCG)
                    cg.fillEllipse(in: CGRect(x: dotX, y: dotY, width: dotD, height: dotD))
                }
            } else {
                let bg = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: width, height: height), cornerRadius: r)
                cg.setFillColor(trackCG)
                cg.addPath(bg.cgPath)
                cg.fillPath()
                let fillW = clamped <= 0.005 ? 0 : max(height, width * clamped)
                if fillW > 0 {
                    let fg = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: min(width, fillW), height: height), cornerRadius: r)
                    cg.setFillColor(activeCG)
                    cg.addPath(fg.cgPath)
                    cg.fillPath()
                }
            }
        }
    }

    public static func renderBatterySlab(
        trackW: CGFloat,
        barHeight: CGFloat,
        barRadius: CGFloat,
        clamped: Double,
        slabColor: Color,
        haloColor: Color,
        trackColor: Color,
        glowStrength: Double
    ) -> (image: UIImage, pad: CGFloat) {
        let pad: CGFloat = 10
        let totalSize = CGSize(width: max(24, trackW) + pad * 2, height: max(12, barHeight) + pad * 2)
        let activeW: CGFloat = clamped <= 0.005 ? 0 : min(trackW, max(barRadius * 1.45, trackW * clamped))
        let trackCG = resolvedCGColor(trackColor)
        let slabCG = resolvedCGColor(slabColor)
        let haloCG = resolvedCGColor(haloColor)

        let renderer = makeRenderer(size: totalSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            let trackRect = CGRect(x: pad, y: pad, width: trackW, height: barHeight)
            let trackPath = UIBezierPath(roundedRect: trackRect, cornerRadius: barRadius)
            cg.setFillColor(trackCG)
            cg.addPath(trackPath.cgPath)
            cg.fillPath()

            if activeW > 0 {
                let activeRect = CGRect(x: pad, y: pad, width: activeW, height: barHeight)
                let activePath = UIBezierPath(roundedRect: activeRect, cornerRadius: barRadius)
                cg.saveGState()
                if let gCol = haloCG.copy(alpha: CGFloat(0.55 * glowStrength)) {
                    cg.setShadow(offset: .zero, blur: 8.5, color: gCol)
                }
                cg.setFillColor(slabCG)
                cg.addPath(activePath.cgPath)
                cg.fillPath()
                cg.restoreGState()
            }

            let markerH = barHeight * 0.64
            let markerRect = CGRect(x: pad + trackW * 0.5 - 0.75, y: pad + (barHeight - markerH) * 0.5, width: 1.5, height: markerH)
            let markerCol = clamped >= 0.51
                ? UIColor(white: 0.0, alpha: 0.16).cgColor
                : UIColor(white: 1.0, alpha: 0.22).cgColor
            cg.setFillColor(markerCol)
            cg.addPath(UIBezierPath(roundedRect: markerRect, cornerRadius: 0.75).cgPath)
            cg.fillPath()
        }
        return (img, pad)
    }

    public static func renderRingGauge(
        size: CGFloat,
        lineWidth: CGFloat,
        progress: Double,
        isMD3: Bool,
        focalColor: Color,
        trackColor: Color
    ) -> UIImage {
        let clamped = min(max(progress, 0.0), 1.0)
        let canvasSize = CGSize(width: max(12, size), height: max(12, size))
        let focalCG = resolvedCGColor(focalColor)
        let trackCG = resolvedCGColor(trackColor)
        let renderer = makeRenderer(size: canvasSize)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            let center = CGPoint(x: size * 0.5, y: size * 0.5)
            if isMD3 {
                let r = max(4, size * 0.5 - lineWidth * 0.5)
                let startA = -CGFloat.pi * 0.5
                let gap = 0.05
                cg.setLineWidth(lineWidth)
                cg.setLineCap(.round)
                if clamped + gap < 1.0 {
                    cg.setStrokeColor(trackCG)
                    cg.addArc(center: center, radius: r, startAngle: startA + CGFloat(clamped + gap) * .pi * 2, endAngle: startA + .pi * 2, clockwise: false)
                    cg.strokePath()
                }
                if clamped > 0.005 {
                    cg.setStrokeColor(focalCG)
                    cg.addArc(center: center, radius: r, startAngle: startA, endAngle: startA + CGFloat(clamped) * .pi * 2, clockwise: false)
                    cg.strokePath()
                }
            } else {
                let tickCount = 24
                let activeTicks = Int((clamped * Double(tickCount)).rounded())
                let outerR = size * 0.5 - 1.5
                let innerR = outerR - max(5.0, lineWidth * 0.95)
                cg.setLineCap(.round)
                for i in 0..<tickCount {
                    let angle = -Double.pi * 0.5 + (Double(i) / Double(tickCount)) * Double.pi * 2.0
                    let cosA = CGFloat(cos(angle))
                    let sinA = CGFloat(sin(angle))
                    let isHead = (i + 1 == activeTicks)
                    let isLit = (i + 1 < activeTicks)
                    if isHead {
                        cg.setStrokeColor(focalCG)
                        cg.setLineWidth(2.5)
                    } else if isLit {
                        cg.setStrokeColor(focalCG.copy(alpha: 0.90) ?? focalCG)
                        cg.setLineWidth(1.75)
                    } else {
                        cg.setStrokeColor(UIColor(white: 1.0, alpha: 0.16).cgColor)
                        cg.setLineWidth(1.75)
                    }
                    cg.move(to: CGPoint(x: center.x + cosA * innerR, y: center.y + sinA * innerR))
                    cg.addLine(to: CGPoint(x: center.x + cosA * outerR, y: center.y + sinA * outerR))
                    cg.strokePath()
                }
            }
        }
    }

    private static let symbolImageCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        #if KIWI_WIDGET_EXTENSION
        c.countLimit = 48
        c.totalCostLimit = 2 * 1024 * 1024
        #else
        c.countLimit = 128
        c.totalCostLimit = 8 * 1024 * 1024
        #endif
        return c
    }()

    public static func renderSymbol(
        systemName: String,
        pointSize: CGFloat,
        weight: UIImage.SymbolWeight = .medium,
        color: Color
    ) -> UIImage? {
        let qSize = (max(4, pointSize) * 2.0).rounded() * 0.5
        let effectiveScale = widgetCompactScale(isCompact: qSize <= 48)
        let uiCol = resolvedUIColor(color)
        let key = "\(systemName)|\(qSize)|\(weight.rawValue)|\(rgbaCacheToken(uiCol.cgColor))|\(Int(effectiveScale))" as NSString
        if let hit = symbolImageCache.object(forKey: key) {
            return hit
        }
        let cfg = UIImage.SymbolConfiguration(pointSize: qSize, weight: weight)
        guard let sym = UIImage(systemName: systemName, withConfiguration: cfg) else { return nil }
        let targetSize = CGSize(width: max(4, sym.size.width), height: max(4, sym.size.height))
        let renderer = makeRenderer(size: targetSize, scale: effectiveScale)
        let img = renderer.image { _ in
            sym.withTintColor(uiCol, renderingMode: .alwaysOriginal).draw(in: CGRect(origin: .zero, size: targetSize))
        }
        symbolImageCache.setObject(img, forKey: key, cost: estimatedBitmapCost(img))
        return img
    }

    public static func renderPlainText(
        _ text: String,
        fontSize: CGFloat,
        color: Color,
        glowColor: Color,
        glowIntensity: Double,
        glow: Bool
    ) -> (image: UIImage, size: CGSize) {
        let baseFont = UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .semibold)
        let roundedFont: UIFont
        if let desc = baseFont.fontDescriptor.withDesign(.rounded) {
            roundedFont = UIFont(descriptor: desc, size: fontSize)
        } else {
            roundedFont = baseFont
        }
        let uiCol = resolvedUIColor(color)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: roundedFont,
            .foregroundColor: uiCol,
            .kern: -0.4
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let measured = attrStr.boundingRect(
            with: CGSize(width: 1200, height: 400),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let pad: CGFloat = glow ? 6 : 2
        let coreW = ceil(max(2, measured.width))
        let coreH = ceil(max(2, measured.height))
        let totalSize = CGSize(width: coreW + pad * 2, height: coreH + pad * 2)
        let glowCG = resolvedCGColor(glowColor)

        let renderer = makeRenderer(size: totalSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            if glow && glowIntensity > 0.05, let shadowCol = glowCG.copy(alpha: CGFloat(0.32 * glowIntensity)) {
                cg.setShadow(offset: .zero, blur: 6, color: shadowCol)
            }
            attrStr.draw(at: CGPoint(x: pad - measured.minX, y: pad - measured.minY))
        }
        return (img, totalSize)
    }

    /// Renders crisp vector `KIWIDotMatrix.ttf` clock digits at exact native `@3x` Retina pixels
    /// (zero bitmap resampling blur) with optional smooth Gaussian glow for iOS Clear / Tinted modes.
    public static func renderDotFontClockText(
        _ text: String,
        fontSize: CGFloat,
        useDotMatrix: Bool,
        activeColor: Color,
        accentPunctuationColor: Color?,
        glowColor: Color,
        glowIntensity: Double
    ) -> (image: UIImage, size: CGSize, pad: CGFloat) {
        KIWIDotFontRegistrar.ensureRegistered()
        let ctFont: CTFont
        if useDotMatrix, let customFont = UIFont(name: "KIWIDotMatrix", size: fontSize) {
            ctFont = customFont as CTFont
        } else {
            let sys = UIFont.monospacedDigitSystemFont(ofSize: fontSize * 0.82, weight: .bold)
            ctFont = sys as CTFont
        }

        let activeCG = resolvedCGColor(activeColor)
        let punctCG = accentPunctuationColor.map { resolvedCGColor($0) } ?? activeCG
        let glowCG = resolvedCGColor(glowColor)

        let attributed = NSMutableAttributedString()
        for ch in text {
            let isPunct = (ch == ":" || ch == ".")
            let attrs: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): isPunct ? punctCG : activeCG
            ]
            attributed.append(NSAttributedString(string: String(ch), attributes: attrs))
        }

        let line = CTLineCreateWithAttributedString(attributed)
        let glyphBounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        let strength = min(max(glowIntensity, 0.0), 1.45)
        let wideGlowRadius = max(3.2, fontSize * 0.19)
        let tightGlowRadius = max(1.4, fontSize * 0.065)
        let pad = snapToPixel(strength > 0.04 ? ceil(wideGlowRadius * 1.75) : 2.0)
        let coreW = max(4.0, glyphBounds.width)
        let coreH = max(4.0, glyphBounds.height)
        let totalSize = CGSize(
            width: snapToPixel(coreW + pad * 2),
            height: snapToPixel(coreH + pad * 2)
        )

        let renderer = makeRenderer(size: totalSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            cg.setAllowsFontSmoothing(false)
            cg.setShouldSmoothFonts(false)
            // Flip from UIKit top-left to CoreText bottom-left origin
            cg.translateBy(x: 0, y: totalSize.height)
            cg.scaleBy(x: 1, y: -1)

            let drawX = (totalSize.width - coreW) * 0.5 - glyphBounds.minX
            let drawY = (totalSize.height - coreH) * 0.5 - glyphBounds.minY

            if strength > 0.04 {
                if let wideHalo = glowCG.copy(alpha: CGFloat(min(0.84, 0.52 * strength))) {
                    cg.saveGState()
                    cg.setShadow(offset: .zero, blur: wideGlowRadius, color: wideHalo)
                    cg.textPosition = CGPoint(x: drawX, y: drawY)
                    CTLineDraw(line, cg)
                    cg.restoreGState()
                }
                if let tightHalo = glowCG.copy(alpha: CGFloat(min(0.92, 0.68 * strength))) {
                    cg.saveGState()
                    cg.setShadow(offset: .zero, blur: tightGlowRadius, color: tightHalo)
                    cg.textPosition = CGPoint(x: drawX, y: drawY)
                    CTLineDraw(line, cg)
                    cg.restoreGState()
                }
            }

            // Crisp un-blurred foreground vector pass on top of dual phosphor glow
            cg.textPosition = CGPoint(x: drawX, y: drawY)
            CTLineDraw(line, cg)
        }
        return (img, totalSize, pad)
    }

    private final class CachedStyledLabelEntry: NSObject {
        let image: UIImage
        let size: CGSize
        let coreSize: CGSize
        let pad: CGFloat

        init(image: UIImage, size: CGSize, coreSize: CGSize, pad: CGFloat) {
            self.image = image
            self.size = size
            self.coreSize = coreSize
            self.pad = pad
        }
    }

    private static let styledLabelCache: NSCache<NSString, CachedStyledLabelEntry> = {
        let c = NSCache<NSString, CachedStyledLabelEntry>()
        #if KIWI_WIDGET_EXTENSION
        c.countLimit = 64
        c.totalCostLimit = 2 * 1024 * 1024
        #else
        c.countLimit = 128
        c.totalCostLimit = 8 * 1024 * 1024
        #endif
        return c
    }()

    /// Renders a crisp full-color UI label bitmap for iOS Clear / Tinted Home Screen widgets
    /// so custom widget text colors remain vibrant at exact 1:1 native point size instead of reverting to monochrome.
    public static func renderStyledLabel(
        _ text: String,
        fontSize: CGFloat,
        weight: UIFont.Weight,
        design: UIFontDescriptor.SystemDesign,
        monospacedDigits: Bool = false,
        color: Color,
        glowColor: Color? = nil,
        glowRadius: CGFloat = 0
    ) -> (image: UIImage, size: CGSize, coreSize: CGSize, pad: CGFloat) {
        let qFontSize = (max(6, fontSize) * 2.0).rounded() * 0.5
        let effectiveScale = widgetCompactScale(isCompact: qFontSize <= 14)
        let uiCol = resolvedUIColor(color)
        let glowToken = glowColor.map { rgbaCacheToken(resolvedCGColor($0)) } ?? "none"
        let qGlow = (max(0, glowRadius) * 4.0).rounded() * 0.25
        let key = "\(text)|\(qFontSize)|\(weight.rawValue)|\(design.rawValue)|\(monospacedDigits ? 1 : 0)|\(rgbaCacheToken(uiCol.cgColor))|\(glowToken)|\(qGlow)|\(Int(effectiveScale))" as NSString
        if let hit = styledLabelCache.object(forKey: key) {
            return (hit.image, hit.size, hit.coreSize, hit.pad)
        }

        let baseFont: UIFont = monospacedDigits
            ? UIFont.monospacedDigitSystemFont(ofSize: qFontSize, weight: weight)
            : UIFont.systemFont(ofSize: qFontSize, weight: weight)
        let finalFont: UIFont
        if design != .default, let desc = baseFont.fontDescriptor.withDesign(design) {
            finalFont = UIFont(descriptor: desc, size: qFontSize)
        } else {
            finalFont = baseFont
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: finalFont,
            .foregroundColor: uiCol
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let measured = attrStr.boundingRect(
            with: CGSize(width: 900, height: 120),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let pad: CGFloat = qGlow > 0.5 ? ceil(qGlow * 1.4) : 1.0
        let coreW = snapToPixel(max(2.0, ceil(measured.width)), scale: effectiveScale)
        let coreH = snapToPixel(max(ceil(finalFont.lineHeight), ceil(measured.height)), scale: effectiveScale)
        let totalSize = CGSize(
            width: snapToPixel(coreW + pad * 2, scale: effectiveScale),
            height: snapToPixel(coreH + pad * 2, scale: effectiveScale)
        )
        let renderer = makeRenderer(size: totalSize, scale: effectiveScale)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            if let glowColor, qGlow > 0.5 {
                let glowCG = resolvedCGColor(glowColor)
                cg.setShadow(offset: .zero, blur: qGlow, color: glowCG)
            }
            let drawY = pad + (coreH - measured.height) * 0.5 - measured.minY
            attrStr.draw(at: CGPoint(x: pad - measured.minX, y: drawY))
        }
        let coreSize = CGSize(width: coreW, height: coreH)
        styledLabelCache.setObject(
            CachedStyledLabelEntry(image: img, size: totalSize, coreSize: coreSize, pad: pad),
            forKey: key,
            cost: estimatedBitmapCost(img)
        )
        return (img, totalSize, coreSize, pad)
    }

    public static func renderMultiRowDotBar(
        size: CGSize,
        rows: Int,
        progress: Double,
        dotColor: Color,
        focalAccent: Color,
        glowColor: Color,
        glowIntensity: Double,
        inactiveOpacity: Double
    ) -> UIImage {
        let clamped = min(max(progress, 0.0), 1.0)
        let gap: CGFloat = 3.4
        let dotDiameter = max(3.6, (size.height - CGFloat(rows - 1) * gap) / CGFloat(rows))
        let cols = max(10, Int((size.width + gap) / (dotDiameter + gap)))
        let totalDots = rows * cols
        let litDots = Int((clamped * Double(totalDots)).rounded())
        let dotCG = resolvedCGColor(dotColor)
        let focalCG = resolvedCGColor(focalAccent)
        let glowCG = resolvedCGColor(glowColor)

        let renderer = makeRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            let gridW = CGFloat(cols) * dotDiameter + CGFloat(cols - 1) * gap
            let originX = max(0, (size.width - gridW) * 0.5)
            for c in 0..<cols {
                for r in 0..<rows {
                    let linearIndex = c * rows + r
                    let rect = CGRect(
                        x: originX + CGFloat(c) * (dotDiameter + gap),
                        y: CGFloat(r) * (dotDiameter + gap),
                        width: dotDiameter,
                        height: dotDiameter
                    )
                    let isLit = linearIndex < litDots
                    let isFrontier = isLit && (linearIndex >= litDots - rows)
                    drawDot(
                        in: cg,
                        rect: rect,
                        isLit: isLit,
                        activeColor: isFrontier ? focalCG : dotCG,
                        glowColor: isFrontier ? focalCG : glowCG,
                        glowIntensity: glowIntensity,
                        inactiveOpacity: inactiveOpacity
                    )
                }
            }
        }
    }

    public static func renderSegmentedTrack(
        size: CGSize,
        segments: Int,
        progress: Double,
        isCapsule: Bool,
        activeColor: Color,
        focalAccent: Color
    ) -> UIImage {
        let clamped = min(max(progress, 0.0), 1.0)
        let count = max(10, min(segments, Int(size.width / 9.2)))
        let activeCount = Int((clamped * Double(count)).rounded())
        let gap: CGFloat = 4.2
        let itemW = max(3.0, (size.width - CGFloat(count - 1) * gap) / CGFloat(count))
        let h = size.height
        let activeCG = resolvedCGColor(activeColor)
        let focalCG = resolvedCGColor(focalAccent)
        let dimCG = UIColor(white: 1.0, alpha: 0.14).cgColor

        let renderer = makeRenderer(size: size)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            for i in 0..<count {
                let x = CGFloat(i) * (itemW + gap)
                let isPassed = i + 1 < activeCount
                let isCurrentHead = (i + 1 == activeCount)
                cg.setFillColor(isCurrentHead ? focalCG : (isPassed ? activeCG : dimCG))
                if isCapsule {
                    let p = UIBezierPath(roundedRect: CGRect(x: x, y: 0, width: itemW, height: h), cornerRadius: itemW * 0.5)
                    cg.addPath(p.cgPath)
                    cg.fillPath()
                } else {
                    let slant: CGFloat = min(3.4, h * 0.30)
                    cg.beginPath()
                    cg.move(to: CGPoint(x: x + slant, y: 0))
                    cg.addLine(to: CGPoint(x: x + itemW + slant, y: 0))
                    cg.addLine(to: CGPoint(x: x + itemW, y: h))
                    cg.addLine(to: CGPoint(x: x, y: h))
                    cg.closePath()
                    cg.fillPath()
                }
            }
        }
    }

    /// Renders a radial 60-dot LED circular clock dial + discrete LED hour/minute/second hands at `@3x`
    /// so custom dot & accent colors remain 100% vibrant in iOS Clear / Tinted Home Screen modes.
    public static func renderCircularDotClock(
        diameter: CGFloat,
        hour: Int,
        minute: Int,
        second: Int = 0,
        showTicks: Bool = true,
        showSeconds: Bool = false,
        activeColor: Color,
        accentColor: Color,
        glowColor: Color,
        glowIntensity: Double,
        inactiveOpacity: Double = 0.14
    ) -> (image: UIImage, size: CGSize, pad: CGFloat) {
        let side = max(36, diameter)
        let pad: CGFloat = 6.0
        let totalSize = CGSize(width: snapToPixel(side + pad * 2), height: snapToPixel(side + pad * 2))
        let center = CGPoint(x: totalSize.width * 0.5, y: totalSize.height * 0.5)
        let outerR = side * 0.5 - max(2.2, side * 0.032)

        let activeCG = resolvedCGColor(activeColor)
        let accentCG = resolvedCGColor(accentColor)
        let glowCG = resolvedCGColor(glowColor)
        let dimCG = UIColor(white: 1.0, alpha: CGFloat(inactiveOpacity)).cgColor

        let minDotD = max(1.7, side * 0.025)
        let hourMarkerD = max(2.6, side * 0.042)
        let handDotD = max(2.4, side * 0.038)

        let renderer = makeRenderer(size: totalSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)

            let dimPath = CGMutablePath()
            let activeRingPath = CGMutablePath()
            let accentHandPath = CGMutablePath()

            // 1. Classic 60-dot outer minute track (ALWAYS rendered — restored previous clock style!)
            for idx in 0..<60 {
                let angle = -Double.pi * 0.5 + (Double(idx) / 60.0) * Double.pi * 2.0
                let isHourTick = (idx % 5 == 0)
                let d = isHourTick ? hourMarkerD : minDotD
                let cx = center.x + CGFloat(cos(angle)) * outerR
                let cy = center.y + CGFloat(sin(angle)) * outerR
                let rect = CGRect(x: cx - d * 0.5, y: cy - d * 0.5, width: d, height: d)

                if idx == minute {
                    accentHandPath.addEllipse(in: rect.insetBy(dx: -0.35, dy: -0.35))
                } else if idx < minute || (minute == 0 && idx == 0) {
                    activeRingPath.addEllipse(in: rect)
                } else {
                    dimPath.addEllipse(in: rect)
                }
            }

            // Inner 4 subtle cardinal dots when 1–12 hour numerals are hidden
            if !showTicks {
                let cardinalR = outerR * 0.82
                let cardD = max(1.8, side * 0.026)
                for q in 0..<4 {
                    let a = -Double.pi * 0.5 + Double(q) * (Double.pi * 0.5)
                    let cx = center.x + CGFloat(cos(a)) * cardinalR
                    let cy = center.y + CGFloat(sin(a)) * cardinalR
                    dimPath.addEllipse(in: CGRect(x: cx - cardD * 0.5, y: cy - cardD * 0.5, width: cardD, height: cardD))
                }
            }

            // 2. Hour hand (5 discrete glowing LED beads)
            let hourFrac = (Double(hour % 12) + Double(minute) / 60.0) / 12.0
            let hourAngle = -Double.pi * 0.5 + hourFrac * Double.pi * 2.0
            let hourLen = outerR * (showTicks ? 0.44 : 0.50)
            let hourSteps = 5
            for s in 1...hourSteps {
                let r = hourLen * (CGFloat(s) / CGFloat(hourSteps))
                let d = handDotD * 1.06
                let cx = center.x + CGFloat(cos(hourAngle)) * r
                let cy = center.y + CGFloat(sin(hourAngle)) * r
                activeRingPath.addEllipse(in: CGRect(x: cx - d * 0.5, y: cy - d * 0.5, width: d, height: d))
            }

            // 3. Minute hand (7 discrete glowing LED beads in synced accent color)
            let minFrac = (Double(minute) + Double(second) / 60.0) / 60.0
            let minAngle = -Double.pi * 0.5 + minFrac * Double.pi * 2.0
            let minLen = outerR * (showTicks ? 0.62 : 0.74)
            let minSteps = 7
            for s in 1...minSteps {
                let r = minLen * (CGFloat(s) / CGFloat(minSteps))
                let d = handDotD * 0.92
                let cx = center.x + CGFloat(cos(minAngle)) * r
                let cy = center.y + CGFloat(sin(minAngle)) * r
                accentHandPath.addEllipse(in: CGRect(x: cx - d * 0.5, y: cy - d * 0.5, width: d, height: d))
            }

            // 4. Optional subtle LED second indicator dot on outer ring when `showSeconds` is enabled
            if showSeconds {
                let secAngle = -Double.pi * 0.5 + (Double(second) / 60.0) * Double.pi * 2.0
                let secLen = outerR * (showTicks ? 0.68 : 0.84)
                let secSteps = 8
                for s in 1...secSteps {
                    let r = secLen * (CGFloat(s) / CGFloat(secSteps))
                    let d = max(1.35, handDotD * (s == secSteps ? 0.78 : 0.52))
                    let cx = center.x + CGFloat(cos(secAngle)) * r
                    let cy = center.y + CGFloat(sin(secAngle)) * r
                    accentHandPath.addEllipse(in: CGRect(x: cx - d * 0.5, y: cy - d * 0.5, width: d, height: d))
                }
            }

            // 5. Center hub dot
            let hubD = handDotD * 1.32
            accentHandPath.addEllipse(in: CGRect(x: center.x - hubD * 0.5, y: center.y - hubD * 0.5, width: hubD, height: hubD))

            if !dimPath.isEmpty {
                cg.setFillColor(dimCG)
                cg.addPath(dimPath)
                cg.fillPath()
            }
            if !activeRingPath.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: activeRingPath,
                    activeColor: activeCG,
                    glowColor: glowCG,
                    glowIntensity: glowIntensity,
                    dotSize: hourMarkerD
                )
            }
            if !accentHandPath.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: accentHandPath,
                    activeColor: accentCG,
                    glowColor: glowCG,
                    glowIntensity: glowIntensity,
                    dotSize: handDotD
                )
            }

            // 6. Optional 1–12 hour numerals arranged cleanly inside the 60-dot perimeter ring
            if showTicks {
                let numR = outerR * 0.77
                let numFontSize = max(6.8, min(11.5, side * 0.086))
                let baseFont = UIFont.monospacedDigitSystemFont(ofSize: numFontSize, weight: .bold)
                let numFont: UIFont = {
                    if let d = baseFont.fontDescriptor.withDesign(.rounded) {
                        return UIFont(descriptor: d, size: numFontSize)
                    }
                    return baseFont
                }()
                let majorUI = UIColor(cgColor: activeCG).withAlphaComponent(0.92)
                let minorUI = UIColor(cgColor: activeCG).withAlphaComponent(0.64)
                for h in 1...12 {
                    let a = -Double.pi * 0.5 + (Double(h) / 12.0) * Double.pi * 2.0
                    let cx = center.x + CGFloat(cos(a)) * numR
                    let cy = center.y + CGFloat(sin(a)) * numR
                    let isMajor = (h % 3 == 0)
                    let str = "\(h)" as NSString
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: numFont,
                        .foregroundColor: isMajor ? majorUI : minorUI
                    ]
                    let sz = str.size(withAttributes: attrs)
                    str.draw(at: CGPoint(x: cx - sz.width * 0.5, y: cy - sz.height * 0.5), withAttributes: attrs)
                }
            }
        }
        return (img, totalSize, pad)
    }

    /// Renders a Clear/Tinted-mode-safe colored pill button (fill + optional SF Symbol + crisp label)
    /// at exact native `@3x` size so interactive Home Screen buttons (e.g. Work Timer start / TODO `+`)
    /// preserve their exact synced theme/dot color instead of bleaching to monochrome white!
    public static func renderActionCapsule(
        title: String,
        systemImage: String?,
        fontSize: CGFloat,
        iconSize: CGFloat,
        horizontalPadding: CGFloat,
        verticalPadding: CGFloat,
        fillColor: Color,
        foregroundColor: Color,
        minWidth: CGFloat = 0,
        fixedWidth: CGFloat? = nil,
        fixedHeight: CGFloat? = nil
    ) -> (image: UIImage, size: CGSize) {
        let baseFont = UIFont.systemFont(ofSize: fontSize, weight: .bold)
        let font: UIFont = {
            if let roundedDesc = baseFont.fontDescriptor.withDesign(.rounded) {
                return UIFont(descriptor: roundedDesc, size: fontSize)
            }
            return baseFont
        }()
        let fgUI = UIColor(cgColor: resolvedCGColor(foregroundColor))
        let fillCG = resolvedCGColor(fillColor)

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: fgUI
        ]
        let textSize = title.isEmpty ? .zero : (title as NSString).size(withAttributes: attrs)

        var symbolImg: UIImage? = nil
        if let systemImage, !systemImage.isEmpty {
            let cfg = UIImage.SymbolConfiguration(pointSize: iconSize, weight: .bold)
            symbolImg = UIImage(systemName: systemImage, withConfiguration: cfg)?
                .withTintColor(fgUI, renderingMode: .alwaysOriginal)
        }
        let iconW: CGFloat = symbolImg?.size.width ?? 0
        let iconH: CGFloat = symbolImg?.size.height ?? 0
        let gap: CGFloat = (!title.isEmpty && iconW > 0) ? 4.5 : 0
        let contentW = iconW + gap + textSize.width
        let contentH = max(iconH, textSize.height)

        let totalW = snapToPixel(fixedWidth ?? max(minWidth, contentW + horizontalPadding * 2))
        let totalH = snapToPixel(fixedHeight ?? max(18, contentH + verticalPadding * 2))
        let size = CGSize(width: totalW, height: totalH)

        let renderer = makeRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let pillRect = CGRect(origin: .zero, size: size)
            let pillPath = UIBezierPath(roundedRect: pillRect, cornerRadius: totalH * 0.5).cgPath
            cg.setFillColor(fillCG)
            cg.addPath(pillPath)
            cg.fillPath()

            let startX = (totalW - contentW) * 0.5
            var cursorX = startX
            if let symbolImg {
                let symRect = CGRect(
                    x: cursorX,
                    y: (totalH - iconH) * 0.5,
                    width: iconW,
                    height: iconH
                )
                symbolImg.draw(in: symRect)
                cursorX += iconW + gap
            }
            if !title.isEmpty {
                let textRect = CGRect(
                    x: cursorX,
                    y: (totalH - textSize.height) * 0.5,
                    width: ceil(textSize.width) + 1,
                    height: ceil(textSize.height) + 1
                )
                (title as NSString).draw(in: textRect, withAttributes: attrs)
            }
        }
        return (img, size)
    }

    /// Automatically extracts an `N×N` (default `11×11`) LED dot-matrix foreground activation mask (`0.0...1.0`)
    /// from any real App Store or photo `UIImage` icon by contrasting pixels against corner background colors.
    /// Results are cached in `NSCache` for zero-overhead 120fps scrolling & WidgetKit rendering.
    private static let dotRasterCache: NSCache<NSString, NSArray> = {
        let c = NSCache<NSString, NSArray>()
        c.countLimit = 128
        return c
    }()

    public static func rasterizeIconToDotWeights(
        image: UIImage,
        cacheKey: String,
        grid: Int = 11
    ) -> [Float] {
        let key = "\(cacheKey)-\(grid)" as NSString
        if let cached = dotRasterCache.object(forKey: key) as? [NSNumber] {
            return cached.map(\.floatValue)
        }
        guard let cgImg = image.cgImage else {
            return Array(repeating: 0, count: grid * grid)
        }

        let bytesPerPixel = 4
        let bytesPerRow = grid * bytesPerPixel
        var rgba = [UInt8](repeating: 0, count: grid * grid * bytesPerPixel)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rgba,
            width: grid,
            height: grid,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            return Array(repeating: 0, count: grid * grid)
        }
        ctx.interpolationQuality = .medium
        // Crop inner 84% slightly to skip rounded icon corner artifacts and focus on the logo glyph
        let inset = CGFloat(grid) * 0.06
        ctx.draw(cgImg, in: CGRect(x: -inset, y: -inset, width: CGFloat(grid) + inset * 2, height: CGFloat(grid) + inset * 2))

        func pixelRGBA(_ r: Int, _ c: Int) -> (Float, Float, Float, Float) {
            let idx = (r * grid + c) * 4
            return (
                Float(rgba[idx]) / 255.0,
                Float(rgba[idx + 1]) / 255.0,
                Float(rgba[idx + 2]) / 255.0,
                Float(rgba[idx + 3]) / 255.0
            )
        }

        // Sample 4 corner regions as the app icon's background reference color
        let corners = [(0, 0), (0, grid - 1), (grid - 1, 0), (grid - 1, grid - 1)]
        var bgR: Float = 0, bgG: Float = 0, bgB: Float = 0, bgA: Float = 0
        for (cr, cc) in corners {
            let p = pixelRGBA(cr, cc)
            bgR += p.0; bgG += p.1; bgB += p.2; bgA += p.3
        }
        bgR /= 4; bgG /= 4; bgB /= 4; bgA /= 4
        let bgLum = 0.299 * bgR + 0.587 * bgG + 0.114 * bgB

        var scores = [Float](repeating: 0, count: grid * grid)
        for r in 0..<grid {
            for c in 0..<grid {
                let (pr, pg, pb, pa) = pixelRGBA(r, c)
                if bgA < 0.15 {
                    // Transparent-background icon: alpha directly defines the silhouette
                    scores[r * grid + c] = pa
                } else {
                    let dr = pr - bgR
                    let dg = pg - bgG
                    let db = pb - bgB
                    let colorDist = sqrt(0.30 * dr * dr + 0.59 * dg * dg + 0.11 * db * db)
                    let lum = 0.299 * pr + 0.587 * pg + 0.114 * pb
                    let lumDiff = abs(lum - bgLum)
                    scores[r * grid + c] = max(colorDist * 1.15, lumDiff * 1.10)
                }
            }
        }

        // Adaptive threshold so the top ~36% most distinct foreground beads form a crisp iconic silhouette
        let sortedScores = scores.sorted()
        let p62 = sortedScores[min(sortedScores.count - 1, Int(Float(sortedScores.count) * 0.62))]
        let maxScore = sortedScores.last ?? 0.01
        let threshold = max(0.14, min(p62, maxScore * 0.45))

        var weights = [Float](repeating: 0, count: grid * grid)
        var litCount = 0
        for i in 0..<scores.count {
            if scores[i] >= threshold {
                let norm = min(1.0, max(0.45, (scores[i] - threshold * 0.65) / max(0.08, maxScore - threshold * 0.65)))
                weights[i] = norm
                litCount += 1
            }
        }

        // Fallback if image is near-uniform: light inner luminance contrast
        if litCount < 6 {
            for r in 1..<(grid - 1) {
                for c in 1..<(grid - 1) {
                    let (pr, pg, pb, _) = pixelRGBA(r, c)
                    let lum = 0.299 * pr + 0.587 * pg + 0.114 * pb
                    if abs(lum - bgLum) > 0.06 || lum > 0.55 {
                        weights[r * grid + c] = 0.85
                    }
                }
            }
        }

        // Auto-center active bounding box inside the `grid × grid` matrix so no asymmetric blank edge ever appears
        var minR = grid, maxR = -1, minC = grid, maxC = -1
        for r in 0..<grid {
            for c in 0..<grid {
                if weights[r * grid + c] >= 0.30 {
                    minR = min(minR, r); maxR = max(maxR, r)
                    minC = min(minC, c); maxC = max(maxC, c)
                }
            }
        }
        if maxR >= minR && maxC >= minC {
            let spanR = maxR - minR + 1
            let spanC = maxC - minC + 1
            let shiftR = ((grid - spanR) / 2) - minR
            let shiftC = ((grid - spanC) / 2) - minC
            if shiftR != 0 || shiftC != 0 {
                var centered = [Float](repeating: 0, count: grid * grid)
                for r in minR...maxR {
                    for c in minC...maxC {
                        let nr = r + shiftR
                        let nc = c + shiftC
                        if nr >= 0 && nr < grid && nc >= 0 && nc < grid {
                            centered[nr * grid + nc] = weights[r * grid + c]
                        }
                    }
                }
                weights = centered
            }
        }

        dotRasterCache.setObject(weights.map { NSNumber(value: $0) } as NSArray, forKey: key)
        return weights
    }

    private static let squareDotMatrixCache: NSCache<NSString, CachedDotBitmapEntry> = {
        let c = NSCache<NSString, CachedDotBitmapEntry>()
        #if KIWI_WIDGET_EXTENSION
        c.countLimit = 48
        c.totalCostLimit = 2 * 1024 * 1024
        #else
        c.countLimit = 128
        c.totalCostLimit = 8 * 1024 * 1024
        #endif
        return c
    }()

    /// Renders an `N×N` (`11×11` default) LED dot-matrix icon from continuous weights (`0.0...1.0`)
    /// for both hand-crafted 11×11 glyphs and auto-rasterized App Store icons in Clear / Tinted widgets.
    public static func renderSquareDotMatrix(
        weights: [Float],
        grid: Int,
        side: CGFloat,
        color: Color,
        glowIntensity: Double = 0.78,
        showDimBackdrop: Bool = true
    ) -> (image: UIImage, size: CGSize, pad: CGFloat) {
        let g = max(5, grid)
        let qSide = (max(12, side) * 2.0).rounded() * 0.5
        let qGlow = (min(max(glowIntensity, 0.0), 1.5) * 20.0).rounded() / 20.0
        let effectiveScale = widgetCompactScale(isCompact: qSide <= 72)
        let activeCG = resolvedCGColor(color)

        var hash: UInt64 = 0xcbf29ce484222325
        for w in weights {
            let bucket: UInt8 = w >= 0.70 ? 2 : (w >= 0.30 ? 1 : 0)
            hash ^= UInt64(bucket)
            hash &*= 0x100000001b3
        }
        let cacheKey = "\(hash)|\(g)|\(qSide)|\(rgbaCacheToken(activeCG))|\(qGlow)|\(showDimBackdrop ? 1 : 0)|\(Int(effectiveScale))" as NSString
        if let hit = squareDotMatrixCache.object(forKey: cacheKey) {
            return (hit.image, hit.size, hit.pad)
        }

        let gap = max(0.75, qSide * 0.032)
        let dotD = max(1.3, (qSide - CGFloat(g - 1) * gap) / CGFloat(g))
        let pitch = dotD + gap
        let gridSpan = CGFloat(g) * dotD + CGFloat(g - 1) * gap
        let pad: CGFloat = max(3.0, dotD * 1.45)
        let totalSize = CGSize(
            width: snapToPixel(qSide + pad * 2, scale: effectiveScale),
            height: snapToPixel(qSide + pad * 2, scale: effectiveScale)
        )
        let originX = (totalSize.width - gridSpan) * 0.5
        let originY = (totalSize.height - gridSpan) * 0.5
        let dimCG = UIColor(white: 1.0, alpha: 0.075).cgColor

        let renderer = makeRenderer(size: totalSize, scale: effectiveScale)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            let strongPath = CGMutablePath()
            let softPath = CGMutablePath()
            let dimPath = CGMutablePath()
            for r in 0..<g {
                for c in 0..<g {
                    let idx = r * g + c
                    let w: Float = idx < weights.count ? weights[idx] : 0
                    let rect = CGRect(
                        x: originX + CGFloat(c) * pitch,
                        y: originY + CGFloat(r) * pitch,
                        width: dotD,
                        height: dotD
                    )
                    if w >= 0.70 {
                        strongPath.addEllipse(in: rect)
                    } else if w >= 0.30 {
                        softPath.addEllipse(in: rect)
                    } else if showDimBackdrop {
                        dimPath.addEllipse(in: rect)
                    }
                }
            }
            if !dimPath.isEmpty {
                cg.setFillColor(dimCG)
                cg.addPath(dimPath)
                cg.fillPath()
            }
            if !softPath.isEmpty {
                cg.setFillColor(activeCG.copy(alpha: 0.62) ?? activeCG)
                cg.addPath(softPath)
                cg.fillPath()
            }
            if !strongPath.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: strongPath,
                    activeColor: activeCG,
                    glowColor: activeCG,
                    glowIntensity: qGlow,
                    dotSize: dotD
                )
            }
        }
        squareDotMatrixCache.setObject(
            CachedDotBitmapEntry(image: img, size: totalSize, pad: pad),
            forKey: cacheKey,
            cost: estimatedBitmapCost(img)
        )
        return (img, totalSize, pad)
    }

    /// Renders a 7×7 LED dot-matrix icon glyph at `@3x` for Folder Dot-Matrix Icon mode in Clear / Tinted widgets.
    public static func renderSquareDotIcon7x7(
        rows: [UInt8],
        side: CGFloat,
        color: Color,
        glowIntensity: Double = 0.75
    ) -> (image: UIImage, size: CGSize, pad: CGFloat) {
        let grid = 7
        let gap = max(0.8, side * 0.048)
        let dotD = max(1.4, (side - CGFloat(grid - 1) * gap) / CGFloat(grid))
        let pitch = dotD + gap
        let pad: CGFloat = max(3.0, dotD * 1.3)
        let totalSize = CGSize(width: snapToPixel(side + pad * 2), height: snapToPixel(side + pad * 2))
        let activeCG = resolvedCGColor(color)
        let dimCG = UIColor(white: 1.0, alpha: 0.08).cgColor

        let renderer = makeRenderer(size: totalSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            let litPath = CGMutablePath()
            let dimPath = CGMutablePath()
            for r in 0..<grid {
                let mask: UInt8 = r < rows.count ? rows[r] : 0
                for c in 0..<grid {
                    let bit = (mask >> (6 - c)) & 1
                    let rect = CGRect(
                        x: pad + CGFloat(c) * pitch,
                        y: pad + CGFloat(r) * pitch,
                        width: dotD,
                        height: dotD
                    )
                    if bit == 1 {
                        litPath.addEllipse(in: rect)
                    } else {
                        dimPath.addEllipse(in: rect)
                    }
                }
            }
            if !dimPath.isEmpty {
                cg.setFillColor(dimCG)
                cg.addPath(dimPath)
                cg.fillPath()
            }
            if !litPath.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: litPath,
                    activeColor: activeCG,
                    glowColor: activeCG,
                    glowIntensity: glowIntensity,
                    dotSize: dotD
                )
            }
        }
        return (img, totalSize, pad)
    }

    public static func renderColumnSpectrumMatrix(
        heights: [Int],
        availWidth: CGFloat,
        dotSize: CGFloat,
        dotSpacing: CGFloat,
        activeColor: Color,
        accentColor: Color,
        glowIntensity: Double,
        inactiveOpacity: Double
    ) -> (image: UIImage, size: CGSize, pad: CGFloat) {
        let rows = KIWIDesignTokens.matrixRows
        let exactHeight = CGFloat(rows) * dotSize + CGFloat(rows - 1) * dotSpacing
        let pitch = dotSize + dotSpacing
        let bleedPad: CGFloat = glowIntensity > 0.02 ? max(6.0, dotSize * 1.9) : 0
        let cols = max(4, Int((availWidth + dotSpacing) / pitch))
        let totalSize = CGSize(
            width: snapToPixel(availWidth + bleedPad * 2),
            height: snapToPixel(exactHeight + bleedPad * 2)
        )

        let activeCG = resolvedCGColor(activeColor)
        let accentCG = resolvedCGColor(accentColor)
        let safeHeights = heights.isEmpty ? [3, 5, 4, 6, 3, 5] : heights

        let renderer = makeRenderer(size: totalSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)
            let dimPath = CGMutablePath()
            let bodyPath = CGMutablePath()
            let peakPath = CGMutablePath()

            for c in 0..<cols {
                let rawH = safeHeights[c % safeHeights.count]
                let litCount = min(rows, max(0, rawH))
                for r in 0..<rows {
                    let fromBottom = (rows - 1) - r
                    let rect = CGRect(
                        x: bleedPad + CGFloat(c) * pitch,
                        y: bleedPad + CGFloat(r) * pitch,
                        width: dotSize,
                        height: dotSize
                    )
                    if litCount > 0 && fromBottom == litCount - 1 {
                        peakPath.addEllipse(in: rect)
                    } else if fromBottom < litCount {
                        bodyPath.addEllipse(in: rect)
                    } else if inactiveOpacity > 0.005 {
                        dimPath.addEllipse(in: rect)
                    }
                }
            }

            if !dimPath.isEmpty {
                cg.setFillColor(UIColor(white: 1.0, alpha: CGFloat(inactiveOpacity)).cgColor)
                cg.addPath(dimPath)
                cg.fillPath()
            }
            if !bodyPath.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: bodyPath,
                    activeColor: activeCG,
                    glowColor: accentCG,
                    glowIntensity: glowIntensity * 0.85,
                    dotSize: dotSize
                )
            }
            if !peakPath.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: peakPath,
                    activeColor: accentCG,
                    glowColor: accentCG,
                    glowIntensity: glowIntensity,
                    dotSize: dotSize
                )
            }
        }
        return (img, totalSize, bleedPad)
    }

    private static let cassetteBitmapCache: NSCache<NSString, CachedDotBitmapEntry> = {
        let c = NSCache<NSString, CachedDotBitmapEntry>()
        #if KIWI_WIDGET_EXTENSION
        c.countLimit = 24
        c.totalCostLimit = 2 * 1024 * 1024
        #else
        c.countLimit = 64
        c.totalCostLimit = 8 * 1024 * 1024
        #endif
        return c
    }()

    public static func renderDualReelCassette(
        width: CGFloat,
        height: CGFloat,
        progress: Double,
        reelPhaseRadians: Double,
        isPlaying: Bool,
        primaryColor: Color,
        accentColor: Color,
        glowIntensity: Double
    ) -> (image: UIImage, size: CGSize, pad: CGFloat) {
        let pad: CGFloat = 5
        let coreW = max(60, width)
        let coreH = max(24, height)
        let totalSize = CGSize(width: snapToPixel(coreW + pad * 2), height: snapToPixel(coreH + pad * 2))
        let primaryCG = resolvedCGColor(primaryColor)
        let accentCG = resolvedCGColor(accentColor)
        let clampedProg = min(max(progress, 0.0), 1.0)
        let progBucket = Int((clampedProg * 100.0).rounded())
        let angleBucket = Int(((reelPhaseRadians.truncatingRemainder(dividingBy: .pi * 2.0) + .pi * 2.0).truncatingRemainder(dividingBy: .pi * 2.0) * 24.0 / (.pi * 2.0)).rounded()) % 24
        let glowBucket = Int((min(max(glowIntensity, 0.0), 1.5) * 20.0).rounded())
        let cacheKey = "\(Int(totalSize.width.rounded()))x\(Int(totalSize.height.rounded()))_\(progBucket)_\(angleBucket)_\(isPlaying ? 1 : 0)_\(rgbaCacheToken(primaryCG))_\(rgbaCacheToken(accentCG))_\(glowBucket)" as NSString

        if let cached = cassetteBitmapCache.object(forKey: cacheKey) {
            return (cached.image, cached.size, cached.pad)
        }

        let renderer = makeRenderer(size: totalSize)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setAllowsAntialiasing(true)
            cg.setShouldAntialias(true)

            // Whisper-thin minimalist Braun / TE cassette viewport capsule
            let windowRect = CGRect(x: pad, y: pad, width: coreW, height: coreH)
            let cornerR = min(coreH * 0.5, 16)
            let windowPath = UIBezierPath(roundedRect: windowRect, cornerRadius: cornerR)
            cg.setFillColor(UIColor(white: 1.0, alpha: 0.03).cgColor)
            cg.addPath(windowPath.cgPath)
            cg.fillPath()
            cg.setStrokeColor(UIColor(white: 1.0, alpha: 0.14).cgColor)
            cg.setLineWidth(0.8)
            cg.addPath(windowPath.cgPath)
            cg.strokePath()

            let reelRadius = min(coreH * 0.36, coreW * 0.16)
            let hubRadius = max(3.2, reelRadius * 0.42)
            let insetX = max(5.5, coreH * 0.18)
            let leftCenter = CGPoint(x: pad + reelRadius + insetX, y: pad + coreH * 0.5)
            let rightCenter = CGPoint(x: pad + coreW - reelRadius - insetX, y: pad + coreH * 0.5)

            let leftPackR = hubRadius + (reelRadius - hubRadius) * CGFloat(0.92 - 0.50 * clampedProg)
            let rightPackR = hubRadius + (reelRadius - hubRadius) * CGFloat(0.42 + 0.50 * clampedProg)
            let dotCount = reelRadius >= 11 ? 12 : 8
            let reelDotD: CGFloat = reelRadius >= 11 ? 1.9 : 1.55

            let ringDots = CGMutablePath()
            for (center, packR) in [(leftCenter, leftPackR), (rightCenter, rightPackR)] {
                // Subtle translucent tape pack halo
                cg.setStrokeColor(primaryCG.copy(alpha: 0.14) ?? primaryCG)
                cg.setLineWidth(max(1.2, packR - hubRadius))
                let midR = (packR + hubRadius) * 0.5
                cg.addEllipse(in: CGRect(x: center.x - midR, y: center.y - midR, width: midR * 2, height: midR * 2))
                cg.strokePath()

                // Minimalist radial phosphor index dots
                for i in 0..<dotCount {
                    let ang = reelPhaseRadians + Double(i) * (.pi * 2.0 / Double(dotCount))
                    let px = center.x + CGFloat(cos(ang)) * reelRadius - reelDotD * 0.5
                    let py = center.y + CGFloat(sin(ang)) * reelRadius - reelDotD * 0.5
                    ringDots.addEllipse(in: CGRect(x: px, y: py, width: reelDotD, height: reelDotD))
                }

                // Clean precision hub + 3 slender spokes
                cg.setStrokeColor(primaryCG.copy(alpha: 0.78) ?? primaryCG)
                cg.setLineWidth(1.0)
                cg.addEllipse(in: CGRect(x: center.x - hubRadius, y: center.y - hubRadius, width: hubRadius * 2, height: hubRadius * 2))
                cg.strokePath()

                for s in 0..<3 {
                    let sAng = reelPhaseRadians + Double(s) * (.pi * 2.0 / 3.0)
                    cg.move(to: CGPoint(x: center.x + CGFloat(cos(sAng)) * 1.4, y: center.y + CGFloat(sin(sAng)) * 1.4))
                    cg.addLine(to: CGPoint(x: center.x + CGFloat(cos(sAng)) * hubRadius, y: center.y + CGFloat(sin(sAng)) * hubRadius))
                    cg.strokePath()
                }
            }

            // Sleek horizontal dot-matrix tape progress bridge between left & right reels
            let bridgeLeft = leftCenter.x + reelRadius + 6
            let bridgeRight = rightCenter.x - reelRadius - 6
            let litBridgeDots = CGMutablePath()
            let dimBridgeDots = CGMutablePath()
            let bridgeDotD: CGFloat = coreH >= 52 ? 2.4 : 2.0
            if bridgeRight - bridgeLeft >= 10 {
                let step: CGFloat = coreH >= 52 ? 4.8 : 4.2
                let cols = max(3, Int((bridgeRight - bridgeLeft) / step))
                let litCols = clampedProg > 0.01 ? max(1, Int((Double(cols) * clampedProg).rounded())) : 0
                let rowOffsets: [CGFloat] = coreH >= 58 ? [-2.6, 2.6] : [0]
                let startX = bridgeLeft + ((bridgeRight - bridgeLeft) - CGFloat(cols - 1) * step - bridgeDotD) * 0.5
                for c in 0..<cols {
                    let x = startX + CGFloat(c) * step
                    for ro in rowOffsets {
                        let y = pad + coreH * 0.5 + ro - bridgeDotD * 0.5
                        let rect = CGRect(x: x, y: y, width: bridgeDotD, height: bridgeDotD)
                        if c < litCols {
                            litBridgeDots.addEllipse(in: rect)
                        } else {
                            dimBridgeDots.addEllipse(in: rect)
                        }
                    }
                }
            }

            if !dimBridgeDots.isEmpty {
                cg.setFillColor(UIColor(white: 1.0, alpha: 0.14).cgColor)
                cg.addPath(dimBridgeDots)
                cg.fillPath()
            }
            if !ringDots.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: ringDots,
                    activeColor: isPlaying ? primaryCG : (primaryCG.copy(alpha: 0.65) ?? primaryCG),
                    glowColor: accentCG,
                    glowIntensity: isPlaying ? glowIntensity * 0.72 : glowIntensity * 0.25,
                    dotSize: reelDotD
                )
            }
            if !litBridgeDots.isEmpty {
                drawPhosphorPath(
                    in: cg,
                    path: litBridgeDots,
                    activeColor: accentCG,
                    glowColor: accentCG,
                    glowIntensity: isPlaying ? glowIntensity : glowIntensity * 0.45,
                    dotSize: bridgeDotD
                )
            }
        }
        let cost = Int(totalSize.width * totalSize.height * 16)
        cassetteBitmapCache.setObject(CachedDotBitmapEntry(image: img, size: totalSize, pad: pad), forKey: cacheKey, cost: cost)
        return (img, totalSize, pad)
    }

    private final class CachedDotBitmapEntry: NSObject {
        let image: UIImage
        let size: CGSize
        let pad: CGFloat

        init(image: UIImage, size: CGSize, pad: CGFloat) {
            self.image = image
            self.size = size
            self.pad = pad
        }
    }

    private static let dotTextGridCache: NSCache<NSString, NSArray> = {
        let c = NSCache<NSString, NSArray>()
        c.countLimit = 256
        return c
    }()

    private static let dotAppNameImageCache: NSCache<NSString, CachedDotBitmapEntry> = {
        let c = NSCache<NSString, CachedDotBitmapEntry>()
        #if KIWI_WIDGET_EXTENSION
        c.countLimit = 48
        c.totalCostLimit = 2 * 1024 * 1024
        #else
        c.countLimit = 256
        c.totalCostLimit = 12 * 1024 * 1024
        #endif
        return c
    }()

    private static func rgbaCacheToken(_ cgColor: CGColor) -> String {
        let ui = UIColor(cgColor: cgColor)
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return "\(Int((r * 255).rounded()))_\(Int((g * 255).rounded()))_\(Int((b * 255).rounded()))_\(Int((a * 255).rounded()))"
    }

    /// Rasterizes ANY Unicode/Chinese/Mixed string into a crisp `gridRows`-tall binary dot matrix
    /// (13 rows by default for razor-sharp 1-bead CJK stroke separation) using pure thread-safe CoreText
    /// (zero `UIGraphicsPushContext` / TextKit mutation), cached for 120fps scrolling.
    private static func rasterizeTextToDotGrid(_ text: String, gridRows: Int = 13) -> (cols: Int, bits: [UInt8]) {
        let cacheKey = "\(text)#\(gridRows)" as NSString
        if let cached = dotTextGridCache.object(forKey: cacheKey),
           cached.count == 2,
           let colsNum = cached[0] as? NSNumber,
           let data = cached[1] as? Data {
            return (colsNum.intValue, [UInt8](data))
        }

        let fontSize = CGFloat(gridRows) - 1.35
        let ctFont = UIFont.systemFont(ofSize: fontSize, weight: .regular) as CTFont
        let whiteCG = CGColor(gray: 1.0, alpha: 1.0)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): whiteCG
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attrStr)
        let glyphBounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        let rawCols = max(6, min(160, Int(ceil(glyphBounds.width)) + 4))
        var gray = [UInt8](repeating: 0, count: rawCols * gridRows)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &gray,
            width: rawCols,
            height: gridRows,
            bitsPerComponent: 8,
            bytesPerRow: rawCols,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return (rawCols, gray)
        }

        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: rawCols, height: gridRows))
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setAllowsFontSmoothing(false)
        ctx.setShouldSmoothFonts(false)

        // Draw in CoreText's native unflipped coordinate space (top of glyph -> row 0 in memory)
        let drawX = (CGFloat(rawCols) - glyphBounds.width) * 0.5 - glyphBounds.minX
        let drawY = (CGFloat(gridRows) - glyphBounds.height) * 0.5 - glyphBounds.minY
        ctx.textPosition = CGPoint(x: drawX, y: drawY)
        CTLineDraw(line, ctx)

        // Trim empty left/right columns and binarize with adaptive threshold so CJK strokes stay crisp 1-bead wide
        var minC = rawCols
        var maxC = -1
        for r in 0..<gridRows {
            for c in 0..<rawCols {
                if gray[r * rawCols + c] >= 84 {
                    if c < minC { minC = c }
                    if c > maxC { maxC = c }
                }
            }
        }
        guard maxC >= minC else {
            return (1, [0])
        }

        let trimmedCols = max(1, maxC - minC + 1)
        var bits = [UInt8](repeating: 0, count: trimmedCols * gridRows)
        for r in 0..<gridRows {
            for c in 0..<trimmedCols {
                let v = gray[r * rawCols + (minC + c)]
                if v >= 132 {
                    bits[r * trimmedCols + c] = 2 // Strong core bead
                } else if v >= 84 {
                    bits[r * trimmedCols + c] = 1 // Subtle secondary bead for diagonal/curved strokes
                }
            }
        }

        let packed: NSArray = [NSNumber(value: trimmedCols), Data(bits)]
        dotTextGridCache.setObject(packed, forKey: cacheKey)
        return (trimmedCols, bits)
    }

    /// Renders ANY Chinese, English, or mixed app name into a crisp `@3x` Retina phosphor dot-matrix bitmap
    /// fitted strictly within `maxWidth × targetHeight` (1:1 Clear/Tinted safe, backed by `NSCache` for O(1) hits).
    public static func renderDotMatrixAppName(
        _ text: String,
        targetHeight: CGFloat,
        maxWidth: CGFloat,
        color: Color,
        glowColor: Color,
        glowIntensity: Double
    ) -> (image: UIImage, size: CGSize, pad: CGFloat) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeText = trimmed.isEmpty ? "APP" : trimmed
        let qHeight = (max(10, targetHeight) * 2.0).rounded() * 0.5
        let qMaxW = max(20, (maxWidth / 4.0).rounded() * 4.0)
        let qGlow = (min(max(glowIntensity, 0.0), 1.5) * 20.0).rounded() / 20.0
        let effectiveScale = widgetCompactScale(isCompact: qHeight <= 24)
        let activeCG = resolvedCGColor(color)
        let glowCG = resolvedCGColor(glowColor)
        let cacheKey = "\(safeText)|\(qHeight)|\(qMaxW)|\(qGlow)|\(rgbaCacheToken(activeCG))|\(rgbaCacheToken(glowCG))|\(Int(effectiveScale))" as NSString
        if let hit = dotAppNameImageCache.object(forKey: cacheKey) {
            return (hit.image, hit.size, hit.pad)
        }

        let isPureASCII = safeText.unicodeScalars.allSatisfy { $0.isASCII }
        let result: (image: UIImage, size: CGSize, pad: CGFloat)

        if isPureASCII {
            // Crisp 5×7 LED matrix for pure English / ASCII names (e.g., Netflix, YouTube, TikTok, Moonlight)
            let chars = Array(safeText)
            let baseDot = max(1.3, min(2.4, qHeight / 9.0))
            let baseGap = max(0.45, baseDot * 0.34)
            let rawCharGap = baseDot * 1.15
            let rawW: CGFloat = chars.enumerated().reduce(0) { acc, item in
                let cols = CGFloat(columns(for: item.element))
                let w = cols * baseDot + max(0, cols - 1) * baseGap
                return acc + w + (item.offset < chars.count - 1 ? rawCharGap : 0)
            }
            let fitScale = rawW > max(8, qMaxW) ? max(0.42, qMaxW / rawW) : 1.0
            let dot = max(1.0, baseDot * fitScale)
            let gap = max(0.32, baseGap * fitScale)
            result = renderDotMatrixText(
                safeText,
                dotSize: dot,
                dotSpacing: gap,
                activeColor: color,
                accentPunctuationColor: nil,
                glowColor: glowColor,
                glowIntensity: qGlow,
                inactiveOpacity: 0.0,
                glow: qGlow > 0.04,
                scale: effectiveScale
            )
        } else {
            // Crisp 13-row LED matrix for Chinese & Mixed CJK+ASCII names (e.g., 芒果 TV, 哔哩哔哩, Movo 视频)
            let rows = 13
            let (cols, bits) = rasterizeTextToDotGrid(safeText, gridRows: rows)
            let idealPitchH = max(1.15, qHeight / CGFloat(rows))
            let idealPitchW = max(0.95, max(12, qMaxW) / CGFloat(max(1, cols)))
            let pitch = min(idealPitchH, idealPitchW)
            let dotD = max(0.85, pitch * 0.78)
            let coreW = max(4, CGFloat(cols) * pitch)
            let coreH = max(4, CGFloat(rows) * pitch)
            let pad: CGFloat = qGlow > 0.04 ? max(3.5, dotD * 2.1) : 1.5
            let totalSize = CGSize(
                width: snapToPixel(coreW + pad * 2, scale: effectiveScale),
                height: snapToPixel(coreH + pad * 2, scale: effectiveScale)
            )
            let softCG = activeCG.copy(alpha: 0.52) ?? activeCG

            let renderer = makeRenderer(size: totalSize, scale: effectiveScale)
            let img = renderer.image { ctx in
                let cg = ctx.cgContext
                cg.setAllowsAntialiasing(true)
                cg.setShouldAntialias(true)

                let strongPath = CGMutablePath()
                let softPath = CGMutablePath()
                for r in 0..<rows {
                    for c in 0..<cols {
                        let level = bits[r * cols + c]
                        guard level > 0 else { continue }
                        let rect = CGRect(
                            x: pad + CGFloat(c) * pitch,
                            y: pad + CGFloat(r) * pitch,
                            width: dotD,
                            height: dotD
                        )
                        if level >= 2 {
                            strongPath.addEllipse(in: rect)
                        } else {
                            softPath.addEllipse(in: rect)
                        }
                    }
                }

                if !softPath.isEmpty {
                    cg.setFillColor(softCG)
                    cg.addPath(softPath)
                    cg.fillPath()
                }
                if !strongPath.isEmpty {
                    drawPhosphorPath(
                        in: cg,
                        path: strongPath,
                        activeColor: activeCG,
                        glowColor: glowCG,
                        glowIntensity: qGlow,
                        dotSize: dotD
                    )
                }
            }
            result = (img, totalSize, pad)
        }

        dotAppNameImageCache.setObject(
            CachedDotBitmapEntry(image: result.image, size: result.size, pad: result.pad),
            forKey: cacheKey,
            cost: estimatedBitmapCost(result.image)
        )
        return result
    }
}

// MARK: - Hand-Crafted 13x13 Chinese + 5x7 ASCII Vector LED Page Title (Unified Phosphor Glow)

public enum KIWICJKTitleGlyphs {
    /// Pixel-crafted 13-row LED matrix bitmaps for every KIWI page title character.
    /// Every stroke is strictly 1 LED bead wide with guaranteed empty-bead air gaps between radicals,
    /// eliminating anti-aliasing clumps and matching Home "KIWI" LED crispness 1:1.
    public static let table13: [Character: [String]] = [
        "大": [
            "......#......",
            "......#......",
            "......#......",
            "......#......",
            ".###########.",
            "......#......",
            "......#......",
            ".....#.#.....",
            ".....#.#.....",
            "....#...#....",
            "...#.....#...",
            "..#.......#..",
            ".#.........#."
        ],
        "文": [
            "......#......",
            "......#......",
            ".###########.",
            ".............",
            "...#.....#...",
            "...#.....#...",
            "....#...#....",
            ".....#.#.....",
            "......#......",
            ".....#.#.....",
            "....#...#....",
            "..##.....##..",
            "##.........##"
        ],
        "件": [
            "..#.....#....",
            "..#...#.#....",
            ".#....#.#....",
            ".#...######..",
            "#.#..#..#....",
            "..#.....#....",
            "..#.....#....",
            "..#.#########",
            "..#.....#....",
            "..#.....#....",
            "..#.....#....",
            "..#.....#....",
            "..#.....#...."
        ],
        "夹": [
            "......#......",
            "......#......",
            "..#########..",
            "......#......",
            "...#..#..#...",
            "....#.#.#....",
            "......#......",
            ".###########.",
            "......#......",
            ".....#.#.....",
            "....#...#....",
            "...#.....#...",
            ".##.......##."
        ],
        "额": [
            "...#...######",
            ".#####....#..",
            "#.....#..#...",
            "..#.....#####",
            ".####...#...#",
            "#...#...#.#.#",
            "...#....#.#.#",
            "..#.#...#.#.#",
            ".#...#..#.#.#",
            "#.####..#.#.#",
            "..#..#....#..",
            "..#..#...#.#.",
            "..####..#...#"
        ],
        "度": [
            "......#......",
            "..###########",
            "..#..........",
            "..#..#...#...",
            "..#.#########",
            "..#..#...#...",
            "..#..#####...",
            "..#..........",
            "..#.#######..",
            "..#..#...#...",
            ".#....###....",
            ".#...#...#...",
            "#..##.....##."
        ],
        "效": [
            "...#....#....",
            "...#....#....",
            "#######.#....",
            "........#####",
            ".#...#.#...#.",
            "#.....#....#.",
            ".#...#....#..",
            "..#.#.....#..",
            "...#.....#...",
            "..#.#...#.#..",
            ".#...#...#...",
            "#.......#..#.",
            ".......#....#"
        ],
        "果": [
            "..#########..",
            "..#...#...#..",
            "..#...#...#..",
            "..#########..",
            "..#...#...#..",
            "..#...#...#..",
            "..#########..",
            "......#......",
            ".###########.",
            "....#.#.#....",
            "...#..#..#...",
            "..#...#...#..",
            ".#....#....#."
        ],
        "调": [
            ".#...########",
            "..#..#...#..#",
            ".....#..###.#",
            "###..#...#..#",
            "..#..#.####.#",
            "..#..#......#",
            "..#..#.####.#",
            "..#..#.#..#.#",
            "..#..#.#..#.#",
            "..#..#.####.#",
            "..#.#.......#",
            "..#..#......#",
            "....#.....##."
        ],
        "校": [
            "..#......#...",
            "..#......#...",
            "..#...#######",
            "#####........",
            "..#....#...#.",
            ".#.#..#.....#",
            ".#..#..#...#.",
            "#.#.....#.#..",
            "#.#......#...",
            "..#.....#.#..",
            "..#....#...#.",
            "..#...#.....#",
            "..#..#......#"
        ],
        "组": [
            "..#...######.",
            ".#....#....#.",
            "#..#..#....#.",
            "####..######.",
            "..#...#....#.",
            ".#....#....#.",
            "####..######.",
            "......#....#.",
            "...#..#....#.",
            ".##...#....#.",
            "#.....#....#.",
            "....#########",
            "............."
        ],
        "设": [
            ".#.....####..",
            "..#....#..#..",
            ".......#..#..",
            "####..#...###",
            "...#..#......",
            "...#...#####.",
            "...#......#..",
            "...#...#..#..",
            "...#....##...",
            "...#.#..##...",
            "...##..#..#..",
            "......#....#.",
            ".....#......#"
        ],
        "置": [
            ".###########.",
            ".#..#...#..#.",
            ".###########.",
            "......#......",
            ".###########.",
            "..#########..",
            "..#.......#..",
            "..#########..",
            "..#.......#..",
            "..#########..",
            "..#.......#..",
            "..#########..",
            "#############"
        ],
        "倒": [
            "..#.........#",
            "..#.#####...#",
            ".#....#.....#",
            ".#...#..#.#.#",
            "#.#.#####.#.#",
            "..#...#...#.#",
            "..#...#...#.#",
            "..#.#####.#.#",
            "..#...#...#.#",
            "..#...#...#.#",
            "..#...###...#",
            "..#.###.....#",
            "..#.......##."
        ],
        "计": [
            ".#.......#...",
            "..#......#...",
            ".........#...",
            ".........#...",
            "####.....#...",
            "...#.....#...",
            "...#..#######",
            "...#.....#...",
            "...#.....#...",
            "...#.....#...",
            "...#.#...#...",
            "...##....#...",
            ".........#..."
        ],
        "时": [
            "..........#..",
            "..........#..",
            "#####.....#..",
            "#...#.....#..",
            "#...#.#######",
            "#...#.....#..",
            "#####.....#..",
            "#...#..#..#..",
            "#...#...#.#..",
            "#...#.....#..",
            "#####.....#..",
            "..........#..",
            "........##..."
        ],
        "A": [
            ".......",
            "..###..",
            ".#...#.",
            "#.....#",
            "#.....#",
            "#.....#",
            "#.....#",
            "#######",
            "#.....#",
            "#.....#",
            "#.....#",
            "#.....#",
            "......."
        ],
        "I": [
            ".....",
            "#####",
            "..#..",
            "..#..",
            "..#..",
            "..#..",
            "..#..",
            "..#..",
            "..#..",
            "..#..",
            "..#..",
            "#####",
            "....."
        ],
        " ": Array(repeating: "..", count: 13)
    ]

    private static var fallbackCache: [Character: [[Bool]]] = [:]

    public static func matrix13(for char: Character) -> [[Bool]] {
        let upper = Character(String(char).uppercased())
        if let rows = table13[char] ?? table13[upper] {
            return rows.map { $0.map { $0 == "#" } }
        }
        if let cached = fallbackCache[char] {
            return cached
        }
        let gridH = 13
        let grayCS = CGColorSpaceCreateDeviceGray()
        let ctFont = CTFontCreateWithName("PingFangSC-Regular" as CFString, 11.5, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1.0, alpha: 1.0)
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(char), attributes: attrs))
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        let cols = max(4, min(14, Int(ceil(bounds.width)) + 1))
        var pixels = [UInt8](repeating: 0, count: cols * gridH)
        if let gCtx = CGContext(
            data: &pixels,
            width: cols,
            height: gridH,
            bitsPerComponent: 8,
            bytesPerRow: cols,
            space: grayCS,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) {
            gCtx.setAllowsAntialiasing(true)
            gCtx.setShouldAntialias(true)
            gCtx.setFillColor(gray: 0, alpha: 1)
            gCtx.fill(CGRect(x: 0, y: 0, width: cols, height: gridH))
            let drawX = (CGFloat(cols) - bounds.width) * 0.5 - bounds.minX
            let drawY = (CGFloat(gridH) - bounds.height) * 0.5 - bounds.minY
            gCtx.textPosition = CGPoint(x: drawX, y: drawY)
            CTLineDraw(line, gCtx)
        }
        var grid = Array(repeating: Array(repeating: false, count: cols), count: gridH)
        for r in 0..<gridH {
            for c in 0..<cols {
                grid[r][c] = pixels[r * cols + c] >= 115
            }
        }
        fallbackCache[char] = grid
        return grid
    }

    public static func isPureASCII(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { $0.isASCII }
    }
}

public struct KIWIDotMatrixTitle: View {
    public var text: String
    public var theme: KIWIThemeConfiguration

    public init(_ text: String, theme: KIWIThemeConfiguration) {
        self.text = text
        self.theme = theme
    }

    private func asciiColumns(for char: Character) -> Int {
        switch char {
        case ":", ".", "!": return 3
        case "°": return 4
        case " ": return 3
        default: return 5
        }
    }

    private func asciiColOffset(for char: Character) -> Int {
        switch char {
        case ":", ".", "!": return 1
        case "°": return 1
        default: return 0
        }
    }

    private func buildDotLayout() -> (rects: [CGRect], coreSize: CGSize) {
        let chars = Array(text)
        var rects: [CGRect] = []

        if KIWICJKTitleGlyphs.isPureASCII(text) {
            let dotSize: CGFloat = 2.75
            let dotGap: CGFloat = 1.00
            let pitch = dotSize + dotGap
            let charGap: CGFloat = 3.6
            var cx: CGFloat = 0

            for (idx, char) in chars.enumerated() {
                let rows = DotMatrixGlyphs.bitmap(for: char)
                let cols = asciiColumns(for: char)
                let offset = asciiColOffset(for: char)
                for r in 0..<7 {
                    let mask = rows[r]
                    for c in 0..<cols {
                        let bitIndex = 4 - (c + offset)
                        if ((mask >> bitIndex) & 1) == 1 {
                            rects.append(CGRect(
                                x: cx + CGFloat(c) * pitch,
                                y: CGFloat(r) * pitch,
                                width: dotSize,
                                height: dotSize
                            ))
                        }
                    }
                }
                cx += CGFloat(cols) * pitch - dotGap + (idx < chars.count - 1 ? charGap : 0)
            }
            let coreH = 6 * pitch + dotSize
            return (rects, CGSize(width: max(4, cx), height: coreH))
        } else {
            let dotSize: CGFloat = 1.56
            let dotGap: CGFloat = 0.58
            let pitch = dotSize + dotGap
            let charGap: CGFloat = 4.2
            var cx: CGFloat = 0

            for (idx, char) in chars.enumerated() {
                let matrix = KIWICJKTitleGlyphs.matrix13(for: char)
                let cols = matrix.first?.count ?? 0
                for r in 0..<matrix.count {
                    for c in 0..<cols where matrix[r][c] {
                        rects.append(CGRect(
                            x: cx + CGFloat(c) * pitch,
                            y: CGFloat(r) * pitch,
                            width: dotSize,
                            height: dotSize
                        ))
                    }
                }
                cx += CGFloat(cols) * pitch - dotGap + (idx < chars.count - 1 ? charGap : 0)
            }
            let coreH = 12 * pitch + dotSize
            return (rects, CGSize(width: max(4, cx), height: coreH))
        }
    }

    public var body: some View {
        let layout = buildDotLayout()
        let padX: CGFloat = 6.5
        let padY: CGFloat = 7.0
        let totalW = layout.coreSize.width + padX * 2
        let totalH = layout.coreSize.height + padY * 2
        let activeColor = theme.resolvedDotColor
        let glowColor = theme.resolvedDotGlowColor
        let glowIntensity = theme.resolvedGlowMultiplier

        Canvas { context, _ in
            var dotsPath = Path()
            for rect in layout.rects {
                dotsPath.addEllipse(in: rect.offsetBy(dx: padX, dy: padY))
            }

            if glowIntensity > 0.04 {
                // Pass 1: Wide soft ambient phosphor bloom (single offscreen shadow pass)
                context.drawLayer { layer in
                    layer.addFilter(.shadow(
                        color: glowColor.opacity(min(0.90, 0.64 * glowIntensity)),
                        radius: 5.5,
                        x: 0,
                        y: 0,
                        options: .shadowOnly
                    ))
                    layer.fill(dotsPath, with: .color(.white))
                }

                // Pass 2: Tight crisp hot-rim LED halo directly on main pass
                context.stroke(
                    dotsPath,
                    with: .color(glowColor.opacity(min(0.72, 0.48 * glowIntensity))),
                    lineWidth: 1.15
                )
            }

            // Pass 3: Razor-sharp native Retina vector LED bead cores
            context.fill(dotsPath, with: .color(activeColor))
        }
        .frame(width: totalW, height: totalH)
        .fixedSize()
        .accessibilityLabel(text)
    }
}

// MARK: - Clear/Tinted-Safe Color-Synchronized Widget Text

public struct KIWIWidgetTintedText: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var text: String
    public var fontSize: CGFloat
    public var weight: Font.Weight
    public var design: Font.Design
    public var color: Color
    public var glowColor: Color?
    public var glowRadius: CGFloat
    public var monospacedDigits: Bool
    public var minimumScaleFactor: CGFloat
    public var preserveColorInClearMode: Bool
    public var maxWidth: CGFloat?

    public init(
        _ text: String,
        size: CGFloat,
        weight: Font.Weight = .semibold,
        design: Font.Design = .rounded,
        color: Color,
        glowColor: Color? = nil,
        glowRadius: CGFloat = 0,
        monospacedDigits: Bool = false,
        minimumScaleFactor: CGFloat = 0.75,
        preserveColorInClearMode: Bool = false,
        maxWidth: CGFloat? = nil
    ) {
        self.text = text
        self.fontSize = size
        self.weight = weight
        self.design = design
        self.color = color
        self.glowColor = glowColor
        self.glowRadius = glowRadius
        self.monospacedDigits = monospacedDigits
        self.minimumScaleFactor = minimumScaleFactor
        self.preserveColorInClearMode = preserveColorInClearMode
        self.maxWidth = maxWidth
    }

    #if canImport(UIKit)
    private var uiWeight: UIFont.Weight {
        switch weight {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        default: return .regular
        }
    }

    private var uiDesign: UIFontDescriptor.SystemDesign {
        switch design {
        case .monospaced: return .monospaced
        case .rounded: return .rounded
        case .serif: return .serif
        default: return .default
        }
    }
    #endif

    public var body: some View {
        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor && preserveColorInClearMode {
            let rendered = KIWIWidgetBitmapRenderer.renderStyledLabel(
                text,
                fontSize: fontSize,
                weight: uiWeight,
                design: uiDesign,
                monospacedDigits: monospacedDigits,
                color: color,
                glowColor: glowColor,
                glowRadius: glowRadius
            )
            let coreW = rendered.coreSize.width
            let coreH = rendered.coreSize.height
            if let maxW = maxWidth {
                if coreW <= maxW {
                    Image(uiImage: rendered.image)
                        .widgetAccentedRenderingMode(.fullColor)
                        .frame(width: coreW, height: coreH, alignment: .center)
                        .accessibilityLabel(text)
                } else {
                    let fitScale = min(1.0, maxW / max(1.0, coreW))
                    Image(uiImage: rendered.image)
                        .resizable()
                        .interpolation(.high)
                        .widgetAccentedRenderingMode(.fullColor)
                        .aspectRatio(contentMode: .fit)
                        .frame(
                            width: min(maxW, coreW * fitScale),
                            height: max(8, coreH * fitScale),
                            alignment: .center
                        )
                        .accessibilityLabel(text)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    Image(uiImage: rendered.image)
                        .widgetAccentedRenderingMode(.fullColor)
                        .frame(width: coreW, height: coreH, alignment: .center)

                    Image(uiImage: rendered.image)
                        .resizable()
                        .interpolation(.high)
                        .widgetAccentedRenderingMode(.fullColor)
                        .aspectRatio(contentMode: .fit)
                        .frame(
                            minHeight: max(8, coreH * minimumScaleFactor),
                            maxHeight: coreH,
                            alignment: .leading
                        )
                }
                .accessibilityLabel(text)
            }
        } else {
            nativeText
        }
        #else
        nativeText
        #endif
    }

    @ViewBuilder
    private var nativeText: some View {
        let base = Text(text)
            .font(.system(size: fontSize, weight: weight, design: design))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(minimumScaleFactor)
            .truncationMode(.tail)
            .shadow(color: glowColor ?? .clear, radius: glowRadius)

        if monospacedDigits {
            base.monospacedDigit()
        } else {
            base
        }
    }
}

// MARK: - Universal Dot-Matrix App Name View (Crisp 5×7 ASCII & 13-Row CJK LED Matrix · Clear/Tinted Safe!)

public struct KIWIDotMatrixAppNameView: View {
    public var text: String
    public var targetHeight: CGFloat
    public var maxWidth: CGFloat
    public var color: Color
    public var glowColor: Color
    public var glowIntensity: Double

    public init(
        _ text: String,
        targetHeight: CGFloat = 15,
        maxWidth: CGFloat = 120,
        color: Color = .white,
        glowColor: Color? = nil,
        glowIntensity: Double = 0.72
    ) {
        self.text = text
        self.targetHeight = max(10, targetHeight)
        self.maxWidth = max(20, maxWidth)
        self.color = color
        self.glowColor = glowColor ?? color
        self.glowIntensity = glowIntensity
    }

    public var body: some View {
        let rendered = KIWIWidgetBitmapRenderer.renderDotMatrixAppName(
            text,
            targetHeight: targetHeight,
            maxWidth: maxWidth,
            color: color,
            glowColor: glowColor,
            glowIntensity: glowIntensity
        )
        #if KIWI_WIDGET_EXTENSION
        Image(uiImage: rendered.image)
            .widgetAccentedRenderingMode(.fullColor)
            .frame(width: rendered.size.width, height: rendered.size.height)
            .padding(-rendered.pad)
            .accessibilityLabel(text)
        #else
        Image(uiImage: rendered.image)
            .frame(width: rendered.size.width, height: rendered.size.height)
            .padding(-rendered.pad)
            .accessibilityLabel(text)
        #endif
    }
}
#endif

// MARK: - Unified Phosphor Glow Dot-Matrix Text

public struct DotMatrixText: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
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
        self.glowIntensity = min(max(glowIntensity, 0.0), 1.45)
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

    private func drawCanvasGlyphs(
        in context: inout GraphicsContext,
        chars: [Character],
        bleedPad: CGFloat,
        pitch: CGFloat,
        charGap: CGFloat,
        bloomTint: Color
    ) {
        var cursorX: CGFloat = bleedPad
        let originY: CGFloat = bleedPad
        var inactivePath = Path()
        var mainLitPath = Path()
        var punctLitPath = Path()

        for char in chars {
            let rows = DotMatrixGlyphs.bitmap(for: char)
            let cols = columns(for: char)
            let offset = colOffset(for: char)
            let isPunct = (char == ":" || char == "." || char == "%" || char == "°") && accentPunctuationColor != nil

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
                    if isLit {
                        if isPunct {
                            punctLitPath.addEllipse(in: rect)
                        } else {
                            mainLitPath.addEllipse(in: rect)
                        }
                    } else if inactiveOpacity > 0.005 {
                        inactivePath.addEllipse(in: rect)
                    }
                }
            }
            cursorX += CGFloat(cols) * dotSize + CGFloat(max(0, cols - 1)) * dotSpacing + charGap
        }

        if !inactivePath.isEmpty {
            context.fill(inactivePath, with: .color(.white.opacity(inactiveOpacity)))
        }
        DotMatrixPixel.drawPhosphorPath(
            in: &context,
            litPath: mainLitPath,
            activeColor: activeColor,
            glowColor: bloomTint,
            glowIntensity: glow ? glowIntensity : 0,
            dotSize: dotSize
        )
        if let punctColor = accentPunctuationColor {
            DotMatrixPixel.drawPhosphorPath(
                in: &context,
                litPath: punctLitPath,
                activeColor: punctColor,
                glowColor: punctColor,
                glowIntensity: glow ? glowIntensity : 0,
                dotSize: dotSize
            )
        }
    }

    public var body: some View {
        let bloomTint = glowColor ?? accentPunctuationColor ?? activeColor
        let bleedPad: CGFloat = glow ? max(6.0, dotSize * 1.9) : 0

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

            #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
            if widgetRenderingMode != .fullColor {
                let rendered = KIWIWidgetBitmapRenderer.renderDotMatrixText(
                    text,
                    dotSize: dotSize,
                    dotSpacing: dotSpacing,
                    activeColor: activeColor,
                    accentPunctuationColor: accentPunctuationColor,
                    glowColor: bloomTint,
                    glowIntensity: glowIntensity,
                    inactiveOpacity: inactiveOpacity,
                    glow: glow
                )
                Image(uiImage: rendered.image)
                    .widgetAccentedRenderingMode(.fullColor)
                    .frame(width: rendered.size.width, height: rendered.size.height)
                    .padding(-rendered.pad)
                    .accessibilityLabel(text)
            } else {
                Canvas { context, _ in
                    drawCanvasGlyphs(
                        in: &context,
                        chars: chars,
                        bleedPad: bleedPad,
                        pitch: pitch,
                        charGap: charGap,
                        bloomTint: bloomTint
                    )
                }
                .frame(width: max(1, coreWidth + bleedPad * 2), height: coreHeight + bleedPad * 2)
                .padding(-bleedPad)
                .accessibilityLabel(text)
            }
            #else
            Canvas { context, _ in
                drawCanvasGlyphs(
                    in: &context,
                    chars: chars,
                    bleedPad: bleedPad,
                    pitch: pitch,
                    charGap: charGap,
                    bloomTint: bloomTint
                )
            }
            .frame(width: max(1, coreWidth + bleedPad * 2), height: coreHeight + bleedPad * 2)
            .padding(-bleedPad)
            .accessibilityLabel(text)
            #endif
        } else {
            #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
            if widgetRenderingMode != .fullColor {
                let rendered = KIWIWidgetBitmapRenderer.renderPlainText(
                    text,
                    fontSize: dotSize * 7.0,
                    color: activeColor,
                    glowColor: bloomTint,
                    glowIntensity: glowIntensity,
                    glow: glow
                )
                let pad: CGFloat = glow ? 6 : 2
                Image(uiImage: rendered.image)
                    .resizable()
                    .interpolation(.high)
                    .widgetAccentedRenderingMode(.fullColor)
                    .frame(width: rendered.size.width, height: rendered.size.height)
                    .padding(-pad)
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
            #else
            Text(text)
                .font(.system(size: dotSize * 7.0, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .tracking(-0.4)
                .foregroundStyle(activeColor)
                .shadow(
                    color: glow ? bloomTint.opacity(0.30 * glowIntensity) : .clear,
                    radius: glow ? 6 : 0
                )
            #endif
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
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var condition: KIWIWeatherCondition
    public var accentColor: Color
    public var primaryColor: Color
    public var dotSize: CGFloat
    public var dotSpacing: CGFloat
    public var glowIntensity: Double

    public init(
        condition: KIWIWeatherCondition,
        accentColor: Color,
        primaryColor: Color = .white,
        dotSize: CGFloat = KIWIDesignTokens.stdDotSize,
        dotSpacing: CGFloat = KIWIDesignTokens.stdDotGap,
        glowIntensity: Double = 0.85
    ) {
        self.condition = condition
        self.accentColor = accentColor
        self.primaryColor = primaryColor
        self.dotSize = dotSize
        self.dotSpacing = dotSpacing
        self.glowIntensity = glowIntensity
    }

    /// Legacy convenience initializer mapping overall size to unified 7-row dotSize/dotSpacing
    public init(condition: KIWIWeatherCondition, accentColor: Color, primaryColor: Color = .white, size: CGFloat) {
        self.condition = condition
        self.accentColor = accentColor
        self.primaryColor = primaryColor
        self.glowIntensity = 0.85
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

    private func drawWeatherCanvas(
        in context: inout GraphicsContext,
        matrix: [[Int]],
        bleedPad: CGFloat,
        pitch: CGFloat
    ) {
        var dimPath = Path()
        var primaryPath = Path()
        var accentPath = Path()

        for r in 0..<7 {
            for c in 0..<9 {
                let cell = matrix[r][c]
                let rect = CGRect(
                    x: bleedPad + CGFloat(c) * pitch,
                    y: bleedPad + CGFloat(r) * pitch,
                    width: dotSize,
                    height: dotSize
                )
                if cell == 2 {
                    accentPath.addEllipse(in: rect)
                } else if cell == 1 {
                    primaryPath.addEllipse(in: rect)
                } else {
                    dimPath.addEllipse(in: rect)
                }
            }
        }
        if !dimPath.isEmpty {
            context.fill(dimPath, with: .color(.white.opacity(0.08)))
        }
        DotMatrixPixel.drawPhosphorPath(
            in: &context,
            litPath: primaryPath,
            activeColor: primaryColor,
            glowColor: accentColor,
            glowIntensity: glowIntensity,
            dotSize: dotSize
        )
        DotMatrixPixel.drawPhosphorPath(
            in: &context,
            litPath: accentPath,
            activeColor: accentColor,
            glowColor: accentColor,
            glowIntensity: glowIntensity,
            dotSize: dotSize
        )
    }

    public var body: some View {
        let matrix = colorGrid
        let rows = 7
        let cols = 9
        let pitch = dotSize + dotSpacing
        let totalW = CGFloat(cols) * dotSize + CGFloat(cols - 1) * dotSpacing
        let totalH = CGFloat(rows) * dotSize + CGFloat(rows - 1) * dotSpacing
        let bleedPad: CGFloat = max(6.0, dotSize * 1.9)

        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor {
            let rendered = KIWIWidgetBitmapRenderer.renderWeatherGlyph(
                matrix: matrix,
                dotSize: dotSize,
                dotSpacing: dotSpacing,
                primaryColor: primaryColor,
                accentColor: accentColor,
                glowIntensity: glowIntensity
            )
            Image(uiImage: rendered.image)
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: rendered.size.width, height: rendered.size.height)
                .padding(-rendered.pad)
        } else {
            Canvas { context, _ in
                drawWeatherCanvas(in: &context, matrix: matrix, bleedPad: bleedPad, pitch: pitch)
            }
            .frame(width: totalW + bleedPad * 2, height: totalH + bleedPad * 2)
            .padding(-bleedPad)
        }
        #else
        Canvas { context, _ in
            drawWeatherCanvas(in: &context, matrix: matrix, bleedPad: bleedPad, pitch: pitch)
        }
        .frame(width: totalW + bleedPad * 2, height: totalH + bleedPad * 2)
        .padding(-bleedPad)
        #endif
    }
}
