import SwiftUI
import AppIntents
#if canImport(UIKit)
import UIKit
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Clear/Tinted Full-Color Helpers for WidgetKit

private struct KIWIWidgetStatusIndicator: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    var isCapsule: Bool
    var width: CGFloat
    var height: CGFloat
    var color: Color
    var glowColor: Color?
    var glowRadius: CGFloat

    var body: some View {
        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor {
            let effectiveGlow: CGFloat = glowColor == nil ? 0 : glowRadius
            let pad: CGFloat = max(2, effectiveGlow)
            let rendered = KIWIWidgetBitmapRenderer.renderIndicator(
                isCapsule: isCapsule,
                width: width,
                height: height,
                color: color,
                glowRadius: effectiveGlow
            )
            Image(uiImage: rendered.image)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: rendered.size.width, height: rendered.size.height)
                .padding(-pad)
        } else {
            standardIndicator
        }
        #else
        standardIndicator
        #endif
    }

    @ViewBuilder
    private var standardIndicator: some View {
        if isCapsule {
            Capsule()
                .fill(color)
                .frame(width: width, height: height)
        } else {
            Circle()
                .fill(color)
                .frame(width: width, height: height)
                .shadow(color: glowColor ?? .clear, radius: glowRadius)
        }
    }
}

private struct KIWIWidgetCapsuleBar: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    var fraction: Double
    var height: CGFloat
    var activeColor: Color
    var trackColor: Color
    var showGapAndEndDot: Bool = false

    var body: some View {
        let clamped = min(max(fraction, 0.0), 1.0)
        GeometryReader { geo in
            let w = max(8, geo.size.width)
            #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
            if widgetRenderingMode != .fullColor {
                let img = KIWIWidgetBitmapRenderer.renderCapsuleProgress(
                    width: w,
                    height: height,
                    fraction: clamped,
                    activeColor: activeColor,
                    trackColor: trackColor,
                    showGapAndEndDot: showGapAndEndDot
                )
                Image(uiImage: img)
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .frame(width: w, height: height)
            } else {
                standardBar(width: w, clamped: clamped)
            }
            #else
            standardBar(width: w, clamped: clamped)
            #endif
        }
        .frame(height: height)
    }

    @ViewBuilder
    private func standardBar(width: CGFloat, clamped: Double) -> some View {
        if showGapAndEndDot {
            let showGap = clamped > 0.04 && clamped < 0.96
            let gap: CGFloat = showGap ? 4.5 : 0
            let activeW = max(0, (width - gap) * clamped)
            let remainW = max(0, width - activeW - gap)

            HStack(spacing: gap) {
                if activeW > 1 {
                    Capsule()
                        .fill(activeColor)
                        .frame(width: activeW, height: height)
                }
                if remainW > 1 {
                    ZStack(alignment: .trailing) {
                        Capsule()
                            .fill(trackColor)
                            .frame(width: remainW, height: height)

                        Circle()
                            .fill(activeColor)
                            .frame(width: max(4, height * 0.34), height: max(4, height * 0.34))
                            .padding(.trailing, max(3, height * 0.25))
                    }
                }
            }
            .frame(width: width, height: height, alignment: .leading)
        } else {
            ZStack(alignment: .leading) {
                Capsule().fill(trackColor)
                Capsule()
                    .fill(activeColor)
                    .frame(width: max(4, width * clamped))
            }
        }
    }
}

// MARK: - KIWI Pure Minimalist 1:1 Monochrome Dot-Matrix Widget Views (iPhone Duo · iOS 27 SDK)
// Key Visual Rules:
// 1. Neutral luminous monochrome palette (NO status traffic-light colors!).
// 2. Both Left 5H digits (`x%`) and Right 7-row Weekly dot matrix use the EXACT SAME `DotMatrixPixel.draw`
//    renderer, diameter, spacing, bleed padding, and diffuse shadow so circles are 100% pixel-identical!
// 3. Generous center breathing gap (`28pt` standard / `20pt` compact) between Left readout and Right matrix.
// 4. Clean top-right weekly readout formatted as `WK xx%` (zero verbose footer text).
// 5. Full support for BOTH standalone single-platform widgets AND multi-platform combined single widgets!

public enum KIWICardSize: String, CaseIterable, Identifiable, Sendable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"
    case extraLarge = "ExtraLarge"

    public var id: String { rawValue }
}

// MARK: - Auto-Filling Full-Span 7-Row Rectangular Dot Matrix (Pixel-Identical to Left 5H Digits!)

