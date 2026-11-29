import SwiftUI
import AppIntents

// MARK: - KIWI Pure Minimalist Full-Span 1:1 Matrix Widget Views (iPhone Duo · iOS 27 SDK)
// Key Visual Rules:
// 1. Zero verbose footer labels ("5H用量", "重置..." removed completely).
// 2. Remaining quota is communicated directly via luminous semantic color:
//    - >= 50% remaining: Luminous Mint-Cyan
//    - 25% ..< 50% remaining: Warm Amber
//    - < 25% remaining: Glowing Orange-Red (#FF4D2A)
// 3. All characters of the 5H `x%` dot-matrix readout share ONE unified color (digits + `%` identical).
// 4. Right-side Weekly 7-row dot matrix uses the EXACT SAME circle diameter & gap as the 5H digits,
//    and dynamically computes column count via GeometryReader to FILL the entire remaining width of the card!

public enum KIWICardSize: String, CaseIterable, Identifiable, Sendable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"
    case extraLarge = "ExtraLarge"

    public var id: String { rawValue }
}

// MARK: - Auto-Filling Full-Span 7-Row Rectangular Dot Matrix (Exact Same Circle Size as 5H Font!)

public struct FullSpanWeeklyDotMatrix: View {
    public var remainingFraction: Double   // 0.0 ... 1.0 (Remaining weekly quota)
    public var dotSize: CGFloat
    public var dotSpacing: CGFloat
    public var activeColor: Color
    public var glowIntensity: Double

    public init(
        remainingFraction: Double,
        dotSize: CGFloat,
        dotSpacing: CGFloat,
        activeColor: Color,
        glowIntensity: Double = 0.85
    ) {
        self.remainingFraction = min(max(remainingFraction, 0.0), 1.0)
        self.dotSize = dotSize
        self.dotSpacing = dotSpacing
        self.activeColor = activeColor
        self.glowIntensity = glowIntensity
    }

    public var body: some View {
        let rows = KIWIDesignTokens.matrixRows // 7 rows, matching 5x7 font 1:1!
        let exactHeight = CGFloat(rows) * dotSize + CGFloat(rows - 1) * dotSpacing
        let pitch = dotSize + dotSpacing

        GeometryReader { geo in
            let cols = max(4, Int((geo.size.width + dotSpacing) / pitch))
            let totalDots = rows * cols
            let litDots = Int((remainingFraction * Double(totalDots)).rounded())
            let gridW = CGFloat(cols) * dotSize + CGFloat(cols - 1) * dotSpacing
            let originX = max(0, geo.size.width - gridW)

            Canvas { context, _ in
                for c in 0..<cols {
                    for r in 0..<rows {
                        let idx = c * rows + r
                        let rect = CGRect(
                            x: originX + CGFloat(c) * pitch,
                            y: CGFloat(r) * pitch,
                            width: dotSize,
                            height: dotSize
                        )
                        let circle = Circle().path(in: rect)

                        if idx < litDots {
                            if glowIntensity > 0.05 {
                                let halo = rect.insetBy(dx: -dotSize * 0.36, dy: -dotSize * 0.36)
                                context.fill(
                                    Circle().path(in: halo),
                                    with: .color(activeColor.opacity(0.24 * glowIntensity))
                                )
                            }
                            context.fill(circle, with: .color(activeColor))
                        } else {
                            context.fill(circle, with: .color(.white.opacity(0.13)))
                        }
                    }
                }
            }
        }
        .frame(height: exactHeight)
    }
}

// MARK: - 1. Pure Minimalist Single-Platform AI Quota Card

public struct SinglePlatformQuotaView: View {
    public var account: AIQuotaAccount
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize

    public init(account: AIQuotaAccount, theme: KIWIThemeConfiguration, size: KIWICardSize = .medium) {
        self.account = account
        self.theme = theme
        self.size = size
    }

    private var remain5HPct: Int {
        account.remainingPercentInt
    }

    private var remainWeekPct: Int {
        account.weeklyRemainingPercentInt
    }

    private var color5H: Color {
        KIWIQuotaColor.color(forRemaining: account.remainingFraction, theme: theme)
    }

    private var colorWeek: Color {
        KIWIQuotaColor.color(forRemaining: account.weeklyRemainingFraction, theme: theme)
    }

    public var body: some View {
        let dot: CGFloat = (size == .small) ? KIWIDesignTokens.compactDotSize : KIWIDesignTokens.stdDotSize
        let gap: CGFloat = (size == .small) ? KIWIDesignTokens.compactDotGap : KIWIDesignTokens.stdDotGap

        VStack(alignment: .leading, spacing: 14) {
            // Top Row: Platform Name on Left | Weekly Remaining % on Right (Zero verbose labels!)
            HStack(alignment: .firstTextBaseline) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Circle()
                        .fill(color5H)
                        .frame(width: 6, height: 6)
                        .shadow(color: color5H.opacity(0.75), radius: 4)
                        .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.bottom] - 2 }

