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
    public var platformOverride: ThirdPartyMusicPlatform?
    public var liveReelRadiansOverride: Double?
    public var now: Date

    public init(
        nowPlaying: NowPlayingSnapshot,
        theme: KIWIThemeConfiguration,
        size: KIWICardSize = .medium,
        deckStyleOverride: NowPlayingDeckStyle? = nil,
        platformOverride: ThirdPartyMusicPlatform? = nil,
        liveReelRadiansOverride: Double? = nil,
        now: Date = Date()
    ) {
        self.nowPlaying = nowPlaying
        self.theme = theme
        self.size = size
        self.deckStyleOverride = deckStyleOverride
        self.platformOverride = platformOverride
        self.liveReelRadiansOverride = liveReelRadiansOverride
        self.now = now
    }

    private var effectiveNowPlaying: NowPlayingSnapshot {
        guard let platformOverride else { return nowPlaying }
        var copy = nowPlaying
        copy.preferredPlatform = platformOverride
        return copy
    }

    private var effectiveDeckStyle: NowPlayingDeckStyle {
        deckStyleOverride ?? nowPlaying.deckStyle
    }

    private var spectrumHeights: [Int] {
        let base = nowPlaying.selectedSoundscape.spectrumProfile
        guard effectiveNowPlaying.effectiveIsPlaying else {
            return Array(repeating: 1, count: 12)
        }
        let shift = abs(nowPlaying.reelPhaseStep) % base.count
        return Array(base[shift...] + base[..<shift])
    }

    private func liveProgress(for np: NowPlayingSnapshot) -> Double {
        if np.effectiveShowsSoundscape {
            return np.isSoundscapePlaying ? 0.62 : 0.32
        }
        if np.durationSeconds > 1 {
            return min(max(np.estimatedElapsedSeconds(at: now) / np.durationSeconds, 0.0), 1.0)
        }
        return np.progressFraction
    }

    private func liveTimeString(for np: NowPlayingSnapshot) -> String {
        if np.effectiveShowsSoundscape {
            return np.isSoundscapePlaying ? "LIVE" : "IDLE"
        }
        if np.durationSeconds > 1 {
            let cur = max(0, Int(np.estimatedElapsedSeconds(at: now).rounded()))
            return String(format: "%02d:%02d", cur / 60, cur % 60)
        }
        return np.formattedTimeBadge
    }

    @ViewBuilder
    private func minimalDotProgressBar(progress: Double, accent: Color, track: Color) -> some View {
        GeometryReader { geo in
            let clamped = min(max(progress, 0.0), 1.0)
            let fillW = max(clamped > 0.01 ? 6 : 0, geo.size.width * clamped)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(track)
                    .frame(height: 3.0)
                if fillW > 0 {
                    Capsule()
                        .fill(accent)
                        .frame(width: fillW, height: 3.0)
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: 5)
    }

    @ViewBuilder
    private func cleanTransportRow(
        isPlaying: Bool,
        accentCol: Color,
        compact: Bool,
        large: Bool = false
    ) -> some View {
        let btnH: CGFloat = compact ? 24 : (large ? 34 : 28)
        let sideW: CGFloat = compact ? 30 : (large ? 44 : 34)
        let playW: CGFloat? = compact ? nil : (large ? 62 : 46)
        let iconSz: CGFloat = compact ? 10 : (large ? 13 : 11.5)
        HStack(spacing: compact ? 6 : (large ? 10 : 7)) {
            previousActionButton {
                KIWIWidgetActionCapsule(
                    title: "",
                    systemImage: "backward.end.fill",
                    fontSize: 10,
                    iconSize: iconSz,
                    horizontalPadding: 0,
                    verticalPadding: 0,
                    fillColor: Color.white.opacity(0.11),
                    foregroundColor: Color.white.opacity(0.92),
                    fixedWidth: sideW,
                    fixedHeight: btnH
                )
            }
            .accessibilityLabel("上一首")

            togglePlayActionButton {
                KIWIWidgetActionCapsule(
                    title: "",
                    systemImage: isPlaying ? "pause.fill" : "play.fill",
                    fontSize: 10.5,
                    iconSize: iconSz + 0.5,
                    horizontalPadding: 0,
                    verticalPadding: 0,
                    fillColor: accentCol,
                    foregroundColor: Color.black.opacity(0.92),
                    expandFullWidth: compact,
                    fixedWidth: playW,
                    fixedHeight: btnH
                )
            }
            .accessibilityLabel(isPlaying ? "暂停" : "播放")

            nextActionButton {
                KIWIWidgetActionCapsule(
                    title: "",
                    systemImage: "forward.end.fill",
                    fontSize: 10,
                    iconSize: iconSz,
                    horizontalPadding: 0,
                    verticalPadding: 0,
                    fillColor: Color.white.opacity(0.11),
                    foregroundColor: Color.white.opacity(0.92),
                    fixedWidth: sideW,
                    fixedHeight: btnH
                )
            }
            .accessibilityLabel("下一首")
        }
        .fixedSize(horizontal: !compact, vertical: true)
    }

    public var body: some View {
        let np = effectiveNowPlaying
        let primaryCol = theme.resolvedDotColor
        let accentCol = theme.resolvedAccentColor
        let glowStrength = theme.resolvedGlowMultiplier
        let primaryTextCol = theme.resolvedWidgetPrimaryText
        let secondaryTextCol = theme.resolvedWidgetSecondaryText
        let mutedTextCol = theme.resolvedWidgetMutedText
        let isPlaying = np.effectiveIsPlaying
        let progress = liveProgress(for: np)
        let timeBadge = liveTimeString(for: np)
        let lyricCtx = np.displayLyricContext(at: now)
        let reelAngle = liveReelRadiansOverride ?? (Double(np.reelPhaseStep) * (.pi / 4.0))

        switch size {
        case .small:
            // Ultra-Clean Minimalist Square Player: Title + Single Lyric Line + Progress + Prev/Play/Next
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    KIWIWidgetStatusIndicator(
                        isCapsule: false,
                        width: 5.5,
                        height: 5.5,
                        color: isPlaying ? accentCol : accentCol.opacity(0.40),
                        glowColor: isPlaying ? accentCol.opacity(0.75) : nil,
                        glowRadius: 3
                    )

                    KIWIWidgetTintedText(
                        timeBadge,
                        size: 10,
                        weight: .bold,
                        design: .monospaced,
                        color: mutedTextCol,
                        monospacedDigits: true,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )

                    Spacer(minLength: 2)

                    switchSourceActionButton {
                        KIWIWidgetActionCapsule(
                            title: np.effectiveShowsSoundscape ? "声景" : "音乐",
                            systemImage: nil,
                            fontSize: 9,
                            iconSize: 0,
                            horizontalPadding: 6,
                            verticalPadding: 2,
                            fillColor: Color.white.opacity(0.10),
                            foregroundColor: primaryTextCol.opacity(0.86)
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 2.5) {
                    KIWIWidgetTintedText(
                        np.displayTitle,
                        size: 13,
                        weight: .bold,
                        design: .rounded,
                        color: primaryTextCol,
                        minimumScaleFactor: 0.78,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )

                    KIWIWidgetTintedText(
                        np.displaySubtitle,
                        size: 10,
                        weight: .medium,
                        design: .rounded,
                        color: mutedTextCol,
                        minimumScaleFactor: 0.78,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                }

                // Prominent Single-Line Lyric Display
                HStack(spacing: 4) {
                    Capsule()
                        .fill(accentCol.opacity(isPlaying ? 0.85 : 0.42))
                        .frame(width: 2.2, height: 11)
                    KIWIWidgetTintedText(
                        lyricCtx.current,
                        size: 10.5,
                        weight: .medium,
                        design: .rounded,
                        color: accentCol.opacity(0.95),
                        minimumScaleFactor: 0.76,
                        preserveColorInClearMode: true
                    )
                }
                .padding(.vertical, 2)

                Spacer(minLength: 0)

                minimalDotProgressBar(
                    progress: progress,
                    accent: accentCol,
                    track: Color.white.opacity(0.14)
                )

                cleanTransportRow(isPlaying: isPlaying, accentCol: accentCol, compact: true)
            }

        case .medium:
            // Minimalist Horizontal Lyrics Player: Crisp Metadata | Subtle Compact Visualizer | Lyric Band | Prev/Play/Next
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            KIWIWidgetStatusIndicator(
                                isCapsule: false,
                                width: 5.5,
                                height: 5.5,
                                color: isPlaying ? accentCol : accentCol.opacity(0.38),
                                glowColor: isPlaying ? accentCol.opacity(0.75) : nil,
                                glowRadius: 3
                            )
                            KIWIWidgetTintedText(
                                np.displayTitle,
                                size: 14,
                                weight: .bold,
                                design: .rounded,
                                color: primaryTextCol,
                                minimumScaleFactor: 0.78,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )
                        }

                        KIWIWidgetTintedText(
                            np.displaySubtitle,
                            size: 10.5,
                            weight: .medium,
                            design: .rounded,
                            color: secondaryTextCol,
                            minimumScaleFactor: 0.78,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)

                    if effectiveDeckStyle == .dualReelCassette {
                        DotMatrixCassetteDeckView(
                            progress: progress,
                            reelPhaseRadians: reelAngle,
                            isPlaying: isPlaying,
                            primaryColor: primaryCol,
                            accentColor: accentCol,
                            glowIntensity: glowStrength
                        )
                        .frame(width: 72, height: 28)
                    } else {
                        DotMatrixColumnSpectrumView(
                            heights: Array(spectrumHeights.prefix(6)),
                            dotSize: KIWIDesignTokens.smallDotSize,
                            dotSpacing: KIWIDesignTokens.smallDotGap,
                            activeColor: primaryCol,
                            accentColor: accentCol,
                            glowIntensity: glowStrength,
                            inactiveOpacity: theme.style == .dotMatrixPure ? 0.16 : 0.10
                        )
                        .frame(width: 56, height: 22)
                    }

                    switchSourceActionButton {
                        KIWIWidgetActionCapsule(
                            title: np.effectiveShowsSoundscape ? "声景" : "音乐",
                            systemImage: nil,
                            fontSize: 9.5,
                            iconSize: 0,
                            horizontalPadding: 7,
                            verticalPadding: 3,
                            fillColor: Color.white.opacity(0.10),
                            foregroundColor: primaryTextCol.opacity(0.86)
                        )
                    }
                }

                // Clean Lyric Spotlight Band
                HStack(spacing: 6) {
                    Capsule()
                        .fill(accentCol.opacity(isPlaying ? 0.90 : 0.45))
                        .frame(width: 2.5, height: 14)

                    KIWIWidgetTintedText(
                        lyricCtx.current,
                        size: 11.5,
                        weight: .semibold,
                        design: .rounded,
                        color: accentCol.opacity(0.96),
                        minimumScaleFactor: 0.76,
                        preserveColorInClearMode: true
                    )

                    Spacer(minLength: 4)

                    KIWIWidgetTintedText(
                        timeBadge,
                        size: 10.5,
                        weight: .semibold,
                        design: .monospaced,
                        color: mutedTextCol,
                        monospacedDigits: true,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )

                Spacer(minLength: 0)

                HStack(alignment: .center, spacing: 10) {
                    minimalDotProgressBar(
                        progress: progress,
                        accent: accentCol,
                        track: Color.white.opacity(0.14)
                    )

                    cleanTransportRow(isPlaying: isPlaying, accentCol: accentCol, compact: false)
                }
            }

        default:
            // Large / ExtraLarge: Minimalist Studio Deck + 3-Line Synced Lyric Stage + Clean Transport Bar
            VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            KIWIWidgetStatusIndicator(
                                isCapsule: false,
                                width: 6,
                                height: 6,
                                color: isPlaying ? accentCol : accentCol.opacity(0.38),
                                glowColor: isPlaying ? accentCol.opacity(0.75) : nil,
                                glowRadius: 3.5
                            )
                            KIWIWidgetTintedText(
                                np.displayTitle,
                                size: 16,
                                weight: .bold,
                                design: .rounded,
                                color: primaryTextCol,
                                minimumScaleFactor: 0.78,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )
                        }
                        KIWIWidgetTintedText(
                            np.displaySubtitle,
                            size: 11.5,
                            weight: .medium,
                            design: .rounded,
                            color: secondaryTextCol,
                            minimumScaleFactor: 0.78,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    KIWIWidgetTintedText(
                        timeBadge,
                        size: 11.5,
                        weight: .semibold,
                        design: .monospaced,
                        color: mutedTextCol,
                        monospacedDigits: true,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )

                    switchSourceActionButton {
                        KIWIWidgetActionCapsule(
                            title: np.effectiveShowsSoundscape ? "声景" : "音乐",
                            systemImage: np.effectiveShowsSoundscape ? "waveform" : "music.note",
                            fontSize: 10,
                            iconSize: 9,
                            horizontalPadding: 8,
                            verticalPadding: 3.5,
                            fillColor: Color.white.opacity(0.10),
                            foregroundColor: primaryTextCol.opacity(0.90)
                        )
                    }
                }

                // Compact Minimalist Visualizer Accent
                if effectiveDeckStyle == .dualReelCassette {
                    DotMatrixCassetteDeckView(
                        progress: progress,
                        reelPhaseRadians: reelAngle,
                        isPlaying: isPlaying,
                        primaryColor: primaryCol,
                        accentColor: accentCol,
                        glowIntensity: glowStrength
                    )
                    .frame(height: 54)
                } else {
                    DotMatrixColumnSpectrumView(
                        heights: spectrumHeights,
                        dotSize: KIWIDesignTokens.stdDotSize,
                        dotSpacing: KIWIDesignTokens.stdDotGap,
                        activeColor: primaryCol,
                        accentColor: accentCol,
                        glowIntensity: glowStrength,
                        inactiveOpacity: theme.style == .dotMatrixPure ? 0.18 : 0.12
                    )
                    .frame(height: 46)
                }

                // 3-Line Minimalist Synced Lyrics Stage
                VStack(alignment: .leading, spacing: 6) {
                    if let prev = lyricCtx.previous {
                        KIWIWidgetTintedText(
                            prev,
                            size: 11,
                            weight: .medium,
                            design: .rounded,
                            color: mutedTextCol.opacity(0.75),
                            minimumScaleFactor: 0.78,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    }

                    HStack(spacing: 7) {
                        Capsule()
                            .fill(accentCol)
                            .frame(width: 3, height: 16)
                        KIWIWidgetTintedText(
                            lyricCtx.current,
                            size: 13.5,
                            weight: .bold,
                            design: .rounded,
                            color: accentCol,
                            minimumScaleFactor: 0.76,
                            preserveColorInClearMode: true
                        )
                    }

                    if let next = lyricCtx.next {
                        KIWIWidgetTintedText(
                            next,
                            size: 11,
                            weight: .medium,
                            design: .rounded,
                            color: secondaryTextCol.opacity(0.78),
                            minimumScaleFactor: 0.78,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )

                Spacer(minLength: 0)

                minimalDotProgressBar(
                    progress: progress,
                    accent: accentCol,
                    track: Color.white.opacity(0.14)
                )

                HStack {
                    Spacer(minLength: 0)
                    cleanTransportRow(isPlaying: isPlaying, accentCol: accentCol, compact: false, large: true)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    @ViewBuilder
    private func togglePlayActionButton<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        #if KIWI_WIDGET_EXTENSION
        Button(intent: NowPlayingTogglePlayIntent()) {
            label()
        }
        .buttonStyle(.plain)
        #else
        Button {
            NowPlayingAndSoundService.shared.performInAppTogglePlayPause(store: KIWIStore.shared)
        } label: {
            label()
        }
        .buttonStyle(.plain)
        #endif
    }

    @ViewBuilder
    private func nextActionButton<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        #if KIWI_WIDGET_EXTENSION
        Button(intent: NowPlayingNextIntent()) {
            label()
        }
        .buttonStyle(.plain)
        #else
        Button {
            NowPlayingAndSoundService.shared.performInAppNext(store: KIWIStore.shared)
        } label: {
            label()
        }
        .buttonStyle(.plain)
        #endif
    }

    @ViewBuilder
    private func previousActionButton<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        #if KIWI_WIDGET_EXTENSION
        Button(intent: NowPlayingPreviousIntent()) {
            label()
        }
        .buttonStyle(.plain)
        #else
        Button {
            NowPlayingAndSoundService.shared.performInAppPrevious(store: KIWIStore.shared)
        } label: {
            label()
        }
        .buttonStyle(.plain)
        #endif
    }

    @ViewBuilder
    private func switchSourceActionButton<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        #if KIWI_WIDGET_EXTENSION
        Button(intent: SwitchNowPlayingSourceIntent()) {
            label()
        }
        .buttonStyle(.plain)
        #else
        Button {
            NowPlayingAndSoundService.shared.performInAppSwitchSource(store: KIWIStore.shared)
        } label: {
            label()
        }
        .buttonStyle(.plain)
        #endif
    }
}