public struct FullSpanWeeklyDotMatrix: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var remainingFraction: Double   // 0.0 ... 1.0
    public var dotSize: CGFloat
    public var dotSpacing: CGFloat
    public var activeColor: Color
    public var glowColor: Color
    public var glowIntensity: Double
    public var inactiveOpacity: Double

    public init(
        remainingFraction: Double,
        dotSize: CGFloat = KIWIDesignTokens.stdDotSize,
        dotSpacing: CGFloat = KIWIDesignTokens.stdDotGap,
        activeColor: Color = .white,
        glowColor: Color? = nil,
        glowIntensity: Double = 0.72,
        inactiveOpacity: Double = 0.14
    ) {
        self.remainingFraction = min(max(remainingFraction, 0.0), 1.0)
        self.dotSize = dotSize
        self.dotSpacing = dotSpacing
        self.activeColor = activeColor
        self.glowColor = glowColor ?? activeColor
        self.glowIntensity = min(max(glowIntensity, 0.0), 1.45)
        self.inactiveOpacity = inactiveOpacity
    }

    private func drawWeeklyCanvas(
        in context: inout GraphicsContext,
        cols: Int,
        rows: Int,
        litDots: Int,
        originX: CGFloat,
        bleedPad: CGFloat,
        pitch: CGFloat
    ) {
        var dimPath = Path()
        var litPath = Path()
        for c in 0..<cols {
            for r in 0..<rows {
                let idx = c * rows + r
                let rect = CGRect(
                    x: originX + CGFloat(c) * pitch,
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
            context.fill(dimPath, with: .color(.white.opacity(inactiveOpacity)))
        }
        DotMatrixPixel.drawPhosphorPath(
            in: &context,
            litPath: litPath,
            activeColor: activeColor,
            glowColor: glowColor,
            glowIntensity: glowIntensity,
            dotSize: dotSize
        )
    }

    public var body: some View {
        let rows = KIWIDesignTokens.matrixRows // 7 rows, 1:1 matched with 5x7 font!
        let exactHeight = CGFloat(rows) * dotSize + CGFloat(rows - 1) * dotSpacing
        let pitch = dotSize + dotSpacing
        let bleedPad: CGFloat = glowIntensity > 0.02 ? max(6.0, dotSize * 1.9) : 0

        GeometryReader { geo in
            let availW = max(dotSize * 4, geo.size.width)
            let cols = max(4, Int((availW + dotSpacing) / pitch))
            let totalDots = rows * cols
            let litDots = Int((remainingFraction * Double(totalDots)).rounded())
            // Starts strictly at the leading edge (50% vertical centerline of the card!)
            let originX = bleedPad

            #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
            if widgetRenderingMode != .fullColor {
                let rendered = KIWIWidgetBitmapRenderer.renderWeeklyMatrix(
                    remainingFraction: remainingFraction,
                    availWidth: availW,
                    dotSize: dotSize,
                    dotSpacing: dotSpacing,
                    activeColor: activeColor,
                    glowColor: glowColor,
                    glowIntensity: glowIntensity,
                    inactiveOpacity: inactiveOpacity
                )
                Image(uiImage: rendered.image)
                    .widgetAccentedRenderingMode(.fullColor)
                    .frame(width: rendered.size.width, height: rendered.size.height)
                    .padding(-rendered.pad)
            } else {
                Canvas { context, _ in
                    drawWeeklyCanvas(
                        in: &context,
                        cols: cols,
                        rows: rows,
                        litDots: litDots,
                        originX: originX,
                        bleedPad: bleedPad,
                        pitch: pitch
                    )
                }
                .frame(width: availW + bleedPad * 2, height: exactHeight + bleedPad * 2)
                .padding(-bleedPad)
            }
            #else
            Canvas { context, _ in
                drawWeeklyCanvas(
                    in: &context,
                    cols: cols,
                    rows: rows,
                    litDots: litDots,
                    originX: originX,
                    bleedPad: bleedPad,
                    pitch: pitch
                )
            }
            .frame(width: availW + bleedPad * 2, height: exactHeight + bleedPad * 2)
            .padding(-bleedPad)
            #endif
        }
        .frame(height: exactHeight)
    }
}

// MARK: - Reusable 50% Centerline-Locked Matrix Band (Left 0..50% Readout | Right 50..100% Matrix or MD3 Capsule)

private struct CenterlineMatrixBand: View {
    var leftText: String
    var rightFraction: Double
    var dotSize: CGFloat
    var dotSpacing: CGFloat
    var activeColor: Color
    var glowColor: Color
    var glowIntensity: Double
    var useDotMatrixDigits: Bool
    var theme: KIWIThemeConfiguration

    private func estimatedDotWidth(for text: String, dot: CGFloat, gap: CGFloat) -> CGFloat {
        let chars = Array(text)
        guard !chars.isEmpty else { return 0 }
        let charGap = dot * 1.25
        return chars.enumerated().reduce(0) { acc, item in
            let cols: CGFloat
            switch item.element {
            case ":", ".", "!": cols = 3
            case "°": cols = 4
            case " ": cols = 3
            default: cols = 5
            }
            let w = cols * dot + max(0, cols - 1) * gap
            return acc + w + (item.offset < chars.count - 1 ? charGap : 0)
        }
    }

    var body: some View {
        let exactHeight = CGFloat(KIWIDesignTokens.matrixRows) * dotSize + CGFloat(KIWIDesignTokens.matrixRows - 1) * dotSpacing
        let digitInactiveOpacity: Double = theme.style == .dotMatrixPure ? 0.12 : 0.08
        let matrixInactiveOpacity: Double = theme.style == .dotMatrixPure ? 0.20 : 0.14

        GeometryReader { geo in
            let halfW = max(24, geo.size.width * 0.5)
            let maxLeftW = max(16, halfW - 10)
            let rawLeftW = max(1, estimatedDotWidth(for: leftText, dot: dotSize, gap: dotSpacing))
            let leftScale = min(1.0, maxLeftW / rawLeftW)
            let effectiveLeftDot = max(1.05, dotSize * leftScale)
            let effectiveLeftGap = max(0.38, dotSpacing * leftScale)

            HStack(alignment: .center, spacing: 0) {
                // Left Half (0% ... 50%): Leading-aligned 5H / API Monetary dot-matrix readout (auto-fitted!)
                DotMatrixText(
                    leftText,
                    dotSize: effectiveLeftDot,
                    dotSpacing: effectiveLeftGap,
                    activeColor: activeColor,
                    accentPunctuationColor: nil,
                    glowColor: glowColor,
                    glowIntensity: glowIntensity,
                    inactiveOpacity: digitInactiveOpacity,
                    enabled: useDotMatrixDigits
                )
                .fixedSize()
                .frame(width: halfW, height: exactHeight, alignment: .leading)

                // Right Half (50% ... 100%): Style-aware visualization aligned strictly to the 50% vertical centerline!
                if theme.style == .materialYou {
                    md3RightCapsule(width: halfW, barHeight: max(10, min(16, exactHeight * 0.44)))
                        .frame(width: halfW, height: exactHeight, alignment: .center)
                } else {
                    FullSpanWeeklyDotMatrix(
                        remainingFraction: rightFraction,
                        dotSize: dotSize,
                        dotSpacing: dotSpacing,
                        activeColor: activeColor,
                        glowColor: glowColor,
                        glowIntensity: glowIntensity,
                        inactiveOpacity: matrixInactiveOpacity
                    )
                    .frame(width: halfW, alignment: .leading)
                }
            }
        }
        .frame(height: exactHeight)
    }

    private func md3RightCapsule(width: CGFloat, barHeight: CGFloat) -> some View {
        KIWIWidgetCapsuleBar(
            fraction: rightFraction,
            height: barHeight,
            activeColor: activeColor,
            trackColor: theme.resolvedMD3Secondary.opacity(0.92),
            showGapAndEndDot: true
        )
        .frame(width: width, height: barHeight, alignment: .leading)
    }
}

// MARK: - 1A. Pure Minimalist Single-Platform AI Quota View (Also Reusable as a Row in Multi-Platform Widgets)

public struct SinglePlatformQuotaView: View {
    public var account: AIQuotaAccount
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var dotOverride: CGFloat?
    public var gapOverride: CGFloat?
    public var rowSpacing: CGFloat
    public var isStackedRow: Bool
    public var now: Date

    public init(
        account: AIQuotaAccount,
        theme: KIWIThemeConfiguration,
        size: KIWICardSize = .medium,
        dotOverride: CGFloat? = nil,
        gapOverride: CGFloat? = nil,
        rowSpacing: CGFloat = 14,
        isStackedRow: Bool = false,
        now: Date = Date()
    ) {
        self.account = account
        self.theme = theme
        self.size = size
        self.dotOverride = dotOverride
        self.gapOverride = gapOverride
        self.rowSpacing = rowSpacing
        self.isStackedRow = isStackedRow
        self.now = now
    }

    private var dotColor: Color {
        theme.resolvedDotColor
    }

    private var glowTint: Color {
        theme.resolvedDotGlowColor
    }

    private var trailingHeaderPair: (code: String, value: String) {
        account.trailingHeaderDisplay
    }

    private var trailingMetricText: String {
        trailingHeaderPair.value
    }

    public var body: some View {
        let dot: CGFloat = dotOverride ?? ((size == .small) ? KIWIDesignTokens.smallDotSize : KIWIDesignTokens.stdDotSize)
        let gap: CGFloat = gapOverride ?? ((size == .small) ? KIWIDesignTokens.smallDotGap : KIWIDesignTokens.stdDotGap)
        let exactHeight = CGFloat(KIWIDesignTokens.matrixRows) * dot + CGFloat(KIWIDesignTokens.matrixRows - 1) * gap
        let activeDisplayColor: Color = account.hasAnyDisplayData ? dotColor : dotColor.opacity(0.55)
        let activeGlowIntensity: Double = account.hasAnyDisplayData ? theme.resolvedGlowMultiplier : 0.22
        let effectiveMatrixFraction: Double = account.hasValidWeekly ? account.weeklyRemainingFraction : account.primaryRemainingFraction
        let compactReset = (size == .small)
        let leftReset = theme.showQuotaResetTime ? account.fiveHourResetText(now: now, compact: compactReset) : nil
        let rightReset = theme.showQuotaResetTime ? account.weeklyResetText(now: now, compact: compactReset) : nil
        let showBottomResetRow = theme.showQuotaResetTime && !isStackedRow && (leftReset != nil || rightReset != nil)
        let inlineHeaderReset = (theme.showQuotaResetTime && isStackedRow) ? account.compactInlineResetBadge(now: now) : nil
        let effectiveRowSpacing = showBottomResetRow ? min(rowSpacing, 7) : rowSpacing
        let isPure = (theme.style == .dotMatrixPure)
        let primaryTextCol = theme.resolvedWidgetPrimaryText.opacity(0.94)
        let secondaryTextCol = theme.resolvedWidgetSecondaryText
        let mutedTextCol = theme.resolvedWidgetMutedText
        let textGlow: Color? = theme.hasCustomChromaticDotColor
            ? theme.resolvedDotGlowColor.opacity(0.30 * theme.dotGlowIntensity)
            : nil

        VStack(alignment: .leading, spacing: effectiveRowSpacing) {
            // Top Row: Vertically-centered Dot + Platform Name (Left) | `[↻2h15m] WK/7D/BAL xx%` (Right)
            HStack(alignment: .center) {
                HStack(alignment: .center, spacing: 7) {
                    KIWIWidgetStatusIndicator(
                        isCapsule: theme.style == .materialYou,
                        width: theme.style == .materialYou ? 10 : 6,
                        height: theme.style == .materialYou ? 5 : 6,
                        color: account.syncState == .live || account.syncState == .manual ? theme.resolvedAccentColor : theme.resolvedAccentColor.opacity(0.35),
                        glowColor: account.syncState == .live ? theme.resolvedAccentColor.opacity(0.75) : nil,
                        glowRadius: theme.style == .dotMatrixPure ? 2 : 3.5
                    )

                    KIWIWidgetTintedText(
                        account.displayTitle,
                        size: isPure ? 12.5 : 13,
                        weight: isPure ? .bold : .semibold,
                        design: isPure ? .monospaced : .rounded,
                        color: primaryTextCol,
                        glowColor: textGlow,
                        glowRadius: textGlow == nil ? 0 : 2.8,
                        minimumScaleFactor: 0.75,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                    .layoutPriority(1)
                }

                Spacer(minLength: 4)

                HStack(alignment: .center, spacing: 3.5) {
                    if let inlineHeaderReset {
                        KIWIWidgetTintedText(
                            inlineHeaderReset,
                            size: 10.5,
                            weight: .medium,
                            design: .monospaced,
                            color: theme.resolvedAccentColor.opacity(0.88),
                            minimumScaleFactor: 0.75,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    }
                    KIWIWidgetTintedText(
                        trailingHeaderPair.code,
                        size: 12,
                        weight: .semibold,
                        design: .monospaced,
                        color: theme.style == .materialYou ? theme.resolvedWidgetPrimaryText.opacity(0.74) : mutedTextCol,
                        minimumScaleFactor: 0.75,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                    KIWIWidgetTintedText(
                        trailingMetricText,
                        size: 12,
                        weight: .semibold,
                        design: .monospaced,
                        color: account.hasAnyDisplayData ? primaryTextCol : mutedTextCol,
                        glowColor: account.hasAnyDisplayData ? textGlow : nil,
                        glowRadius: textGlow == nil ? 0 : 2.4,
                        minimumScaleFactor: 0.75,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                }
                .padding(.horizontal, theme.style == .materialYou ? 7 : 0)
                .padding(.vertical, theme.style == .materialYou ? 2.5 : 0)
                .background {
                    if theme.style == .materialYou {
                        Capsule().fill(theme.resolvedMD3Secondary.opacity(0.90))
                    }
                }
            }

            Spacer(minLength: 0)

            // Main Visualization Band: Respects `theme.chartMode` (.progressBar / .ring / .hybrid)!
            switch theme.chartMode {
            case .ring:
                HStack(alignment: .center, spacing: 10) {
                    DotMatrixText(
                        account.primaryDisplayString,
                        dotSize: dot,
                        dotSpacing: gap,
                        activeColor: activeDisplayColor,
                        accentPunctuationColor: nil,
                        glowColor: glowTint,
                        glowIntensity: activeGlowIntensity,
                        inactiveOpacity: theme.style == .dotMatrixPure ? 0.12 : 0.08,
                        enabled: theme.useDotMatrixDigits
                    )
                    .fixedSize()

                    Spacer(minLength: 6)

                    KIWIRingGauge(
                        progress: effectiveMatrixFraction,
                        theme: theme,
                        tint: activeDisplayColor,
                        size: max(36, exactHeight + 8),
                        lineWidth: size == .small ? 4.0 : 5.0,
                        centerText: trailingMetricText,
                        subtitleText: account.metricKind.secondaryHeaderCode
                    )
                }
                .frame(height: max(36, exactHeight + 8))

            case .hybrid:
                HStack(alignment: .center, spacing: 10) {
                    KIWIRingGauge(
                        progress: account.primaryRemainingFraction,
                        theme: theme,
                        tint: activeDisplayColor,
                        size: max(34, exactHeight + 4),
                        lineWidth: 4.0,
                        centerText: account.primaryDisplayString
                    )

                    FullSpanWeeklyDotMatrix(
                        remainingFraction: effectiveMatrixFraction,
                        dotSize: dot,
                        dotSpacing: gap,
                        activeColor: activeDisplayColor,
                        glowColor: glowTint,
                        glowIntensity: activeGlowIntensity,
                        inactiveOpacity: theme.style == .dotMatrixPure ? 0.20 : 0.14
                    )
                }
                .frame(height: max(34, exactHeight + 4))

            case .progressBar:
                CenterlineMatrixBand(
                    leftText: account.primaryDisplayString,
                    rightFraction: effectiveMatrixFraction,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: activeDisplayColor,
                    glowColor: glowTint,
                    glowIntensity: activeGlowIntensity,
                    useDotMatrixDigits: theme.useDotMatrixDigits,
                    theme: theme
                )
            }

            if showBottomResetRow {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let leftReset {
                        KIWIWidgetTintedText(
                            leftReset,
                            size: size == .small ? 9.5 : 10.5,
                            weight: .medium,
                            design: .monospaced,
                            color: secondaryTextCol,
                            minimumScaleFactor: 0.8,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    }
                    Spacer(minLength: 4)
                    if let rightReset {
                        KIWIWidgetTintedText(
                            rightReset,
                            size: size == .small ? 9.5 : 10.5,
                            weight: .medium,
                            design: .monospaced,
                            color: mutedTextCol,
                            minimumScaleFactor: 0.8,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    }
                }
            }
        }
    }
}

// MARK: - 1B. Multi-Platform Combined Single Widget (Displays 2–4 AI Platforms Together in ONE Card!)

public struct MultiPlatformQuotaCardView: View {
    public var accounts: [AIQuotaAccount]
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var now: Date

    public init(
        accounts: [AIQuotaAccount],
        theme: KIWIThemeConfiguration,
        size: KIWICardSize = .large,
        now: Date = Date()
    ) {
        self.accounts = accounts
        self.theme = theme
        self.size = size
        self.now = now
    }

    private var activeList: [AIQuotaAccount] {
        let enabled = accounts.filter(\.isEnabled)
        let pool = enabled.isEmpty ? KIWIStore.defaultSnapshot(now: now).quotaAccounts : enabled
        switch size {
        case .small, .medium:
            return Array(pool.prefix(2))
        case .large, .extraLarge:
            return Array(pool.prefix(4))
        }
    }

    public var body: some View {
        let list = activeList
        switch size {
        case .extraLarge:
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 26), GridItem(.flexible(), spacing: 26)],
                spacing: 20
            ) {
                ForEach(list) { acc in
                    SinglePlatformQuotaView(
                        account: acc,
                        theme: theme,
                        size: .medium,
                        dotOverride: KIWIDesignTokens.stdDotSize,
                        gapOverride: KIWIDesignTokens.stdDotGap,
                        rowSpacing: 12,
                        isStackedRow: false,
                        now: now
                    )
                    .frame(height: theme.showQuotaResetTime ? 90 : 76)
                }
            }

        case .medium, .small:
            // Fits 2 platforms cleanly inside one Medium widget with every row's matrix aligned to exact 50% centerline!
            VStack(spacing: 11) {
                ForEach(Array(list.enumerated()), id: \.element.id) { idx, acc in
                    SinglePlatformQuotaView(
                        account: acc,
                        theme: theme,
                        size: .small,
                        dotOverride: KIWIDesignTokens.compactDotSize,
                        gapOverride: KIWIDesignTokens.compactDotGap,
                        rowSpacing: 7,
                        isStackedRow: true,
                        now: now
                    )
                    if idx < list.count - 1 {
                        Rectangle()
                            .fill(Color.white.opacity(0.09))
                            .frame(height: 0.75)
                    }
                }
            }

        case .large:
            let useCompact = list.count >= 4
            let rowDot = useCompact ? KIWIDesignTokens.compactDotSize : KIWIDesignTokens.stdDotSize
            let rowGap = useCompact ? KIWIDesignTokens.compactDotGap : KIWIDesignTokens.stdDotGap

            VStack(spacing: useCompact ? 13 : 16) {
                ForEach(Array(list.enumerated()), id: \.element.id) { idx, acc in
                    SinglePlatformQuotaView(
                        account: acc,
                        theme: theme,
                        size: .medium,
                        dotOverride: rowDot,
                        gapOverride: rowGap,
                        rowSpacing: useCompact ? 8 : 11,
                        isStackedRow: true,
                        now: now
                    )
                    if idx < list.count - 1 {
                        Rectangle()
                            .fill(Color.white.opacity(0.09))
                            .frame(height: 0.75)
                    }
                }
            }
        }
    }
}

// MARK: - Unified Quota Wrapper (Supports Both Standalone Single-Platform & Combined Multi-Platform Modes)

public struct QuotaWidgetContentView: View {
    public var accounts: [AIQuotaAccount]
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var selectedPlatform: AIQuotaPlatform?
    public var multiPlatform: Bool
    public var slotIndex: Int
    public var now: Date

    public init(
        accounts: [AIQuotaAccount],
        theme: KIWIThemeConfiguration,
        size: KIWICardSize,
        selectedPlatform: AIQuotaPlatform? = nil,
        multiPlatform: Bool = false,
        slotIndex: Int = 1,
        now: Date = Date()
    ) {
        self.accounts = accounts
        self.theme = theme
        self.size = size
        self.selectedPlatform = selectedPlatform
        self.multiPlatform = multiPlatform
        self.slotIndex = max(1, slotIndex)
        self.now = now
    }

    private var targetAccount: AIQuotaAccount {
        if let selectedPlatform {
            let candidates = accounts.filter { $0.platform == selectedPlatform }
            let enabledList = candidates.filter(\.isEnabled)
            let pool = enabledList.isEmpty ? candidates : enabledList
            if !pool.isEmpty {
                if slotIndex > 1 {
                    let clamped = min(slotIndex - 1, pool.count - 1)
                    return pool[clamped]
                }
                if let liveFirst = pool.first(where: \.hasRealData), pool.count == 1 {
                    return liveFirst
                }
                return pool[0]
            }
        }
        let enabledAll = accounts.filter(\.isEnabled)
        if !enabledAll.isEmpty {
            let clamped = min(slotIndex - 1, enabledAll.count - 1)
            return enabledAll[max(0, clamped)]
        }
        return accounts.first ?? KIWIStore.defaultSnapshot(now: now).quotaAccounts[0]
    }

    public var body: some View {
        if multiPlatform {
            MultiPlatformQuotaCardView(accounts: accounts, theme: theme, size: size, now: now)
        } else {
            SinglePlatformQuotaView(account: targetAccount, theme: theme, size: size, now: now)
        }
    }
}

// MARK: - 2. Countdown & Month Matrix Widget (1:1 Monochrome Pixel Pitch)

public struct CountdownMatrixContentView: View {
    public var event: CountdownEvent?
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var now: Date

    public init(event: CountdownEvent?, theme: KIWIThemeConfiguration, size: KIWICardSize, now: Date = Date()) {
        self.event = event
        self.theme = theme
        self.size = size
        self.now = now
    }

    public var body: some View {
        let metrics = CalendarService.computeTimeProgress(for: now)
        let dot: CGFloat = (size == .small) ? KIWIDesignTokens.smallDotSize : KIWIDesignTokens.stdDotSize
        let gap: CGFloat = (size == .small) ? KIWIDesignTokens.smallDotGap : KIWIDesignTokens.stdDotGap
        let activeCol: Color = theme.resolvedDotColor
        let glowCol: Color = theme.resolvedDotGlowColor

        if let event {
            let hms = event.hmsComponents(from: now)
            VStack(alignment: .leading, spacing: 14) {
                KIWIHeaderBadge(
                    title: event.title,
                    theme: theme,
                    trailingText: "\(metrics.dayOfMonth)/\(metrics.totalDaysInMonth)"
                )

                Spacer(minLength: 0)

                CenterlineMatrixBand(
                    leftText: "\(hms.days)D",
                    rightFraction: 1.0 - metrics.monthFraction,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: activeCol,
                    glowColor: glowCol,
                    glowIntensity: theme.resolvedGlowMultiplier,
                    useDotMatrixDigits: theme.useDotMatrixDigits,
                    theme: theme
                )
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                KIWIHeaderBadge(
                    title: "暂无倒计时",
                    theme: theme,
                    trailingText: "\(metrics.dayOfMonth)/\(metrics.totalDaysInMonth)"
                )

                Spacer(minLength: 0)

                CenterlineMatrixBand(
                    leftText: "--D",
                    rightFraction: 1.0 - metrics.monthFraction,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: activeCol.opacity(0.45),
                    glowColor: glowCol,
                    glowIntensity: 0.18,
                    useDotMatrixDigits: theme.useDotMatrixDigits,
                    theme: theme
                )
            }
        }
    }
}

// MARK: - 3. System CPU / Memory Telemetry Widget (Synced with Main App · Zero-Clip Header)

public struct SystemTelemetryContentView: View {
    public var telemetry: TelemetrySnapshot
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize

    public init(telemetry: TelemetrySnapshot, theme: KIWIThemeConfiguration, size: KIWICardSize) {
        self.telemetry = telemetry
        self.theme = theme
        self.size = size
    }

    public var body: some View {
        let cpuPct = Int((telemetry.cpuUsage * 100).rounded())
        let ramPct = Int((telemetry.memoryUsage * 100).rounded())
        let dot: CGFloat = (size == .small) ? KIWIDesignTokens.smallDotSize : KIWIDesignTokens.stdDotSize
        let gap: CGFloat = (size == .small) ? KIWIDesignTokens.smallDotGap : KIWIDesignTokens.stdDotGap
        let activeCol: Color = theme.resolvedDotColor
        let glowCol: Color = theme.resolvedDotGlowColor
        let isPure = (theme.style == .dotMatrixPure)
        let primaryTextCol = theme.resolvedWidgetPrimaryText.opacity(0.94)
        let textGlow: Color? = theme.hasCustomChromaticDotColor
            ? theme.resolvedDotGlowColor.opacity(0.30 * theme.dotGlowIntensity)
            : nil

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: size == .small ? 5 : 7) {
                KIWIWidgetStatusIndicator(
                    isCapsule: theme.style == .materialYou,
                    width: theme.style == .materialYou ? (size == .small ? 8 : 10) : 6,
                    height: theme.style == .materialYou ? 5 : 6,
                    color: theme.resolvedAccentColor,
                    glowColor: theme.resolvedAccentColor.opacity(0.75),
                    glowRadius: theme.style == .dotMatrixPure ? 2 : 4
                )

                KIWIWidgetTintedText(
                    size == .small ? "CPU" : "CPU · 内存",
                    size: isPure ? (size == .small ? 11.5 : 12.5) : (size == .small ? 12 : 13),
                    weight: isPure ? .bold : .semibold,
                    design: isPure ? .monospaced : .rounded,
                    color: primaryTextCol,
                    glowColor: textGlow,
                    glowRadius: textGlow == nil ? 0 : 2.8,
                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                )
                .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 4)

                telemetryRefreshPill(ramPct: ramPct)
            }

            Spacer(minLength: 0)

            CenterlineMatrixBand(
                leftText: "\(cpuPct)%",
                rightFraction: telemetry.memoryUsage,
                dotSize: dot,
                dotSpacing: gap,
                activeColor: activeCol,
                glowColor: glowCol,
                glowIntensity: theme.resolvedGlowMultiplier,
                useDotMatrixDigits: theme.useDotMatrixDigits,
                theme: theme
            )
        }
    }

    @ViewBuilder
    private func telemetryRefreshPill(ramPct: Int) -> some View {
        let isSmall = (size == .small)
        let primaryTextCol = theme.resolvedWidgetPrimaryText.opacity(0.94)
        let secondaryTextCol = theme.resolvedWidgetSecondaryText
        let pillFill: Color = theme.style == .materialYou
            ? theme.resolvedMD3Secondary.opacity(0.92)
            : Color.white.opacity(0.08)

        #if KIWI_WIDGET_EXTENSION
        Button(intent: RefreshTelemetryWidgetIntent()) {
            HStack(alignment: .center, spacing: isSmall ? 2.5 : 3.5) {
                KIWIWidgetTintedText(
                    "RAM",
                    size: isSmall ? 10 : 12,
                    weight: .medium,
                    design: .rounded,
                    color: secondaryTextCol,
                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                )
                .fixedSize(horizontal: true, vertical: false)
                KIWIWidgetTintedText(
                    "\(ramPct)%",
                    size: isSmall ? 10.5 : 12,
                    weight: .semibold,
                    design: .monospaced,
                    color: primaryTextCol,
                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                )
                .fixedSize(horizontal: true, vertical: false)
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: isSmall ? 8.5 : 10, weight: .semibold))
                    .foregroundStyle(theme.resolvedAccentColor.opacity(0.92))
            }
            .padding(.horizontal, isSmall ? 5 : 7)
            .padding(.vertical, isSmall ? 2.5 : 3)
            .background(Capsule().fill(pillFill))
        }
        .buttonStyle(.plain)
        #else
        HStack(alignment: .center, spacing: isSmall ? 3 : 4) {
            KIWIWidgetTintedText(
                "RAM",
                size: isSmall ? 10 : 12,
                weight: .medium,
                design: .rounded,
                color: secondaryTextCol,
                preserveColorInClearMode: theme.hasCustomChromaticDotColor
            )
            .fixedSize(horizontal: true, vertical: false)
            KIWIWidgetTintedText(
                "\(ramPct)%",
                size: isSmall ? 10.5 : 12,
                weight: .semibold,
                design: .monospaced,
                color: primaryTextCol,
                preserveColorInClearMode: theme.hasCustomChromaticDotColor
            )
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, theme.style == .materialYou ? (isSmall ? 5 : 7) : 0)
        .padding(.vertical, theme.style == .materialYou ? 2.5 : 0)
        .background {
            if theme.style == .materialYou {
                Capsule().fill(pillFill)
            }
        }
        #endif
    }
}

