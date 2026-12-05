import SwiftUI
import AppIntents
#if canImport(UIKit)
import UIKit
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - 1. Reusable 7-Row Dot-Matrix Column Spectrum / Sparkline View (Single Shadow Layer · Clear/Tinted Safe)

public struct DotMatrixColumnSpectrumView: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var heights: [Int]
    public var dotSize: CGFloat
    public var dotSpacing: CGFloat
    public var activeColor: Color
    public var accentColor: Color
    public var glowIntensity: Double
    public var inactiveOpacity: Double

    public init(
        heights: [Int],
        dotSize: CGFloat = KIWIDesignTokens.stdDotSize,
        dotSpacing: CGFloat = KIWIDesignTokens.stdDotGap,
        activeColor: Color = .white,
        accentColor: Color = .cyan,
        glowIntensity: Double = 0.72,
        inactiveOpacity: Double = 0.14
    ) {
        self.heights = heights
        self.dotSize = dotSize
        self.dotSpacing = dotSpacing
        self.activeColor = activeColor
        self.accentColor = accentColor
        self.glowIntensity = min(max(glowIntensity, 0.0), 1.45)
        self.inactiveOpacity = inactiveOpacity
    }

    public var body: some View {
        let rows = KIWIDesignTokens.matrixRows
        let exactHeight = CGFloat(rows) * dotSize + CGFloat(rows - 1) * dotSpacing
        let pitch = dotSize + dotSpacing
        let bleedPad: CGFloat = glowIntensity > 0.02 ? max(6.0, dotSize * 1.9) : 0
        let safeHeights = heights.isEmpty ? [3, 5, 4, 6, 3, 5] : heights

        GeometryReader { geo in
            let availW = max(dotSize * 4, geo.size.width)
            let cols = max(4, Int((availW + dotSpacing) / pitch))

            #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
            if widgetRenderingMode != .fullColor {
                let rendered = KIWIWidgetBitmapRenderer.renderColumnSpectrumMatrix(
                    heights: safeHeights,
                    availWidth: availW,
                    dotSize: dotSize,
                    dotSpacing: dotSpacing,
                    activeColor: activeColor,
                    accentColor: accentColor,
                    glowIntensity: glowIntensity,
                    inactiveOpacity: inactiveOpacity
                )
                Image(uiImage: rendered.image)
                    .widgetAccentedRenderingMode(.fullColor)
                    .frame(width: rendered.size.width, height: rendered.size.height)
                    .padding(-rendered.pad)
            } else {
                spectrumCanvas(
                    availW: availW,
                    exactHeight: exactHeight,
                    cols: cols,
                    rows: rows,
                    pitch: pitch,
                    bleedPad: bleedPad,
                    safeHeights: safeHeights
                )
            }
            #else
            spectrumCanvas(
                availW: availW,
                exactHeight: exactHeight,
                cols: cols,
                rows: rows,
                pitch: pitch,
                bleedPad: bleedPad,
                safeHeights: safeHeights
            )
            #endif
        }
        .frame(height: exactHeight)
    }

    private func spectrumCanvas(
        availW: CGFloat,
        exactHeight: CGFloat,
        cols: Int,
        rows: Int,
        pitch: CGFloat,
        bleedPad: CGFloat,
        safeHeights: [Int]
    ) -> some View {
        Canvas { context, _ in
            var dimPath = Path()
            var allLitPath = Path()
            var peakPath = Path()

            for c in 0..<cols {
                let litCount = min(rows, max(0, safeHeights[c % safeHeights.count]))
                for r in 0..<rows {
                    let fromBottom = (rows - 1) - r
                    let rect = CGRect(
                        x: bleedPad + CGFloat(c) * pitch,
                        y: bleedPad + CGFloat(r) * pitch,
                        width: dotSize,
                        height: dotSize
                    )
                    if fromBottom < litCount {
                        allLitPath.addEllipse(in: rect)
                        if fromBottom == litCount - 1 {
                            peakPath.addEllipse(in: rect)
                        }
                    } else if inactiveOpacity > 0.005 {
                        dimPath.addEllipse(in: rect)
                    }
                }
            }

            if !dimPath.isEmpty {
                context.fill(dimPath, with: .color(.white.opacity(inactiveOpacity)))
            }
            // Strictly 1 offscreen shadow layer per Canvas (AGENTS.md performance rule)
            DotMatrixPixel.drawPhosphorPath(
                in: &context,
                litPath: allLitPath,
                activeColor: activeColor.opacity(0.88),
                glowColor: accentColor,
                glowIntensity: glowIntensity,
                dotSize: dotSize
            )
            if !peakPath.isEmpty {
                context.fill(peakPath, with: .color(accentColor))
            }
        }
        .frame(width: availW + bleedPad * 2, height: exactHeight + bleedPad * 2)
        .padding(-bleedPad)
    }
}

