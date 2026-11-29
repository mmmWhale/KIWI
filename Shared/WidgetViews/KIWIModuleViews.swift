import SwiftUI
import AppIntents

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
        self.glowIntensity = min(max(glowIntensity, 0.0), 1.0)
        self.inactiveOpacity = inactiveOpacity
    }

    public var body: some View {
        let rows = KIWIDesignTokens.matrixRows // 7 rows, 1:1 matched with 5x7 font!
        let exactHeight = CGFloat(rows) * dotSize + CGFloat(rows - 1) * dotSpacing
        let pitch = dotSize + dotSpacing
        let bleedPad: CGFloat = glowIntensity > 0.02 ? dotSize * 1.1 : 0

        GeometryReader { geo in
            let availW = max(dotSize * 4, geo.size.width)
            let cols = max(4, Int((availW + dotSpacing) / pitch))
            let totalDots = rows * cols
            let litDots = Int((remainingFraction * Double(totalDots)).rounded())
            let gridW = CGFloat(cols) * dotSize + CGFloat(cols - 1) * dotSpacing
            let originX = max(0, availW - gridW) + bleedPad

            Canvas { context, _ in
                for c in 0..<cols {
                    for r in 0..<rows {
                        let idx = c * rows + r
                        let rect = CGRect(
                            x: originX + CGFloat(c) * pitch,
                            y: bleedPad + CGFloat(r) * pitch,
                            width: dotSize,
                            height: dotSize
                        )
                        DotMatrixPixel.draw(
                            in: &context,
                            rect: rect,
                            isLit: idx < litDots,
                            activeColor: activeColor,
                            glowColor: glowColor,
                            glowIntensity: glowIntensity,
                            inactiveOpacity: inactiveOpacity
                        )
                    }
                }
            }
            .frame(width: availW + bleedPad * 2, height: exactHeight + bleedPad * 2)
            .padding(-bleedPad)
            .shadow(
                color: glowIntensity > 0.02 ? glowColor.opacity(0.32 * glowIntensity) : .clear,
                radius: glowIntensity > 0.02 ? dotSize * 1.55 : 0
            )
        }
        .frame(height: exactHeight)
    }
}

// MARK: - 1A. Pure Minimalist Single-Platform AI Quota View (Also Reusable as a Row in Multi-Platform Widgets)

public struct SinglePlatformQuotaView: View {
    public var account: AIQuotaAccount
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var dotOverride: CGFloat?
    public var gapOverride: CGFloat?
    public var centerGapOverride: CGFloat?
    public var rowSpacing: CGFloat

    public init(
        account: AIQuotaAccount,
        theme: KIWIThemeConfiguration,
        size: KIWICardSize = .medium,
        dotOverride: CGFloat? = nil,
        gapOverride: CGFloat? = nil,
        centerGapOverride: CGFloat? = nil,
        rowSpacing: CGFloat = 14
    ) {
        self.account = account
        self.theme = theme
        self.size = size
        self.dotOverride = dotOverride
        self.gapOverride = gapOverride
        self.centerGapOverride = centerGapOverride
        self.rowSpacing = rowSpacing
    }

    private var remain5HPct: Int {
        account.remainingPercentInt
    }

    private var remainWeekPct: Int {
        account.weeklyRemainingPercentInt
    }

    private var dotColor: Color {
        theme.style == .materialYou ? theme.accent.primaryColor : .white
    }

    private var glowTint: Color {
        theme.style == .materialYou ? theme.accent.primaryColor : theme.accent.primaryColor
    }