// MARK: - 3B. Luminous Dot-Matrix Clock / Time Display Widget (With Date, Day Progress & Live Dot-Matrix Seconds!)

public struct KIWILiveDotMatrixClockText: View {
    public var now: Date
    public var fontSize: CGFloat
    public var activeColor: Color
    public var glowColor: Color
    public var glowIntensity: Double
    public var useDotMatrixDigits: Bool
    public var alignment: Alignment

    public init(
        now: Date,
        fontSize: CGFloat,
        activeColor: Color,
        glowColor: Color,
        glowIntensity: Double,
        useDotMatrixDigits: Bool = true,
        alignment: Alignment = .center
    ) {
        self.now = now
        self.fontSize = fontSize
        self.activeColor = activeColor
        self.glowColor = glowColor
        self.glowIntensity = glowIntensity
        self.useDotMatrixDigits = useDotMatrixDigits
        self.alignment = alignment
    }

    /// Builds a live-ticking `HH:mm:ss` WidgetKit `Text` whose zero-padding is exact across all 24 hours.
    /// SwiftUI's `Text(timerInterval:countsDown:false, showsHours:true)` omits the hour component when
    /// elapsed time is `< 1h` (e.g., `00:48:00` renders `"48:00"` and `00:05:12` renders `"5:12"`).
    /// Clamping each regime's upper bound to its boundary second (`00:09:59`, `00:59:59`, `09:59:59`, `23:59:59`)
    /// also prevents brief digit-overflow flashes if WidgetKit switches timeline entries slightly late.
    public static func liveClockText(for now: Date) -> Text {
        let cal = Calendar.current
        let comps = cal.dateComponents([.hour, .minute, .second], from: now)
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0
        let second = comps.second ?? 0

        let floorSecond = cal.dateInterval(of: .second, for: now)?.start ?? now
        let secsSinceMidnight = TimeInterval(hour * 3600 + minute * 60 + second)
        let anchorMidnight = floorSecond.addingTimeInterval(-secsSinceMidnight)

        let prefix: String
        let segmentEndOffset: TimeInterval
        if hour == 0 {
            if minute < 10 {
                prefix = "00:0"
                segmentEndOffset = 10 * 60 - 1     // 00:09:59
            } else {
                prefix = "00:"
                segmentEndOffset = 60 * 60 - 1     // 00:59:59
            }
        } else if hour < 10 {
            prefix = "0"
            segmentEndOffset = 10 * 3600 - 1       // 09:59:59
        } else {
            prefix = ""
            segmentEndOffset = 24 * 3600 - 1       // 23:59:59
        }

        let segmentEnd = anchorMidnight.addingTimeInterval(segmentEndOffset)
        let timer = Text(timerInterval: anchorMidnight...segmentEnd, countsDown: false, showsHours: true)
        return prefix.isEmpty ? timer : (Text(prefix) + timer)
    }