// MARK: - 2. Teenage Engineering / Braun Dual-Reel Dot-Matrix Cassette Deck View

public struct DotMatrixCassetteDeckView: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var progress: Double
    public var reelPhaseRadians: Double
    public var isPlaying: Bool
    public var primaryColor: Color
    public var accentColor: Color
    public var glowIntensity: Double

    public init(
        progress: Double,
        reelPhaseRadians: Double,
        isPlaying: Bool,
        primaryColor: Color = .white,
        accentColor: Color = .cyan,
        glowIntensity: Double = 0.72
    ) {
        self.progress = min(max(progress, 0.0), 1.0)
        self.reelPhaseRadians = reelPhaseRadians
        self.isPlaying = isPlaying
        self.primaryColor = primaryColor
        self.accentColor = accentColor
        self.glowIntensity = glowIntensity
    }

    public var body: some View {
        GeometryReader { geo in
            let w = max(68, geo.size.width)
            let h = max(34, geo.size.height)

            #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
            if widgetRenderingMode != .fullColor {
                let rendered = KIWIWidgetBitmapRenderer.renderDualReelCassette(
                    width: w,
                    height: h,
                    progress: progress,
                    reelPhaseRadians: reelPhaseRadians,
                    isPlaying: isPlaying,
                    primaryColor: primaryColor,
                    accentColor: accentColor,
                    glowIntensity: glowIntensity
                )
                Image(uiImage: rendered.image)
                    .widgetAccentedRenderingMode(.fullColor)
                    .frame(width: rendered.size.width, height: rendered.size.height)
                    .padding(-rendered.pad)
            } else {
                cassetteCanvas(width: w, height: h)
            }
            #else
            cassetteCanvas(width: w, height: h)
            #endif
        }
    }

    private func cassetteCanvas(width: CGFloat, height: CGFloat) -> some View {
        let bleedPad: CGFloat = 6
        return Canvas { context, _ in
            let windowRect = CGRect(x: bleedPad, y: bleedPad, width: width, height: height)
            let cornerR = min(14, height * 0.36)
            let windowShape = RoundedRectangle(cornerRadius: cornerR, style: .continuous).path(in: windowRect)

            context.fill(windowShape, with: .color(.white.opacity(0.045)))
            context.stroke(windowShape, with: .color(.white.opacity(0.18)), lineWidth: 0.9)

            let reelRadius = min(height * 0.39, width * 0.19)
            let hubRadius = max(4.0, reelRadius * 0.44)
            let leftCenter = CGPoint(x: bleedPad + reelRadius + 7, y: bleedPad + height * 0.5)
            let rightCenter = CGPoint(x: bleedPad + width - reelRadius - 7, y: bleedPad + height * 0.5)

            let leftPackR = hubRadius + (reelRadius - hubRadius) * CGFloat(0.95 - 0.55 * progress)
            let rightPackR = hubRadius + (reelRadius - hubRadius) * CGFloat(0.40 + 0.55 * progress)

            var allPhosphorDots = Path()
            var dimBridgeDots = Path()
            var spokePath = Path()

            for (center, packR) in [(leftCenter, leftPackR), (rightCenter, rightPackR)] {
                let midR = (packR + hubRadius) * 0.5
                let packCircle = Circle().path(in: CGRect(
                    x: center.x - midR,
                    y: center.y - midR,
                    width: midR * 2,
                    height: midR * 2
                ))
                context.stroke(
                    packCircle,
                    with: .color(primaryColor.opacity(0.20)),
                    lineWidth: max(1.5, packR - hubRadius)
                )

                let dotD: CGFloat = 2.1
                for i in 0..<12 {
                    let ang = reelPhaseRadians + Double(i) * (.pi * 2.0 / 12.0)
                    let px = center.x + CGFloat(cos(ang)) * reelRadius - dotD * 0.5
                    let py = center.y + CGFloat(sin(ang)) * reelRadius - dotD * 0.5
                    allPhosphorDots.addEllipse(in: CGRect(x: px, y: py, width: dotD, height: dotD))
                }

                let hubCircle = Circle().path(in: CGRect(
                    x: center.x - hubRadius,
                    y: center.y - hubRadius,
                    width: hubRadius * 2,
                    height: hubRadius * 2
                ))
                spokePath.addPath(hubCircle)

                for s in 0..<3 {
                    let sAng = reelPhaseRadians + Double(s) * (.pi * 2.0 / 3.0)
                    spokePath.move(to: CGPoint(
                        x: center.x + CGFloat(cos(sAng)) * 2.0,
                        y: center.y + CGFloat(sin(sAng)) * 2.0
                    ))
                    spokePath.addLine(to: CGPoint(
                        x: center.x + CGFloat(cos(sAng)) * hubRadius,
                        y: center.y + CGFloat(sin(sAng)) * hubRadius
                    ))
                }
            }

            context.stroke(spokePath, with: .color(primaryColor.opacity(0.84)), lineWidth: 1.25)

            // Magnetic tape dot bridge between left & right reels
            let bridgeLeft = leftCenter.x + reelRadius + 5
            let bridgeRight = rightCenter.x - reelRadius - 5
            if bridgeRight - bridgeLeft >= 10 {
                let dotD: CGFloat = 2.4
                let step: CGFloat = 4.4
                let cols = max(2, Int((bridgeRight - bridgeLeft) / step))
                let litCols = max(1, Int((Double(cols) * progress).rounded()))
                for c in 0..<cols {
                    let x = bridgeLeft + CGFloat(c) * step
                    for r in [-1, 0, 1] {
                        let y = bleedPad + height * 0.5 + CGFloat(r) * 4.3 - dotD * 0.5
                        let rect = CGRect(x: x, y: y, width: dotD, height: dotD)
                        if c < litCols {
                            allPhosphorDots.addEllipse(in: rect)
                        } else {
                            dimBridgeDots.addEllipse(in: rect)
                        }
                    }
                }
            }

            if !dimBridgeDots.isEmpty {
                context.fill(dimBridgeDots, with: .color(.white.opacity(0.13)))
            }

            // Single consolidated phosphor pass for both reels + tape bridge!
            DotMatrixPixel.drawPhosphorPath(
                in: &context,
                litPath: allPhosphorDots,
                activeColor: isPlaying ? accentColor : primaryColor,
                glowColor: accentColor,
                glowIntensity: isPlaying ? glowIntensity : glowIntensity * 0.35,
                dotSize: 2.3
            )
        }
        .frame(width: width + bleedPad * 2, height: height + bleedPad * 2)
        .padding(-bleedPad)
    }
}

