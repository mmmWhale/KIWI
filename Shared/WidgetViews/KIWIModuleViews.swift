import SwiftUI
import AppIntents
#if canImport(UIKit)
import UIKit
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Clear/Tinted Full-Color Helpers for WidgetKit

struct KIWIWidgetStatusIndicator: View {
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

struct KIWIWidgetCapsuleBar: View {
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

// MARK: - Inline Dot-Matrix Digit / Numeric Badge (Clear/Tinted 1:1 Native Safe)

private struct KIWIDotMatrixInlineText: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    var text: String
    var fontSize: CGFloat
    var color: Color
    var glowColor: Color? = nil
    var glowRadius: CGFloat = 0
    var minimumScaleFactor: CGFloat = 0.72
    var preserveColorInClearMode: Bool = false

    var body: some View {
        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor && preserveColorInClearMode {
            let rendered = KIWIWidgetBitmapRenderer.renderDotFontClockText(
                text,
                fontSize: fontSize,
                useDotMatrix: true,
                activeColor: color,
                accentPunctuationColor: nil,
                glowColor: glowColor ?? color,
                glowIntensity: glowRadius > 0.1 ? 0.55 : 0.0
            )
            Image(uiImage: rendered.image)
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: rendered.size.width, height: rendered.size.height)
                .padding(-rendered.pad)
                .accessibilityLabel(text)
        } else {
            nativeDotText
        }
        #else
        nativeDotText
        #endif
    }

    private var nativeDotText: some View {
        Text(text)
            .font(KIWIDotFontRegistrar.font(size: fontSize, useDotMatrix: true))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(minimumScaleFactor)
            .shadow(color: glowColor ?? .clear, radius: glowRadius)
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

    @ViewBuilder
    private func countdownHeader(title: String, trailingCounter: String) -> some View {
        let isPure = (theme.style == .dotMatrixPure)
        let primaryTextCol = theme.resolvedWidgetPrimaryText.opacity(0.94)
        let textGlow: Color? = theme.hasCustomChromaticDotColor
            ? theme.resolvedDotGlowColor.opacity(0.32 * theme.dotGlowIntensity)
            : nil

        HStack(alignment: .center, spacing: 7) {
            KIWIWidgetStatusIndicator(
                isCapsule: theme.style == .materialYou,
                width: theme.style == .materialYou ? 10 : 6,
                height: theme.style == .materialYou ? 5 : 6,
                color: theme.resolvedAccentColor,
                glowColor: theme.style == .materialYou ? nil : theme.resolvedAccentColor.opacity(0.75),
                glowRadius: theme.style == .dotMatrixPure ? 2 : 3.5
            )

            KIWIWidgetTintedText(
                title,
                size: isPure ? 12.5 : 13,
                weight: isPure ? .bold : .semibold,
                design: isPure ? .monospaced : .rounded,
                color: primaryTextCol,
                glowColor: textGlow,
                glowRadius: textGlow == nil ? 0 : 3.0,
                minimumScaleFactor: 0.78,
                preserveColorInClearMode: theme.hasCustomChromaticDotColor
            )

            Spacer(minLength: 6)

            KIWIDotMatrixInlineText(
                text: trailingCounter,
                fontSize: 12,
                color: primaryTextCol,
                glowColor: textGlow,
                glowRadius: textGlow == nil ? 0 : 2.4,
                minimumScaleFactor: 0.75,
                preserveColorInClearMode: theme.hasCustomChromaticDotColor
            )
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, theme.style == .materialYou ? 7 : 0)
            .padding(.vertical, theme.style == .materialYou ? 2.5 : 0)
            .background {
                if theme.style == .materialYou {
                    Capsule().fill(theme.resolvedMD3Secondary.opacity(0.90))
                }
            }
        }
    }