    public var body: some View {
        let strength = min(max(glowIntensity, 0.0), 1.45)
        let wideR = max(3.2, fontSize * 0.20)
        let tightR = max(1.4, fontSize * 0.07)
        #if KIWI_WIDGET_EXTENSION
        Self.liveClockText(for: now)
            .font(KIWIDotFontRegistrar.font(size: fontSize, useDotMatrix: useDotMatrixDigits))
            .monospacedDigit()
            .multilineTextAlignment(alignment == .center ? .center : .leading)
            .lineLimit(1)
            .minimumScaleFactor(0.40)
            .foregroundStyle(activeColor)
            .widgetAccentable(true)
            .shadow(color: glowColor.opacity(min(0.85, 0.62 * strength)), radius: tightR)
            .shadow(color: glowColor.opacity(min(0.76, 0.48 * strength)), radius: wideR)
            .frame(maxWidth: .infinity, alignment: alignment)
        #else
        Self.liveClockText(for: now)
            .font(KIWIDotFontRegistrar.font(size: fontSize, useDotMatrix: useDotMatrixDigits))
            .monospacedDigit()
            .multilineTextAlignment(alignment == .center ? .center : .leading)
            .lineLimit(1)
            .minimumScaleFactor(0.40)
            .foregroundStyle(activeColor)
            .shadow(color: glowColor.opacity(min(0.85, 0.62 * strength)), radius: tightR)
            .shadow(color: glowColor.opacity(min(0.76, 0.48 * strength)), radius: wideR)
            .frame(maxWidth: .infinity, alignment: alignment)
        #endif
    }
}

// MARK: - Sharp Vector Dot-Matrix Clock Text for Non-Seconds (`HH:mm`) & Live-Seconds Parity

public struct KIWIDotMatrixClockHMText: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var timeText: String
    public var fontSize: CGFloat
    public var activeColor: Color
    public var accentPunctuationColor: Color?
    public var glowColor: Color
    public var glowIntensity: Double
    public var useDotMatrixDigits: Bool
    public var alignment: Alignment

    public init(
        timeText: String,
        fontSize: CGFloat,
        activeColor: Color,
        accentPunctuationColor: Color? = nil,
        glowColor: Color,
        glowIntensity: Double,
        useDotMatrixDigits: Bool = true,
        alignment: Alignment = .center
    ) {
        self.timeText = timeText
        self.fontSize = fontSize
        self.activeColor = activeColor
        self.accentPunctuationColor = accentPunctuationColor
        self.glowColor = glowColor
        self.glowIntensity = glowIntensity
        self.useDotMatrixDigits = useDotMatrixDigits
        self.alignment = alignment
    }

    private var styledVectorText: Text {
        let punctCol = accentPunctuationColor ?? activeColor
        let parts = timeText.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 2 {
            return Text(String(parts[0]))
                + Text(":").foregroundColor(punctCol)
                + Text(String(parts[1]))
        } else if parts.count == 3 {
            return Text(String(parts[0]))
                + Text(":").foregroundColor(punctCol)
                + Text(String(parts[1]))
                + Text(":").foregroundColor(punctCol)
                + Text(String(parts[2]))
        }
        return Text(timeText)
    }

    public var body: some View {
        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor {
            let rendered = KIWIWidgetBitmapRenderer.renderDotFontClockText(
                timeText,
                fontSize: fontSize,
                useDotMatrix: useDotMatrixDigits,
                activeColor: activeColor,
                accentPunctuationColor: accentPunctuationColor,
                glowColor: glowColor,
                glowIntensity: glowIntensity
            )
            Image(uiImage: rendered.image)
                .widgetAccentedRenderingMode(.fullColor)
                .padding(-rendered.pad)
                .frame(maxWidth: .infinity, alignment: alignment)
                .accessibilityLabel(timeText)
        } else {
            vectorTextBody
        }
        #else
        vectorTextBody
        #endif
    }

    private var vectorTextBody: some View {
        let strength = min(max(glowIntensity, 0.0), 1.45)
        let wideR = max(3.2, fontSize * 0.19)
        let tightR = max(1.4, fontSize * 0.065)
        return styledVectorText
            .font(KIWIDotFontRegistrar.font(size: fontSize, useDotMatrix: useDotMatrixDigits))
            .monospacedDigit()
            .multilineTextAlignment(alignment == .center ? .center : .leading)
            .lineLimit(1)
            .minimumScaleFactor(0.45)
            .foregroundStyle(activeColor)
            .shadow(color: glowColor.opacity(min(0.86, 0.62 * strength)), radius: tightR)
            .shadow(color: glowColor.opacity(min(0.76, 0.46 * strength)), radius: wideR)
            .frame(maxWidth: .infinity, alignment: alignment)
    }
}

public struct ClockMatrixContentView: View {
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var now: Date

    public init(theme: KIWIThemeConfiguration, size: KIWICardSize, now: Date = Date()) {
        self.theme = theme
        self.size = size
        self.now = now
    }