// MARK: - 3. KIWINowPlayingMatrixWidget Shared Content View (Small / Medium / Large · Interactive AppIntents)

public struct NowPlayingMatrixContentView: View {
    public var nowPlaying: NowPlayingSnapshot
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var deckStyleOverride: NowPlayingDeckStyle?
    public var liveReelRadiansOverride: Double?

    public init(
        nowPlaying: NowPlayingSnapshot,
        theme: KIWIThemeConfiguration,
        size: KIWICardSize = .medium,
        deckStyleOverride: NowPlayingDeckStyle? = nil,
        liveReelRadiansOverride: Double? = nil
    ) {
        self.nowPlaying = nowPlaying
        self.theme = theme
        self.size = size
        self.deckStyleOverride = deckStyleOverride
        self.liveReelRadiansOverride = liveReelRadiansOverride
    }

    private var effectiveDeckStyle: NowPlayingDeckStyle {
        deckStyleOverride ?? nowPlaying.deckStyle
    }

    private var spectrumHeights: [Int] {
        let base = nowPlaying.selectedSoundscape.spectrumProfile
        guard nowPlaying.effectiveIsPlaying else {
            return Array(repeating: 1, count: 12)
        }
        let shift = abs(nowPlaying.reelPhaseStep) % base.count
        return Array(base[shift...] + base[..<shift])
    }