    public var body: some View {
        let metrics = CalendarService.computeTimeProgress(for: now)
        let dot: CGFloat = (size == .small) ? KIWIDesignTokens.smallDotSize : KIWIDesignTokens.stdDotSize
        let gap: CGFloat = (size == .small) ? KIWIDesignTokens.smallDotGap : KIWIDesignTokens.stdDotGap
        let activeCol: Color = theme.resolvedDotColor
        let glowCol: Color = theme.resolvedDotGlowColor
        let monthCounter = "\(metrics.dayOfMonth)/\(metrics.totalDaysInMonth)"

        if let event {
            let hms = event.hmsComponents(from: now)
            VStack(alignment: .leading, spacing: 14) {
                countdownHeader(title: event.title, trailingCounter: monthCounter)

                Spacer(minLength: 0)

                CenterlineMatrixBand(
                    leftText: "\(hms.days)D",
                    rightFraction: 1.0 - metrics.monthFraction,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: activeCol,
                    glowColor: glowCol,
                    glowIntensity: theme.resolvedGlowMultiplier,
                    useDotMatrixDigits: true,
                    theme: theme
                )
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                countdownHeader(title: "暂无倒计时", trailingCounter: monthCounter)

                Spacer(minLength: 0)

                CenterlineMatrixBand(
                    leftText: "--D",
                    rightFraction: 1.0 - metrics.monthFraction,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: activeCol.opacity(0.45),
                    glowColor: glowCol,
                    glowIntensity: 0.18,
                    useDotMatrixDigits: true,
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

    /// Builds a continuous live-ticking `HH:mm:ss` WidgetKit `Text` powered by `Text(anchorMidnight, style: .timer)`.
    /// Unlike `Text(timerInterval:countsDown:false)` (which can freeze or drop seconds >1h on iOS 18–27 SpringBoard),
    /// `style: .timer` ticks natively EVERY SINGLE SECOND at 0% CPU across Home Screen & Lock Screen!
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
        if hour == 0 {
            prefix = (minute < 10) ? "00:0" : "00:"
        } else if hour < 10 {
            prefix = "0"
        } else {
            prefix = ""
        }

        let timer = Text(anchorMidnight, style: .timer)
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
                let containsCJK = renderedLines.contains { !KIWICJKTitleGlyphs.isPureASCII($0) }
                if containsCJK {
                    let dotByW = (geo.size.width * 0.88) / max(18.0, CGFloat(maxChars) * 18.5)
                    let dotByH = (geo.size.height * (showHeader ? 0.82 : 0.70)) / (CGFloat(renderedLines.count) * 18.0)
                    let rawDot = max(1.3, min(dotByW, dotByH, 2.8))
                    let dot = floor(rawDot * 2.0) / 2.0
                    let gap = max(0.75, dot * 0.45)

                    VStack(alignment: .center, spacing: dot * 3.0) {
                        ForEach(Array(renderedLines.enumerated()), id: \.offset) { _, line in
                            KIWIDotMatrixTitle(line, theme: theme)
                                .scaleEffect(min(1.4, max(0.75, (dot + gap) / 2.14)))
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
                } else {
                    // Pixel-snapped dot diameter + wider air gap (0.48×) + controlled bloom for razor-sharp readability!
                    let horizUnits = max(20.0, CGFloat(maxChars) * 8.1)
                    let vertUnits = CGFloat(renderedLines.count) * 10.2 + CGFloat(max(0, renderedLines.count - 1)) * 3.2
                    let dotByW = (geo.size.width * 0.90) / horizUnits
                    let dotByH = (geo.size.height * (showHeader ? 0.84 : 0.72)) / vertUnits
                    let capDot: CGFloat = (size == .small) ? 4.0 : 5.0
                    let rawDot = max(1.5, min(dotByW, dotByH, capDot))
                    let dot = max(1.5, floor(rawDot * 2.0) / 2.0)
                    let gap = max(1.0, (dot * 0.48 * 2.0).rounded() / 2.0)
                    let crispGlow = min(0.48, theme.resolvedGlowMultiplier * 0.44)

                    VStack(alignment: .center, spacing: dot * 2.4) {
                        ForEach(Array(renderedLines.enumerated()), id: \.offset) { _, line in
                            DotMatrixText(
                                line,
                                dotSize: dot,
                                dotSpacing: gap,
                                activeColor: activeCol,
                                accentPunctuationColor: punctCol,
                                glowColor: glowCol,
                                glowIntensity: crispGlow,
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

// MARK: - Clear / Tinted Mode Safe Colored Action Capsule Pill (Never Bleaches to White!)

struct KIWIWidgetActionCapsule: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    var title: String
    var systemImage: String?
    var fontSize: CGFloat
    var iconSize: CGFloat
    var horizontalPadding: CGFloat
    var verticalPadding: CGFloat
    var fillColor: Color
    var foregroundColor: Color = Color.black.opacity(0.92)
    var expandFullWidth: Bool = false
    var shadowColor: Color? = nil
    var fixedWidth: CGFloat? = nil
    var fixedHeight: CGFloat? = nil

    var body: some View {
        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor {
            if expandFullWidth {
                GeometryReader { geo in
                    let rendered = KIWIWidgetBitmapRenderer.renderActionCapsule(
                        title: title,
                        systemImage: systemImage,
                        fontSize: fontSize,
                        iconSize: iconSize,
                        horizontalPadding: horizontalPadding,
                        verticalPadding: verticalPadding,
                        fillColor: fillColor,
                        foregroundColor: foregroundColor,
                        minWidth: max(44, geo.size.width),
                        fixedHeight: fixedHeight
                    )
                    Image(uiImage: rendered.image)
                        .widgetAccentedRenderingMode(.fullColor)
                        .frame(width: geo.size.width, height: rendered.size.height, alignment: .center)
                }
                .frame(height: fixedHeight ?? max(22, fontSize + verticalPadding * 2 + 2))
            } else {
                let rendered = KIWIWidgetBitmapRenderer.renderActionCapsule(
                    title: title,
                    systemImage: systemImage,
                    fontSize: fontSize,
                    iconSize: iconSize,
                    horizontalPadding: horizontalPadding,
                    verticalPadding: verticalPadding,
                    fillColor: fillColor,
                    foregroundColor: foregroundColor,
                    fixedWidth: fixedWidth,
                    fixedHeight: fixedHeight
                )
                Image(uiImage: rendered.image)
                    .widgetAccentedRenderingMode(.fullColor)
                    .frame(width: rendered.size.width, height: rendered.size.height)
            }
        } else {
            nativePill
        }
        #else
        nativePill
        #endif
    }

    private var nativePill: some View {
        HStack(spacing: title.isEmpty ? 0 : 4.5) {
            if let systemImage, !systemImage.isEmpty {
                Image(systemName: systemImage)
                    .font(.system(size: iconSize, weight: .bold))
            }
            if !title.isEmpty {
                Text(title)
                    .font(.system(size: fontSize, weight: .bold, design: .rounded))
                    .lineLimit(1)
            }
        }
        .foregroundStyle(foregroundColor)
        .frame(
            width: fixedWidth,
            height: fixedHeight
        )
        .frame(maxWidth: expandFullWidth ? .infinity : nil)
        .padding(.horizontal, fixedWidth == nil ? horizontalPadding : 0)
        .padding(.vertical, fixedHeight == nil ? verticalPadding : 0)
        .background(
            Capsule()
                .fill(fillColor)
                .shadow(color: shadowColor ?? .clear, radius: shadowColor == nil ? 0 : 8)
        )
    }
}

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
        let progFraction = workTimer.progressFraction(at: now)
        let pctInt = workTimer.completionPercentInt(at: now)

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

                    if isCounting {
                        KIWIWidgetTintedText(
                            "工作中",
                            size: isPure ? 11.5 : 12,
                            weight: isPure ? .bold : .semibold,
                            design: isPure ? .monospaced : .rounded,
                            color: primaryTextCol,
                            glowColor: textGlow,
                            glowRadius: textGlow == nil ? 0 : 2.6,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            KIWIWidgetTintedText(
                                isDone ? "已满" : "工作",
                                size: isPure ? 11.5 : 12,
                                weight: isPure ? .bold : .semibold,
                                design: isPure ? .monospaced : .rounded,
                                color: primaryTextCol,
                                glowColor: textGlow,
                                glowRadius: textGlow == nil ? 0 : 2.6,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )
                            KIWIDotMatrixInlineText(
                                text: workTimer.durationLabelShort,
                                fontSize: 11.5,
                                color: primaryTextCol,
                                glowColor: textGlow,
                                glowRadius: textGlow == nil ? 0 : 2.4,
                                minimumScaleFactor: 0.72,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )
                        }
                    }

                    Spacer(minLength: 2)

                    if isCounting {
                        Button(intent: ResetWorkTimerIntent()) {
                            KIWIWidgetActionCapsule(
                                title: "",
                                systemImage: "arrow.counterclockwise",
                                fontSize: 9.5,
                                iconSize: 9.5,
                                horizontalPadding: 5,
                                verticalPadding: 4.5,
                                fillColor: accentCol.opacity(0.22),
                                foregroundColor: accentCol
                            )
                        }
                        .buttonStyle(.plain)
                    } else {
                        KIWIDotMatrixInlineText(
                            text: workTimer.initialFormattedHM,
                            fontSize: 11,
                            color: mutedTextCol,
                            minimumScaleFactor: 0.72,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }

                Spacer(minLength: 0)

                if isCounting, let start = workTimer.startDate, let end = workTimer.targetEndDate {
                    GeometryReader { geo in
                        // 5.60 * fontSize = exact width of 8-char "HH:mm:ss" in KIWIDotMatrix.ttf
                        let fitFont = max(14, min((geo.size.width * 0.96) / 5.60, 23))
                        #if KIWI_WIDGET_EXTENSION
                        Text(timerInterval: start...end, countsDown: true, showsHours: true)
                            .font(KIWIDotFontRegistrar.font(size: fitFont, useDotMatrix: true))
                            .monospacedDigit()
                            .multilineTextAlignment(.leading)
                            .foregroundStyle(activeCol)
                            .widgetAccentable(true)
                            .shadow(color: glowCol.opacity(min(0.85, 0.62 * glowStrength)), radius: max(1.4, fitFont * 0.07))
                            .shadow(color: glowCol.opacity(min(0.76, 0.48 * glowStrength)), radius: max(3.2, fitFont * 0.19))
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
                        #else
                        let _ = (start, end)
                        KIWIDotMatrixClockHMText(
                            timeText: workTimer.formattedHMS(at: now),
                            fontSize: fitFont,
                            activeColor: activeCol,
                            accentPunctuationColor: punctCol,
                            glowColor: glowCol,
                            glowIntensity: glowStrength,
                            useDotMatrixDigits: true,
                            alignment: .leading
                        )
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
                        #endif
                    }
                    .frame(height: 28)

                    Spacer(minLength: 0)

                    HStack(spacing: 6) {
                        KIWIWidgetCapsuleBar(
                            fraction: progFraction,
                            height: theme.style == .materialYou ? 5.5 : 4,
                            activeColor: accentCol,
                            trackColor: theme.style == .materialYou ? theme.resolvedMD3Secondary : Color.white.opacity(0.12)
                        )

                        KIWIDotMatrixInlineText(
                            text: "\(pctInt)%",
                            fontSize: 10.5,
                            color: secondaryTextCol,
                            minimumScaleFactor: 0.72,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                        .fixedSize(horizontal: true, vertical: false)
                    }
                } else {
                    DotMatrixText(
                        isDone ? "100%" : workTimer.initialFormattedHM,
                        dotSize: 2.85,
                        dotSpacing: 1.0,
                        activeColor: activeCol.opacity(isDone ? 0.96 : 0.78),
                        accentPunctuationColor: punctCol,
                        glowColor: glowCol,
                        glowIntensity: glowStrength * (isDone ? 0.95 : 0.80),
                        inactiveOpacity: 0.07,
                        enabled: true
                    )
                    .fixedSize()

                    Spacer(minLength: 0)

                    if isDone {
                        KIWIWidgetCapsuleBar(
                            fraction: 1.0,
                            height: theme.style == .materialYou ? 5.0 : 3.5,
                            activeColor: accentCol,
                            trackColor: theme.style == .materialYou ? theme.resolvedMD3Secondary : Color.white.opacity(0.12)
                        )
                    }

                    Button(intent: StartWorkTimerIntent()) {
                        KIWIWidgetActionCapsule(
                            title: isDone ? "重开下班倒计时" : "下班倒计时",
                            systemImage: isDone ? "arrow.clockwise" : "play.fill",
                            fontSize: 11,
                            iconSize: 9.5,
                            horizontalPadding: 8,
                            verticalPadding: 5.5,
                            fillColor: accentCol,
                            foregroundColor: .black.opacity(0.92),
                            expandFullWidth: true
                        )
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

                    if isCounting {
                        KIWIWidgetTintedText(
                            "下班倒计时",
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
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            KIWIWidgetTintedText(
                                isDone ? "已满" : "下班倒计时 ·",
                                size: isPure ? 12.5 : 13,
                                weight: isPure ? .bold : .semibold,
                                design: isPure ? .monospaced : .rounded,
                                color: primaryTextCol,
                                glowColor: textGlow,
                                glowRadius: textGlow == nil ? 0 : 2.8,
                                minimumScaleFactor: 0.76,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )
                            KIWIDotMatrixInlineText(
                                text: workTimer.durationLabelShort,
                                fontSize: 12.5,
                                color: primaryTextCol,
                                glowColor: textGlow,
                                glowRadius: textGlow == nil ? 0 : 2.4,
                                minimumScaleFactor: 0.75,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )
                        }
                        .layoutPriority(1)
                    }

                    Spacer(minLength: 4)

                    if isCounting {
                        HStack(alignment: .firstTextBaseline, spacing: 3.5) {
                            if let endClock = workTimer.endClockText {
                                KIWIWidgetTintedText(
                                    "下班",
                                    size: 11,
                                    weight: .semibold,
                                    design: .rounded,
                                    color: accentCol,
                                    minimumScaleFactor: 0.75,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )
                                KIWIDotMatrixInlineText(
                                    text: endClock,
                                    fontSize: 11.5,
                                    color: accentCol,
                                    minimumScaleFactor: 0.75,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )
                                KIWIWidgetTintedText(
                                    "·",
                                    size: 11,
                                    weight: .semibold,
                                    design: .rounded,
                                    color: accentCol.opacity(0.75),
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )
                            }
                            KIWIDotMatrixInlineText(
                                text: "\(pctInt)%",
                                fontSize: 11.5,
                                color: accentCol,
                                minimumScaleFactor: 0.75,
                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                            )
                        }
                        Button(intent: ResetWorkTimerIntent()) {
                            KIWIWidgetActionCapsule(
                                title: "重置",
                                systemImage: "arrow.counterclockwise",
                                fontSize: 10.5,
                                iconSize: 9.5,
                                horizontalPadding: 7.5,
                                verticalPadding: 3.5,
                                fillColor: accentCol.opacity(0.22),
                                foregroundColor: accentCol
                            )
                        }
                        .buttonStyle(.plain)
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 3.5) {
                            if isDone {
                                KIWIWidgetTintedText(
                                    "已完成 ·",
                                    size: 11,
                                    weight: .semibold,
                                    design: .rounded,
                                    color: accentCol,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )
                                KIWIDotMatrixInlineText(
                                    text: "100%",
                                    fontSize: 11.5,
                                    color: accentCol,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )
                            } else {
                                KIWIDotMatrixInlineText(
                                    text: "0%",
                                    fontSize: 11.5,
                                    color: mutedTextCol,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )
                                KIWIWidgetTintedText(
                                    "·",
                                    size: 11,
                                    weight: .semibold,
                                    design: .rounded,
                                    color: mutedTextCol,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )
                                KIWIDotMatrixInlineText(
                                    text: workTimer.initialFormattedHM,
                                    fontSize: 11.5,
                                    color: mutedTextCol,
                                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                )
                            }
                        }
                    }
                }

                Spacer(minLength: 0)

                if isCounting, let start = workTimer.startDate, let end = workTimer.targetEndDate {
                    GeometryReader { geo in
                        let halfW = max(36, geo.size.width * 0.54)
                        let rightW = max(28, geo.size.width - halfW)
                        let fitFont = max(15, min(((halfW - 8) * 0.96) / 5.60, (KIWIDesignTokens.stdMatrixHeight * 1.00) / 0.862, 30))
                        HStack(alignment: .center, spacing: 0) {
                            #if KIWI_WIDGET_EXTENSION
                            Text(timerInterval: start...end, countsDown: true, showsHours: true)
                                .font(KIWIDotFontRegistrar.font(size: fitFont, useDotMatrix: true))
                                .monospacedDigit()
                                .multilineTextAlignment(.leading)
                                .foregroundStyle(activeCol)
                                .widgetAccentable(true)
                                .shadow(color: glowCol.opacity(min(0.86, 0.62 * glowStrength)), radius: max(1.4, fitFont * 0.07))
                                .shadow(color: glowCol.opacity(min(0.76, 0.48 * glowStrength)), radius: max(3.2, fitFont * 0.19))
                                .lineLimit(1)
                                .minimumScaleFactor(0.50)
                                .frame(width: halfW - 6, alignment: .leading)
                                .frame(width: halfW, alignment: .leading)
                            #else
                            let _ = (start, end)
                            KIWIDotMatrixClockHMText(
                                timeText: workTimer.formattedHMS(at: now),
                                fontSize: fitFont,
                                activeColor: activeCol,
                                accentPunctuationColor: punctCol,
                                glowColor: glowCol,
                                glowIntensity: glowStrength,
                                useDotMatrixDigits: true,
                                alignment: .leading
                            )
                            .frame(width: halfW - 6, alignment: .leading)
                            .frame(width: halfW, alignment: .leading)
                            #endif

                            if theme.style == .materialYou {
                                KIWIProgressBar(
                                    progress: progFraction,
                                    theme: theme,
                                    tint: activeCol,
                                    height: 12
                                )
                                .frame(width: rightW, alignment: .leading)
                            } else {
                                FullSpanWeeklyDotMatrix(
                                    remainingFraction: progFraction,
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
                            isDone ? "100%" : workTimer.initialFormattedHM,
                            dotSize: KIWIDesignTokens.stdDotSize,
                            dotSpacing: KIWIDesignTokens.stdDotGap,
                            activeColor: activeCol.opacity(isDone ? 0.96 : 0.84),
                            accentPunctuationColor: punctCol,
                            glowColor: glowCol,
                            glowIntensity: glowStrength * (isDone ? 0.95 : 0.85),
                            inactiveOpacity: 0.08,
                            enabled: true
                        )
                        .fixedSize()

                        Spacer(minLength: 6)

                        Button(intent: StartWorkTimerIntent()) {
                            KIWIWidgetActionCapsule(
                                title: isDone ? "重开下班倒计时" : "下班倒计时",
                                systemImage: isDone ? "arrow.clockwise" : "play.fill",
                                fontSize: 13,
                                iconSize: 11,
                                horizontalPadding: 14,
                                verticalPadding: 9,
                                fillColor: accentCol,
                                foregroundColor: .black.opacity(0.92),
                                shadowColor: accentCol.opacity(0.45)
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
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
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
        let accentCol = theme.resolvedAccentColor
        let isPure = (theme.style == .dotMatrixPure)
        let primaryTextCol = theme.resolvedWidgetPrimaryText.opacity(0.95)
        let textGlow: Color? = theme.hasCustomChromaticDotColor
            ? glowCol.opacity(0.30 * theme.dotGlowIntensity)
            : nil
        let hiLoText: String = weather.hasValidReading
            ? (size == .small
                ? "高\(weather.highTemp)° 低\(weather.lowTemp)°"
                : "最高 \(weather.highTemp)° · 最低 \(weather.lowTemp)°")
            : "高--° 低--°"
        let rainText: String = weather.hasValidReading
            ? "降雨概率 \(weather.precipitationProbability)%"
            : "降雨概率 --%"

        VStack(alignment: .leading, spacing: size == .small ? 9 : 11) {
            HStack(alignment: .center, spacing: 7) {
                KIWIWidgetStatusIndicator(
                    isCapsule: theme.style == .materialYou,
                    width: theme.style == .materialYou ? 10 : 6,
                    height: theme.style == .materialYou ? 5 : 6,
                    color: accentCol,
                    glowColor: accentCol.opacity(0.75),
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

            // Current Temperature & 1:1 Matched Dot-Matrix Weather Glyph (aligned above footer, non-centered)
            HStack(alignment: .center, spacing: 8) {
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
                .fixedSize()

                Spacer(minLength: 4)

                DotMatrixWeatherGlyph(
                    condition: weather.condition,
                    accentColor: glowCol,
                    primaryColor: activeCol,
                    dotSize: dot,
                    dotSpacing: gap,
                    glowIntensity: theme.resolvedGlowMultiplier
                )
            }

            // Dedicated Full-Width Footer Row: High/Low Temp (+ Rain Probability on horizontal medium/large)
            if size == .small {
                KIWIWidgetTintedText(
                    hiLoText,
                    size: 13,
                    weight: .bold,
                    design: isPure ? .monospaced : .rounded,
                    color: primaryTextCol.opacity(0.90),
                    monospacedDigits: true,
                    minimumScaleFactor: 0.80,
                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                )
            } else {
                HStack(alignment: .center, spacing: 8) {
                    KIWIWidgetTintedText(
                        hiLoText,
                        size: 14,
                        weight: .bold,
                        design: isPure ? .monospaced : .rounded,
                        color: primaryTextCol.opacity(0.92),
                        monospacedDigits: true,
                        minimumScaleFactor: 0.78,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )

                    Spacer(minLength: 6)

                    HStack(alignment: .center, spacing: 3.5) {
                        rainDropGlyph(color: accentCol)
                        KIWIWidgetTintedText(
                            rainText,
                            size: 13,
                            weight: .bold,
                            design: isPure ? .monospaced : .rounded,
                            color: accentCol,
                            monospacedDigits: true,
                            minimumScaleFactor: 0.78,
                            preserveColorInClearMode: theme.dotColor != .pureWhite
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func rainDropGlyph(color: Color) -> some View {
        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor,
           let img = KIWIWidgetBitmapRenderer.renderSymbol(
               systemName: "drop.fill",
               pointSize: 11,
               weight: .bold,
               color: color
           ) {
            Image(uiImage: img)
                .widgetAccentedRenderingMode(.fullColor)
        } else {
            Image(systemName: "drop.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
        }
        #else
        Image(systemName: "drop.fill")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(color)
        #endif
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
        let preserveChromatic = (theme.dotColor != .pureWhite)
        let dotColor: Color = (theme.dotColor == .pureWhite) ? .white : theme.resolvedAccentColor
        let dotSide: CGFloat = compact ? 5.5 : 6.5
        return HStack(alignment: .center, spacing: 5.5) {
            KIWIWidgetStatusIndicator(
                isCapsule: false,
                width: dotSide,
                height: dotSide,
                color: ev.isCompleted ? dotColor.opacity(0.38) : dotColor,
                glowColor: ev.isCompleted ? nil : dotColor.opacity(0.70),
                glowRadius: 2.6
            )

            KIWIWidgetTintedText(
                ev.timeText,
                size: compact ? 9 : 10.5,
                weight: .semibold,
                design: .monospaced,
                color: ev.isCompleted ? dotColor.opacity(0.48) : dotColor.opacity(0.95),
                preserveColorInClearMode: preserveChromatic
            )
            .fixedSize(horizontal: true, vertical: false)

            KIWIWidgetTintedText(
                ev.title,
                size: compact ? 10 : 11.5,
                weight: .medium,
                design: .default,
                color: theme.resolvedWidgetPrimaryText.opacity(ev.isCompleted ? 0.42 : 0.90),
                preserveColorInClearMode: theme.hasCustomChromaticDotColor
            )
        }
    }
}

#if canImport(UIKit)
public enum KIWIFolderIconImageCache {
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        #if KIWI_WIDGET_EXTENSION
        c.countLimit = 32
        c.totalCostLimit = 2 * 1024 * 1024
        #else
        c.countLimit = 96
        c.totalCostLimit = 12 * 1024 * 1024
        #endif
        return c
    }()

    public static func image(for appID: UUID, data: Data) -> UIImage? {
        let prefixByte = data.first ?? 0
        let suffixByte = data.last ?? 0
        let key = "\(appID.uuidString)-\(data.count)-\(prefixByte)-\(suffixByte)" as NSString
        if let hit = cache.object(forKey: key) {
            return hit
        }
        guard var decoded = UIImage(data: data) else { return nil }
        #if KIWI_WIDGET_EXTENSION
        let maxPixelEdge: CGFloat = 144.0
        let pxW = decoded.size.width * decoded.scale
        let pxH = decoded.size.height * decoded.scale
        let longest = max(pxW, pxH)
        if longest > maxPixelEdge, longest > 0 {
            let ratio = maxPixelEdge / longest
            let targetSize = CGSize(
                width: max(1, (pxW * ratio).rounded()),
                height: max(1, (pxH * ratio).rounded())
            )
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1.0
            format.opaque = false
            format.preferredRange = .standard
            decoded = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
                decoded.draw(in: CGRect(origin: .zero, size: targetSize))
            }
        }
        #endif
        let cost = max(1, Int((decoded.size.width * decoded.scale).rounded()))
            * max(1, Int((decoded.size.height * decoded.scale).rounded())) * 4
        cache.setObject(decoded, forKey: key, cost: cost)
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
    private var systemShortcutLookup: (@Sendable (UUID) -> (any Sendable)?)?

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
        self.systemShortcutLookup = nil
    }

    #if KIWI_WIDGET_EXTENSION
    @available(iOS 27.0, *)
    public init(
        folder: LauncherFolder,
        theme: KIWIThemeConfiguration,
        size: KIWICardSize,
        fitContainer: Bool = false,
        ignoreFolderStyleOverride: Bool = false,
        forceGlyphTint: Bool = false,
        systemShortcutsByAppID: [UUID: SystemShortcut]
    ) {
        self.folder = folder
        self.globalTheme = theme
        self.size = size
        self.fitContainer = fitContainer
        self.ignoreFolderStyleOverride = ignoreFolderStyleOverride
        self.forceGlyphTint = forceGlyphTint
        if systemShortcutsByAppID.isEmpty {
            self.systemShortcutLookup = nil
        } else {
            self.systemShortcutLookup = { id in
                systemShortcutsByAppID[id]
            }
        }
    }
    #endif

    private var effectiveTheme: KIWIThemeConfiguration {
        ignoreFolderStyleOverride ? globalTheme : folder.resolvedTheme(fallback: globalTheme)
    }

    private var effectiveCols: Int {
        folder.gridLayout.columns
    }

    private var effectiveRows: Int {
        switch size {
        case .medium:
            return min(folder.gridLayout.rows, 2)
        case .small, .large, .extraLarge:
            return folder.gridLayout.rows
        }
    }

    private var effectiveMaxItems: Int {
        max(1, effectiveCols * effectiveRows)
    }

    /// Theme-synchronized accent/dot color used for folder title and default theme-matched icons.
    private func syncedFolderThemeColor(for fTheme: KIWIThemeConfiguration) -> Color {
        switch fTheme.dotColor {
        case .pureWhite:
            return Color(red: 0.99, green: 0.995, blue: 1.0)
        case .auto:
            switch fTheme.style {
            case .dotMatrixPure:
                return fTheme.resolvedDotColor
            case .materialYou, .frostedBlur, .liquidGlass:
                return fTheme.accent.primaryColor
            }
        default:
            return fTheme.resolvedDotColor
        }
    }

    public var body: some View {
        let fTheme = effectiveTheme
        let items = Array(folder.apps.prefix(effectiveMaxItems))
        let useDotStyle = folder.styleSettings.useDotMatrixFont
        let textOnlyDot = folder.styleSettings.textOnlyDotMatrix
        let themeColor = syncedFolderThemeColor(for: fTheme)

        if textOnlyDot {
            // Shortcuts-Style Ultra-Clean Translucent Tiles Showing Glowing Dot-Matrix App Names Only!
            shortcutsTextOnlyDotMatrixLayout(items: items, fTheme: fTheme, themeColor: themeColor)
        } else if folder.gridLayout == .grid1x1 {
            // Item #5: 1×1 — Zero icon border, icon fills the entire widget edge-to-edge!
            fullBleedSingleLayout(item: items.first, fTheme: fTheme, themeColor: themeColor, useDotStyle: useDotStyle)
        } else if folder.gridLayout == .grid1x2 {
            // Item #6: 1×2 — Vertical stack (top & bottom) of 2 full-bleed rectangular tiles filling all 4 edges!
            verticalStackedPairLayout(items: items, fTheme: fTheme, themeColor: themeColor, useDotStyle: useDotStyle)
        } else if fitContainer {
            GeometryReader { geo in
                let cols = max(1, effectiveCols)
                let targetRows = max(1, effectiveRows)
                let actualRows = max(1, min(targetRows, (max(1, items.count) + cols - 1) / cols))
                let layoutRows = max(actualRows, targetRows)
                let showHeader = folder.styleSettings.showFolderHeader
                let showLabels = folder.showAppLabels && cols <= 4 && !(size == .small && layoutRows >= 3)
                let headerH: CGFloat = showHeader ? 17 : 0
                let headerGap: CGFloat = showHeader ? (size == .small ? 5 : 7) : 0
                let rowGap: CGFloat = layoutRows == 1 ? 0 : (cols >= 6 ? 6 : (layoutRows <= 2 ? 9 : 7))
                let colGap: CGFloat = cols == 1 ? 0 : (cols >= 6 ? 5.5 : (size == .small ? 8 : 10))
                let labelBlockH: CGFloat = showLabels ? 14 : 0

                let availGridH = max(36, geo.size.height - headerH - headerGap)
                let maxBoxByH = (availGridH - CGFloat(max(0, layoutRows - 1)) * rowGap) / CGFloat(layoutRows) - labelBlockH
                let maxBoxByW = (geo.size.width - CGFloat(max(0, cols - 1)) * colGap) / CGFloat(cols)
                let maxCap: CGFloat = cols == 2 ? 108 : 84
                let boxSize = max(16, min(maxCap, min(maxBoxByH, maxBoxByW)))

                VStack(alignment: .leading, spacing: headerGap) {
                    if showHeader {
                        folderHeaderView(fTheme: fTheme, themeColor: themeColor, useDotStyle: useDotStyle)
                    }

                    // Deterministic VStack/HStack row grid (zero LazyVGrid-in-GeometryReader stall during mode switches)
                    VStack(spacing: rowGap) {
                        ForEach(0..<actualRows, id: \.self) { r in
                            HStack(spacing: colGap) {
                                ForEach(0..<cols, id: \.self) { c in
                                    let idx = r * cols + c
                                    if idx < items.count {
                                        let app = items[idx]
                                        folderAppLaunchTrigger(app: app) {
                                            VStack(spacing: showLabels ? 3 : 0) {
                                                appGlassSquircle(app: app, fTheme: fTheme, themeColor: themeColor, boxSize: boxSize, useDotStyle: useDotStyle)
                                                if showLabels {
                                                    let labelMaxW = max(20, maxBoxByW)
                                                    folderAppLabel(
                                                        app.name,
                                                        fTheme: fTheme,
                                                        themeColor: themeColor,
                                                        boxSize: boxSize,
                                                        useDotStyle: useDotStyle,
                                                        maxWidth: labelMaxW
                                                    )
                                                    .frame(maxWidth: labelMaxW)
                                                }
                                            }
                                            .frame(maxWidth: .infinity)
                                        }
                                    } else {
                                        Color.clear
                                            .frame(maxWidth: .infinity, maxHeight: 1)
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
            let cols = max(1, effectiveCols)
            let defaultBox: CGFloat = cols == 2 ? 58 : (cols >= 6 ? 32 : (size == .small ? 42 : 46))
            let colSpacing: CGFloat = cols >= 6 ? 6 : 10
            let columns = Array(repeating: GridItem(.flexible(), spacing: colSpacing), count: cols)
            let showLabels = folder.showAppLabels && cols <= 4 && size != .small

            VStack(alignment: .leading, spacing: size == .small ? 10 : 12) {
                if folder.styleSettings.showFolderHeader {
                    folderHeaderView(fTheme: fTheme, themeColor: themeColor, useDotStyle: useDotStyle)
                }

                LazyVGrid(columns: columns, spacing: cols >= 6 ? 8 : (size == .large ? 12 : 10)) {
                    ForEach(items) { app in
                        folderAppLaunchTrigger(app: app) {
                            VStack(spacing: showLabels ? 4 : 0) {
                                appGlassSquircle(app: app, fTheme: fTheme, themeColor: themeColor, boxSize: defaultBox, useDotStyle: useDotStyle)
                                if showLabels {
                                    folderAppLabel(app.name, fTheme: fTheme, themeColor: themeColor, boxSize: defaultBox, useDotStyle: useDotStyle)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    // MARK: - Unified Folder App Launch Trigger (iOS 27 Native SystemShortcut + UL Direct + Pure-Black Relay)

    @ViewBuilder
    private func folderAppLaunchTrigger<Label: View>(
        app: LauncherAppItem,
        @ViewBuilder label: () -> Label
    ) -> some View {
        #if KIWI_WIDGET_EXTENSION
        if #available(iOS 27.0, *),
           let rawShortcut = systemShortcutLookup?(app.id),
           let shortcut = rawShortcut as? SystemShortcut {
            // Priority 1: iOS 27 Native `RunSystemShortcutIntent` (`SystemIntent`) — SpringBoard opens ANY app
            // (including WeChat/Alipay/Xiaohongshu/Douyin) or Shortcut directly with 0% host wakeup and 0% flash!
            Button(intent: RunSystemShortcutIntent(shortcut: shortcut)) {
                label()
            }
            .buttonStyle(.plain)
        } else if folder.styleSettings.preferUniversalLinks,
                  let universalURL = app.resolvedUniversalLinkURL {
            // Priority 2: Universal Link apps via dual-target `KIWILaunchUniversalLinkIntent` (`OpensIntent`).
            // NOTE: Never pass `OpenURLIntent(externalURL)` directly to `Button(intent:)` — WidgetKit drops
            // external domains not owned by the host app!
            Button(intent: KIWILaunchUniversalLinkIntent(urlString: universalURL.absoluteString)) {
                label()
            }
            .buttonStyle(.plain)
        } else if size == .small {
            // Priority 3A: WidgetKit ignores multi-target `Link` on `.systemSmall`; `Button(intent:)` gives every
            // 1×2 / 2×2 Small Folder icon an independent hit target with immediate foreground `#000000` relay!
            Button(intent: KIWILaunchAppRelayIntent(relayURLString: app.widgetRelayLaunchURL.absoluteString)) {
                label()
            }
            .buttonStyle(.plain)
        } else {
            // Priority 3B: Medium / Large / ExtraLarge `#000000` instant URL-scheme relay fallback.
            Link(destination: app.widgetRelayLaunchURL) {
                label()
            }
        }
        #else
        Link(destination: app.launchURL) {
            label()
        }
        #endif
    }

    // MARK: - Shortcuts-Style Text-Only Glowing Dot-Matrix App Name Tiles (Zero App Icon!)

    @ViewBuilder
    private func shortcutsTextOnlyDotMatrixLayout(
        items: [LauncherAppItem],
        fTheme: KIWIThemeConfiguration,
        themeColor: Color
    ) -> some View {
        GeometryReader { geo in
            let cols = max(1, effectiveCols)
            let rows = max(1, effectiveRows)
            let showHeader = folder.styleSettings.showFolderHeader && rows <= 3 && folder.gridLayout != .grid4x2 && folder.gridLayout != .grid1x1
            let headerH: CGFloat = showHeader ? 17 : 0
            let headerGap: CGFloat = showHeader ? 6 : 0
            let colGap: CGFloat = cols == 1 ? 0 : (cols >= 4 ? 6 : 9)
            let rowGap: CGFloat = rows == 1 ? 0 : (rows >= 4 ? 8 : 9)

            let availH = max(32, geo.size.height - headerH - headerGap)
            let tileW = max(24, (geo.size.width - CGFloat(cols - 1) * colGap) / CGFloat(cols))
            let tileH = max(22, (availH - CGFloat(rows - 1) * rowGap) / CGFloat(rows))
            let tileRadius = min(20, min(tileW, tileH) * 0.28)
            let horizPad: CGFloat = tileW >= 100 ? 12 : (tileW >= 68 ? 8 : 5)
            let nameTargetH: CGFloat = {
                if folder.gridLayout == .grid1x1 {
                    return min(28, tileH * 0.28)
                }
                if tileH >= 64 {
                    return 18.5
                }
                if tileH >= 46 {
                    return 16.0
                }
                return max(11.5, min(15.0, tileH * 0.42))
            }()

            VStack(alignment: .leading, spacing: headerGap) {
                if showHeader {
                    folderHeaderView(fTheme: fTheme, themeColor: themeColor, useDotStyle: true)
                }

                VStack(spacing: rowGap) {
                    ForEach(0..<rows, id: \.self) { r in
                        HStack(spacing: colGap) {
                            ForEach(0..<cols, id: \.self) { c in
                                let idx = r * cols + c
                                if idx < items.count {
                                    let app = items[idx]
                                    let appTint = Color(kiwiHex: app.tintHex)
                                    let glyphColor: Color = (!forceGlyphTint && folder.styleSettings.coloredGlyphs)
                                        ? appTint
                                        : themeColor

                                    folderAppLaunchTrigger(app: app) {
                                        ZStack {
                                            #if canImport(UIKit)
                                            KIWIDotMatrixAppNameView(
                                                app.name,
                                                targetHeight: nameTargetH,
                                                maxWidth: max(20, tileW - horizPad * 2),
                                                color: glyphColor,
                                                glowColor: fTheme.resolvedDotGlowColor,
                                                glowIntensity: fTheme.resolvedGlowMultiplier
                                            )
                                            #else
                                            Text(app.name)
                                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                                .foregroundStyle(glyphColor)
                                                .lineLimit(1)
                                            #endif
                                        }
                                        .padding(.horizontal, horizPad)
                                        .frame(width: tileW, height: tileH, alignment: .center)
                                        .background {
                                            folderTileBackdrop(
                                                cornerRadius: tileRadius,
                                                fTheme: fTheme,
                                                glyphColor: glyphColor,
                                                tintedFill: !forceGlyphTint && folder.styleSettings.coloredGlyphs,
                                                isLargeTile: true
                                            )
                                        }
                                        .contentShape(RoundedRectangle(cornerRadius: tileRadius, style: .continuous))
                                    }
                                } else {
                                    RoundedRectangle(cornerRadius: tileRadius, style: .continuous)
                                        .fill(Color.white.opacity(0.035))
                                        .frame(width: tileW, height: tileH)
                                }
                            }
                        }
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }

    // MARK: - 1×1 Full-Bleed Borderless Single Icon (Fills Entire Widget Edge-to-Edge)

    @ViewBuilder
    private func fullBleedSingleLayout(
        item: LauncherAppItem?,
        fTheme: KIWIThemeConfiguration,
        themeColor: Color,
        useDotStyle: Bool
    ) -> some View {
        GeometryReader { geo in
            if let app = item {
                let glyphColor: Color = (!forceGlyphTint && folder.styleSettings.coloredGlyphs)
                    ? Color(kiwiHex: app.tintHex)
                    : themeColor
                let minSide = max(24, min(geo.size.width, geo.size.height))

                folderAppLaunchTrigger(app: app) {
                    ZStack {
                        if useDotStyle {
                            DotMatrixFolderSymbolGlyph(
                                app: app,
                                side: minSide * 0.80,
                                color: glyphColor,
                                glowIntensity: fTheme.resolvedGlowMultiplier,
                                showDimBackdrop: true
                            )
                        } else {
                            #if canImport(UIKit)
                            if let data = app.customIconData, let uiImg = KIWIFolderIconImageCache.image(for: app.id, data: data) {
                                #if KIWI_WIDGET_EXTENSION
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .widgetAccentedRenderingMode(.fullColor)
                                    .scaledToFill()
                                    .frame(width: geo.size.width, height: geo.size.height)
                                    .clipped()
                                #else
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: geo.size.width, height: geo.size.height)
                                    .clipped()
                                #endif
                            } else {
                                fullBleedSymbol(symbolName: app.symbolName, pointSize: minSide * 0.56, color: glyphColor)
                            }
                            #else
                            fullBleedSymbol(symbolName: app.symbolName, pointSize: minSide * 0.56, color: glyphColor)
                            #endif
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
                    .contentShape(Rectangle())
                }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "plus.app")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(themeColor.opacity(0.65))
                    KIWIWidgetTintedText(
                        "添加应用",
                        size: 11.5,
                        weight: .semibold,
                        design: .rounded,
                        color: themeColor.opacity(0.75),
                        preserveColorInClearMode: fTheme.dotColor != .pureWhite
                    )
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }

    @ViewBuilder
    private func fullBleedSymbol(symbolName: String, pointSize: CGFloat, color: Color) -> some View {
        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor,
           let symImg = KIWIWidgetBitmapRenderer.renderSymbol(
               systemName: symbolName,
               pointSize: pointSize,
               weight: .semibold,
               color: color
           ) {
            Image(uiImage: symImg)
                .widgetAccentedRenderingMode(.fullColor)
        } else {
            Image(systemName: symbolName)
                .font(.system(size: pointSize, weight: .semibold))
                .foregroundStyle(color)
        }
        #else
        Image(systemName: symbolName)
            .font(.system(size: pointSize, weight: .semibold))
            .foregroundStyle(color)
        #endif
    }

    // MARK: - 1×2 Vertical Top-Bottom Full-Edge Rectangular Tiles

    @ViewBuilder
    private func verticalStackedPairLayout(
        items: [LauncherAppItem],
        fTheme: KIWIThemeConfiguration,
        themeColor: Color,
        useDotStyle: Bool
    ) -> some View {
        GeometryReader { geo in
            let pair = Array(items.prefix(2))
            let gap: CGFloat = 6
            let tileH = max(28, (geo.size.height - gap) * 0.5)
            let isCompactW = geo.size.width < 190
            let iconSide = max(20, min(tileH * 0.62, isCompactW ? 34 : 44))
            let cornerR: CGFloat = min(18, tileH * 0.30)

            VStack(spacing: gap) {
                ForEach(0..<2, id: \.self) { slot in
                    if slot < pair.count {
                        let app = pair[slot]
                        let glyphColor: Color = (!forceGlyphTint && folder.styleSettings.coloredGlyphs)
                            ? Color(kiwiHex: app.tintHex)
                            : themeColor

                        folderAppLaunchTrigger(app: app) {
                            HStack(spacing: isCompactW ? 10 : 14) {
                                Group {
                                    if useDotStyle {
                                        DotMatrixFolderSymbolGlyph(
                                            app: app,
                                            side: iconSide,
                                            color: glyphColor,
                                            glowIntensity: fTheme.resolvedGlowMultiplier,
                                            showDimBackdrop: fTheme.style == .dotMatrixPure
                                        )
                                    } else {
                                        #if canImport(UIKit)
                                        if let data = app.customIconData, let uiImg = KIWIFolderIconImageCache.image(for: app.id, data: data) {
                                            #if KIWI_WIDGET_EXTENSION
                                            Image(uiImage: uiImg)
                                                .resizable()
                                                .widgetAccentedRenderingMode(.fullColor)
                                                .scaledToFill()
                                                .frame(width: iconSide, height: iconSide)
                                                .clipShape(RoundedRectangle(cornerRadius: iconSide * 0.24, style: .continuous))
                                            #else
                                            Image(uiImage: uiImg)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: iconSide, height: iconSide)
                                                .clipShape(RoundedRectangle(cornerRadius: iconSide * 0.24, style: .continuous))
                                            #endif
                                        } else {
                                            fullBleedSymbol(symbolName: app.symbolName, pointSize: iconSide * 0.72, color: glyphColor)
                                                .frame(width: iconSide, height: iconSide)
                                        }
                                        #else
                                        Image(systemName: app.symbolName)
                                            .font(.system(size: iconSide * 0.72, weight: .semibold))
                                            .foregroundStyle(glyphColor)
                                            .frame(width: iconSide, height: iconSide)
                                        #endif
                                    }
                                }

                                if folder.showAppLabels {
                                    KIWIWidgetTintedText(
                                        app.name,
                                        size: isCompactW ? 12.5 : 15,
                                        weight: .bold,
                                        design: useDotStyle ? .monospaced : .rounded,
                                        color: glyphColor.opacity(0.95),
                                        minimumScaleFactor: 0.72,
                                        preserveColorInClearMode: fTheme.dotColor != .pureWhite
                                    )
                                }

                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, isCompactW ? 12 : 18)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background {
                                folderTileBackdrop(
                                    cornerRadius: cornerR,
                                    fTheme: fTheme,
                                    glyphColor: glyphColor,
                                    tintedFill: !forceGlyphTint && folder.styleSettings.coloredGlyphs,
                                    isLargeTile: true
                                )
                            }
                        }
                    } else {
                        RoundedRectangle(cornerRadius: cornerR, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    @ViewBuilder
    private func folderHeaderView(
        fTheme: KIWIThemeConfiguration,
        themeColor: Color,
        useDotStyle: Bool
    ) -> some View {
        let preserveColor = (fTheme.dotColor != .pureWhite && fTheme.style != .dotMatrixPure)
        let indicatorColor = fTheme.resolvedAccentColor
        HStack(spacing: 6) {
            KIWIWidgetStatusIndicator(
                isCapsule: fTheme.style == .materialYou,
                width: fTheme.style == .materialYou ? 10 : 6,
                height: fTheme.style == .materialYou ? 5 : 6,
                color: indicatorColor,
                glowColor: indicatorColor.opacity(0.75),
                glowRadius: fTheme.style == .dotMatrixPure ? 2 : 3.5
            )
            KIWIWidgetTintedText(
                folder.title,
                size: (useDotStyle || fTheme.style == .dotMatrixPure) ? 12.5 : 13,
                weight: .bold,
                design: (useDotStyle || fTheme.style == .dotMatrixPure) ? .monospaced : .rounded,
                color: themeColor,
                glowColor: preserveColor ? themeColor.opacity(0.32 * fTheme.dotGlowIntensity) : nil,
                glowRadius: preserveColor ? 2.6 : 0,
                minimumScaleFactor: 0.74,
                preserveColorInClearMode: preserveColor
            )
            Spacer(minLength: 2)
        }
    }

    @ViewBuilder
    private func folderAppLabel(
        _ name: String,
        fTheme: KIWIThemeConfiguration,
        themeColor: Color,
        boxSize: CGFloat,
        useDotStyle: Bool,
        maxWidth: CGFloat? = nil
    ) -> some View {
        let labelSize: CGFloat = boxSize >= 72 ? 12 : (boxSize < 34 ? 9 : 10.5)
        let preserveColor = (fTheme.dotColor != .pureWhite)
        KIWIWidgetTintedText(
            name,
            size: labelSize,
            weight: useDotStyle ? .semibold : .medium,
            design: useDotStyle ? .monospaced : .rounded,
            color: themeColor.opacity(0.90),
            minimumScaleFactor: 0.70,
            preserveColorInClearMode: preserveColor,
            maxWidth: maxWidth
        )
    }

    /// Style-faithful folder tile surface supporting all 4 KIWI design languages
    /// (`Liquid Glass`, `高斯毛玻璃`, `Google MD3`, and `纯粹点阵`) across main app & WidgetKit.
    @ViewBuilder
    private func folderTileBackdrop(
        cornerRadius: CGFloat,
        fTheme: KIWIThemeConfiguration,
        glyphColor: Color,
        tintedFill: Bool,
        isLargeTile: Bool = false
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        switch fTheme.style {
        case .liquidGlass:
            let baseTint = tintedFill ? glyphColor.opacity(0.08) : Color.white.opacity(max(0.055, min(0.18, 0.055 + fTheme.glassOpacityLevel * 0.35)))
            ZStack {
                shape.fill(baseTint)
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.36 * fTheme.specularRimIntensity), location: 0.0),
                            .init(color: fTheme.resolvedAccentColor.opacity(0.14 * fTheme.specularRimIntensity), location: 0.25),
                            .init(color: .white.opacity(0.04), location: 0.58),
                            .init(color: .white.opacity(0.18 * fTheme.specularRimIntensity), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: isLargeTile ? 0.9 : 0.7
                )
            }

        case .frostedBlur:
            ZStack {
                shape.fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.28, green: 0.33, blue: 0.43).opacity(0.66),
                            Color(red: 0.17, green: 0.21, blue: 0.30).opacity(0.74)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.24), Color.clear],
                        startPoint: .topLeading,
                        endPoint: .center
                    )
                )
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.50), Color.white.opacity(0.20)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: isLargeTile ? 1.15 : 1.0
                )
            }

        case .materialYou:
            ZStack {
                shape.fill(fTheme.resolvedMD3Secondary.opacity(0.88))
                shape.strokeBorder(fTheme.resolvedAccentColor.opacity(0.52), lineWidth: isLargeTile ? 1.5 : 1.25)
            }

        case .dotMatrixPure:
            ZStack {
                shape.fill(Color(red: 0.016, green: 0.020, blue: 0.028).opacity(0.95))
                shape.strokeBorder(Color.white.opacity(0.32), lineWidth: isLargeTile ? 1.0 : 0.85)
                shape
                    .inset(by: isLargeTile ? 2.5 : 2.0)
                    .strokeBorder(
                        fTheme.resolvedAccentColor.opacity(isLargeTile ? 0.30 : 0.24),
                        style: StrokeStyle(lineWidth: 0.65, dash: [2.0, 2.6])
                    )
            }
        }
    }

    /// Style-aware squircle tile honoring Liquid Glass, Frosted Blur, Material You, and Pure Dot-Matrix.
    private func appGlassSquircle(
        app: LauncherAppItem,
        fTheme: KIWIThemeConfiguration,
        themeColor: Color,
        boxSize: CGFloat,
        useDotStyle: Bool
    ) -> some View {
        let ratio = folder.styleSettings.useIndependentStyle && !ignoreFolderStyleOverride
            ? CGFloat(folder.styleSettings.iconCornerRatio)
            : (fTheme.style == .materialYou ? 0.45 : (fTheme.style == .dotMatrixPure ? 0.16 : 0.24))
        let radius: CGFloat = boxSize * ratio
        let appTint = Color(kiwiHex: app.tintHex)
        let glyphColor: Color = (!forceGlyphTint && folder.styleSettings.coloredGlyphs)
            ? appTint
            : themeColor

        let showPhotoDirect = (!useDotStyle && app.customIconData != nil)

        return ZStack {
            if !showPhotoDirect {
                folderTileBackdrop(
                    cornerRadius: radius,
                    fTheme: fTheme,
                    glyphColor: glyphColor,
                    tintedFill: !forceGlyphTint && folder.styleSettings.coloredGlyphs,
                    isLargeTile: false
                )
            }

            appSquircleIconContent(
                app: app,
                fTheme: fTheme,
                boxSize: boxSize,
                radius: radius,
                glyphColor: glyphColor,
                useDotStyle: useDotStyle
            )

            if showPhotoDirect {
                let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
                switch fTheme.style {
                case .materialYou:
                    shape.strokeBorder(fTheme.resolvedAccentColor.opacity(0.65), lineWidth: 1.6)
                case .dotMatrixPure:
                    shape.strokeBorder(Color.white.opacity(0.42), lineWidth: 1.0)
                case .frostedBlur:
                    shape.strokeBorder(Color.white.opacity(0.46), lineWidth: 1.1)
                case .liquidGlass:
                    shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 0.7)
                }
            }
        }
        .frame(width: boxSize, height: boxSize)
    }

    @ViewBuilder
    private func appSquircleIconContent(
        app: LauncherAppItem,
        fTheme: KIWIThemeConfiguration,
        boxSize: CGFloat,
        radius: CGFloat,
        glyphColor: Color,
        useDotStyle: Bool
    ) -> some View {
        // When Dot-Matrix Style is enabled, ALL icons — including App Store searched icons with `customIconData` —
        // automatically render as glowing 11×11 LED dot-matrix icons (auto-drawn from the original icon)!
        if useDotStyle {
            DotMatrixFolderSymbolGlyph(
                app: app,
                side: boxSize * 0.68,
                color: glyphColor,
                glowIntensity: fTheme.resolvedGlowMultiplier,
                showDimBackdrop: fTheme.style == .dotMatrixPure
            )
        } else {
            #if canImport(UIKit)
            if let data = app.customIconData, let uiImg = KIWIFolderIconImageCache.image(for: app.id, data: data) {
                #if KIWI_WIDGET_EXTENSION
                Image(uiImage: uiImg)
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .scaledToFill()
                    .frame(width: boxSize, height: boxSize)
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                #else
                Image(uiImage: uiImg)
                    .resizable()
                    .scaledToFill()
                    .frame(width: boxSize, height: boxSize)
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                #endif
            } else {
                fullBleedSymbol(symbolName: app.symbolName, pointSize: boxSize * 0.42, color: glyphColor)
            }
            #else
            Image(systemName: app.symbolName)
                .font(.system(size: boxSize * 0.42, weight: .semibold))
                .foregroundStyle(glyphColor)
            #endif
        }
    }
}

// MARK: - 6B. 11×11 High-Definition LED Dot-Matrix Folder Icon Renderer (45+ Iconic Glyphs + Auto Icon Rasterizer!)

private struct DotMatrixFolderSymbolGlyph: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    var app: LauncherAppItem
    var side: CGFloat
    var color: Color
    var glowIntensity: Double
    var showDimBackdrop: Bool = false

    private static let gridSize = 11
    private static let handCraftedCacheLock = NSLock()
    nonisolated(unsafe) private static var handCraftedWeightsCache: [String: [Float]] = [:]

    private static func cachedHandCraftedWeights(name: String, symbolName: String) -> [Float] {
        let key = "\(name.lowercased())|\(symbolName.lowercased())"
        handCraftedCacheLock.lock()
        if let cached = handCraftedWeightsCache[key] {
            handCraftedCacheLock.unlock()
            return cached
        }
        handCraftedCacheLock.unlock()

        let computed = weightsFromPattern(handCrafted11x11(name: name, symbolName: symbolName))
        handCraftedCacheLock.lock()
        handCraftedWeightsCache[key] = computed
        handCraftedCacheLock.unlock()
        return computed
    }

    /// Resolves `11×11` LED activation weights (`0.0...1.0`):
    /// 1. If the app has a real App Store / custom photo icon (`customIconData`), automatically draws an 11×11
    ///    dot-matrix silhouette directly from the original app icon!
    /// 2. Otherwise matches our expanded 45+ hand-crafted 11×11 pixel-art app glyph library (O(1) cached)!
    private var resolvedWeights: [Float] {
        #if canImport(UIKit)
        if let data = app.customIconData, let uiImg = KIWIFolderIconImageCache.image(for: app.id, data: data) {
            let key = "\(app.id.uuidString)-\(data.count)"
            return KIWIWidgetBitmapRenderer.rasterizeIconToDotWeights(
                image: uiImg,
                cacheKey: key,
                grid: Self.gridSize
            )
        }
        #endif
        return Self.cachedHandCraftedWeights(name: app.name, symbolName: app.symbolName)
    }

    private static func weightsFromPattern(_ rows: [String]) -> [Float] {
        var raw = [Float](repeating: 0, count: gridSize * gridSize)
        var minR = gridSize, maxR = -1, minC = gridSize, maxC = -1
        for r in 0..<min(gridSize, rows.count) {
            let chars = Array(rows[r])
            for c in 0..<min(gridSize, chars.count) {
                let val: Float
                switch chars[c] {
                case "#": val = 1.0
                case "+": val = 0.55
                default: val = 0
                }
                if val > 0 {
                    raw[r * gridSize + c] = val
                    minR = min(minR, r); maxR = max(maxR, r)
                    minC = min(minC, c); maxC = max(maxC, c)
                }
            }
        }
        guard maxR >= minR && maxC >= minC else { return raw }
        let spanR = maxR - minR + 1
        let spanC = maxC - minC + 1
        let shiftR = ((gridSize - spanR) / 2) - minR
        let shiftC = ((gridSize - spanC) / 2) - minC
        if shiftR == 0 && shiftC == 0 { return raw }

        var centered = [Float](repeating: 0, count: gridSize * gridSize)
        for r in minR...maxR {
            for c in minC...maxC {
                let nr = r + shiftR
                let nc = c + shiftC
                if nr >= 0 && nr < gridSize && nc >= 0 && nc < gridSize {
                    centered[nr * gridSize + nc] = raw[r * gridSize + c]
                }
            }
        }
        return centered
    }

    private static func handCrafted11x11(name: String, symbolName: String) -> [String] {
        let n = name.lowercased()
        let s = symbolName.lowercased()

        // App-Specific Recognizable 11×11 Iconic Silhouettes
        if n.contains("微信") || n.contains("wechat") {
            return [
                ".######....",
                "########...",
                "##+##+##...",
                "########...",
                ".###.#####.",
                "..#.#######",
                "....##+#+##",
                "....#######",
                ".....#####.",
                "........##.",
                "..........."
            ]
        } else if n.contains("支付宝") || n.contains("alipay") {
            return [
                ".....#.....",
                "..#######..",
                ".....#.....",
                ".#########.",
                ".....#.....",
                "..#######..",
                "......#....",
                "..####+#...",
                ".##....##..",
                "..####..##.",
                "..........."
            ]
        } else if n.contains("扫一扫") || s.contains("qrcode") {
            return [
                "###.....###",
                "#.#.....#.#",
                "###.....###",
                "...........",
                ".#########.",
                "...........",
                "###..#..###",
                "#.#.#.#.#.#",
                "###..#..###",
                "...........",
                "..........."
            ]
        } else if n.contains("抖音") || n.contains("tiktok") {
            return [
                "......##...",
                "......###..",
                "......#.##.",
                "......#..##",
                "......#....",
                "..###.#....",
                ".##..##....",
                ".#....#....",
                ".##..##....",
                "..####.....",
                "..........."
            ]
        } else if n.contains("芒果") || n.contains("imgotv") || n.contains("mango") {
            // Iconic Mango TV rounded ribbon "M" / Mango leaf silhouette
            return [
                "......###..",
                ".....##....",
                "...#####...",
                "..#######..",
                ".####+####.",
                ".###+#+###.",
                ".###...###.",
                "..#######..",
                "...#####...",
                "....###....",
                "..........."
            ]
        } else if n.contains("netflix") || n.contains("nflx") {
            // Iconic Netflix ribbon "N"
            return [
                ".##.....##.",
                ".###....##.",
                ".####...##.",
                ".##.##..##.",
                ".##..##.##.",
                ".##...####.",
                ".##....###.",
                ".##.....##.",
                ".##.....##.",
                "...........",
                "..........."
            ]
        } else if n.contains("instagram") || n == "ins" {
            // Iconic Instagram rounded camera frame + lens ring + top-right dot
            return [
                "..#######..",
                ".#.......#.",
                "#.......#.#",
                "#...###...#",
                "#..#...#..#",
                "#..#...#..#",
                "#...###...#",
                "#.........#",
                ".#.......#.",
                "..#######..",
                "..........."
            ]
        } else if n.contains("moonlight") || n.contains("steam") || s.contains("gamecontroller") {
            // Crisp Game Streaming / Controller silhouette
            return [
                "...........",
                "..#######..",
                ".#########.",
                "##.#...#.##",
                "#.###.#.#.#",
                "##.#...#.##",
                "###########",
                "###.....###",
                ".##.....##.",
                "...........",
                "..........."
            ]
        } else if n.contains("腾讯视频") || n.contains("txvideo") {
            // Iconic Tencent Video overlapping play triangles
            return [
                "..##.......",
                "..####.....",
                "..##+##....",
                "..##..##...",
                "..##...##..",
                "..##....##.",
                "..##...##..",
                "..##..##...",
                "..##+##....",
                "..####.....",
                "..##......."
            ]
        } else if n.contains("爱奇艺") || n.contains("iqiyi") {
            // Iconic iQIYI rounded "Q" with center play triangle
            return [
                "..#######..",
                ".##.....##.",
                "##..##...##",
                "##..###..##",
                "##..####.##",
                "##..###..##",
                "##..##...##",
                ".##.....##.",
                "..#######..",
                "........##.",
                "..........."
            ]
        } else if n.contains("优酷") || n.contains("youku") || n.contains("movo") {
            // Crisp Cinema Play Circle emblem
            return [
                "...#####...",
                ".##.....##.",
                "##..#....##",
                "#...###...#",
                "#...####..#",
                "#...###...#",
                "##..#....##",
                ".##.....##.",
                "...#####...",
                "...........",
                "..........."
            ]
        } else if n.contains("快手") || n.contains("kwai") {
            // Iconic Kuaishou twin-reel cine camera
            return [
                ".###..###..",
                ".#.#..#.#..",
                ".###..###..",
                ".#######...",
                ".#######.#.",
                ".########..",
                ".#######.#.",
                ".#######...",
                "...........",
                "...........",
                "..........."
            ]
        } else if n.contains("qq音乐") || n.contains("qqmusic") {
            // Iconic QQ Music circled eighth-note
            return [
                "...#####...",
                ".##..###.##",
                "##...#..###",
                "#....#....#",
                "#...##....#",
                "#..###....#",
                "##..##...##",
                ".##.....##.",
                "...#####...",
                "...........",
                "..........."
            ]
        } else if n.contains("网易云") || n.contains("cloudmusic") {
            // Iconic NetEase Cloud Music vinyl swirl
            return [
                ".....###...",
                "....#...#..",
                "..###.#....",
                ".#..#.#..#.",
                "#..#..#...#",
                "#..#.###..#",
                "#..#...#..#",
                ".#..###..#.",
                "..#######..",
                "...........",
                "..........."
            ]
        } else if n.contains("酷狗") || n.contains("kugou") {
            // Iconic KuGou bold "K" inside sound badge
            return [
                "..#######..",
                ".#.......#.",
                "#..#...#..#",
                "#..#..#...#",
                "#..###....#",
                "#..#..#...#",
                "#..#...#..#",
                ".#.......#.",
                "..#######..",
                "...........",
                "..........."
            ]
        } else if n.contains("小宇宙") || n.contains("cosmos") || n.contains("播客") {
            // Iconic Xiaoyuzhou ringed Saturn planet
            return [
                "........##.",
                "...###.##..",
                "..#####....",
                ".######....",
                "#######.#..",
                "###.####...",
                "..#####....",
                ".##.###....",
                "##.........",
                "...........",
                "..........."
            ]
        } else if n.contains("喜马拉雅") || n.contains("iting") {
            // Iconic Ximalaya mountain peak wave
            return [
                ".....#.....",
                "....###....",
                "....###....",
                "..#.###.#..",
                "..#######..",
                ".#########.",
                "###########",
                "##..###..##",
                "...........",
                "...........",
                "..........."
            ]
        } else if n == "qq" || n.contains("腾讯qq") {
            // Iconic QQ Penguin silhouette
            return [
                "....###....",
                "...#####...",
                "...#+#+#...",
                "...#####...",
                "..#######..",
                ".###+++###.",
                ".##+++++##.",
                "..#######..",
                "..##...##..",
                ".###...###.",
                "..........."
            ]
        } else if n.contains("微博") || n.contains("weibo") {
            // Iconic Weibo eye + broadcast signal arcs
            return [
                ".......###.",
                "......#..##",
                "...###..#.#",
                "..#####....",
                ".##...##...",
                "##..#..##..",
                "##.###.##..",
                ".##...##...",
                "..#####....",
                "...........",
                "..........."
            ]
        } else if n.contains("知乎") || n.contains("zhihu") {
            // Iconic Zhihu "?" / knowledge emblem
            return [
                "..#######..",
                ".#.......#.",
                "#...###...#",
                "#..#...#..#",
                "#.....##..#",
                "#....##...#",
                "#.........#",
                "#....#....#",
                ".#.......#.",
                "..#######..",
                "..........."
            ]
        } else if n.contains("豆瓣") || n.contains("douban") {
            // Iconic Douban "豆" emblem
            return [
                ".#########.",
                "...........",
                "..#######..",
                "..#.....#..",
                "..#.....#..",
                "..#######..",
                "...#...#...",
                "...#...#...",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if n.contains("饿了么") || n.contains("eleme") {
            // Iconic Ele.me stylized "e"
            return [
                "...#####...",
                ".##.....##.",
                "##.......##",
                "##..#####.#",
                "##.######..",
                "##.........",
                "##......##.",
                ".##....##..",
                "...#####...",
                "...........",
                "..........."
            ]
        } else if n.contains("大众点评") || n.contains("dianping") {
            // Iconic 5-point star badge
            return [
                ".....#.....",
                "....###....",
                "....###....",
                ".#########.",
                "..#######..",
                "...#####...",
                "..###.###..",
                ".##.....##.",
                "...........",
                "...........",
                "..........."
            ]
        } else if n.contains("美团") || n.contains("meituan") {
            // Iconic Meituan kangaroo ears & smile
            return [
                ".##.....##.",
                ".###...###.",
                ".#########.",
                "#.........#",
                "#..#...#..#",
                "#.........#",
                "#..#####..#",
                ".#.......#.",
                "..#######..",
                "...........",
                "..........."
            ]
        } else if n.contains("京东") || n.contains("jd") {
            // Iconic JD Joy dog ears & nose
            return [
                ".##.....##.",
                "####...####",
                "###########",
                ".#.......#.",
                ".#.##.##.#.",
                ".#...#...#.",
                ".#..###..#.",
                "..#######..",
                "...........",
                "...........",
                "..........."
            ]
        } else if n.contains("得物") || n.contains("dewu") {
            // Iconic Dewu sneaker / crest
            return [
                "...........",
                "..##.......",
                "..###......",
                "..####..##.",
                "..########.",
                ".##########",
                "###########",
                "###########",
                "...........",
                "...........",
                "..........."
            ]
        } else if n.contains("瑞幸") || n.contains("星巴克") || s.contains("cup.and.saucer") {
            // Crisp Coffee Cup + steam silhouette
            return [
                "...#...#...",
                "....#...#..",
                "...........",
                ".#######...",
                ".#.....###.",
                ".#.....#.#.",
                ".#.....###.",
                "..#####....",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if n.contains("高德") || n.contains("百度地图") || n.contains("地图") {
            // Crisp Navigation Paper-Dart Arrow
            return [
                ".....#.....",
                "....###....",
                "...#####...",
                "...#####...",
                "..#######..",
                ".####.####.",
                ".###...###.",
                "##.......##",
                "#.........#",
                "...........",
                "..........."
            ]
        } else if n.contains("滴滴") || n.contains("didi") {
            // Iconic DiDi open "D" steering curve
            return [
                ".#######...",
                ".########..",
                ".##....###.",
                ".##.....##.",
                "........##.",
                ".##.....##.",
                ".##....###.",
                ".########..",
                ".#######...",
                "...........",
                "..........."
            ]
        } else if n.contains("12306") || s.contains("tram") {
            // Crisp High-Speed Bullet Train front
            return [
                "...#####...",
                "..#######..",
                ".##.....##.",
                ".#..###..#.",
                ".#########.",
                ".#.#...#.#.",
                ".#########.",
                "..#.....#..",
                ".##.....##.",
                "...........",
                "..........."
            ]
        } else if n.contains("gemini") || n.contains("antigravity") {
            // Iconic 4-point Gemini / Antigravity star
            return [
                ".....#.....",
                ".....#.....",
                "....###....",
                "...#####...",
                "..#######..",
                "###########",
                "..#######..",
                "...#####...",
                "....###....",
                ".....#.....",
                ".....#....."
            ]
        } else if n.contains("perplexity") {
            // Iconic Perplexity geometric prism star
            return [
                ".#...#...#.",
                "..#..#..#..",
                ".#########.",
                "..#..#..#..",
                "#.#..#..#.#",
                ".#########.",
                "..#..#..#..",
                ".#...#...#.",
                ".....#.....",
                "...........",
                "..........."
            ]
        } else if n.contains("grok") {
            // Iconic Grok slashed black-hole orbit ring
            return [
                "........##.",
                "...#####...",
                "..#....##..",
                ".#....##.#.",
                ".#...##..#.",
                ".#..##...#.",
                ".#.##....#.",
                "..##....#..",
                ".##.####...",
                "##.........",
                "..........."
            ]
        } else if n.contains("豆包") || n.contains("doubao") {
            // Friendly AI orb face
            return [
                "...#####...",
                ".#########.",
                "##.......##",
                "#..##.##..#",
                "#..##.##..#",
                "#.........#",
                "#...###...#",
                "##.......##",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if n.contains("notion") {
            // Iconic Notion "N" cube
            return [
                "..#######..",
                ".#########.",
                ".#.......#.",
                ".#.##..#.#.",
                ".#.###.#.#.",
                ".#.#.###.#.",
                ".#.#..##.#.",
                ".#.......#.",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if n.contains("obsidian") || s.contains("diamond") {
            // Iconic Obsidian crystal gem
            return [
                ".....#.....",
                "....###....",
                "...#####...",
                "..##+#+##..",
                ".###+++###.",
                ".##+++++##.",
                "..#######..",
                "...#####...",
                "....###....",
                ".....#.....",
                "..........."
            ]
        } else if n.contains("wps") {
            // Iconic WPS ribbon "W"
            return [
                "...........",
                "#.........#",
                "##.......##",
                "##...#...##",
                ".##.###.##.",
                ".###.#.###.",
                "..##...##..",
                "..##...##..",
                "...........",
                "...........",
                "..........."
            ]
        } else if n.contains("网盘") || n.contains("云盘") || n.contains("icloud") {
            // Crisp Cloud Drive icon
            return [
                "...........",
                "....###....",
                "..#######..",
                ".#########.",
                "###########",
                "###########",
                ".#########.",
                "...........",
                "....###....",
                "...........",
                "..........."
            ]
        } else if n.contains("chrome") {
            // Iconic Chrome concentric tri-ring
            return [
                "...#####...",
                ".##.....##.",
                "##..###..##",
                "#..#####..#",
                "#..#####..#",
                "#..#####..#",
                "##..###..##",
                ".##.....##.",
                "...#####...",
                "...........",
                "..........."
            ]
        } else if n.contains("safari") || n.contains("夸克") {
            // Iconic Compass dial
            return [
                "...#####...",
                ".##.....##.",
                "##.....#.##",
                "#....###..#",
                "#...###...#",
                "#..###....#",
                "##.#.....##",
                ".##.....##.",
                "...#####...",
                "...........",
                "..........."
            ]
        } else if n.contains("discord") {
            // Iconic Discord Clyde visor
            return [
                "...........",
                "..##...##..",
                ".#########.",
                "###########",
                "##.##.##.##",
                "##.##.##.##",
                "###########",
                ".##.###.##.",
                "..#.....#..",
                "...........",
                "..........."
            ]
        } else if n.contains("reddit") {
            // Iconic Reddit Snoo antenna head
            return [
                ".....###...",
                ".....#..#..",
                "...#####...",
                ".#########.",
                "##.##.##.##",
                "###########",
                "##..###..##",
                ".#########.",
                "...#####...",
                "...........",
                "..........."
            ]
        } else if n.contains("whatsapp") {
            // WhatsApp ring + receiver
            return [
                "...#####...",
                ".##.....##.",
                "##.##....##",
                "#..##.....#",
                "#...###...#",
                "#.....##..#",
                "##....##.##",
                ".##.....##.",
                ".#########.",
                "##.........",
                "..........."
            ]
        } else if n.contains("tailscale") {
            // Iconic Tailscale 3×3 mesh dots
            return [
                "...........",
                ".##..##.##.",
                ".##..##.##.",
                "...........",
                ".##..##.##.",
                ".##..##.##.",
                "...........",
                ".....##....",
                ".....##....",
                "...........",
                "..........."
            ]
        } else if n.contains("1password") || n.contains("bitwarden") || s.contains("key") {
            // Keyhole / Vault emblem
            return [
                "...#####...",
                "..##...##..",
                ".##..#..##.",
                ".##.###.##.",
                ".##.###.##.",
                ".##..#..##.",
                "..##.#.##..",
                "...#####...",
                "...........",
                "...........",
                "..........."
            ]
        } else if n.contains("哔哩") || n.contains("bilibili") || s.contains("play.tv") {
            return [
                "..#.....#..",
                "...#...#...",
                ".#########.",
                "#.........#",
                "#..##.##..#",
                "#.........#",
                "#...###...#",
                "#.........#",
                ".#########.",
                "..#.....#..",
                "..........."
            ]
        } else if n.contains("小红书") || s.contains("book.closed") {
            return [
                "..#######..",
                ".##.....##.",
                ".#.##.##.#.",
                ".#.#...#.#.",
                ".#..#.#..#.",
                ".#...#...#.",
                ".#.......#.",
                ".##.....##.",
                "..#######..",
                "...........",
                "..........."
            ]
        } else if n.contains("淘宝") || n.contains("购物") || s.contains("cart") {
            return [
                "#..........",
                ".##........",
                "..#########",
                "..#.......#",
                "...#.....#.",
                "...#######.",
                "...#.....#.",
                "....#####..",
                "...........",
                "....#...#..",
                "..........."
            ]
        } else if n.contains("美团") || n.contains("京东") || s.contains("bag") || s.contains("shippingbox") {
            return [
                "...#####...",
                "..#.....#..",
                ".#########.",
                ".#.......#.",
                ".#.##.##.#.",
                ".#.......#.",
                ".#..###..#.",
                ".#.......#.",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if n.contains("闲鱼") || s.contains("fish") {
            return [
                "...........",
                "....###....",
                "..#######..",
                ".##.#.####.",
                "##########.",
                ".########.#",
                "..#######..",
                "....###....",
                "...........",
                "...........",
                "..........."
            ]
        } else if n.contains("拼多多") || s.contains("tag") {
            return [
                ".####......",
                ".#..##.....",
                ".#.#.##....",
                ".#....##...",
                "..##...##..",
                "...##...##.",
                "....##.##..",
                ".....###...",
                "...........",
                "...........",
                "..........."
            ]
        } else if n.contains("米家") || s.contains("home") {
            return [
                ".....#.....",
                "....###....",
                "...#####...",
                "..##...##..",
                ".##.....##.",
                ".#.##.##.#.",
                ".#.#.#.#.#.",
                ".#.#...#.#.",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if n.contains("chatgpt") || n.contains("openai") {
            return [
                "...#####...",
                "..#..#..#..",
                ".#..###..#.",
                ".###...###.",
                ".#.#...#.#.",
                ".###...###.",
                ".#..###..#.",
                "..#..#..#..",
                "...#####...",
                "...........",
                "..........."
            ]
        } else if n.contains("claude") || s.contains("sparkles") {
            return [
                ".....#.....",
                "..#..#..#..",
                "...#.#.#...",
                "....###....",
                ".#########.",
                "....###....",
                "...#.#.#...",
                "..#..#..#..",
                ".....#.....",
                "...........",
                "..........."
            ]
        } else if n.contains("deepseek") || s.contains("waveform") {
            return [
                ".....#.....",
                ".....#.....",
                "..#..#..#..",
                "..#..#..#..",
                "#.#..#..#.#",
                "#.#..#..#.#",
                "#.#..#..#.#",
                "..#..#..#..",
                ".....#.....",
                ".....#.....",
                "..........."
            ]
        } else if n.contains("kimi") || s.contains("moon") {
            return [
                "....####...",
                "..###..#...",
                ".###....#..",
                ".##.....#..",
                ".##........",
                ".##......#.",
                ".###....#..",
                "..####.##..",
                "....####...",
                "...........",
                "..........."
            ]
        } else if n.contains("github") || s.contains("chevron") {
            return [
                "......#....",
                "..#...#.#..",
                ".#...#...#.",
                "#....#....#",
                ".#..#....#.",
                "..#.#...#..",
                "....#......",
                "...........",
                "...........",
                "...........",
                "..........."
            ]
        } else if n.contains("termius") || s.contains("terminal") {
            return [
                ".#########.",
                "#.........#",
                "#.#.......#",
                "#..#......#",
                "#...#.....#",
                "#..#......#",
                "#.#..####.#",
                "#.........#",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if n.contains("飞书") || n.contains("telegram") || s.contains("paperplane") {
            return [
                ".........##",
                ".......####",
                ".....######",
                "...#####.##",
                ".#####..##.",
                "...##..##..",
                "....#.###..",
                "....###....",
                ".....#.....",
                "...........",
                "..........."
            ]
        } else if n.contains("钉钉") || s.contains("bolt") {
            return [
                "......###..",
                ".....###...",
                "....###....",
                "...#######.",
                "..#######..",
                ".....###...",
                "....###....",
                "...###.....",
                "..##.......",
                "...........",
                "..........."
            ]
        } else if n.contains("x") && n.count <= 2 {
            return [
                ".##.....##.",
                "..##...##..",
                "...##.##...",
                "....###....",
                "....###....",
                "...##.##...",
                "..##...##..",
                ".##.....##.",
                "...........",
                "...........",
                "..........."
            ]
        } else if n.contains("youtube") || s.contains("play.rectangle") {
            return [
                "...........",
                ".#########.",
                "###########",
                "###.##.####",
                "###.####.##",
                "###.####.##",
                "###.##.####",
                "###########",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if n.contains("网易云") || n.contains("音乐") || n.contains("music") || s.contains("headphones") || s.contains("music") {
            return [
                "....#######",
                "....#.....#",
                "....#######",
                "....#.....#",
                "....#.....#",
                "..###...###",
                ".####..####",
                "..###...###",
                "...........",
                "...........",
                "..........."
            ]
        } else if n.contains("spotify") {
            return [
                "..#######..",
                ".#########.",
                "##.......##",
                "#.#######.#",
                "#.........#",
                "#.#######.#",
                "##.......##",
                ".#.#####.#.",
                "..#######..",
                "...........",
                "..........."
            ]
        } else if s.contains("camera") {
            return [
                "...#####...",
                "..#######..",
                ".#########.",
                "#...###...#",
                "#..#...#..#",
                "#..#.#.#..#",
                "#..#...#..#",
                "#...###...#",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if n.contains("照片") || n.contains("相册") || s.contains("photo") {
            // Crisp Apple Photos iconic 8-petal flower rosette — 100% symmetrical across full 11×11 grid!
            return [
                "....###....",
                ".##.###.##.",
                ".##.###.##.",
                "....###....",
                "###..+..###",
                "###+...+###",
                "###..+..###",
                "....###....",
                ".##.###.##.",
                ".##.###.##.",
                "....###...."
            ]
        } else if s.contains("gear") {
            return [
                "....###....",
                ".#..###..#.",
                ".#########.",
                "..##...##..",
                "###..#..###",
                "###..#..###",
                "..##...##..",
                ".#########.",
                ".#..###..#.",
                "....###....",
                "..........."
            ]
        } else if s.contains("calendar") {
            return [
                "..#.....#..",
                ".#########.",
                ".#########.",
                ".#.......#.",
                ".#.##.##.#.",
                ".#.##.##.#.",
                ".#.##.##.#.",
                ".#.......#.",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if s.contains("alarm") || s.contains("clock") {
            return [
                ".##.....##.",
                "...#####...",
                "..#..#..#..",
                ".#...#...#.",
                ".#...###.#.",
                ".#.......#.",
                "..#.....#..",
                "...#####...",
                "..#.....#..",
                "...........",
                "..........."
            ]
        } else if s.contains("cloud") || s.contains("sun") {
            return [
                "......#....",
                "....#.#.#..",
                ".....###...",
                "..####.....",
                ".######....",
                "#########..",
                "##########.",
                ".########..",
                "...........",
                "...........",
                "..........."
            ]
        } else if s.contains("location") || s.contains("map") || s.contains("safari") || s.contains("globe") {
            return [
                "...#####...",
                "..#.....#..",
                ".#...#...#.",
                ".#..###..#.",
                ".#...#...#.",
                "..#.....#..",
                "...#...#...",
                "....#.#....",
                ".....#.....",
                "...........",
                "..........."
            ]
        } else if s.contains("car") || s.contains("tram") || s.contains("airplane") {
            return [
                ".....#.....",
                ".....#.....",
                "....###....",
                ".#########.",
                "###########",
                "....###....",
                "....###....",
                "...#####...",
                "...........",
                "...........",
                "..........."
            ]
        } else if s.contains("phone") {
            return [
                ".###.......",
                "####.......",
                "###........",
                ".##........",
                "..##.......",
                "...##......",
                "....##..###",
                ".....######",
                ".......###.",
                "...........",
                "..........."
            ]
        } else if s.contains("envelope") {
            return [
                "...........",
                ".#########.",
                "##.......##",
                "#.##...##.#",
                "#...#.#...#",
                "#....#....#",
                "#.........#",
                "#.........#",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if s.contains("checklist") || s.contains("checkmark") {
            return [
                ".........#.",
                "........##.",
                ".......##..",
                "......##...",
                ".#...##....",
                ".##.##.....",
                "..###......",
                "...#.......",
                "...........",
                "...........",
                "..........."
            ]
        } else if s.contains("note") || s.contains("doc") {
            return [
                "..#######..",
                "..#.....##.",
                "..#.##...#.",
                "..#......#.",
                "..#.####.#.",
                "..#......#.",
                "..#.####.#.",
                "..#......#.",
                "..########.",
                "...........",
                "..........."
            ]
        } else if s.contains("folder") {
            return [
                ".####......",
                ".#####.....",
                ".#########.",
                ".#.......#.",
                ".#.......#.",
                ".#.......#.",
                ".#.......#.",
                ".#.......#.",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if s.contains("creditcard") || s.contains("banknote") || s.contains("wallet") {
            return [
                "...........",
                ".#########.",
                "###########",
                "#.........#",
                "###########",
                "#.........#",
                "#..###....#",
                "#.........#",
                ".#########.",
                "...........",
                "..........."
            ]
        } else if s.contains("message") || s.contains("bubble") {
            return [
                "..#######..",
                ".#########.",
                "##.......##",
                "#..#.#.#..#",
                "##.......##",
                ".#########.",
                "...##......",
                "..##.......",
                "...........",
                "...........",
                "..........."
            ]
        } else if s.contains("video") {
            return [
                "...........",
                ".######....",
                "########.#.",
                "########.##",
                "##########.",
                "########.##",
                "########.#.",
                ".######....",
                "...........",
                "...........",
                "..........."
            ]
        } else if s.contains("scissors") {
            return [
                ".##.....##.",
                ".##....##..",
                "...##.##...",
                "....###....",
                "...##.##...",
                "..##...##..",
                ".##.....##.",
                "...........",
                "...........",
                "...........",
                "..........."
            ]
        } else if s.contains("heart") {
            return [
                "..##...##..",
                ".####.####.",
                "###########",
                "###########",
                ".#########.",
                "..#######..",
                "...#####...",
                "....###....",
                ".....#.....",
                "...........",
                "..........."
            ]
        } else {
            // Crisp centered 5×7 ASCII initial inside 11×11 frame if ASCII, else diamond emblem
            if let ch = name.uppercased().first, ch.isASCII && (ch.isLetter || ch.isNumber) {
                let g5 = DotMatrixGlyphs.bitmap(for: ch)
                var rows = Array(repeating: "...........", count: 11)
                for r in 0..<7 {
                    var line = Array("...........")
                    let mask = g5[r]
                    for c in 0..<5 {
                        if ((mask >> (4 - c)) & 1) == 1 {
                            line[3 + c] = "#"
                        }
                    }
                    rows[2 + r] = String(line)
                }
                return rows
            }
            return [
                ".....#.....",
                "....###....",
                "...##.##...",
                "..##...##..",
                ".##..#..##.",
                "..##...##..",
                "...##.##...",
                "....###....",
                ".....#.....",
                "...........",
                "..........."
            ]
        }
    }

    var body: some View {
        let clampedSide = max(12, side)
        let weights = resolvedWeights
        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor {
            let rendered = KIWIWidgetBitmapRenderer.renderSquareDotMatrix(
                weights: weights,
                grid: Self.gridSize,
                side: clampedSide,
                color: color,
                glowIntensity: glowIntensity,
                showDimBackdrop: showDimBackdrop
            )
            Image(uiImage: rendered.image)
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: rendered.size.width, height: rendered.size.height)
                .padding(-rendered.pad)
        } else {
            canvasBody(side: clampedSide, weights: weights)
        }
        #else
        canvasBody(side: clampedSide, weights: weights)
        #endif
    }

    private func canvasBody(side: CGFloat, weights: [Float]) -> some View {
        let g = Self.gridSize
        let gap = max(0.75, side * 0.032)
        let dotD = max(1.3, (side - CGFloat(g - 1) * gap) / CGFloat(g))
        let pitch = dotD + gap
        let gridSpan = CGFloat(g) * dotD + CGFloat(g - 1) * gap
        return Canvas { context, canvasSize in
            let originX = (canvasSize.width - gridSpan) * 0.5
            let originY = (canvasSize.height - gridSpan) * 0.5
            var strongPath = Path()
            var softPath = Path()
            var dimPath = Path()
            for r in 0..<g {
                for c in 0..<g {
                    let w = weights[r * g + c]
                    let rect = CGRect(x: originX + CGFloat(c) * pitch, y: originY + CGFloat(r) * pitch, width: dotD, height: dotD)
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
                context.fill(dimPath, with: .color(.white.opacity(0.075)))
            }
            if !softPath.isEmpty {
                context.fill(softPath, with: .color(color.opacity(0.62)))
            }
            if !strongPath.isEmpty {
                // Zero-offscreen-buffer stroke halo complying with AGENTS.md multi-Canvas shadow budget
                if glowIntensity > 0.05 {
                    context.stroke(
                        strongPath,
                        with: .color(color.opacity(min(0.42, 0.30 * glowIntensity))),
                        lineWidth: max(1.1, dotD * 0.48)
                    )
                }
                context.fill(strongPath, with: .color(color))
            }
        }
        .frame(width: side, height: side)
    }
}

// MARK: - 7. Full Month Calendar Grid Widget (System Calendar Style — All Days of Current Month!)

public struct MonthCalendarMatrixContentView: View {
    public var events: [CalendarEventSummary]
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var now: Date

    private static let weekdayHeadersCN = ["一", "二", "三", "四", "五", "六", "日"]

    public init(
        events: [CalendarEventSummary] = [],
        theme: KIWIThemeConfiguration,
        size: KIWICardSize,
        now: Date = Date()
    ) {
        self.events = events
        self.theme = theme
        self.size = size
        self.now = now
    }

    public var body: some View {
        let cells = CalendarService.generateMonthGrid(for: now)
        let rowCount = max(5, cells.count / 7)
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: now)
        let monthInt = comps.month ?? 12
        let yearInt = comps.year ?? 2026
        let dayInt = comps.day ?? 1
        let accentCol: Color = (theme.dotColor == .pureWhite) ? .white : theme.resolvedAccentColor
        let dotCol = theme.resolvedDotColor
        let primaryTextCol = theme.resolvedWidgetPrimaryText
        let mutedTextCol = theme.resolvedWidgetMutedText
        let preserveColor = (theme.dotColor != .pureWhite)

        if size == .medium {
            HStack(alignment: .top, spacing: 14) {
                monthGridColumn(
                    cells: cells,
                    rowCount: rowCount,
                    monthTitle: "\(monthInt)月",
                    trailingYear: "\(yearInt)",
                    accentCol: accentCol,
                    primaryTextCol: primaryTextCol,
                    mutedTextCol: mutedTextCol,
                    preserveColor: preserveColor,
                    compact: true
                )
                .frame(maxWidth: .infinity)

                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 0.8)
                    .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        KIWIDotMatrixClockHMText(
                            timeText: "\(dayInt)",
                            fontSize: 30,
                            activeColor: dotCol,
                            accentPunctuationColor: accentCol,
                            glowColor: theme.resolvedDotGlowColor,
                            glowIntensity: theme.resolvedGlowMultiplier,
                            useDotMatrixDigits: true,
                            alignment: .leading
                        )
                        .frame(height: 30, alignment: .leading)

                        Spacer(minLength: 2)

                        KIWIWidgetTintedText(
                            CalendarService.weekdayCNTitle(for: now),
                            size: 11.5,
                            weight: .semibold,
                            design: .rounded,
                            color: accentCol,
                            preserveColorInClearMode: preserveColor
                        )
                    }

                    Spacer(minLength: 0)

                    let upcoming = Array(events.filter { !$0.isCompleted }.prefix(3))
                    if upcoming.isEmpty {
                        KIWIWidgetTintedText(
                            "本月共 \(CalendarService.computeTimeProgress(for: now).totalDaysInMonth) 天\n今日暂无日程安排",
                            size: 10.5,
                            weight: .medium,
                            design: .rounded,
                            color: mutedTextCol,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    } else {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(upcoming) { ev in
                                HStack(spacing: 5) {
                                    KIWIWidgetStatusIndicator(
                                        isCapsule: false,
                                        width: 5.5,
                                        height: 5.5,
                                        color: accentCol,
                                        glowColor: accentCol.opacity(0.65),
                                        glowRadius: 2.2
                                    )
                                    KIWIWidgetTintedText(
                                        ev.title,
                                        size: 10.5,
                                        weight: .medium,
                                        design: .rounded,
                                        color: primaryTextCol.opacity(0.90),
                                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                    )
                                }
                            }
                        }
                    }
                }
                .frame(width: 112, alignment: .topLeading)
            }
        } else {
            monthGridColumn(
                cells: cells,
                rowCount: rowCount,
                monthTitle: size == .large ? "\(yearInt)年 \(monthInt)月" : "\(monthInt)月",
                trailingYear: size == .large ? CalendarService.weekdayCNTitle(for: now) : "\(yearInt)",
                accentCol: accentCol,
                primaryTextCol: primaryTextCol,
                mutedTextCol: mutedTextCol,
                preserveColor: preserveColor,
                compact: size == .small
            )
        }
    }

    private func monthGridColumn(
        cells: [CalendarGridCell],
        rowCount: Int,
        monthTitle: String,
        trailingYear: String,
        accentCol: Color,
        primaryTextCol: Color,
        mutedTextCol: Color,
        preserveColor: Bool,
        compact: Bool
    ) -> some View {
        GeometryReader { geo in
            let headerH: CGFloat = compact ? 15 : 22
            let weekdayH: CGFloat = compact ? 12 : 16
            let topGap: CGFloat = compact ? 3 : 6
            let availRowsH = max(48, geo.size.height - headerH - weekdayH - topGap * 2)
            let cellH = availRowsH / CGFloat(max(5, rowCount))
            let badgeD = min(compact ? 15.5 : 24.0, cellH * 0.92)
            let dayFont: CGFloat = compact ? (rowCount >= 6 ? 9.2 : 9.8) : 12.5

            VStack(alignment: .leading, spacing: topGap) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    KIWIWidgetTintedText(
                        monthTitle,
                        size: compact ? 12 : 15,
                        weight: .bold,
                        design: .rounded,
                        color: accentCol,
                        preserveColorInClearMode: preserveColor
                    )
                    Spacer(minLength: 2)
                    KIWIWidgetTintedText(
                        trailingYear,
                        size: compact ? 9.5 : 11.5,
                        weight: .semibold,
                        design: .monospaced,
                        color: mutedTextCol,
                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                    )
                }
                .frame(height: headerH)

                // Weekday Header Row (一 二 三 四 五 六 日)
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { wIdx in
                        KIWIWidgetTintedText(
                            Self.weekdayHeadersCN[wIdx],
                            size: compact ? 8.5 : 10.5,
                            weight: .semibold,
                            design: .rounded,
                            color: wIdx >= 5 ? mutedTextCol.opacity(0.68) : mutedTextCol,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: weekdayH)

                // Full Month Days Matrix
                VStack(spacing: 0) {
                    ForEach(0..<rowCount, id: \.self) { r in
                        HStack(spacing: 0) {
                            ForEach(0..<7, id: \.self) { c in
                                let idx = r * 7 + c
                                if idx < cells.count, let d = cells[idx].dayNumber {
                                    let cell = cells[idx]
                                    ZStack {
                                        if cell.isToday {
                                            KIWIWidgetStatusIndicator(
                                                isCapsule: false,
                                                width: badgeD,
                                                height: badgeD,
                                                color: accentCol,
                                                glowColor: accentCol.opacity(0.55),
                                                glowRadius: compact ? 2.2 : 3.5
                                            )
                                            Text("\(d)")
                                                .font(.system(size: dayFont, weight: .heavy, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(Color.black.opacity(0.92))
                                        } else {
                                            KIWIWidgetTintedText(
                                                "\(d)",
                                                size: dayFont,
                                                weight: cell.isPastInMonth ? .regular : .semibold,
                                                design: .rounded,
                                                color: cell.isWeekend
                                                    ? primaryTextCol.opacity(cell.isPastInMonth ? 0.42 : 0.62)
                                                    : primaryTextCol.opacity(cell.isPastInMonth ? 0.56 : 0.92),
                                                monospacedDigits: true,
                                                preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                            )
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                    .frame(height: cellH)
                                } else {
                                    Color.clear
                                        .frame(maxWidth: .infinity)
                                        .frame(height: cellH)
                                }
                            }
                        }
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
    }
}

// MARK: - 8. Interactive TODO Checklist Widget (Direct Home Screen Check-Off + Quick Add!)

public struct TodoListMatrixContentView: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var events: [CalendarEventSummary]
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var pageIndex: Int

    public init(
        events: [CalendarEventSummary],
        theme: KIWIThemeConfiguration,
        size: KIWICardSize,
        pageIndex: Int = 0
    ) {
        self.events = events
        self.theme = theme
        self.size = size
        self.pageIndex = max(0, pageIndex)
    }

    private var orderedTodos: [CalendarEventSummary] {
        // Show manual & reminder todos first (uncompleted on top, completed below)
        let todoFirst = events.sorted { lhs, rhs in
            if lhs.isCompleted != rhs.isCompleted {
                return !lhs.isCompleted
            }
            if lhs.isManualTodo != rhs.isManualTodo {
                return lhs.isManualTodo
            }
            return false
        }
        return todoFirst
    }

    public var body: some View {
        let items = orderedTodos
        let pendingCount = items.filter { !$0.isCompleted }.count
        let completedCount = items.filter(\.isCompleted).count
        let pageSize: Int = (size == .large) ? 7 : 3
        let totalPages: Int = max(1, (items.count + pageSize - 1) / pageSize)
        let safePage: Int = min(max(0, pageIndex), totalPages - 1)
        let visibleItems = Array(items.dropFirst(safePage * pageSize).prefix(pageSize))
        let accentCol: Color = (theme.dotColor == .pureWhite) ? .white : theme.resolvedAccentColor
        let preserveChromatic = (theme.dotColor != .pureWhite)
        let primaryTextCol = theme.resolvedWidgetPrimaryText
        let mutedTextCol = theme.resolvedWidgetMutedText
        let addURL = URL(string: "kiwi://open?tab=studio&action=addTodo")!

        VStack(alignment: .leading, spacing: size == .small ? 6 : 8) {
            // Header with pending count + Interactive Paging (when overflowing) + Quick Add (+) button
            HStack(alignment: .center, spacing: 5) {
                KIWIWidgetStatusIndicator(
                    isCapsule: false,
                    width: 6.5,
                    height: 6.5,
                    color: accentCol,
                    glowColor: accentCol.opacity(0.75),
                    glowRadius: 3
                )

                KIWIWidgetTintedText(
                    size == .small ? "TODO·\(pendingCount)" : "待办清单 · 剩余 \(pendingCount) 项",
                    size: size == .small ? 11.5 : 12.5,
                    weight: .bold,
                    design: .rounded,
                    color: primaryTextCol,
                    minimumScaleFactor: 0.76,
                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                )

                Spacer(minLength: 2)

                if totalPages > 1 {
                    HStack(spacing: 3) {
                        Button(intent: PageTodoWidgetIntent(delta: -1, totalPages: totalPages)) {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(accentCol)
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(accentCol.opacity(0.16)))
                        }
                        .buttonStyle(.plain)

                        KIWIWidgetTintedText(
                            "\(safePage + 1)/\(totalPages)",
                            size: 9.5,
                            weight: .bold,
                            design: .monospaced,
                            color: mutedTextCol,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                        .fixedSize(horizontal: true, vertical: false)

                        Button(intent: PageTodoWidgetIntent(delta: 1, totalPages: totalPages)) {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(accentCol)
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(accentCol.opacity(0.16)))
                        }
                        .buttonStyle(.plain)
                    }
                } else if size != .small && completedCount > 0 {
                    Button(intent: ClearCompletedTodosIntent()) {
                        KIWIWidgetActionCapsule(
                            title: "清理",
                            systemImage: nil,
                            fontSize: 10,
                            iconSize: 0,
                            horizontalPadding: 6.5,
                            verticalPadding: 3,
                            fillColor: accentCol.opacity(0.18),
                            foregroundColor: accentCol
                        )
                    }
                    .buttonStyle(.plain)
                }

                Button(intent: RefreshTodoWidgetIntent()) {
                    KIWIWidgetActionCapsule(
                        title: "",
                        systemImage: "arrow.clockwise",
                        fontSize: 9.5,
                        iconSize: 9.5,
                        horizontalPadding: 5.5,
                        verticalPadding: 4,
                        fillColor: accentCol.opacity(0.20),
                        foregroundColor: accentCol
                    )
                }
                .buttonStyle(.plain)

                Link(destination: addURL) {
                    KIWIWidgetActionCapsule(
                        title: size == .small ? "" : "新增",
                        systemImage: "plus",
                        fontSize: 10.5,
                        iconSize: 10,
                        horizontalPadding: size == .small ? 6.5 : 8.5,
                        verticalPadding: 4,
                        fillColor: accentCol,
                        foregroundColor: Color.black.opacity(0.92)
                    )
                }
            }

            if visibleItems.isEmpty {
                Spacer(minLength: 0)
                Link(destination: addURL) {
                    VStack(alignment: .leading, spacing: 4) {
                        KIWIWidgetTintedText(
                            "暂无待办事项",
                            size: size == .small ? 12 : 13.5,
                            weight: .semibold,
                            design: .rounded,
                            color: primaryTextCol.opacity(0.85),
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                        KIWIWidgetTintedText(
                            "点击 + 新增事项，支持桌面直接勾选",
                            size: size == .small ? 9.5 : 11,
                            weight: .medium,
                            design: .rounded,
                            color: mutedTextCol,
                            preserveColorInClearMode: theme.hasCustomChromaticDotColor
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer(minLength: 0)
            } else {
                VStack(alignment: .leading, spacing: size == .small ? 6 : 7.5) {
                    ForEach(visibleItems) { item in
                        Button(intent: ToggleTodoItemIntent(todoID: item.id)) {
                            HStack(alignment: .center, spacing: 7) {
                                todoCheckboxGlyph(isCompleted: item.isCompleted, color: accentCol)

                                ZStack(alignment: .leading) {
                                    KIWIWidgetTintedText(
                                        item.title,
                                        size: size == .small ? 11 : 12.5,
                                        weight: item.isCompleted ? .regular : .medium,
                                        design: .rounded,
                                        color: primaryTextCol.opacity(item.isCompleted ? 0.42 : 0.94),
                                        preserveColorInClearMode: theme.hasCustomChromaticDotColor
                                    )
                                    if item.isCompleted {
                                        Rectangle()
                                            .fill(primaryTextCol.opacity(0.42))
                                            .frame(height: 1)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                if size != .small {
                                    KIWIWidgetTintedText(
                                        item.isCompleted ? "已完成" : item.timeText,
                                        size: 10,
                                        weight: .semibold,
                                        design: .monospaced,
                                        color: item.isCompleted ? mutedTextCol.opacity(0.6) : accentCol.opacity(0.92),
                                        preserveColorInClearMode: preserveChromatic
                                    )
                                    .fixedSize(horizontal: true, vertical: false)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private func todoCheckboxGlyph(isCompleted: Bool, color: Color) -> some View {
        let sym = isCompleted ? "checkmark.circle.fill" : "circle"
        let pt: CGFloat = size == .small ? 13.5 : 15
        let effectiveCol = isCompleted ? color.opacity(0.72) : color
        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor,
           let img = KIWIWidgetBitmapRenderer.renderSymbol(
               systemName: sym,
               pointSize: pt,
               weight: .semibold,
               color: effectiveCol
           ) {
            Image(uiImage: img)
                .widgetAccentedRenderingMode(.fullColor)
        } else {
            Image(systemName: sym)
                .font(.system(size: pt, weight: .semibold))
                .foregroundStyle(effectiveCol)
        }
        #else
        Image(systemName: sym)
            .font(.system(size: pt, weight: .semibold))
            .foregroundStyle(effectiveCol)
        #endif
    }
}

// MARK: - 9. Minimalist Current Day-of-Month Dot-Matrix Calendar Widget (e.g. Dec 5 -> "5")

public struct DayNumberCalendarContentView: View {
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var now: Date

    public init(theme: KIWIThemeConfiguration, size: KIWICardSize, now: Date = Date()) {
        self.theme = theme
        self.size = size
        self.now = now
    }

    public var body: some View {
        let cal = Calendar.current
        let dayInt = cal.component(.day, from: now)
        let monthInt = cal.component(.month, from: now)
        // Strictly unpadded day number per user spec: e.g. Dec 5 displays "5", Dec 18 displays "18"
        let dayString = "\(dayInt)"
        let weekdayStr = CalendarService.weekdayCNTitle(for: now)
        let activeCol = theme.resolvedDotColor
        let accentCol: Color = (theme.dotColor == .pureWhite) ? .white : theme.resolvedAccentColor
        let glowCol = theme.resolvedDotGlowColor
        let preserveColor = (theme.dotColor != .pureWhite)

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 6) {
                KIWIWidgetStatusIndicator(
                    isCapsule: false,
                    width: 6,
                    height: 6,
                    color: accentCol,
                    glowColor: accentCol.opacity(0.75),
                    glowRadius: 3
                )
                KIWIWidgetTintedText(
                    "\(monthInt)月",
                    size: size == .small ? 12.5 : 14,
                    weight: .bold,
                    design: .rounded,
                    color: accentCol,
                    preserveColorInClearMode: preserveColor
                )
                Spacer(minLength: 4)
                KIWIWidgetTintedText(
                    weekdayStr,
                    size: size == .small ? 11.5 : 13,
                    weight: .semibold,
                    design: .rounded,
                    color: theme.resolvedWidgetSecondaryText,
                    preserveColorInClearMode: theme.hasCustomChromaticDotColor
                )
            }

            Spacer(minLength: 2)

            GeometryReader { geo in
                let maxFontByH = geo.size.height * 0.88
                let charFactor: CGFloat = dayString.count == 1 ? 1.15 : 1.75
                let maxFontByW = (geo.size.width * 0.90) / charFactor
                let fitFont = max(34, min(maxFontByH, maxFontByW, size == .small ? 76 : 88))

                KIWIDotMatrixClockHMText(
                    timeText: dayString,
                    fontSize: fitFont,
                    activeColor: activeCol,
                    accentPunctuationColor: accentCol,
                    glowColor: glowCol,
                    glowIntensity: theme.resolvedGlowMultiplier,
                    useDotMatrixDigits: true,
                    alignment: .center
                )
                .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
            }
        }
    }
}

// MARK: - 10. Circular Radial LED Dot-Matrix Clock Widget (Full Color & Clear/Tinted Sync!)

public struct CircularDotMatrixClockView: View {
    #if KIWI_WIDGET_EXTENSION
    @Environment(\.widgetRenderingMode) private var widgetRenderingMode
    #endif
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var now: Date

    public init(theme: KIWIThemeConfiguration, size: KIWICardSize, now: Date = Date()) {
        self.theme = theme
        self.size = size
        self.now = now
    }

    public var body: some View {
        let comps = Calendar.current.dateComponents([.hour, .minute, .second], from: now)
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0
        let second = comps.second ?? 0
        let activeCol = theme.resolvedDotColor
        let accentCol: Color = (theme.dotColor == .pureWhite) ? .white : theme.resolvedAccentColor
        let glowCol = theme.resolvedDotGlowColor
        let glowStrength = theme.resolvedGlowMultiplier

        GeometryReader { geo in
            if size == .medium {
                let dialSide = max(56, min(geo.size.height, geo.size.width * 0.44))
                HStack(alignment: .center, spacing: 16) {
                    circularDial(
                        side: dialSide,
                        hour: hour,
                        minute: minute,
                        second: second,
                        activeCol: activeCol,
                        accentCol: accentCol,
                        glowCol: glowCol,
                        glowStrength: glowStrength
                    )
                    .frame(width: dialSide, height: dialSide)

                    VStack(alignment: .leading, spacing: 7) {
                        KIWIHeaderBadge(
                            title: CalendarService.fullDateHeaderTitle(for: now, compact: true),
                            theme: theme,
                            trailingText: CalendarService.weekdayCNTitle(for: now)
                        )

                        Spacer(minLength: 0)

                        #if KIWI_WIDGET_EXTENSION
                        if theme.showClockSeconds {
                            KIWILiveDotMatrixClockText(
                                now: now,
                                fontSize: 24,
                                activeColor: activeCol,
                                glowColor: glowCol,
                                glowIntensity: glowStrength,
                                useDotMatrixDigits: theme.useDotMatrixDigits,
                                alignment: .leading
                            )
                            .frame(height: 36, alignment: .leading)
                        } else {
                            KIWIDotMatrixClockHMText(
                                timeText: CalendarService.clockTimeString(for: now),
                                fontSize: 34,
                                activeColor: activeCol,
                                accentPunctuationColor: theme.resolvedPunctuationColor,
                                glowColor: glowCol,
                                glowIntensity: glowStrength,
                                useDotMatrixDigits: theme.useDotMatrixDigits,
                                alignment: .leading
                            )
                            .frame(height: 36, alignment: .leading)
                        }
                        #else
                        KIWIDotMatrixClockHMText(
                            timeText: theme.showClockSeconds
                                ? CalendarService.clockTimeWithSecondsString(for: now)
                                : CalendarService.clockTimeString(for: now),
                            fontSize: theme.showClockSeconds ? 24 : 34,
                            activeColor: activeCol,
                            accentPunctuationColor: theme.resolvedPunctuationColor,
                            glowColor: glowCol,
                            glowIntensity: glowStrength,
                            useDotMatrixDigits: theme.useDotMatrixDigits,
                            alignment: .leading
                        )
                        .frame(height: 36, alignment: .leading)
                        #endif
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
            } else {
                let dialSide = max(48, min(geo.size.width, geo.size.height))
                ZStack {
                    circularDial(
                        side: dialSide,
                        hour: hour,
                        minute: minute,
                        second: second,
                        activeCol: activeCol,
                        accentCol: accentCol,
                        glowCol: glowCol,
                        glowStrength: glowStrength
                    )

                    // Continuous live-ticking seconds pill on small Circular Clock when `showClockSeconds == true`
                    if theme.showClockSeconds {
                        #if KIWI_WIDGET_EXTENSION
                        KIWILiveDotMatrixClockText(
                            now: now,
                            fontSize: max(9.5, min(12.5, dialSide * 0.095)),
                            activeColor: accentCol,
                            glowColor: glowCol,
                            glowIntensity: glowStrength * 0.5,
                            useDotMatrixDigits: theme.useDotMatrixDigits,
                            alignment: .center
                        )
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                        .fixedSize()
                        .offset(y: dialSide * 0.21)
                        #else
                        KIWIDotMatrixClockHMText(
                            timeText: CalendarService.clockTimeWithSecondsString(for: now),
                            fontSize: max(9.5, min(12.5, dialSide * 0.095)),
                            activeColor: accentCol,
                            accentPunctuationColor: accentCol,
                            glowColor: glowCol,
                            glowIntensity: glowStrength * 0.5,
                            useDotMatrixDigits: theme.useDotMatrixDigits,
                            alignment: .center
                        )
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.black.opacity(0.45)))
                        .fixedSize()
                        .offset(y: dialSide * 0.21)
                        #endif
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
            }
        }
    }

    @ViewBuilder
    private func circularDial(
        side: CGFloat,
        hour: Int,
        minute: Int,
        second: Int,
        activeCol: Color,
        accentCol: Color,
        glowCol: Color,
        glowStrength: Double
    ) -> some View {
        #if KIWI_WIDGET_EXTENSION && canImport(UIKit)
        if widgetRenderingMode != .fullColor {
            let rendered = KIWIWidgetBitmapRenderer.renderCircularDotClock(
                diameter: side,
                hour: hour,
                minute: minute,
                second: second,
                showTicks: theme.showClockTicks,
                showSeconds: theme.showClockSeconds,
                activeColor: activeCol,
                accentColor: accentCol,
                glowColor: glowCol,
                glowIntensity: glowStrength,
                inactiveOpacity: theme.style == .dotMatrixPure ? 0.18 : 0.14
            )
            Image(uiImage: rendered.image)
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: rendered.size.width, height: rendered.size.height)
                .padding(-rendered.pad)
        } else {
            liveCircularCanvas(
                side: side,
                hour: hour,
                minute: minute,
                second: second,
                activeCol: activeCol,
                accentCol: accentCol,
                glowCol: glowCol,
                glowStrength: glowStrength
            )
        }
        #else
        liveCircularCanvas(
            side: side,
            hour: hour,
            minute: minute,
            second: second,
            activeCol: activeCol,
            accentCol: accentCol,
            glowCol: glowCol,
            glowStrength: glowStrength
        )
        #endif
    }

    private func liveCircularCanvas(
        side: CGFloat,
        hour: Int,
        minute: Int,
        second: Int,
        activeCol: Color,
        accentCol: Color,
        glowCol: Color,
        glowStrength: Double
    ) -> some View {
        let inactiveAlpha: Double = theme.style == .dotMatrixPure ? 0.18 : 0.14
        let showTicks = theme.showClockTicks
        let showSeconds = theme.showClockSeconds
        return Canvas { context, canvasSize in
            let center = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.5)
            let outerR = side * 0.5 - max(2.2, side * 0.032)
            let minDotD = max(1.7, side * 0.025)
            let hourMarkerD = max(2.6, side * 0.042)
            let handDotD = max(2.4, side * 0.038)

            var dimPath = Path()
            var activePath = Path()
            var accentPath = Path()

            // Classic 60-dot outer track ALWAYS visible (restored previous clock display!)
            for idx in 0..<60 {
                let angle = -Double.pi * 0.5 + (Double(idx) / 60.0) * Double.pi * 2.0
                let isHourTick = (idx % 5 == 0)
                let d = isHourTick ? hourMarkerD : minDotD
                let cx = center.x + CGFloat(cos(angle)) * outerR
                let cy = center.y + CGFloat(sin(angle)) * outerR
                let rect = CGRect(x: cx - d * 0.5, y: cy - d * 0.5, width: d, height: d)
                if idx == minute {
                    accentPath.addEllipse(in: rect.insetBy(dx: -0.35, dy: -0.35))
                } else if idx < minute || (minute == 0 && idx == 0) {
                    activePath.addEllipse(in: rect)
                } else {
                    dimPath.addEllipse(in: rect)
                }
            }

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

            let hourFrac = (Double(hour % 12) + Double(minute) / 60.0) / 12.0
            let hourAngle = -Double.pi * 0.5 + hourFrac * Double.pi * 2.0
            let hourLen = outerR * (showTicks ? 0.44 : 0.50)
            for s in 1...5 {
                let r = hourLen * (CGFloat(s) / 5.0)
                let d = handDotD * 1.06
                let cx = center.x + CGFloat(cos(hourAngle)) * r
                let cy = center.y + CGFloat(sin(hourAngle)) * r
                activePath.addEllipse(in: CGRect(x: cx - d * 0.5, y: cy - d * 0.5, width: d, height: d))
            }

            let minFrac = (Double(minute) + Double(second) / 60.0) / 60.0
            let minAngle = -Double.pi * 0.5 + minFrac * Double.pi * 2.0
            let minLen = outerR * (showTicks ? 0.62 : 0.74)
            for s in 1...7 {
                let r = minLen * (CGFloat(s) / 7.0)
                let d = handDotD * 0.92
                let cx = center.x + CGFloat(cos(minAngle)) * r
                let cy = center.y + CGFloat(sin(minAngle)) * r
                accentPath.addEllipse(in: CGRect(x: cx - d * 0.5, y: cy - d * 0.5, width: d, height: d))
            }

            if showSeconds {
                let secAngle = -Double.pi * 0.5 + (Double(second) / 60.0) * Double.pi * 2.0
                let secLen = outerR * (showTicks ? 0.68 : 0.84)
                for s in 1...8 {
                    let r = secLen * (CGFloat(s) / 8.0)
                    let d = max(1.35, handDotD * (s == 8 ? 0.78 : 0.52))
                    let cx = center.x + CGFloat(cos(secAngle)) * r
                    let cy = center.y + CGFloat(sin(secAngle)) * r
                    accentPath.addEllipse(in: CGRect(x: cx - d * 0.5, y: cy - d * 0.5, width: d, height: d))
                }
            }

            let hubD = handDotD * 1.32
            accentPath.addEllipse(in: CGRect(x: center.x - hubD * 0.5, y: center.y - hubD * 0.5, width: hubD, height: hubD))

            context.fill(dimPath, with: .color(.white.opacity(inactiveAlpha)))
            // Single drawLayer(.shadow) pass complying strictly with AGENTS.md Canvas offscreen budget!
            if glowStrength > 0.05 {
                context.drawLayer { glowCtx in
                    glowCtx.addFilter(.shadow(color: glowCol.opacity(min(0.75, 0.50 * glowStrength)), radius: max(2.5, hourMarkerD * 1.35)))
                    glowCtx.fill(activePath, with: .color(activeCol))
                    glowCtx.fill(accentPath, with: .color(accentCol))
                }
            }
            context.fill(activePath, with: .color(activeCol))
            context.fill(accentPath, with: .color(accentCol))

            // 1–12 hour numerals arranged cleanly inside the 60-dot perimeter ring when `showTicks` is ON
            if showTicks {
                let numR = outerR * 0.77
                let numFontSize = max(6.8, min(11.5, side * 0.086))
                for h in 1...12 {
                    let a = -Double.pi * 0.5 + (Double(h) / 12.0) * Double.pi * 2.0
                    let pt = CGPoint(x: center.x + CGFloat(cos(a)) * numR, y: center.y + CGFloat(sin(a)) * numR)
                    let isMajor = (h % 3 == 0)
                    let txt = Text("\(h)")
                        .font(.system(size: numFontSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(activeCol.opacity(isMajor ? 0.92 : 0.64))
                    context.draw(txt, at: pt, anchor: .center)
                }
            }
        }
        .frame(width: side, height: side)
    }
}