    public var body: some View {
        let showSecs = theme.showClockSeconds
        let hmStr = CalendarService.clockTimeString(for: now)
        let hmsStr = CalendarService.clockTimeWithSecondsString(for: now)
        let dateStr = CalendarService.fullDateHeaderTitle(for: now, compact: size == .small)
        let weekdayCN = CalendarService.weekdayCNTitle(for: now)
        let metrics = CalendarService.computeTimeProgress(for: now)
        let dayPct = Int((metrics.dayFraction * 100).rounded())
        let activeCol: Color = theme.resolvedDotColor
        let punctCol: Color = theme.resolvedPunctuationColor
        let glowCol: Color = theme.resolvedDotGlowColor

        switch size {
        case .small:
            VStack(alignment: .leading, spacing: showSecs ? 8 : 10) {
                KIWIHeaderBadge(
                    title: dateStr,
                    theme: theme,
                    trailingText: weekdayCN
                )

                Spacer(minLength: 0)

                GeometryReader { geo in
                    #if KIWI_WIDGET_EXTENSION
                    if showSecs {
                        // 5.60 * fontSize = exact width of 8-char "HH:mm:ss" in KIWIDotMatrix.ttf
                        let fitFont = max(14, min((geo.size.width * 0.96) / 5.60, 22))
                        KIWILiveDotMatrixClockText(
                            now: now,
                            fontSize: fitFont,
                            activeColor: activeCol,
                            glowColor: glowCol,
                            glowIntensity: theme.resolvedGlowMultiplier,
                            useDotMatrixDigits: theme.useDotMatrixDigits,
                            alignment: .center
                        )
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
                    } else {
                        // 3.564 * fontSize = exact width of 5-char "HH:mm" in KIWIDotMatrix.ttf
                        let fitFont = max(18, min((geo.size.width * 0.92) / 3.564, (geo.size.height * 0.92) / 0.862, 34))
                        KIWIDotMatrixClockHMText(
                            timeText: hmStr,
                            fontSize: fitFont,
                            activeColor: activeCol,
                            accentPunctuationColor: punctCol,
                            glowColor: glowCol,
                            glowIntensity: theme.resolvedGlowMultiplier,
                            useDotMatrixDigits: theme.useDotMatrixDigits,
                            alignment: .center
                        )
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
                    }
                    #else
                    if showSecs {
                        let fitFont = max(14, min((geo.size.width * 0.96) / 5.60, 22))
                        KIWIDotMatrixClockHMText(
                            timeText: hmsStr,
                            fontSize: fitFont,
                            activeColor: activeCol,
                            accentPunctuationColor: punctCol,
                            glowColor: glowCol,
                            glowIntensity: theme.resolvedGlowMultiplier,
                            useDotMatrixDigits: theme.useDotMatrixDigits,
                            alignment: .center
                        )
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
                    } else {
                        let fitFont = max(18, min((geo.size.width * 0.92) / 3.564, (geo.size.height * 0.92) / 0.862, 34))
                        KIWIDotMatrixClockHMText(
                            timeText: hmStr,
                            fontSize: fitFont,
                            activeColor: activeCol,
                            accentPunctuationColor: punctCol,
                            glowColor: glowCol,
                            glowIntensity: theme.resolvedGlowMultiplier,
                            useDotMatrixDigits: theme.useDotMatrixDigits,
                            alignment: .center
                        )
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
                    }
                    #endif
                }
                .frame(height: 30)

                Spacer(minLength: 0)

                HStack(alignment: .center, spacing: 6) {
                    KIWIWidgetTintedText(
                        "DAY",
                        size: 9.5,
                        weight: .semibold,
                        design: .monospaced,
                        color: theme.resolvedWidgetMutedText,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                    KIWIWidgetCapsuleBar(
                        fraction: metrics.dayFraction,
                        height: theme.style == .materialYou ? 5.0 : 3.5,
                        activeColor: activeCol.opacity(0.92),
                        trackColor: theme.style == .materialYou ? theme.resolvedMD3Secondary : Color.white.opacity(0.12)
                    )
                    KIWIWidgetTintedText(
                        "\(dayPct)%",
                        size: 9.5,
                        weight: .semibold,
                        design: .monospaced,
                        color: theme.resolvedWidgetPrimaryText.opacity(0.86),
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                }
            }

        default:
            VStack(alignment: .leading, spacing: 14) {
                KIWIHeaderBadge(
                    title: dateStr,
                    theme: theme,
                    trailingLabel: weekdayCN,
                    trailingText: "DAY \(dayPct)%"
                )

                Spacer(minLength: 0)

                GeometryReader { geo in
                    let leftFraction: CGFloat = showSecs ? 0.58 : 0.54
                    let halfW = max(36, geo.size.width * leftFraction)
                    let rightW = max(24, geo.size.width - halfW - 10)

                    HStack(alignment: .center, spacing: 10) {
                        #if KIWI_WIDGET_EXTENSION
                        if showSecs {
                            let fitFont = max(16, min((halfW * 0.96) / 5.60, 32))
                            KIWILiveDotMatrixClockText(
                                now: now,
                                fontSize: fitFont,
                                activeColor: activeCol,
                                glowColor: glowCol,
                                glowIntensity: theme.resolvedGlowMultiplier,
                                useDotMatrixDigits: theme.useDotMatrixDigits,
                                alignment: .leading
                            )
                            .frame(width: halfW, height: KIWIDesignTokens.stdMatrixHeight, alignment: .leading)
                        } else {
                            let fitFont = max(22, min((halfW * 0.94) / 3.564, (KIWIDesignTokens.stdMatrixHeight * 1.02) / 0.862, 42))
                            KIWIDotMatrixClockHMText(
                                timeText: hmStr,
                                fontSize: fitFont,
                                activeColor: activeCol,
                                accentPunctuationColor: punctCol,
                                glowColor: glowCol,
                                glowIntensity: theme.resolvedGlowMultiplier,
                                useDotMatrixDigits: theme.useDotMatrixDigits,
                                alignment: .leading
                            )
                            .frame(width: halfW, height: KIWIDesignTokens.stdMatrixHeight, alignment: .leading)
                        }
                        #else
                        if showSecs {
                            let fitFont = max(16, min((halfW * 0.96) / 5.60, 32))
                            KIWIDotMatrixClockHMText(
                                timeText: hmsStr,
                                fontSize: fitFont,
                                activeColor: activeCol,
                                accentPunctuationColor: punctCol,
                                glowColor: glowCol,
                                glowIntensity: theme.resolvedGlowMultiplier,
                                useDotMatrixDigits: theme.useDotMatrixDigits,
                                alignment: .leading
                            )
                            .frame(width: halfW, height: KIWIDesignTokens.stdMatrixHeight, alignment: .leading)
                        } else {
                            let fitFont = max(22, min((halfW * 0.94) / 3.564, (KIWIDesignTokens.stdMatrixHeight * 1.02) / 0.862, 42))
                            KIWIDotMatrixClockHMText(
                                timeText: hmStr,
                                fontSize: fitFont,
                                activeColor: activeCol,
                                accentPunctuationColor: punctCol,
                                glowColor: glowCol,
                                glowIntensity: theme.resolvedGlowMultiplier,
                                useDotMatrixDigits: theme.useDotMatrixDigits,
                                alignment: .leading
                            )
                            .frame(width: halfW, height: KIWIDesignTokens.stdMatrixHeight, alignment: .leading)
                        }
                        #endif

                        if theme.style == .materialYou {
                            KIWIProgressBar(
                                progress: metrics.dayFraction,
                                theme: theme,
                                tint: activeCol,
                                height: 12
                            )
                            .frame(width: rightW, alignment: .leading)
                        } else {
                            FullSpanWeeklyDotMatrix(
                                remainingFraction: metrics.dayFraction,
                                dotSize: KIWIDesignTokens.stdDotSize,
                                dotSpacing: KIWIDesignTokens.stdDotGap,
                                activeColor: activeCol,
                                glowColor: glowCol,
                                glowIntensity: theme.resolvedGlowMultiplier,
                                inactiveOpacity: theme.style == .dotMatrixPure ? 0.20 : 0.14
                            )
                            .frame(width: rightW, alignment: .leading)
                        }
                    }
                }
                .frame(height: KIWIDesignTokens.stdMatrixHeight)
            }
        }
    }
}

// MARK: - 3C. Pure Minimalist Time-Only Widget (Razor-Sharp KIWIDotMatrix.ttf Vector + True Live Seconds!)

public struct PureTimeMatrixContentView: View {
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var now: Date

    public init(theme: KIWIThemeConfiguration, size: KIWICardSize, now: Date = Date()) {
        self.theme = theme
        self.size = size
        self.now = now
    }

    public var body: some View {
        let showSecs = theme.showClockSeconds
        let hmStr = CalendarService.clockTimeString(for: now)
        let hmsStr = CalendarService.clockTimeWithSecondsString(for: now)
        let activeCol = theme.resolvedDotColor
        let punctCol = theme.resolvedPunctuationColor
        let glowCol = theme.resolvedDotGlowColor

        GeometryReader { geo in
            let isCompact = (geo.size.width < 180)
            #if KIWI_WIDGET_EXTENSION
            if showSecs {
                let fontByW = (geo.size.width * (isCompact ? 0.94 : 0.88)) / 5.60
                let fontByH = (geo.size.height * 0.62) / 0.862
                let fitFont = max(14, min(fontByW, fontByH, isCompact ? 24 : 46))

                KIWILiveDotMatrixClockText(
                    now: now,
                    fontSize: fitFont,
                    activeColor: activeCol,
                    glowColor: glowCol,
                    glowIntensity: theme.resolvedGlowMultiplier,
                    useDotMatrixDigits: theme.useDotMatrixDigits,
                    alignment: .center
                )
                .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
            } else {
                let fontByW = (geo.size.width * (isCompact ? 0.92 : 0.86)) / 3.564
                let fontByH = (geo.size.height * 0.64) / 0.862
                let fitFont = max(20, min(fontByW, fontByH, isCompact ? 38 : 66))

                KIWIDotMatrixClockHMText(
                    timeText: hmStr,
                    fontSize: fitFont,
                    activeColor: activeCol,
                    accentPunctuationColor: punctCol,
                    glowColor: glowCol,
                    glowIntensity: theme.resolvedGlowMultiplier,
                    useDotMatrixDigits: theme.useDotMatrixDigits,
                    alignment: .center
                )
                .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
            }
            #else
            if showSecs {
                let fontByW = (geo.size.width * (isCompact ? 0.94 : 0.88)) / 5.60
                let fontByH = (geo.size.height * 0.62) / 0.862
                let fitFont = max(14, min(fontByW, fontByH, isCompact ? 24 : 46))

                KIWIDotMatrixClockHMText(
                    timeText: hmsStr,
                    fontSize: fitFont,
                    activeColor: activeCol,
                    accentPunctuationColor: punctCol,
                    glowColor: glowCol,
                    glowIntensity: theme.resolvedGlowMultiplier,
                    useDotMatrixDigits: theme.useDotMatrixDigits,
                    alignment: .center
                )
                .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
            } else {
                let fontByW = (geo.size.width * (isCompact ? 0.92 : 0.86)) / 3.564
                let fontByH = (geo.size.height * 0.64) / 0.862
                let fitFont = max(20, min(fontByW, fontByH, isCompact ? 38 : 66))

                KIWIDotMatrixClockHMText(
                    timeText: hmStr,
                    fontSize: fitFont,
                    activeColor: activeCol,
                    accentPunctuationColor: punctCol,
                    glowColor: glowCol,
                    glowIntensity: theme.resolvedGlowMultiplier,
                    useDotMatrixDigits: theme.useDotMatrixDigits,
                    alignment: .center
                )
                .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
            }
            #endif
        }
    }
}

// MARK: - 3D. Custom Dot-Matrix Text Banner Widget (5×7 Phosphor Glow Custom Message)

public struct DotTextMatrixContentView: View {
    public var text: String
    public var subtitle: String
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize

    public init(
        text: String,
        subtitle: String = "",
        theme: KIWIThemeConfiguration,
        size: KIWICardSize
    ) {
        self.text = text
        self.subtitle = subtitle
        self.theme = theme
        self.size = size
    }

    private var lines: [String] {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = cleaned.isEmpty ? "KIWI" : cleaned.uppercased()
        let explicitLines = source
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if explicitLines.count >= 2 {
            return Array(explicitLines.prefix(2))
        }
        let single = explicitLines.first ?? "KIWI"
        if (size == .small && single.count > 6) || single.count > 11 {
            let words = single.split(separator: " ").map(String.init)
            if words.count >= 2 {
                let mid = max(1, words.count / 2)
                return [
                    words.prefix(mid).joined(separator: " "),
                    words.dropFirst(mid).joined(separator: " ")
                ]
            }
        }
        return [single]
    }

    public var body: some View {
        let renderedLines = lines
        let activeCol = theme.resolvedDotColor
        let punctCol = theme.resolvedPunctuationColor
        let glowCol = theme.resolvedDotGlowColor
        let inactiveOp: Double = theme.style == .dotMatrixPure ? 0.12 : 0.075
        let trimmedSub = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let showHeader = !trimmedSub.isEmpty && size != .small

        VStack(alignment: .leading, spacing: showHeader ? 8 : 0) {
            if showHeader {
                KIWIHeaderBadge(
                    title: trimmedSub,
                    theme: theme,
                    trailingText: "MATRIX"
                )
            }

            GeometryReader { geo in
                let maxChars = max(1, renderedLines.map(\.count).max() ?? 4)
                // Each 5×7 character + gap occupies ~7.45 * dot horizontally
                let horizUnits = max(20.0, CGFloat(maxChars) * 7.45)
                let vertUnits = CGFloat(renderedLines.count) * 9.2 + CGFloat(max(0, renderedLines.count - 1)) * 2.8
                let dotByW = (geo.size.width * 0.90) / horizUnits
                let dotByH = (geo.size.height * (showHeader ? 0.84 : 0.72)) / vertUnits
                let capDot: CGFloat = (size == .small) ? 4.4 : 5.8
                let dot = max(1.85, min(dotByW, dotByH, capDot))
                let gap = dot * 0.36

                VStack(alignment: .center, spacing: dot * 2.2) {
                    ForEach(Array(renderedLines.enumerated()), id: \.offset) { _, line in
                        DotMatrixText(
                            line,
                            dotSize: dot,
                            dotSpacing: gap,
                            activeColor: activeCol,
                            accentPunctuationColor: punctCol,
                            glowColor: glowCol,
                            glowIntensity: theme.resolvedGlowMultiplier,
                            inactiveOpacity: inactiveOp,
                            enabled: theme.useDotMatrixDigits,
                            glow: true
                        )
                        .fixedSize()
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
            }
        }
    }
}

// MARK: - 3E. Minimal Battery Widget (Luminous Glowing Slab + 0/50/100 Scale + Remaining Hours)

public struct MinimalBatteryContentView: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var telemetry: TelemetrySnapshot
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize

    public init(telemetry: TelemetrySnapshot, theme: KIWIThemeConfiguration, size: KIWICardSize) {
        self.telemetry = telemetry
        self.theme = theme
        self.size = size
    }

    private var slabColor: Color {
        switch theme.dotColor {
        case .auto:
            return theme.style == .materialYou ? theme.accent.primaryColor : .white
        case .pureWhite:
            return .white
        default:
            return theme.resolvedDotColor
        }
    }

    private var haloColor: Color {
        switch theme.dotColor {
        case .auto:
            return theme.style == .materialYou ? theme.accent.primaryColor : .white
        case .pureWhite:
            return .white
        default:
            return theme.resolvedDotGlowColor
        }
    }

    private func statusHeadline(pct: Int) -> String {
        if telemetry.isCharging {
            return pct >= 100 ? "已充满" : "充电中..."
        }
        return "未充电..."
    }

    private func subtitleReadout(clamped: Double, pct: Int) -> String {
        if telemetry.isCharging {
            if pct >= 100 {
                return "100% • Full"
            }
            let hoursToFull = max(0.1, (1.0 - clamped) * 1.55)
            return String(format: "%d%% • %.1fH full", pct, hoursToFull)
        } else {
            // Calibrated to ~23.06H mixed endurance so 85% -> "85% • 19.6H left"
            let hoursLeft = max(0.1, clamped * 23.06)
            return String(format: "%d%% • %.1fH left", pct, hoursLeft)
        }
    }

    public var body: some View {
        let clamped = min(max(telemetry.batteryLevel, 0.0), 1.0)
        let pct = Int((clamped * 100.0).rounded())
        let isSmall = (size == .small)
        let barHeight: CGFloat = isSmall ? 35 : 40
        let barRadius: CGFloat = isSmall ? 10.5 : 12.0
        let glowStrength = max(0.55, theme.resolvedGlowMultiplier)
        let primaryTextCol = theme.resolvedWidgetPrimaryText
        let statusCol = telemetry.isCharging ? primaryTextCol.opacity(0.88) : theme.resolvedWidgetSecondaryText
        let scaleCol = theme.resolvedWidgetMutedText
        let boltCol = telemetry.isCharging ? slabColor.opacity(0.95) : theme.resolvedWidgetMutedText
        let textGlow: Color? = theme.hasCustomChromaticDotColor
            ? haloColor.opacity(0.30 * theme.dotGlowIntensity)
            : nil

        VStack(alignment: .leading, spacing: 0) {
            // Top-Left Status & Remaining Hours Block
            VStack(alignment: .leading, spacing: isSmall ? 3.5 : 4.5) {
                HStack(alignment: .center, spacing: 4.5) {
                    #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
                    if widgetRenderingMode != .fullColor,
                       let symImg = KIWIWidgetBitmapRenderer.renderSymbol(
                           systemName: telemetry.isCharging ? "bolt.fill" : "bolt.slash",
                           pointSize: isSmall ? 11 : 12,
                           weight: .medium,
                           color: boltCol
                       ) {
                        Image(uiImage: symImg)
                            .widgetAccentedRenderingMode(.fullColor)
                    } else {
                        Image(systemName: telemetry.isCharging ? "bolt.fill" : "bolt.slash")
                            .font(.system(size: isSmall ? 11 : 12, weight: .medium))
                            .foregroundStyle(boltCol)
                    }
                    #else
                    Image(systemName: telemetry.isCharging ? "bolt.fill" : "bolt.slash")
                        .font(.system(size: isSmall ? 11 : 12, weight: .medium))
                        .foregroundStyle(boltCol)
                    #endif

                    KIWIWidgetTintedText(
                        statusHeadline(pct: pct),
                        size: isSmall ? 12 : 13,
                        weight: .medium,
                        design: .default,
                        color: statusCol,
                        minimumScaleFactor: 0.75,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                }

                KIWIWidgetTintedText(
                    subtitleReadout(clamped: clamped, pct: pct),
                    size: isSmall ? 13 : 14.5,
                    weight: .medium,
                    design: .default,
                    color: primaryTextCol.opacity(0.95),
                    glowColor: textGlow,
                    glowRadius: textGlow == nil ? 0 : 2.8,
                    monospacedDigits: true,
                    minimumScaleFactor: 0.72,
                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                )
            }

            Spacer(minLength: isSmall ? 8 : 10)

            // Bottom Scale (0 / 50 / 100) + Luminous Glowing Slab Bar
            VStack(alignment: .leading, spacing: isSmall ? 5.5 : 6.5) {
                HStack(spacing: 0) {
                    KIWIWidgetTintedText("0", size: isSmall ? 10 : 10.5, weight: .medium, design: .monospaced, color: scaleCol, preserveColorInClearMode: theme.hasCustomChromaticDotColor)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 4)
                    KIWIWidgetTintedText("100", size: isSmall ? 10 : 10.5, weight: .medium, design: .monospaced, color: scaleCol, preserveColorInClearMode: theme.hasCustomChromaticDotColor)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .overlay {
                    KIWIWidgetTintedText("50", size: isSmall ? 10 : 10.5, weight: .medium, design: .monospaced, color: scaleCol, preserveColorInClearMode: theme.hasCustomChromaticDotColor)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .scaleEffect(x: 0.90, y: 1.04, anchor: .center)

                GeometryReader { geo in
                    let trackW = max(24, geo.size.width)
                    let activeW = clamped <= 0.005
                        ? 0
                        : min(trackW, max(barRadius * 1.45, trackW * clamped))

                    if theme.style == .dotMatrixPure {
                        FullSpanWeeklyDotMatrix(
                            remainingFraction: clamped,
                            dotSize: isSmall ? 3.2 : 3.8,
                            dotSpacing: isSmall ? 1.4 : 1.6,
                            activeColor: slabColor,
                            glowColor: haloColor,
                            glowIntensity: glowStrength,
                            inactiveOpacity: 0.18
                        )
                        .frame(width: trackW, height: barHeight, alignment: .center)
                    } else {
                        let effectiveBarRadius: CGFloat = theme.style == .materialYou ? (barHeight * 0.5) : barRadius
                        let trackFill: Color = theme.style == .materialYou
                            ? theme.resolvedMD3Secondary.opacity(0.92)
                            : Color.white.opacity(0.11)

                        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
                        if widgetRenderingMode != .fullColor {
                            let rendered = KIWIWidgetBitmapRenderer.renderBatterySlab(
                                trackW: trackW,
                                barHeight: barHeight,
                                barRadius: effectiveBarRadius,
                                clamped: clamped,
                                slabColor: slabColor,
                                haloColor: haloColor,
                                trackColor: trackFill,
                                glowStrength: glowStrength
                            )
                            Image(uiImage: rendered.image)
                                .resizable()
                                .interpolation(.high)
                                .widgetAccentedRenderingMode(.fullColor)
                                .frame(width: trackW + rendered.pad * 2, height: barHeight + rendered.pad * 2)
                                .padding(-rendered.pad)
                        } else {
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: effectiveBarRadius, style: .continuous)
                                    .fill(trackFill)
                                    .frame(width: trackW, height: barHeight)

                                if activeW > 0 {
                                    RoundedRectangle(cornerRadius: effectiveBarRadius, style: .continuous)
                                        .fill(slabColor)
                                        .frame(width: activeW, height: barHeight)
                                        .shadow(
                                            color: haloColor.opacity(0.42 * glowStrength),
                                            radius: isSmall ? 8 : 10,
                                            x: 0,
                                            y: 0
                                        )
                                        .shadow(
                                            color: haloColor.opacity(0.24 * glowStrength),
                                            radius: 3,
                                            x: 0,
                                            y: 0
                                        )
                                }

                                Capsule()
                                    .fill(
                                        clamped >= 0.51
                                            ? Color.black.opacity(0.14)
                                            : Color.white.opacity(0.18)
                                    )
                                    .frame(width: 1.5, height: barHeight * 0.64)
                                    .position(x: trackW * 0.5, y: barHeight * 0.5)
                            }
                        }
                        #else
                        ZStack(alignment: .leading) {
                            // Unfilled 0..100 dark translucent or MD3 tonal track
                            RoundedRectangle(cornerRadius: effectiveBarRadius, style: .continuous)
                                .fill(trackFill)
                                .frame(width: trackW, height: barHeight)

                            if activeW > 0 {
                                // Crisp luminous solid foreground slab with GPU-fast analytical optical bloom
                                // (replaces two expensive Gaussian `.blur()` offscreen passes for 120fps scrolling!)
                                RoundedRectangle(cornerRadius: effectiveBarRadius, style: .continuous)
                                    .fill(slabColor)
                                    .frame(width: activeW, height: barHeight)
                                    .shadow(
                                        color: haloColor.opacity(0.42 * glowStrength),
                                        radius: isSmall ? 8 : 10,
                                        x: 0,
                                        y: 0
                                    )
                                    .shadow(
                                        color: haloColor.opacity(0.24 * glowStrength),
                                        radius: 3,
                                        x: 0,
                                        y: 0
                                    )
                            }

                            // Center 50% vertical hairline marker inside the bar
                            Capsule()
                                .fill(
                                    clamped >= 0.51
                                        ? Color.black.opacity(0.14)
                                        : Color.white.opacity(0.18)
                                )
                                .frame(width: 1.5, height: barHeight * 0.64)
                                .position(x: trackW * 0.5, y: barHeight * 0.5)
                        }
                        #endif
                    }
                }
                .frame(height: barHeight)
            }
            .padding(.bottom, 2)
        }
    }
}

// MARK: - 3F. 9-Hour Work Countdown Widget (Tap to Start 9H · Live Ticking Readout + Reset)

public struct WorkTimerContentView: View {
    public var workTimer: WorkTimerState
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var now: Date

    public init(
        workTimer: WorkTimerState,
        theme: KIWIThemeConfiguration,
        size: KIWICardSize,
        now: Date = Date()
    ) {
        self.workTimer = workTimer
        self.theme = theme
        self.size = size
        self.now = now
    }

    public var body: some View {
        let activeCol = theme.resolvedDotColor
        let punctCol = theme.resolvedPunctuationColor
        let glowCol = theme.resolvedDotGlowColor
        let accentCol = theme.resolvedAccentColor
        let glowStrength = theme.resolvedGlowMultiplier
        let primaryTextCol = theme.resolvedWidgetPrimaryText.opacity(0.94)
        let secondaryTextCol = theme.resolvedWidgetSecondaryText
        let mutedTextCol = theme.resolvedWidgetMutedText
        let textGlow: Color? = theme.hasCustomChromaticDotColor
            ? glowCol.opacity(0.30 * theme.dotGlowIntensity)
            : nil
        let isPure = (theme.style == .dotMatrixPure)
        let isCounting = workTimer.isActivelyCounting(at: now)
        let isDone = workTimer.isFinished(at: now)
        let remFraction = workTimer.remainingFraction(at: now)

        switch size {
        case .small:
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .center, spacing: 5) {
                    KIWIWidgetStatusIndicator(
                        isCapsule: theme.style == .materialYou,
                        width: theme.style == .materialYou ? 9 : 6,
                        height: theme.style == .materialYou ? 5 : 6,
                        color: isCounting ? accentCol : accentCol.opacity(0.38),
                        glowColor: isCounting ? accentCol.opacity(0.75) : nil,
                        glowRadius: 3.5
                    )

                    KIWIWidgetTintedText(
                        isCounting ? "工作中" : (isDone ? "已满 \(workTimer.durationLabelShort)" : "工作 \(workTimer.durationLabelShort)"),
                        size: isPure ? 11.5 : 12,
                        weight: isPure ? .bold : .semibold,
                        design: isPure ? .monospaced : .rounded,
                        color: primaryTextCol,
                        glowColor: textGlow,
                        glowRadius: textGlow == nil ? 0 : 2.6,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )

                    Spacer(minLength: 2)

                    if isCounting {
                        Button(intent: ResetWorkTimerIntent()) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(secondaryTextCol)
                                .padding(4.5)
                                .background(Circle().fill(Color.white.opacity(0.10)))
                        }
                        .buttonStyle(.plain)
                    } else {
                        KIWIWidgetTintedText(
                            workTimer.initialFormattedHM,
                            size: 10.5,
                            weight: .semibold,
                            design: .monospaced,
                            color: mutedTextCol,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    }
                }

                Spacer(minLength: 0)

                if isCounting, let start = workTimer.startDate, let end = workTimer.targetEndDate {
                    #if KIWI_WIDGET_EXTENSION
                    Text(timerInterval: start...end, countsDown: true, showsHours: true)
                        .font(.system(size: 21, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(activeCol)
                        .widgetAccentable(true)
                        .shadow(color: glowCol.opacity(min(0.85, 0.62 * glowStrength)), radius: 2.2)
                        .shadow(color: glowCol.opacity(min(0.76, 0.48 * glowStrength)), radius: 6.5)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    #else
                    DotMatrixText(
                        workTimer.formattedHM(at: now),
                        dotSize: 2.85,
                        dotSpacing: 1.0,
                        activeColor: activeCol,
                        accentPunctuationColor: punctCol,
                        glowColor: glowCol,
                        glowIntensity: glowStrength,
                        inactiveOpacity: 0.08,
                        enabled: theme.useDotMatrixDigits
                    )
                    .fixedSize()
                    #endif

                    Spacer(minLength: 0)

                    HStack(spacing: 6) {
                        KIWIWidgetCapsuleBar(
                            fraction: remFraction,
                            height: theme.style == .materialYou ? 5.5 : 4,
                            activeColor: accentCol,
                            trackColor: theme.style == .materialYou ? theme.resolvedMD3Secondary : Color.white.opacity(0.12)
                        )

                        if let endStr = workTimer.endClockText {
                            KIWIWidgetTintedText(
                                endStr,
                                size: 9.5,
                                weight: .semibold,
                                design: .monospaced,
                                color: secondaryTextCol,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )
                        }
                    }
                } else {
                    DotMatrixText(
                        isDone ? "00:00" : workTimer.initialFormattedHM,
                        dotSize: 2.85,
                        dotSpacing: 1.0,
                        activeColor: activeCol.opacity(isDone ? 0.95 : 0.78),
                        accentPunctuationColor: punctCol,
                        glowColor: glowCol,
                        glowIntensity: glowStrength * 0.80,
                        inactiveOpacity: 0.07,
                        enabled: theme.useDotMatrixDigits
                    )
                    .fixedSize()

                    Spacer(minLength: 0)

                    Button(intent: StartWorkTimerIntent()) {
                        HStack(spacing: 4) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 9.5, weight: .bold))
                            Text(isDone ? "再来 \(workTimer.durationLabelShort)" : "点击开始 \(workTimer.durationLabelShort)")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.black.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5.5)
                        .background(Capsule().fill(accentCol))
                    }
                    .buttonStyle(.plain)
                }
            }

        default:
            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .center, spacing: 7) {
                    KIWIWidgetStatusIndicator(
                        isCapsule: theme.style == .materialYou,
                        width: theme.style == .materialYou ? 10 : 6,
                        height: theme.style == .materialYou ? 5 : 6,
                        color: isCounting ? accentCol : accentCol.opacity(0.38),
                        glowColor: isCounting ? accentCol.opacity(0.75) : nil,
                        glowRadius: 4
                    )

                    KIWIWidgetTintedText(
                        isCounting ? "工作倒计时" : (isDone ? "已满 \(workTimer.durationLabelShort)" : "工作倒计时 · \(workTimer.durationLabelShort)"),
                        size: isPure ? 12.5 : 13,
                        weight: isPure ? .bold : .semibold,
                        design: isPure ? .monospaced : .rounded,
                        color: primaryTextCol,
                        glowColor: textGlow,
                        glowRadius: textGlow == nil ? 0 : 2.8,
                        minimumScaleFactor: 0.76,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                    .layoutPriority(1)

                    Spacer(minLength: 4)

                    if isCounting {
                        if let endStr = workTimer.endClockText {
                            KIWIWidgetTintedText(
                                "下班 \(endStr)",
                                size: 12,
                                weight: .semibold,
                                design: .monospaced,
                                color: accentCol,
                                minimumScaleFactor: 0.75,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )
                        }
                        Button(intent: ResetWorkTimerIntent()) {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.system(size: 9.5, weight: .bold))
                                KIWIWidgetTintedText(
                                    "重置",
                                    size: 10.5,
                                    weight: .semibold,
                                    design: .rounded,
                                    color: primaryTextCol.opacity(0.82),
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )
                            }
                            .foregroundStyle(primaryTextCol.opacity(0.82))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                        }
                        .buttonStyle(.plain)
                    } else {
                        KIWIWidgetTintedText(
                            workTimer.initialFormattedHMS,
                            size: 12,
                            weight: .semibold,
                            design: .monospaced,
                            color: mutedTextCol,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    }
                }

                Spacer(minLength: 0)

                if isCounting, let start = workTimer.startDate, let end = workTimer.targetEndDate {
                    GeometryReader { geo in
                        let halfW = max(36, geo.size.width * 0.54)
                        let rightW = max(28, geo.size.width - halfW)
                        let workDot = max(1.15, min(2.75, (halfW - 10) / 55.2))
                        let workGap = workDot * 0.36
                        HStack(alignment: .center, spacing: 0) {
                            #if KIWI_WIDGET_EXTENSION
                            Text(timerInterval: start...end, countsDown: true, showsHours: true)
                                .font(.system(size: 24, weight: .bold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(activeCol)
                                .widgetAccentable(true)
                                .shadow(color: glowCol.opacity(min(0.86, 0.62 * glowStrength)), radius: 2.5)
                                .shadow(color: glowCol.opacity(min(0.76, 0.48 * glowStrength)), radius: 7.5)
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                                .frame(width: halfW - 6, alignment: .leading)
                                .frame(width: halfW, alignment: .leading)
                            #else
                            DotMatrixText(
                                workTimer.formattedHMS(at: now),
                                dotSize: workDot,
                                dotSpacing: workGap,
                                activeColor: activeCol,
                                accentPunctuationColor: punctCol,
                                glowColor: glowCol,
                                glowIntensity: glowStrength,
                                inactiveOpacity: 0.08,
                                enabled: theme.useDotMatrixDigits
                            )
                            .fixedSize()
                            .frame(width: halfW, alignment: .leading)
                            #endif

                            if theme.style == .materialYou {
                                KIWIProgressBar(
                                    progress: remFraction,
                                    theme: theme,
                                    tint: activeCol,
                                    height: 12
                                )
                                .frame(width: rightW, alignment: .leading)
                            } else {
                                FullSpanWeeklyDotMatrix(
                                    remainingFraction: remFraction,
                                    dotSize: KIWIDesignTokens.stdDotSize,
                                    dotSpacing: KIWIDesignTokens.stdDotGap,
                                    activeColor: activeCol,
                                    glowColor: glowCol,
                                    glowIntensity: glowStrength,
                                    inactiveOpacity: theme.style == .dotMatrixPure ? 0.20 : 0.14
                                )
                                .frame(width: rightW, alignment: .leading)
                            }
                        }
                    }
                    .frame(height: KIWIDesignTokens.stdMatrixHeight)
                } else {
                    HStack(alignment: .center, spacing: 14) {
                        DotMatrixText(
                            isDone ? "00:00" : workTimer.initialFormattedHM,
                            dotSize: KIWIDesignTokens.stdDotSize,
                            dotSpacing: KIWIDesignTokens.stdDotGap,
                            activeColor: activeCol.opacity(0.84),
                            accentPunctuationColor: punctCol,
                            glowColor: glowCol,
                            glowIntensity: glowStrength * 0.85,
                            inactiveOpacity: 0.08,
                            enabled: theme.useDotMatrixDigits
                        )
                        .fixedSize()

                        Spacer(minLength: 6)

                        Button(intent: StartWorkTimerIntent()) {
                            HStack(spacing: 6) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 11, weight: .bold))
                                Text(isDone ? "重新开始 \(workTimer.durationLabelCN)" : "点击开始 \(workTimer.durationLabelCN)")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.black.opacity(0.92))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(
                                Capsule()
                                    .fill(accentCol)
                                    .shadow(color: accentCol.opacity(0.45), radius: 8)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(height: KIWIDesignTokens.stdMatrixHeight)
                }
            }
        }
    }
}