    public var body: some View {
        let primaryCol = theme.resolvedDotColor
        let accentCol = theme.resolvedAccentColor
        let glowStrength = theme.resolvedGlowMultiplier
        let primaryTextCol = theme.resolvedWidgetPrimaryText
        let secondaryTextCol = theme.resolvedWidgetSecondaryText
        let mutedTextCol = theme.resolvedWidgetMutedText
        let isPlaying = nowPlaying.effectiveIsPlaying
        let reelAngle = liveReelRadiansOverride ?? (Double(nowPlaying.reelPhaseStep) * (.pi / 4.0))

        switch size {
        case .small:
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 5) {
                    KIWIWidgetStatusIndicator(
                        isCapsule: theme.style == .materialYou,
                        width: theme.style == .materialYou ? 9 : 6,
                        height: theme.style == .materialYou ? 4.5 : 6,
                        color: isPlaying ? accentCol : accentCol.opacity(0.42),
                        glowColor: isPlaying ? accentCol.opacity(0.75) : nil,
                        glowRadius: 3
                    )

                    KIWIWidgetTintedText(
                        nowPlaying.effectiveShowsSoundscape ? "TAPE" : "PLAY",
                        size: 11,
                        weight: .bold,
                        design: .monospaced,
                        color: primaryTextCol,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )

                    Spacer(minLength: 2)

                    Button(intent: SwitchNowPlayingSourceIntent()) {
                        KIWIWidgetActionCapsule(
                            title: nowPlaying.effectiveShowsSoundscape ? "声景" : "音乐",
                            systemImage: nil,
                            fontSize: 9.5,
                            iconSize: 0,
                            horizontalPadding: 6,
                            verticalPadding: 2.5,
                            fillColor: accentCol.opacity(0.18),
                            foregroundColor: accentCol
                        )
                    }
                    .buttonStyle(.plain)
                }

                if effectiveDeckStyle == .dualReelCassette {
                    DotMatrixCassetteDeckView(
                        progress: nowPlaying.progressFraction,
                        reelPhaseRadians: reelAngle,
                        isPlaying: isPlaying,
                        primaryColor: primaryCol,
                        accentColor: accentCol,
                        glowIntensity: glowStrength
                    )
                    .frame(height: 40)
                } else {
                    DotMatrixColumnSpectrumView(
                        heights: spectrumHeights,
                        dotSize: KIWIDesignTokens.smallDotSize,
                        dotSpacing: KIWIDesignTokens.smallDotGap,
                        activeColor: primaryCol,
                        accentColor: accentCol,
                        glowIntensity: glowStrength,
                        inactiveOpacity: theme.style == .dotMatrixPure ? 0.18 : 0.12
                    )
                    .frame(height: 36)
                }

                KIWIWidgetTintedText(
                    nowPlaying.displayTitle,
                    size: 11.5,
                    weight: .semibold,
                    design: .rounded,
                    color: primaryTextCol,
                    minimumScaleFactor: 0.78,
                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                )

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    Button(intent: NowPlayingTogglePlayIntent()) {
                        KIWIWidgetActionCapsule(
                            title: isPlaying ? "暂停" : "播放",
                            systemImage: isPlaying ? "pause.fill" : "play.fill",
                            fontSize: 10,
                            iconSize: 9.5,
                            horizontalPadding: 9,
                            verticalPadding: 4.5,
                            fillColor: accentCol,
                            foregroundColor: Color.black.opacity(0.92),
                            expandFullWidth: true
                        )
                    }
                    .buttonStyle(.plain)

                    Button(intent: NowPlayingNextIntent()) {
                        KIWIWidgetActionCapsule(
                            title: "",
                            systemImage: "forward.end.fill",
                            fontSize: 10,
                            iconSize: 9.5,
                            horizontalPadding: 7.5,
                            verticalPadding: 4.5,
                            fillColor: accentCol.opacity(0.20),
                            foregroundColor: accentCol
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

        default:
            // Medium / Large / ExtraLarge: Teenage Engineering TP-7 / Braun T3 Precision Horizontal Deck
            VStack(alignment: .leading, spacing: size == .large ? 12 : 9) {
                HStack(alignment: .center, spacing: 7) {
                    KIWIWidgetStatusIndicator(
                        isCapsule: theme.style == .materialYou,
                        width: theme.style == .materialYou ? 10 : 6,
                        height: theme.style == .materialYou ? 5 : 6,
                        color: isPlaying ? accentCol : accentCol.opacity(0.38),
                        glowColor: isPlaying ? accentCol.opacity(0.75) : nil,
                        glowRadius: 3.5
                    )

                    KIWIWidgetTintedText(
                        nowPlaying.effectiveShowsSoundscape ? "BRAUN FOCUS DECK" : "DOT CASSETTE PLAYER",
                        size: 12,
                        weight: .bold,
                        design: .monospaced,
                        color: primaryTextCol.opacity(0.92),
                        minimumScaleFactor: 0.75,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )

                    Spacer(minLength: 4)

                    KIWIWidgetTintedText(
                        nowPlaying.formattedTimeBadge,
                        size: 11.5,
                        weight: .semibold,
                        design: .monospaced,
                        color: mutedTextCol,
                        monospacedDigits: true,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )

                    Button(intent: SwitchNowPlayingSourceIntent()) {
                        KIWIWidgetActionCapsule(
                            title: nowPlaying.effectiveShowsSoundscape ? "声景模式" : "系统音乐",
                            systemImage: nowPlaying.effectiveShowsSoundscape ? "waveform" : "music.note",
                            fontSize: 10,
                            iconSize: 9,
                            horizontalPadding: 7.5,
                            verticalPadding: 3.5,
                            fillColor: accentCol.opacity(0.18),
                            foregroundColor: accentCol
                        )
                    }
                    .buttonStyle(.plain)
                }

                // 50% Centerline-Aligned Main Deck: Left Track Metadata & Tactile Keys | Right Dual-Reel Cassette or 7-Row Spectrum
                GeometryReader { geo in
                    let halfW = max(90, (geo.size.width - 14) * 0.5)
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 5) {
                            KIWIWidgetTintedText(
                                nowPlaying.displayTitle,
                                size: size == .large ? 15 : 13.5,
                                weight: .bold,
                                design: .rounded,
                                color: primaryTextCol,
                                minimumScaleFactor: 0.76,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )

                            KIWIWidgetTintedText(
                                nowPlaying.displaySubtitle,
                                size: 11,
                                weight: .medium,
                                design: .monospaced,
                                color: secondaryTextCol,
                                minimumScaleFactor: 0.75,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )

                            Spacer(minLength: 2)

                            // Mechanical Transport Key Row (`[ |◀ ]  [ ▶ PLAY ]  [ ▶| ]`)
                            HStack(spacing: 6) {
                                Button(intent: NowPlayingPreviousIntent()) {
                                    KIWIWidgetActionCapsule(
                                        title: "",
                                        systemImage: "backward.end.fill",
                                        fontSize: 10,
                                        iconSize: 9.5,
                                        horizontalPadding: 8,
                                        verticalPadding: 5,
                                        fillColor: accentCol.opacity(0.18),
                                        foregroundColor: accentCol
                                    )
                                }
                                .buttonStyle(.plain)

                                Button(intent: NowPlayingTogglePlayIntent()) {
                                    KIWIWidgetActionCapsule(
                                        title: isPlaying ? "PAUSE" : "PLAY",
                                        systemImage: isPlaying ? "pause.fill" : "play.fill",
                                        fontSize: 10,
                                        iconSize: 9.5,
                                        horizontalPadding: 10,
                                        verticalPadding: 5,
                                        fillColor: accentCol,
                                        foregroundColor: Color.black.opacity(0.92)
                                    )
                                }
                                .buttonStyle(.plain)

                                Button(intent: NowPlayingNextIntent()) {
                                    KIWIWidgetActionCapsule(
                                        title: "",
                                        systemImage: "forward.end.fill",
                                        fontSize: 10,
                                        iconSize: 9.5,
                                        horizontalPadding: 8,
                                        verticalPadding: 5,
                                        fillColor: accentCol.opacity(0.18),
                                        foregroundColor: accentCol
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(width: halfW, alignment: .leading)

                        // Right 50% Visual Deck
                        if effectiveDeckStyle == .dualReelCassette {
                            DotMatrixCassetteDeckView(
                                progress: nowPlaying.progressFraction,
                                reelPhaseRadians: reelAngle,
                                isPlaying: isPlaying,
                                primaryColor: primaryCol,
                                accentColor: accentCol,
                                glowIntensity: glowStrength
                            )
                            .frame(width: halfW, height: size == .large ? 68 : 54)
                        } else {
                            DotMatrixColumnSpectrumView(
                                heights: spectrumHeights,
                                dotSize: KIWIDesignTokens.stdDotSize,
                                dotSpacing: KIWIDesignTokens.stdDotGap,
                                activeColor: primaryCol,
                                accentColor: accentCol,
                                glowIntensity: glowStrength,
                                inactiveOpacity: theme.style == .dotMatrixPure ? 0.20 : 0.14
                            )
                            .frame(width: halfW, alignment: .leading)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
                .frame(height: size == .large ? 76 : 64)

                if size == .large {
                    // Large card bonus: 7-Row Full-Width Equalizer Bar + Preset Quick Strip
                    Rectangle()
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 0.75)

                    DotMatrixColumnSpectrumView(
                        heights: spectrumHeights,
                        dotSize: KIWIDesignTokens.stdDotSize,
                        dotSpacing: KIWIDesignTokens.stdDotGap,
                        activeColor: primaryCol,
                        accentColor: accentCol,
                        glowIntensity: glowStrength,
                        inactiveOpacity: theme.style == .dotMatrixPure ? 0.20 : 0.14
                    )

                    HStack {
                        KIWIWidgetTintedText(
                            nowPlaying.selectedSoundscape.tapeCode,
                            size: 10.5,
                            weight: .semibold,
                            design: .monospaced,
                            color: secondaryTextCol,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                        Spacer()
                        KIWIWidgetTintedText(
                            nowPlaying.syncSoundscapeWithWorkTimer ? "⏱ 联动工作计时器" : "独立声景磁带",
                            size: 10.5,
                            weight: .medium,
                            design: .rounded,
                            color: mutedTextCol,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    }
                }
            }
        }
    }
}

// MARK: - 4. KIWIAIPricingMatrixWidget Shared Content View (Official Tiers · Live API $/1M · My Monthly Burn)

public struct AIPricingMatrixContentView: View {
    public var pricing: AIPricingMarketSnapshot
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var modeOverride: AIPricingDisplayMode?

    public init(
        pricing: AIPricingMarketSnapshot,
        theme: KIWIThemeConfiguration,
        size: KIWICardSize = .medium,
        modeOverride: AIPricingDisplayMode? = nil
    ) {
        self.pricing = pricing
        self.theme = theme
        self.size = size
        self.modeOverride = modeOverride
    }

    private var effectiveMode: AIPricingDisplayMode {
        modeOverride ?? pricing.displayMode
    }

    private var headlineReadout: String {
        switch effectiveMode {
        case .mySubscriptions:
            return pricing.formattedMonthlyBurnHeadline
        case .officialTiers:
            // Show Pro ($20) or Max ($200) converted by live FX when CNY preferred & available
            if pricing.preferCNYDisplay, let fx = pricing.usdToCnyRate, fx > 1.0 {
                return AIQuotaAccount.formatMonetaryValue(20.0 * fx, symbol: "¥", compactCap: true)
            }
            return "$20"
        case .tokenMarket:
            if let first = pricing.marketQuotes.first {
                if pricing.preferCNYDisplay, let fx = pricing.usdToCnyRate, fx > 1.0 {
                    return String(format: "¥%.1f", first.inputPerMillionUSD * fx)
                }
                return "$\(AITokenMarketQuote.compactRate(first.inputPerMillionUSD))"
            }
            return "$--"
        }
    }

    private var subtitleCaption: String {
        switch effectiveMode {
        case .mySubscriptions:
            let count = pricing.subscribedItems.count
            return count > 0 ? "\(count) 项已订 · \(pricing.formattedDailyAmortizedText)" : "点击勾选已订阅 AI 套餐"
        case .officialTiers:
            if let fx = pricing.usdToCnyRate, fx > 1.0 {
                return String(format: "PRO 基准 · 实时汇率 %.2f", fx)
            }
            return "PRO $20 / MAX $200 官方月费"
        case .tokenMarket:
            if let first = pricing.marketQuotes.first {
                return "\(first.shortName) · 每百万输入"
            }
            return "点按右上角刷新实时 $/1M 行情"
        }
    }

    private var comparisonHeights: [Int] {
        switch effectiveMode {
        case .mySubscriptions:
            let subs = pricing.subscribedItems
            guard !subs.isEmpty else { return [1, 1, 1, 1, 1, 1] }
            let maxUSD = max(20.0, subs.map { $0.priceInUSD(usdToCny: pricing.usdToCnyRate) }.max() ?? 200.0)
            return subs.map { item in
                let ratio = item.priceInUSD(usdToCny: pricing.usdToCnyRate) / maxUSD
                return max(1, min(7, Int((ratio * 7.0).rounded())))
            }
        case .officialTiers:
            // Visualizes $20 Pro vs $100 Max 5x vs $200 Max 20x/Pro vs $250 Ultra tiers
            return [2, 2, 4, 6, 2, 6, 2, 7]
        case .tokenMarket:
            guard !pricing.marketQuotes.isEmpty else { return [2, 3, 2, 4, 2, 3] }
            let maxOut = max(1.0, pricing.marketQuotes.map(\.outputPerMillionUSD).max() ?? 15.0)
            return pricing.marketQuotes.flatMap { q -> [Int] in
                let inH = max(1, min(7, Int(((q.inputPerMillionUSD / maxOut) * 7.0).rounded(.up))))
                let outH = max(1, min(7, Int(((q.outputPerMillionUSD / maxOut) * 7.0).rounded(.up))))
                return [inH, outH]
            }
        }
    }

    private var tickerRows: [(code: String, title: String, value: String)] {
        switch effectiveMode {
        case .tokenMarket:
            if pricing.marketQuotes.isEmpty {
                return [
                    ("CLD", "Claude Sonnet", "点刷新拉取"),
                    ("CDX", "OpenAI GPT", "实时 $/1M"),
                    ("DSK", "DeepSeek API", "官方公开行情")
                ]
            }
            return pricing.marketQuotes.prefix(size == .large ? 5 : 3).map { q in
                if pricing.preferCNYDisplay, let fx = pricing.usdToCnyRate, fx > 1.0 {
                    let inCNY = AITokenMarketQuote.compactRate(q.inputPerMillionUSD * fx)
                    let outCNY = AITokenMarketQuote.compactRate(q.outputPerMillionUSD * fx)
                    return (q.providerCode, q.shortName, "¥\(inCNY)/¥\(outCNY)")
                }
                return (q.providerCode, q.shortName, q.formattedPairUSD)
            }

        case .mySubscriptions:
            let subs = pricing.subscribedItems
            if subs.isEmpty {
                return pricing.subscriptionTiers.prefix(3).map { t in
                    (t.platform.shortCode, t.tierName, t.formattedPrice(preferCNY: pricing.preferCNYDisplay, usdToCny: pricing.usdToCnyRate) + "/月")
                }
            }
            return subs.prefix(size == .large ? 5 : 3).map { t in
                (t.platform.shortCode, t.tierName, t.formattedPrice(preferCNY: pricing.preferCNYDisplay, usdToCny: pricing.usdToCnyRate) + "/月")
            }

        case .officialTiers:
            // Pick diverse representative tiers across Claude, Codex, Cursor, Antigravity
            let picks: [AISubscriptionTierItem] = [
                pricing.subscriptionTiers.first(where: { $0.tierName.contains("Claude Max 20x") }),
                pricing.subscriptionTiers.first(where: { $0.tierName.contains("Claude Pro") }),
                pricing.subscriptionTiers.first(where: { $0.tierName.contains("ChatGPT Pro") }),
                pricing.subscriptionTiers.first(where: { $0.tierName.contains("Cursor Pro") }),
                pricing.subscriptionTiers.first(where: { $0.tierName.contains("Google AI Pro") })
            ].compactMap { $0 }
            let source = picks.isEmpty ? pricing.subscriptionTiers : picks
            return source.prefix(size == .large ? 5 : 3).map { t in
                (t.platform.shortCode, t.tierName, t.formattedPrice(preferCNY: pricing.preferCNYDisplay, usdToCny: pricing.usdToCnyRate) + "/m")
            }
        }
    }

    public var body: some View {
        let dotCol = theme.resolvedDotColor
        let accentCol = theme.resolvedAccentColor
        let glowStrength = theme.resolvedGlowMultiplier
        let primaryTextCol = theme.resolvedWidgetPrimaryText
        let secondaryTextCol = theme.resolvedWidgetSecondaryText
        let mutedTextCol = theme.resolvedWidgetMutedText

        VStack(alignment: .leading, spacing: size == .small ? 7 : (size == .large ? 11 : 8)) {
            // Header Row: Indicator + Mode Title + Currency ($/¥) & Refresh Intents
            HStack(alignment: .center, spacing: 5) {
                KIWIWidgetStatusIndicator(
                    isCapsule: theme.style == .materialYou,
                    width: theme.style == .materialYou ? 9 : 6,
                    height: theme.style == .materialYou ? 4.5 : 6,
                    color: accentCol,
                    glowColor: accentCol.opacity(0.75),
                    glowRadius: 3
                )

                Button(intent: CycleAIPricingModeIntent()) {
                    KIWIWidgetTintedText(
                        size == .small ? effectiveMode.shortLabel : effectiveMode.displayName,
                        size: size == .small ? 11.5 : 12.5,
                        weight: .bold,
                        design: .rounded,
                        color: primaryTextCol,
                        minimumScaleFactor: 0.75,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                }
                .buttonStyle(.plain)

                Spacer(minLength: 2)

                Button(intent: ToggleAIPricingCurrencyIntent()) {
                    KIWIWidgetActionCapsule(
                        title: pricing.preferCNYDisplay ? "CNY ¥" : "USD $",
                        systemImage: nil,
                        fontSize: 9.5,
                        iconSize: 0,
                        horizontalPadding: 6,
                        verticalPadding: 3,
                        fillColor: accentCol.opacity(0.18),
                        foregroundColor: accentCol
                    )
                }
                .buttonStyle(.plain)

                if size != .small {
                    Button(intent: RefreshAIPricingWidgetIntent()) {
                        KIWIWidgetActionCapsule(
                            title: "",
                            systemImage: "arrow.clockwise",
                            fontSize: 9.5,
                            iconSize: 9.5,
                            horizontalPadding: 5.5,
                            verticalPadding: 3.5,
                            fillColor: accentCol.opacity(0.18),
                            foregroundColor: accentCol
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if size == .small {
                Spacer(minLength: 0)

                DotMatrixText(
                    headlineReadout,
                    dotSize: KIWIDesignTokens.smallDotSize,
                    dotSpacing: KIWIDesignTokens.smallDotGap,
                    activeColor: dotCol,
                    glowColor: theme.resolvedDotGlowColor,
                    glowIntensity: glowStrength,
                    inactiveOpacity: theme.style == .dotMatrixPure ? 0.12 : 0.08,
                    enabled: theme.useDotMatrixDigits
                )
                .fixedSize()

                DotMatrixColumnSpectrumView(
                    heights: comparisonHeights,
                    dotSize: 2.2,
                    dotSpacing: 1.0,
                    activeColor: dotCol,
                    accentColor: accentCol,
                    glowIntensity: glowStrength,
                    inactiveOpacity: theme.style == .dotMatrixPure ? 0.18 : 0.12
                )
                .frame(height: 21)

                KIWIWidgetTintedText(
                    subtitleCaption,
                    size: 10,
                    weight: .medium,
                    design: .monospaced,
                    color: secondaryTextCol,
                    minimumScaleFactor: 0.72,
                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                )
            } else {
                // Medium & Large: 50% Centerline-Locked Left Dot-Matrix Readout | Right 7-Row Market Bars or Ticker
                GeometryReader { geo in
                    let halfW = max(90, (geo.size.width - 14) * 0.5)
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            DotMatrixText(
                                headlineReadout,
                                dotSize: KIWIDesignTokens.compactDotSize,
                                dotSpacing: KIWIDesignTokens.compactDotGap,
                                activeColor: dotCol,
                                glowColor: theme.resolvedDotGlowColor,
                                glowIntensity: glowStrength,
                                inactiveOpacity: theme.style == .dotMatrixPure ? 0.12 : 0.08,
                                enabled: theme.useDotMatrixDigits
                            )
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)

                            KIWIWidgetTintedText(
                                subtitleCaption,
                                size: 10.5,
                                weight: .medium,
                                design: .rounded,
                                color: secondaryTextCol,
                                minimumScaleFactor: 0.75,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )
                        }
                        .frame(width: halfW, alignment: .leading)

                        // Right Half: Crisp 3-row live market ticker in Medium, or 7-row matrix in Large (with full table below!)
                        if size == .medium {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(Array(tickerRows.prefix(3).enumerated()), id: \.offset) { _, row in
                                    HStack(spacing: 4) {
                                        KIWIWidgetTintedText(
                                            row.title,
                                            size: 10.5,
                                            weight: .semibold,
                                            design: .rounded,
                                            color: primaryTextCol.opacity(0.90),
                                            minimumScaleFactor: 0.72,
                                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                        )
                                        Spacer(minLength: 2)
                                        KIWIWidgetTintedText(
                                            row.value,
                                            size: 10.5,
                                            weight: .bold,
                                            design: .monospaced,
                                            color: accentCol,
                                            monospacedDigits: true,
                                            minimumScaleFactor: 0.72,
                                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                        )
                                    }
                                }
                            }
                            .frame(width: halfW, alignment: .leading)
                        } else {
                            DotMatrixColumnSpectrumView(
                                heights: comparisonHeights,
                                dotSize: KIWIDesignTokens.stdDotSize,
                                dotSpacing: KIWIDesignTokens.stdDotGap,
                                activeColor: dotCol,
                                accentColor: accentCol,
                                glowIntensity: glowStrength,
                                inactiveOpacity: theme.style == .dotMatrixPure ? 0.20 : 0.14
                            )
                            .frame(width: halfW, alignment: .leading)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
                .frame(height: 58)

                if size == .large || size == .extraLarge {
                    Rectangle()
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 0.75)

                    VStack(spacing: 7) {
                        ForEach(Array(tickerRows.enumerated()), id: \.offset) { _, row in
                            HStack(spacing: 7) {
                                KIWIWidgetTintedText(
                                    row.code,
                                    size: 10,
                                    weight: .bold,
                                    design: .monospaced,
                                    color: mutedTextCol,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )
                                .frame(width: 28, alignment: .leading)

                                KIWIWidgetTintedText(
                                    row.title,
                                    size: 12,
                                    weight: .semibold,
                                    design: .rounded,
                                    color: primaryTextCol,
                                    minimumScaleFactor: 0.78,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )

                                Spacer(minLength: 4)

                                KIWIWidgetTintedText(
                                    row.value,
                                    size: 12,
                                    weight: .bold,
                                    design: .monospaced,
                                    color: accentCol,
                                    monospacedDigits: true,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )
                            }
                        }
                    }

                    Spacer(minLength: 0)

                    HStack {
                        KIWIWidgetTintedText(
                            effectiveMode == .tokenMarket ? "单位：输入/输出 每百万 Token" : "点击左上角标题切换 3 种行情视图",
                            size: 10,
                            weight: .medium,
                            design: .rounded,
                            color: mutedTextCol,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                        Spacer()
                        if let fx = pricing.usdToCnyRate, fx > 1.0 {
                            KIWIWidgetTintedText(
                                String(format: "USD/CNY %.2f", fx),
                                size: 10,
                                weight: .semibold,
                                design: .monospaced,
                                color: secondaryTextCol,
                                monospacedDigits: true,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )
                        }
                    }
                }
            }
        }
    }
}