// MARK: - 4. KIWIAIPricingMatrixWidget Shared Content View (Regional Prices · X Quota Reset News · Live API $/1M · My Burn)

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

    private var activeRegionalItems: [AIRegionalSubscriptionItem] {
        pricing.filteredRegionalItems()
    }

    private var headlineReadout: String {
        switch effectiveMode {
        case .mySubscriptions:
            return pricing.formattedMonthlyBurnHeadline
        case .officialTiers:
            if let lowest = activeRegionalItems.first {
                return pricing.formattedUnifiedPrice(for: lowest)
            }
            return pricing.formatInUnifiedCurrency(pricing.convertedAmount(20.0, from: "USD"))
        case .quotaNews:
            let curatedCount = pricing.curatedQuotaNews.count
            return curatedCount > 0 ? "\(curatedCount) 条" : "--"
        case .tokenMarket:
            if let first = pricing.activeTokenMarketQuotes.first {
                let converted = pricing.convertedAmount(first.inputPerMillionUSD, from: "USD")
                return pricing.formatInUnifiedCurrency(converted)
            }
            return "\(pricing.unifiedCurrency.symbol)--"
        }
    }

    private var subtitleCaption: String {
        switch effectiveMode {
        case .mySubscriptions:
            let count = pricing.subscribedItems.count
            return count > 0 ? "\(count) 项已订 · \(pricing.formattedDailyAmortizedText)" : "含 Ultra / Pro 套餐 · 点击勾选月供"
        case .officialTiers:
            if let lowest = activeRegionalItems.first {
                let trend = pricing.trendDisplay(for: lowest)
                return "\(lowest.region.flag)\(lowest.region.shortName)最低 · \(pricing.selectedRegionalService) \(trend.badge)"
            }
            return "美/土/日/港 Ultra & Pro 折算"
        case .quotaNews:
            if let top = pricing.curatedQuotaNews.first {
                let resolvedCat = top.resolvedCategory()
                return "\(resolvedCat.badgeText) · \(top.formattedTimestampText())"
            }
            return "点按右上角刷新实时推文与快讯"
        case .tokenMarket:
            if let first = pricing.activeTokenMarketQuotes.first {
                return "\(first.shortName) · \(pricing.tokenRankingMode.shortLabel)"
            }
            return "点按右上角刷新实时 $/1M 行情"
        }
    }

    private var comparisonHeights: [Int] {
        switch effectiveMode {
        case .mySubscriptions:
            let subs = pricing.subscribedItems
            let source = subs.isEmpty ? Array(pricing.sortedSubscriptionTiers.prefix(6)) : subs
            guard !source.isEmpty else { return [1, 1, 1, 1, 1, 1] }
            let maxUSD = max(20.0, source.map { $0.priceInUSD(usdToCny: pricing.effectiveRate(for: "CNY")) }.max() ?? 250.0)
            return source.map { item in
                let ratio = item.priceInUSD(usdToCny: pricing.effectiveRate(for: "CNY")) / maxUSD
                return max(1, min(7, Int((ratio * 7.0).rounded())))
            }
        case .officialTiers:
            let list = activeRegionalItems
            guard !list.isEmpty else { return [3, 4, 5, 6, 4, 5] }
            let prices = list.map { pricing.unifiedPrice(for: $0) }
            let maxP = max(1.0, prices.max() ?? 200.0)
            return prices.map { p in
                max(2, min(7, Int(((p / maxP) * 7.0).rounded())))
            }
        case .quotaNews:
            return [6, 3, 7, 4, 5, 7, 3, 6]
        case .tokenMarket:
            let quotes = pricing.activeTokenMarketQuotes
            guard !quotes.isEmpty else { return [2, 3, 2, 4, 2, 3] }
            let maxOut = max(1.0, quotes.map(\.outputPerMillionUSD).max() ?? 20.0)
            return quotes.prefix(5).flatMap { q -> [Int] in
                let inH = max(1, min(7, Int(((q.inputPerMillionUSD / maxOut) * 7.0).rounded(.up))))
                let outH = max(1, min(7, Int(((q.outputPerMillionUSD / maxOut) * 7.0).rounded(.up))))
                return [inH, outH]
            }
        }
    }

    private struct TickerRow {
        let code: String
        let title: String
        let value: String
        let deltaBadge: String?
        let isUp: Bool
        let isDown: Bool
    }

    private var tickerRows: [TickerRow] {
        switch effectiveMode {
        case .officialTiers:
            let count = (size == .large || size == .extraLarge) ? 5 : 3
            return activeRegionalItems.prefix(count).map { item in
                let trend = pricing.trendDisplay(for: item)
                return TickerRow(
                    code: item.region.rawValue,
                    title: "\(item.region.flag) \(item.region.shortName) \(item.formattedLocalPrice)",
                    value: pricing.formattedUnifiedPrice(for: item),
                    deltaBadge: trend.badge,
                    isUp: trend.isUp,
                    isDown: trend.isDown
                )
            }

        case .quotaNews:
            let count = (size == .large || size == .extraLarge) ? 5 : 3
            let nowDate = Date()
            let curated = pricing.curatedQuotaNews
            if curated.isEmpty {
                return [
                    TickerRow(code: "资讯", title: "点击右上角刷新拉取最新动态", value: "待同步", deltaBadge: nil, isUp: false, isDown: false),
                    TickerRow(code: "推文", title: "支持 @_mohansolo / @thsottiaux", value: "X 源", deltaBadge: nil, isUp: false, isDown: false),
                    TickerRow(code: "日历", title: "在 App 内查看重置日历标记", value: "已/即将", deltaBadge: nil, isUp: false, isDown: false)
                ]
            }
            return curated.prefix(count).map { news in
                let resolvedCat = news.resolvedCategory(relativeTo: nowDate)
                return TickerRow(
                    code: resolvedCat.shortWidgetCode,
                    title: news.title,
                    value: news.compactWidgetTimeText(relativeTo: nowDate),
                    deltaBadge: nil,
                    isUp: false,
                    isDown: resolvedCat == .quotaReset
                )
            }

        case .tokenMarket:
            let quotes = pricing.activeTokenMarketQuotes
            return quotes.prefix(size == .large ? 5 : 3).enumerated().map { idx, q in
                let inConv = pricing.formatInUnifiedCurrency(pricing.convertedAmount(q.inputPerMillionUSD, from: "USD"))
                let outConv = pricing.formatInUnifiedCurrency(pricing.convertedAmount(q.outputPerMillionUSD, from: "USD"))
                let code = (pricing.tokenRankingMode == .topWeeklyUsage) ? "#\(idx + 1)" : q.providerCode
                return TickerRow(
                    code: code,
                    title: q.shortName,
                    value: "\(inConv)/\(outConv)",
                    deltaBadge: nil,
                    isUp: false,
                    isDown: pricing.tokenRankingMode == .topWeeklyUsage && idx == 0
                )
            }

        case .mySubscriptions:
            let subs = pricing.subscribedItems
            let source = subs.isEmpty ? pricing.sortedSubscriptionTiers : subs.sorted {
                $0.tierSortTuple(usdToCny: pricing.effectiveRate(for: "CNY"))
                    < $1.tierSortTuple(usdToCny: pricing.effectiveRate(for: "CNY"))
            }
            return source.prefix(size == .large ? 5 : 3).map { t in
                let converted = pricing.convertedAmount(t.monthlyPrice, from: t.currency)
                return TickerRow(
                    code: t.platform.shortCode,
                    title: t.tierName,
                    value: pricing.formatInUnifiedCurrency(converted) + "/月",
                    deltaBadge: nil,
                    isUp: false,
                    isDown: false
                )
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
        let upColor = Color(red: 1.0, green: 0.42, blue: 0.38)
        let downColor = Color(red: 0.24, green: 0.88, blue: 0.62)

        VStack(alignment: .leading, spacing: size == .small ? 7 : (size == .large ? 11 : 8)) {
            // Header Row: Indicator + Mode Title + Unified Currency & Refresh Intents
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
                        title: pricing.unifiedCurrency.shortBadge,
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
                    enabled: theme.useDotMatrixDigits && effectiveMode != .quotaNews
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
                                enabled: theme.useDotMatrixDigits && effectiveMode != .quotaNews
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

                        if size == .medium {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(Array(tickerRows.prefix(3).enumerated()), id: \.offset) { _, row in
                                    HStack(spacing: 4) {
                                        KIWIWidgetTintedText(
                                            row.title,
                                            size: 10,
                                            weight: .semibold,
                                            design: .rounded,
                                            color: primaryTextCol.opacity(0.90),
                                            minimumScaleFactor: 0.72,
                                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                        )
                                        Spacer(minLength: 2)
                                        KIWIWidgetTintedText(
                                            row.value,
                                            size: 10,
                                            weight: .bold,
                                            design: .monospaced,
                                            color: accentCol,
                                            monospacedDigits: true,
                                            minimumScaleFactor: 0.72,
                                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                        )
                                        if let delta = row.deltaBadge {
                                            KIWIWidgetTintedText(
                                                delta,
                                                size: 8.8,
                                                weight: .bold,
                                                design: .monospaced,
                                                color: row.isUp ? upColor : (row.isDown ? downColor : mutedTextCol),
                                                monospacedDigits: true,
                                                preserveColorInClearMode: true
                                            )
                                        }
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
                            HStack(spacing: 6) {
                                KIWIWidgetTintedText(
                                    row.code,
                                    size: 9.5,
                                    weight: .bold,
                                    design: .monospaced,
                                    color: row.isDown ? downColor : mutedTextCol,
                                    preserveColorInClearMode: true
                                )
                                .frame(width: 26, alignment: .leading)

                                KIWIWidgetTintedText(
                                    row.title,
                                    size: 11.5,
                                    weight: .semibold,
                                    design: .rounded,
                                    color: primaryTextCol,
                                    minimumScaleFactor: 0.78,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )

                                Spacer(minLength: 4)

                                KIWIWidgetTintedText(
                                    row.value,
                                    size: 11.5,
                                    weight: .bold,
                                    design: .monospaced,
                                    color: accentCol,
                                    monospacedDigits: true,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )

                                if let delta = row.deltaBadge {
                                    KIWIWidgetTintedText(
                                        delta,
                                        size: 9.5,
                                        weight: .bold,
                                        design: .monospaced,
                                        color: row.isUp ? upColor : (row.isDown ? downColor : mutedTextCol),
                                        monospacedDigits: true,
                                        preserveColorInClearMode: true
                                    )
                                }
                            }
                        }
                    }

                    Spacer(minLength: 0)

                    HStack {
                        KIWIWidgetTintedText(
                            effectiveMode == .officialTiers
                                ? "已折算为 \(pricing.unifiedCurrency.displayName) · 含30日涨跌"
                                : (effectiveMode == .quotaNews ? "来源：X 官方与实时额度追踪" : "点击左上角标题切换 4 种行情视图"),
                            size: 10,
                            weight: .medium,
                            design: .rounded,
                            color: mutedTextCol,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                        Spacer()
                        KIWIWidgetTintedText(
                            String(format: "USD/CNY %.2f", pricing.effectiveRate(for: "CNY")),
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

    @ViewBuilder
    private func togglePlayActionButton<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        #if KIWI_WIDGET_EXTENSION
        Button(intent: NowPlayingTogglePlayIntent()) {
            label()
        }
        .buttonStyle(.plain)
        #else
        Button {
            NowPlayingAndSoundService.shared.performInAppTogglePlayPause(store: KIWIStore.shared)
        } label: {
            label()
        }
        .buttonStyle(.plain)
        #endif
    }

    @ViewBuilder
    private func nextActionButton<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        #if KIWI_WIDGET_EXTENSION
        Button(intent: NowPlayingNextIntent()) {
            label()
        }
        .buttonStyle(.plain)
        #else
        Button {
            NowPlayingAndSoundService.shared.performInAppNext(store: KIWIStore.shared)
        } label: {
            label()
        }
        .buttonStyle(.plain)
        #endif
    }

    @ViewBuilder
    private func previousActionButton<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        #if KIWI_WIDGET_EXTENSION
        Button(intent: NowPlayingPreviousIntent()) {
            label()
        }
        .buttonStyle(.plain)
        #else
        Button {
            NowPlayingAndSoundService.shared.performInAppPrevious(store: KIWIStore.shared)
        } label: {
            label()
        }
        .buttonStyle(.plain)
        #endif
    }

    @ViewBuilder
    private func switchSourceActionButton<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        #if KIWI_WIDGET_EXTENSION
        Button(intent: SwitchNowPlayingSourceIntent()) {
            label()
        }
        .buttonStyle(.plain)
        #else
        Button {
            NowPlayingAndSoundService.shared.performInAppSwitchSource(store: KIWIStore.shared)
        } label: {
            label()
        }
        .buttonStyle(.plain)
        #endif
    }
}