// MARK: - 4. Luminous Dot-Matrix Weather Widget

public struct WeatherMatrixContentView: View {
    public var weather: WeatherSnapshot
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize

    public init(weather: WeatherSnapshot, theme: KIWIThemeConfiguration, size: KIWICardSize) {
        self.weather = weather
        self.theme = theme
        self.size = size
    }

    public var body: some View {
        let dot: CGFloat = (size == .small) ? KIWIDesignTokens.smallDotSize : KIWIDesignTokens.stdDotSize
        let gap: CGFloat = (size == .small) ? KIWIDesignTokens.smallDotGap : KIWIDesignTokens.stdDotGap
        let activeCol = theme.resolvedDotColor
        let glowCol = theme.resolvedDotGlowColor
        let isPure = (theme.style == .dotMatrixPure)
        let primaryTextCol = theme.resolvedWidgetPrimaryText.opacity(0.94)
        let textGlow: Color? = theme.hasCustomChromaticDotColor
            ? glowCol.opacity(0.30 * theme.dotGlowIntensity)
            : nil

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 7) {
                KIWIWidgetStatusIndicator(
                    isCapsule: theme.style == .materialYou,
                    width: theme.style == .materialYou ? 10 : 6,
                    height: theme.style == .materialYou ? 5 : 6,
                    color: theme.resolvedAccentColor,
                    glowColor: theme.resolvedAccentColor.opacity(0.75),
                    glowRadius: theme.style == .dotMatrixPure ? 2 : 4
                )

                KIWIWidgetTintedText(
                    weather.cityName,
                    size: isPure ? 12.5 : 13,
                    weight: isPure ? .bold : .semibold,
                    design: isPure ? .monospaced : .rounded,
                    color: primaryTextCol,
                    glowColor: textGlow,
                    glowRadius: textGlow == nil ? 0 : 2.8,
                    minimumScaleFactor: 0.78,
                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                )

                Spacer(minLength: 4)

                weatherRefreshPill
            }