                    Text(account.platform.displayName)
                        .font(KIWIDesignTokens.cardTitleFont)
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Text("\(remainWeekPct)%")
                    .font(KIWIDesignTokens.cardTrailingValueFont)
                    .foregroundStyle(colorWeek)
                    .shadow(color: colorWeek.opacity(0.35), radius: 4)
            }

            Spacer(minLength: 0)

            // Main Full-Bleed 7-Row Matrix Band:
            // Left: Unified-color 5H Remaining `x%` | Right: Full-Span 7-Row Weekly Dot Matrix with IDENTICAL circle size!
            HStack(alignment: .center, spacing: 14) {
                DotMatrixText(
                    "\(remain5HPct)%",
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: color5H,
                    accentPunctuationColor: nil, // Digits and `%` share 100% IDENTICAL color!
                    glowColor: color5H,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                .fixedSize()

                FullSpanWeeklyDotMatrix(
                    remainingFraction: account.weeklyRemainingFraction,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: colorWeek,
                    glowIntensity: theme.dotGlowIntensity
                )
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - Multi-Platform Stack Wrapper

public struct QuotaWidgetContentView: View {
    public var accounts: [AIQuotaAccount]
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var selectedPlatform: AIQuotaPlatform?
    public var now: Date

    public init(
        accounts: [AIQuotaAccount],
        theme: KIWIThemeConfiguration,
        size: KIWICardSize,
        selectedPlatform: AIQuotaPlatform? = nil,
        now: Date = Date()
    ) {
        self.accounts = accounts
        self.theme = theme
        self.size = size
        self.selectedPlatform = selectedPlatform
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
        switch size {
        case .small, .medium:
            SinglePlatformQuotaView(account: targetAccount, theme: theme, size: size)

        case .large:
            let list = Array((accounts.filter(\.isEnabled).isEmpty ? KIWIStore.defaultSnapshot(now: now).quotaAccounts : accounts.filter(\.isEnabled)).prefix(3))
            VStack(spacing: 16) {
                ForEach(Array(list.enumerated()), id: \.element.id) { idx, acc in
                    SinglePlatformQuotaView(account: acc, theme: theme, size: .medium)
                    if idx < list.count - 1 {
                        Divider().overlay(Color.white.opacity(0.08))
                    }
                }
            }

        case .extraLarge:
            let list = Array((accounts.filter(\.isEnabled).isEmpty ? KIWIStore.defaultSnapshot(now: now).quotaAccounts : accounts.filter(\.isEnabled)).prefix(4))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 24), GridItem(.flexible(), spacing: 24)], spacing: 18) {
                ForEach(list) { acc in
                    SinglePlatformQuotaView(account: acc, theme: theme, size: .medium)
                        .frame(height: 86)
                }
            }
        }
    }
}

// MARK: - 2. Countdown & Month Matrix Widget (Full-Span 1:1 Scale)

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

        VStack(alignment: .leading, spacing: 14) {
            KIWIHeaderBadge(
                title: event.title,
                theme: theme,
                trailingText: "\(metrics.dayOfMonth)/\(metrics.totalDaysInMonth)"
            )

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: 14) {
                DotMatrixText(
                    "\(hms.days)D",
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: .white,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                .fixedSize()

                FullSpanWeeklyDotMatrix(
                    remainingFraction: 1.0 - metrics.monthFraction,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity
                )
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - 3. System CPU / Memory Telemetry Widget (Full-Span 1:1 Scale)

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
        let cpuColor = KIWIQuotaColor.color(forRemaining: 1.0 - telemetry.cpuUsage, theme: theme)
        let ramColor = KIWIQuotaColor.color(forRemaining: 1.0 - telemetry.memoryUsage, theme: theme)

        VStack(alignment: .leading, spacing: 14) {
            KIWIHeaderBadge(
                title: "CPU · 内存",
                theme: theme,
                trailingText: "\(ramPct)%",
                dotColorOverride: cpuColor
            )

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: 14) {
                DotMatrixText(
                    "\(cpuPct)%",
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: cpuColor,
                    glowColor: cpuColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                .fixedSize()

                FullSpanWeeklyDotMatrix(
                    remainingFraction: telemetry.memoryUsage,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: ramColor,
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

        VStack(alignment: .leading, spacing: 14) {
            KIWIHeaderBadge(
                title: monthTitle,
                theme: theme,
                trailingText: weekday
            )

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: 14) {
                DotMatrixText(
                    String(format: "%02d", dayNum),
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: .white,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                .fixedSize()

                FullSpanWeeklyDotMatrix(
                    remainingFraction: metrics.monthFraction,
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: theme.accent.primaryColor,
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