    public var body: some View {
        let dot: CGFloat = dotOverride ?? ((size == .small) ? KIWIDesignTokens.compactDotSize : KIWIDesignTokens.stdDotSize)
        let gap: CGFloat = gapOverride ?? ((size == .small) ? KIWIDesignTokens.compactDotGap : KIWIDesignTokens.stdDotGap)
        let centerGap: CGFloat = centerGapOverride ?? ((size == .small) ? KIWIDesignTokens.compactMatrixCenterGap : KIWIDesignTokens.matrixCenterGap)

        VStack(alignment: .leading, spacing: rowSpacing) {
            // Top Row: Platform Name (Left) | `WK xx%` (Right)
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Circle()
                        .fill(theme.accent.primaryColor)
                        .frame(width: 5.5, height: 5.5)
                        .shadow(color: theme.accent.primaryColor.opacity(0.65), radius: 3.5)
                        .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.bottom] - 2 }

                    Text(account.platform.displayName)
                        .font(KIWIDesignTokens.cardTitleFont)
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("WK")
                        .font(KIWIDesignTokens.cardTrailingValueFont)
                        .foregroundStyle(.white.opacity(0.46))
                    Text("\(remainWeekPct)%")
                        .font(KIWIDesignTokens.cardTrailingValueFont)
                        .foregroundStyle(.white.opacity(0.92))
                }
            }

            Spacer(minLength: 0)

            // Main 7-Row Matrix Band:
            // Left: Pure Luminous 5H `x%` | Generous Middle Gap | Right: Pixel-Identical Full-Span Weekly Dot Matrix!
            HStack(alignment: .center, spacing: centerGap) {
                DotMatrixText(
                    "\(remain5HPct)%",
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: dotColor,
                    accentPunctuationColor: nil, // Digits and `%` share 100% identical color!
                    glowColor: glowTint,
                    glowIntensity: theme.dotGlowIntensity,
                    inactiveOpacity: 0.08,
                    enabled: theme.useDotMatrixDigits
                )
                .fixedSize()

                FullSpanWeeklyDotMatrix(
                    remainingFraction: account.weeklyRemainingFraction,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: dotColor,
                    glowColor: glowTint,
                    glowIntensity: theme.dotGlowIntensity,
                    inactiveOpacity: 0.14
                )
                .frame(maxWidth: .infinity)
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
        case .small:
            return Array(pool.prefix(2))
        case .medium:
            return Array(pool.prefix(2))
        case .large:
            return Array(pool.prefix(4))
        case .extraLarge:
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
                        centerGapOverride: KIWIDesignTokens.matrixCenterGap,
                        rowSpacing: 12
                    )
                    .frame(height: 76)
                }
            }

        case .medium, .small:
            // Fits 2 platforms cleanly inside one Medium widget with 100% identical compact dot pitch
            VStack(spacing: 11) {
                ForEach(Array(list.enumerated()), id: \.element.id) { idx, acc in
                    SinglePlatformQuotaView(
                        account: acc,
                        theme: theme,
                        size: .small,
                        dotOverride: KIWIDesignTokens.compactDotSize,
                        gapOverride: KIWIDesignTokens.compactDotGap,
                        centerGapOverride: 22,
                        rowSpacing: 7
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
            let rowMidGap: CGFloat = useCompact ? 22 : KIWIDesignTokens.matrixCenterGap

            VStack(spacing: useCompact ? 13 : 16) {
                ForEach(Array(list.enumerated()), id: \.element.id) { idx, acc in
                    SinglePlatformQuotaView(
                        account: acc,
                        theme: theme,
                        size: .medium,
                        dotOverride: rowDot,
                        gapOverride: rowGap,
                        centerGapOverride: rowMidGap,
                        rowSpacing: useCompact ? 8 : 11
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
    public var now: Date

    public init(
        accounts: [AIQuotaAccount],
        theme: KIWIThemeConfiguration,
        size: KIWICardSize,
        selectedPlatform: AIQuotaPlatform? = nil,
        multiPlatform: Bool = false,
        now: Date = Date()
    ) {
        self.accounts = accounts
        self.theme = theme
        self.size = size
        self.selectedPlatform = selectedPlatform
        self.multiPlatform = multiPlatform
        self.now = now
    }

    private var targetAccount: AIQuotaAccount {
        if let selectedPlatform,
           let matched = accounts.first(where: { $0.platform == selectedPlatform }) {
            return matched
        }
        return accounts.first(where: \.isEnabled) ?? KIWIStore.defaultSnapshot(now: now).quotaAccounts[0]
    }

    public var body: some View {
        if multiPlatform || size == .large || size == .extraLarge {
            MultiPlatformQuotaCardView(accounts: accounts, theme: theme, size: size, now: now)
        } else {
            SinglePlatformQuotaView(account: targetAccount, theme: theme, size: size)
        }
    }
}

// MARK: - 2. Countdown & Month Matrix Widget (1:1 Monochrome Pixel Pitch)

public struct CountdownMatrixContentView: View {
    public var event: CountdownEvent
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var now: Date

    public init(event: CountdownEvent, theme: KIWIThemeConfiguration, size: KIWICardSize, now: Date = Date()) {
        self.event = event
        self.theme = theme
        self.size = size
        self.now = now
    }

    public var body: some View {
        let metrics = CalendarService.computeTimeProgress(for: now)
        let hms = event.hmsComponents(from: now)
        let dot: CGFloat = (size == .small) ? KIWIDesignTokens.compactDotSize : KIWIDesignTokens.stdDotSize
        let gap: CGFloat = (size == .small) ? KIWIDesignTokens.compactDotGap : KIWIDesignTokens.stdDotGap
        let midGap: CGFloat = (size == .small) ? KIWIDesignTokens.compactMatrixCenterGap : KIWIDesignTokens.matrixCenterGap
        let activeCol: Color = theme.style == .materialYou ? theme.accent.primaryColor : .white

        VStack(alignment: .leading, spacing: 14) {
            KIWIHeaderBadge(
                title: event.title,
                theme: theme,
                trailingText: "\(metrics.dayOfMonth)/\(metrics.totalDaysInMonth)"
            )

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: midGap) {
                DotMatrixText(
                    "\(hms.days)D",
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: activeCol,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                .fixedSize()

                FullSpanWeeklyDotMatrix(
                    remainingFraction: 1.0 - metrics.monthFraction,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: activeCol,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity
                )
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - 3. System CPU / Memory Telemetry Widget (1:1 Monochrome Pixel Pitch)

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
        let dot: CGFloat = (size == .small) ? KIWIDesignTokens.compactDotSize : KIWIDesignTokens.stdDotSize
        let gap: CGFloat = (size == .small) ? KIWIDesignTokens.compactDotGap : KIWIDesignTokens.stdDotGap
        let midGap: CGFloat = (size == .small) ? KIWIDesignTokens.compactMatrixCenterGap : KIWIDesignTokens.matrixCenterGap
        let activeCol: Color = theme.style == .materialYou ? theme.accent.primaryColor : .white

        VStack(alignment: .leading, spacing: 14) {
            KIWIHeaderBadge(
                title: "CPU · 内存",
                theme: theme,
                trailingLabel: "RAM",
                trailingText: "\(ramPct)%"
            )

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: midGap) {
                DotMatrixText(
                    "\(cpuPct)%",
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: activeCol,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                .fixedSize()

                FullSpanWeeklyDotMatrix(
                    remainingFraction: telemetry.memoryUsage,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: activeCol,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity
                )
                .frame(maxWidth: .infinity)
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
        let dot: CGFloat = (size == .small) ? KIWIDesignTokens.compactDotSize : KIWIDesignTokens.stdDotSize
        let gap: CGFloat = (size == .small) ? KIWIDesignTokens.compactDotGap : KIWIDesignTokens.stdDotGap

        VStack(alignment: .leading, spacing: 14) {
            KIWIHeaderBadge(
                title: weather.cityName,
                theme: theme,
                trailingLabel: weather.condition.labelCN
            )

            Spacer(minLength: 0)

            HStack(alignment: .center) {
                DotMatrixText(
                    "\(weather.temperature)°",
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: .white,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                Spacer()
                DotMatrixWeatherGlyph(
                    condition: weather.condition,
                    accentColor: theme.accent.primaryColor,
                    dotSize: dot,
                    dotSpacing: gap
                )
            }
        }
    }
}

// MARK: - 5. Minimalist Month Calendar Widget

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
        let weekday = CalendarService.weekdayShortTitle(for: now)
        let metrics = CalendarService.computeTimeProgress(for: now)
        let dot: CGFloat = (size == .small) ? KIWIDesignTokens.compactDotSize : KIWIDesignTokens.stdDotSize
        let gap: CGFloat = (size == .small) ? KIWIDesignTokens.compactDotGap : KIWIDesignTokens.stdDotGap
        let midGap: CGFloat = (size == .small) ? KIWIDesignTokens.compactMatrixCenterGap : KIWIDesignTokens.matrixCenterGap
        let activeCol: Color = theme.style == .materialYou ? theme.accent.primaryColor : .white

        VStack(alignment: .leading, spacing: 14) {
            KIWIHeaderBadge(
                title: monthTitle,
                theme: theme,
                trailingText: weekday
            )

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: midGap) {
                DotMatrixText(
                    String(format: "%02d", dayNum),
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: activeCol,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                .fixedSize()

                FullSpanWeeklyDotMatrix(
                    remainingFraction: metrics.monthFraction,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: activeCol,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity
                )
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - 6. Independently Customizable Large Folder Widget

public struct LargeFolderContentView: View {
    public var folder: LauncherFolder
    public var globalTheme: KIWIThemeConfiguration
    public var size: KIWICardSize

    public init(folder: LauncherFolder, theme: KIWIThemeConfiguration, size: KIWICardSize) {
        self.folder = folder
        self.globalTheme = theme
        self.size = size
    }

    private var effectiveTheme: KIWIThemeConfiguration {
        folder.resolvedTheme(fallback: globalTheme)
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
        let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: effectiveCols)

        VStack(alignment: .leading, spacing: size == .small ? 12 : 16) {
            if folder.styleSettings.showFolderHeader {
                KIWIHeaderBadge(
                    title: folder.title,
                    theme: fTheme,
                    trailingLabel: folder.styleSettings.useIndependentStyle ? fTheme.style.shortName : nil
                )
            }

            LazyVGrid(columns: columns, spacing: size == .large ? 16 : 12) {
                ForEach(items) { app in
                    Link(destination: app.launchURL) {
                        VStack(spacing: 6) {
                            appGlassSquircle(app: app, fTheme: fTheme)
                            if folder.showAppLabels && size != .small {
                                Text(app.name)
                                    .font(KIWIDesignTokens.appLabelFont)
                                    .foregroundStyle(.white.opacity(0.80))
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func appGlassSquircle(app: LauncherAppItem, fTheme: KIWIThemeConfiguration) -> some View {
        let boxSize: CGFloat = (size == .small) ? 46 : (size == .medium ? 46 : 52)
        let ratio = folder.styleSettings.useIndependentStyle
            ? CGFloat(folder.styleSettings.iconCornerRatio)
            : (fTheme.style == .materialYou ? 0.46 : 0.28)
        let radius: CGFloat = boxSize * ratio
        let glyphColor: Color = folder.styleSettings.coloredGlyphs
            ? Color(kiwiHex: app.tintHex)
            : .white.opacity(0.94)

        return ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    fTheme.style == .materialYou
                        ? fTheme.accent.md3SecondaryContainer
                        : Color.white.opacity(fTheme.style == .liquidGlass ? 0.065 : 0.11)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.50), .white.opacity(0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.9
                        )
                )

            Image(systemName: app.symbolName)
                .font(.system(size: boxSize * 0.38, weight: .medium))
                .foregroundStyle(glyphColor)
                .shadow(color: glyphColor.opacity(0.28), radius: 4)
        }
        .frame(width: boxSize, height: boxSize)
    }
}