            Spacer(minLength: 0)

            HStack(alignment: .center) {
                DotMatrixText(
                    weather.hasValidReading ? "\(weather.temperature)°" : "--°",
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: weather.hasValidReading ? activeCol : activeCol.opacity(0.42),
                    glowColor: glowCol,
                    glowIntensity: weather.hasValidReading ? theme.resolvedGlowMultiplier : 0.15,
                    inactiveOpacity: theme.style == .dotMatrixPure ? 0.11 : 0.075,
                    enabled: theme.useDotMatrixDigits
                )
                Spacer()
                DotMatrixWeatherGlyph(
                    condition: weather.condition,
                    accentColor: glowCol,
                    primaryColor: activeCol,
                    dotSize: dot,
                    dotSpacing: gap,
                    glowIntensity: theme.resolvedGlowMultiplier
                )
            }
        }
    }

    @ViewBuilder
    private var weatherRefreshPill: some View {
        let label = weather.hasValidReading ? weather.condition.labelCN : "离线"
        let pillFill: Color = theme.style == .materialYou
            ? theme.resolvedMD3Secondary.opacity(0.90)
            : Color.white.opacity(0.08)
        let labelCol = theme.style == .materialYou
            ? theme.resolvedWidgetPrimaryText
            : theme.resolvedWidgetSecondaryText

        #if KIWI_WIDGET_EXTENSION
        Button(intent: RefreshWeatherWidgetIntent()) {
            HStack(alignment: .center, spacing: 3.5) {
                KIWIWidgetTintedText(
                    label,
                    size: 12,
                    weight: .medium,
                    design: .rounded,
                    color: labelCol,
                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                )
                .fixedSize(horizontal: true, vertical: false)
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(theme.resolvedAccentColor.opacity(0.88))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Capsule().fill(pillFill))
        }
        .buttonStyle(.plain)
        #else
        KIWIWidgetTintedText(
            label,
            size: 12,
            weight: .medium,
            design: .rounded,
            color: labelCol,
            preserveColorInClearMode: theme.hasCustomChromaticDotColor
        )
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, theme.style == .materialYou ? 7 : 0)
        .padding(.vertical, theme.style == .materialYou ? 2.5 : 0)
        .background {
            if theme.style == .materialYou {
                Capsule().fill(pillFill)
            }
        }
        #endif
    }
}

// MARK: - 5. Original Minimalist Month Calendar Widget (+ Optional Middle To-Do Reminders Section!)

public struct CalendarMatrixContentView: View {
    public var events: [CalendarEventSummary]
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var now: Date

    public init(events: [CalendarEventSummary], theme: KIWIThemeConfiguration, size: KIWICardSize, now: Date = Date()) {
        self.events = events
        self.theme = theme
        self.size = size
        self.now = now
    }

    public var body: some View {
        let dayNum = Calendar.current.component(.day, from: now)
        let monthTitle = CalendarService.monthHeaderTitle(for: now)
        let weekday = CalendarService.weekdayCNTitle(for: now)
        let metrics = CalendarService.computeTimeProgress(for: now)
        let activeCol: Color = theme.resolvedDotColor
        let glowCol: Color = theme.resolvedDotGlowColor
        let showTodos = theme.showCalendarTodos

        let dot: CGFloat = {
            switch size {
            case .small:
                return KIWIDesignTokens.smallDotSize
            case .medium:
                return showTodos ? KIWIDesignTokens.compactDotSize : KIWIDesignTokens.stdDotSize
            case .large, .extraLarge:
                return KIWIDesignTokens.stdDotSize
            }
        }()
        let gap: CGFloat = {
            switch size {
            case .small:
                return KIWIDesignTokens.smallDotGap
            case .medium:
                return showTodos ? KIWIDesignTokens.compactDotGap : KIWIDesignTokens.stdDotGap
            case .large, .extraLarge:
                return KIWIDesignTokens.stdDotGap
            }
        }()
        let maxTodoCount: Int = {
            switch size {
            case .small: return 2
            case .medium: return 2
            case .large, .extraLarge: return 6
            }
        }()

        VStack(alignment: .leading, spacing: showTodos ? (size == .large ? 10 : 6) : 14) {
            // Original Top Header: yyyy.MM | 周X
            KIWIHeaderBadge(
                title: monthTitle,
                theme: theme,
                trailingText: weekday
            )

            Spacer(minLength: 0)

            // Optional Middle Section: To-Do Reminders & Upcoming Events (ONLY when `showCalendarTodos == true`)
            if showTodos {
                middleTodoSection(maxCount: maxTodoCount, compact: size == .small)
                Spacer(minLength: 0)
            }

            // Original Bottom Band: 01 Day Readout (0..50%) | Monthly Dot Matrix (50..100%)
            CenterlineMatrixBand(
                leftText: String(format: "%02d", dayNum),
                rightFraction: metrics.monthFraction,
                dotSize: dot,
                dotSpacing: gap,
                activeColor: activeCol,
                glowColor: glowCol,
                glowIntensity: theme.resolvedGlowMultiplier,
                useDotMatrixDigits: theme.useDotMatrixDigits,
                theme: theme
            )
        }
    }

    @ViewBuilder
    private func middleTodoSection(maxCount: Int, compact: Bool) -> some View {
        let items = Array(events.prefix(maxCount))
        VStack(alignment: .leading, spacing: compact ? 3 : (size == .large ? 7 : 4)) {
            if items.isEmpty {
                HStack(alignment: .center, spacing: 5) {
                    Image(systemName: "checklist")
                        .font(.system(size: compact ? 8.5 : 10, weight: .semibold))
                        .foregroundStyle(theme.resolvedAccentColor.opacity(0.80))
                    KIWIWidgetTintedText(
                        "今日暂无待办提醒",
                        size: compact ? 9.5 : 11,
                        weight: .medium,
                        design: .default,
                        color: theme.resolvedWidgetMutedText,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                }
            } else {
                ForEach(items) { ev in
                    todoRowView(ev, compact: compact)
                }
            }
        }
        .padding(.vertical, size == .large ? 6 : 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func todoRowView(_ ev: CalendarEventSummary, compact: Bool) -> some View {
        let dotColor = theme.hasCustomChromaticDotColor ? theme.resolvedAccentColor : Color(kiwiHex: ev.colorHex)
        return HStack(alignment: .center, spacing: 5) {
            Image(systemName: (ev.isReminder || ev.isManualTodo) ? "circle" : "circle.fill")
                .font(.system(size: compact ? 6.5 : 7.5, weight: .bold))
                .foregroundStyle(dotColor)

            KIWIWidgetTintedText(
                ev.timeText,
                size: compact ? 9 : 10.5,
                weight: .semibold,
                design: .monospaced,
                color: dotColor.opacity(0.92),
                preserveColorInClearMode: theme.hasCustomChromaticDotColor
            )
            .fixedSize(horizontal: true, vertical: false)

            KIWIWidgetTintedText(
                ev.title,
                size: compact ? 10 : 11.5,
                weight: .medium,
                design: .default,
                color: theme.resolvedWidgetPrimaryText.opacity(0.90),
                preserveColorInClearMode: theme.hasCustomChromaticDotColor
            )
        }
    }
}

#if canImport(UIKit)
public enum KIWIFolderIconImageCache {
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 96
        return c
    }()

    public static func image(for appID: UUID, data: Data) -> UIImage? {
        let prefixByte = data.first ?? 0
        let suffixByte = data.last ?? 0
        let key = "\(appID.uuidString)-\(data.count)-\(prefixByte)-\(suffixByte)" as NSString
        if let hit = cache.object(forKey: key) {
            return hit
        }
        guard let decoded = UIImage(data: data) else { return nil }
        cache.setObject(decoded, forKey: key)
        return decoded
    }
}
#endif

// MARK: - 6. Independently Customizable Large Folder Widget (Adaptive Container-Safe Grid!)

public struct LargeFolderContentView: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var folder: LauncherFolder
    public var globalTheme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var fitContainer: Bool
    public var ignoreFolderStyleOverride: Bool
    public var forceGlyphTint: Bool

    public init(
        folder: LauncherFolder,
        theme: KIWIThemeConfiguration,
        size: KIWICardSize,
        fitContainer: Bool = false,
        ignoreFolderStyleOverride: Bool = false,
        forceGlyphTint: Bool = false
    ) {
        self.folder = folder
        self.globalTheme = theme
        self.size = size
        self.fitContainer = fitContainer
        self.ignoreFolderStyleOverride = ignoreFolderStyleOverride
        self.forceGlyphTint = forceGlyphTint
    }

    private var effectiveTheme: KIWIThemeConfiguration {
        ignoreFolderStyleOverride ? globalTheme : folder.resolvedTheme(fallback: globalTheme)
    }

    private var effectiveCols: Int {
        switch size {
        case .small: return 2
        case .medium: return 4
        case .large: return folder.gridLayout.columns
        case .extraLarge: return 4
        }
    }

    private var effectiveMaxItems: Int {
        switch size {
        case .small: return 4
        case .medium: return 8
        case .large: return folder.gridLayout.maxItems
        case .extraLarge: return min(16, max(8, folder.apps.count))
        }
    }

    public var body: some View {
        let fTheme = effectiveTheme
        let items = Array(folder.apps.prefix(effectiveMaxItems))

        if fitContainer {
            // Adaptive container-fitting mode for WidgetKit Home Screen & System Widget Gallery Picker:
            // dynamically sizes icon boxes & spacing so Small/Medium/Large/ExtraLarge NEVER clip!
            GeometryReader { geo in
                let cols = max(1, effectiveCols)
                let rows = max(1, (items.count + cols - 1) / cols)
                let showHeader = folder.styleSettings.showFolderHeader
                let showLabels = folder.showAppLabels && size != .small
                let headerH: CGFloat = showHeader ? 17 : 0
                let headerGap: CGFloat = showHeader ? (size == .small ? 6 : 7) : 0
                let rowGap: CGFloat = (size == .large && rows <= 3) ? 10 : 6
                let colGap: CGFloat = (size == .small) ? 8 : 10
                let labelBlockH: CGFloat = showLabels ? 14 : 0

                let availGridH = max(44, geo.size.height - headerH - headerGap)
                let maxBoxByH = (availGridH - CGFloat(rows - 1) * rowGap) / CGFloat(rows) - labelBlockH
                let maxBoxByW = (geo.size.width - CGFloat(cols - 1) * colGap) / CGFloat(cols)
                let capBox: CGFloat = (size == .small) ? 44 : (size == .medium ? 40 : 52)
                let boxSize = max(24, min(capBox, min(maxBoxByH, maxBoxByW)))
                let columns = Array(repeating: GridItem(.flexible(), spacing: colGap), count: cols)

                VStack(alignment: .leading, spacing: headerGap) {
                    if showHeader {
                        KIWIHeaderBadge(
                            title: folder.title,
                            theme: fTheme,
                            trailingLabel: nil,
                            trailingText: nil
                        )
                    }

                    LazyVGrid(columns: columns, spacing: rowGap) {
                        ForEach(items) { app in
                            Link(destination: app.widgetRelayLaunchURL) {
                                VStack(spacing: showLabels ? 3 : 0) {
                                    appGlassSquircle(app: app, fTheme: fTheme, boxSize: boxSize)
                                    if showLabels {
                                        KIWIWidgetTintedText(
                                            app.name,
                                            size: boxSize < 36 ? 9.5 : 10.5,
                                            weight: .medium,
                                            design: .rounded,
                                            color: fTheme.resolvedWidgetPrimaryText.opacity(0.86),
                                            minimumScaleFactor: 0.72,
                                            preserveColorInClearMode: fTheme.hasCustomChromaticDotColor
                                        )
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
        } else {
            let defaultBox: CGFloat = effectiveCols >= 5 ? 40 : (size == .small ? 42 : (size == .medium ? 42 : 46))
            let colSpacing: CGFloat = effectiveCols >= 5 ? 8 : 11
            let columns = Array(repeating: GridItem(.flexible(), spacing: colSpacing), count: effectiveCols)

            VStack(alignment: .leading, spacing: size == .small ? 12 : 14) {
                if folder.styleSettings.showFolderHeader {
                    KIWIHeaderBadge(
                        title: folder.title,
                        theme: fTheme,
                        trailingLabel: nil,
                        trailingText: nil
                    )
                }

                LazyVGrid(columns: columns, spacing: size == .large ? 14 : 11) {
                    ForEach(items) { app in
                        Link(destination: app.launchURL) {
                            VStack(spacing: 5) {
                                appGlassSquircle(app: app, fTheme: fTheme, boxSize: defaultBox)
                                if folder.showAppLabels && size != .small {
                                    KIWIWidgetTintedText(
                                        app.name,
                                        size: 11,
                                        weight: .medium,
                                        design: .rounded,
                                        color: fTheme.resolvedWidgetPrimaryText.opacity(0.84),
                                        minimumScaleFactor: 0.75,
                                        preserveColorInClearMode: fTheme.hasCustomChromaticDotColor
                                    )
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }

    private func appGlassSquircle(app: LauncherAppItem, fTheme: KIWIThemeConfiguration, boxSize: CGFloat) -> some View {
        let ratio = folder.styleSettings.useIndependentStyle && !ignoreFolderStyleOverride
            ? CGFloat(folder.styleSettings.iconCornerRatio)
            : (fTheme.style == .materialYou ? 0.46 : (fTheme.style == .dotMatrixPure ? 0.22 : 0.28))
        let radius: CGFloat = boxSize * ratio
        let glyphColor: Color = (!forceGlyphTint && folder.styleSettings.coloredGlyphs)
            ? Color(kiwiHex: app.tintHex)
            : fTheme.resolvedDotColor

        let tileFill: Color = {
            switch fTheme.style {
            case .liquidGlass: return Color.white.opacity(0.065)
            case .frostedBlur: return Color.white.opacity(0.18)
            case .materialYou: return fTheme.resolvedMD3Secondary
            case .dotMatrixPure: return Color(red: 0.085, green: 0.090, blue: 0.105)
            }
        }()

        let tileStroke: Color = {
            switch fTheme.style {
            case .liquidGlass: return Color.white.opacity(0.45)
            case .frostedBlur: return Color.white.opacity(0.46)
            case .materialYou: return fTheme.resolvedAccentColor.opacity(0.44)
            case .dotMatrixPure: return Color.white.opacity(0.24)
            }
        }()

        return ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(tileFill)
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [tileStroke, tileStroke.opacity(0.22)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: fTheme.style == .materialYou ? 1.15 : 0.9
                        )
                )

            appSquircleIconContent(app: app, boxSize: boxSize, radius: radius, glyphColor: glyphColor)
        }
        .frame(width: boxSize, height: boxSize)
    }

    @ViewBuilder
    private func appSquircleIconContent(
        app: LauncherAppItem,
        boxSize: CGFloat,
        radius: CGFloat,
        glyphColor: Color
    ) -> some View {
        #if canImport(UIKit)
        if let data = app.customIconData, let uiImg = KIWIFolderIconImageCache.image(for: app.id, data: data) {
            #if KIWI_WIDGET_EXTENSION
            Image(uiImage: uiImg)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .scaledToFill()
                .frame(width: boxSize, height: boxSize)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.75)
                )
            #else
            Image(uiImage: uiImg)
                .resizable()
                .scaledToFill()
                .frame(width: boxSize, height: boxSize)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.75)
                )
            #endif
        } else {
            #if KIWI_WIDGET_EXTENSION
            if widgetRenderingMode != .fullColor,
               let symImg = KIWIWidgetBitmapRenderer.renderSymbol(
                   systemName: app.symbolName,
                   pointSize: boxSize * 0.38,
                   weight: .medium,
                   color: glyphColor
               ) {
                Image(uiImage: symImg)
                    .widgetAccentedRenderingMode(.fullColor)
            } else {
                Image(systemName: app.symbolName)
                    .font(.system(size: boxSize * 0.38, weight: .medium))
                    .foregroundStyle(glyphColor)
                    .shadow(color: glyphColor.opacity(0.28), radius: 4)
            }
            #else
            Image(systemName: app.symbolName)
                .font(.system(size: boxSize * 0.38, weight: .medium))
                .foregroundStyle(glyphColor)
                .shadow(color: glyphColor.opacity(0.28), radius: 4)
            #endif
        }
        #else
        Image(systemName: app.symbolName)
            .font(.system(size: boxSize * 0.38, weight: .medium))
            .foregroundStyle(glyphColor)
            .shadow(color: glyphColor.opacity(0.28), radius: 4)
        #endif
    }
}
