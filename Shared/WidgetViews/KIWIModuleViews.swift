import SwiftUI
import AppIntents

// MARK: - KIWI Unified Grid & Typography Widget Views (iPhone Duo · iOS 27 SDK)
// Strict Geometric & Typographic Consistency Rules:
// 1. Left Dot-Matrix Font (5x7) and Right Rectangular Dot Matrix (7xN) share the EXACT SAME
//    7-row count, dotSize, dotSpacing, and vertical baseline alignment!
// 2. Every card across the entire app & WidgetKit uses KIWIDesignTokens fonts:
//    - Card Title: 13pt Semibold Rounded
//    - Card Top-Right Metric: 12pt Medium Label + 12pt Semibold Monospaced Value
//    - Card Bottom Caption & App Labels: 11pt Medium Monospaced / Rounded

public enum KIWICardSize: String, CaseIterable, Identifiable, Sendable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"
    case extraLarge = "ExtraLarge"

    public var id: String { rawValue }
}

// MARK: - 1:1 Pitch-Matched 7-Row Rectangular Dot Matrix

public struct RectangularQuotaDotMatrix: View {
    public var progress: Double          // 0.0 ... 1.0 (Weekly Usage fraction)
    public var rows: Int
    public var columns: Int
    public var dotSize: CGFloat
    public var dotSpacing: CGFloat
    public var accentColor: Color
    public var glowIntensity: Double

    public init(
        progress: Double,
        rows: Int = KIWIDesignTokens.matrixRows,
        columns: Int = 16,
        dotSize: CGFloat = KIWIDesignTokens.stdDotSize,
        dotSpacing: CGFloat = KIWIDesignTokens.stdDotGap,
        accentColor: Color,
        glowIntensity: Double = 0.85
    ) {
        self.progress = min(max(progress, 0.0), 1.0)
        self.rows = max(2, rows)
        self.columns = max(4, columns)
        self.dotSize = dotSize
        self.dotSpacing = dotSpacing
        self.accentColor = accentColor
        self.glowIntensity = glowIntensity
    }

    public var body: some View {
        let total = rows * columns
        let litCount = Int((progress * Double(total)).rounded())
        let pitch = dotSize + dotSpacing
        let exactWidth = CGFloat(columns) * dotSize + CGFloat(columns - 1) * dotSpacing
        let exactHeight = CGFloat(rows) * dotSize + CGFloat(rows - 1) * dotSpacing

        Canvas { context, _ in
            for c in 0..<columns {
                for r in 0..<rows {
                    // Column-by-column fill from left to right across the 7-row rectangle
                    let idx = c * rows + r
                    let rect = CGRect(
                        x: CGFloat(c) * pitch,
                        y: CGFloat(r) * pitch,
                        width: dotSize,
                        height: dotSize
                    )
                    let circle = Circle().path(in: rect)

                    if idx < litCount {
                        let isFrontier = (idx >= litCount - rows)
                        let fillCol: Color = isFrontier ? accentColor : .white.opacity(0.94)
                        if glowIntensity > 0.05 {
                            let halo = rect.insetBy(dx: -dotSize * 0.40, dy: -dotSize * 0.40)
                            context.fill(
                                Circle().path(in: halo),
                                with: .color((isFrontier ? accentColor : .white).opacity(0.24 * glowIntensity))
                            )
                        }
                        context.fill(circle, with: .color(fillCol))
                    } else {
                        context.fill(circle, with: .color(.white.opacity(0.13)))
                    }
                }
            }
        }
        .frame(width: exactWidth, height: exactHeight)
    }
}

// MARK: - 1. Standalone Single-Platform AI Quota Card (Exact 3-Band Unified Grid)

public struct SinglePlatformQuotaView: View {
    public var account: AIQuotaAccount
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize

    public init(account: AIQuotaAccount, theme: KIWIThemeConfiguration, size: KIWICardSize = .medium) {
        self.account = account
        self.theme = theme
        self.size = size
    }

    private var used5HPct: Int {
        account.usagePercentInt
    }

    private var usedWeekPct: Int {
        Int((account.weeklyUsageFraction * 100.0).rounded())
    }

    private var platformTint: Color {
        theme.style == .materialYou ? theme.accent.primaryColor : account.platform.brandColor
    }

    public var body: some View {
        switch size {
        case .small:
            smallUnifiedCard
        case .medium, .large, .extraLarge:
            mediumUnifiedSplitCard
        }
    }

    /// Small Card: Uses Compact Unified Scale (dot=3.5, gap=1.3, 7 rows) + Unified Header & Caption Fonts
    private var smallUnifiedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            KIWIHeaderBadge(
                title: account.platform.displayName,
                theme: theme,
                trailingLabel: "周",
                trailingText: "\(usedWeekPct)%",
                dotColorOverride: platformTint
            )

            Spacer(minLength: 0)

            DotMatrixText(
                "\(used5HPct)%",
                dotSize: KIWIDesignTokens.compactDotSize,
                dotSpacing: KIWIDesignTokens.compactDotGap,
                activeColor: .white,
                accentPunctuationColor: platformTint,
                glowColor: platformTint,
                glowIntensity: theme.dotGlowIntensity,
                enabled: theme.useDotMatrixDigits
            )

            HStack {
                Text("5H 用量")
                Spacer()
                Text(account.formattedResetCountdown())
            }
            .font(KIWIDesignTokens.cardCaptionFont)
            .foregroundStyle(.white.opacity(0.50))
        }
    }

    /// Signature Medium Split Card:
    /// - Band 1 (Top): Unified KIWIHeaderBadge (Left = Platform Title 13pt, Right = `周用 y%` 12pt)
    /// - Band 2 (Middle): Left = 5x7 DotMatrixText (dot=4.0, gap=1.5, height=37pt) | Right = 7x16 RectangularQuotaDotMatrix (dot=4.0, gap=1.5, height=37pt) — 1:1 PIXEL ALIGNED!
    /// - Band 3 (Bottom): Unified 11pt Monospaced Captions (`5H 用量` | `7D 周期`)
    private var mediumUnifiedSplitCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Band 1: Unified Header
            KIWIHeaderBadge(
                title: account.platform.displayName,
                theme: theme,
                trailingLabel: "周用",
                trailingText: "\(usedWeekPct)%",
                dotColorOverride: platformTint
            )

            Spacer(minLength: 0)

            // Band 2: 1:1 Proportion-Locked 7-Row Matrix Band
            HStack(alignment: .center, spacing: 16) {
                DotMatrixText(
                    "\(used5HPct)%",
                    dotSize: KIWIDesignTokens.stdDotSize,
                    dotSpacing: KIWIDesignTokens.stdDotGap,
                    activeColor: .white,
                    accentPunctuationColor: platformTint,
                    glowColor: platformTint,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )

                Spacer(minLength: 8)

                if theme.chartMode == .ring {
                    KIWIRingGauge(
                        progress: account.weeklyUsageFraction,
                        theme: theme,
                        tint: platformTint,
                        size: 56,
                        lineWidth: 4.8,
                        centerText: "\(usedWeekPct)%",
                        subtitleText: nil
                    )
                } else {
                    RectangularQuotaDotMatrix(
                        progress: account.weeklyUsageFraction,
                        rows: KIWIDesignTokens.matrixRows,
                        columns: 16,
                        dotSize: KIWIDesignTokens.stdDotSize,
                        dotSpacing: KIWIDesignTokens.stdDotGap,
                        accentColor: platformTint,
                        glowIntensity: theme.dotGlowIntensity
                    )
                }
            }

            // Band 3: Unified Bottom Caption Row
            HStack {
                Text("5H 用量")
                Spacer()
                Text("重置 \(account.formattedResetCountdown())")
            }
            .font(KIWIDesignTokens.cardCaptionFont)
            .foregroundStyle(.white.opacity(0.50))
        }
    }
}

// MARK: - Multi-Platform Overview Wrapper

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
            VStack(spacing: 14) {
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
                        .frame(height: 108)
                }
            }
        }
    }
}

// MARK: - 2. Countdown & Month Matrix Widget (Exact Same 1:1 Scale & Typography!)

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

        switch size {
        case .small:
            VStack(alignment: .leading, spacing: 12) {
                KIWIHeaderBadge(title: event.title, theme: theme)
                Spacer(minLength: 0)
                DotMatrixText(
                    "\(hms.days)D",
                    dotSize: KIWIDesignTokens.compactDotSize,
                    dotSpacing: KIWIDesignTokens.compactDotGap,
                    activeColor: .white,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                HStack {
                    Text("倒计时")
                    Spacer()
                    Text("\(Int((event.progressFraction(at: now) * 100).rounded()))%")
                }
                .font(KIWIDesignTokens.cardCaptionFont)
                .foregroundStyle(.white.opacity(0.50))
            }

        case .medium, .large, .extraLarge:
            VStack(alignment: .leading, spacing: 14) {
                KIWIHeaderBadge(
                    title: event.title,
                    theme: theme,
                    trailingLabel: "本月",
                    trailingText: "\(metrics.dayOfMonth)/\(metrics.totalDaysInMonth)"
                )

                Spacer(minLength: 0)

                HStack(alignment: .center, spacing: 16) {
                    DotMatrixText(
                        String(format: "%02dD", min(99, hms.days)),
                        dotSize: KIWIDesignTokens.stdDotSize,
                        dotSpacing: KIWIDesignTokens.stdDotGap,
                        activeColor: .white,
                        glowColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity,
                        enabled: theme.useDotMatrixDigits
                    )

                    Spacer(minLength: 8)

                    RectangularQuotaDotMatrix(
                        progress: metrics.monthFraction,
                        rows: KIWIDesignTokens.matrixRows,
                        columns: 16,
                        dotSize: KIWIDesignTokens.stdDotSize,
                        dotSpacing: KIWIDesignTokens.stdDotGap,
                        accentColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity
                    )
                }

                HStack {
                    Text("剩余天数")
                    Spacer()
                    Text(String(format: "%02dh %02dm", hms.hours, hms.minutes))
                }
                .font(KIWIDesignTokens.cardCaptionFont)
                .foregroundStyle(.white.opacity(0.50))
            }
        }
    }
}

// MARK: - 3. System CPU / Memory Telemetry Widget (Exact Same 1:1 Scale & Typography!)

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

        switch size {
        case .small:
            VStack(alignment: .leading, spacing: 12) {
                KIWIHeaderBadge(
                    title: "硬件遥测",
                    theme: theme,
                    trailingLabel: "RAM",
                    trailingText: "\(ramPct)%"
                )

                Spacer(minLength: 0)

                HStack(alignment: .center) {
                    DotMatrixText(
                        "\(cpuPct)%",
                        dotSize: KIWIDesignTokens.compactDotSize,
                        dotSpacing: KIWIDesignTokens.compactDotGap,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.primaryColor,
                        glowColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity,
                        enabled: theme.useDotMatrixDigits
                    )
                    Spacer()
                    RectangularQuotaDotMatrix(
                        progress: telemetry.memoryUsage,
                        rows: KIWIDesignTokens.matrixRows,
                        columns: 7,
                        dotSize: KIWIDesignTokens.compactDotSize,
                        dotSpacing: KIWIDesignTokens.compactDotGap,
                        accentColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity
                    )
                }

                HStack {
                    Text("CPU 负载")
                    Spacer()
                    Text(String(format: "%.1f/%.0fG", telemetry.memoryUsedGB, telemetry.memoryTotalGB))
                }
                .font(KIWIDesignTokens.cardCaptionFont)
                .foregroundStyle(.white.opacity(0.50))
            }

        default:
            VStack(alignment: .leading, spacing: 14) {
                KIWIHeaderBadge(
                    title: "硬件遥测",
                    theme: theme,
                    trailingLabel: "内存",
                    trailingText: "\(ramPct)%"
                )

                Spacer(minLength: 0)

                HStack(alignment: .center, spacing: 16) {
                    DotMatrixText(
                        "\(cpuPct)%",
                        dotSize: KIWIDesignTokens.stdDotSize,
                        dotSpacing: KIWIDesignTokens.stdDotGap,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.primaryColor,
                        glowColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity,
                        enabled: theme.useDotMatrixDigits
                    )

                    Spacer(minLength: 8)

                    RectangularQuotaDotMatrix(
                        progress: telemetry.memoryUsage,
                        rows: KIWIDesignTokens.matrixRows,
                        columns: 16,
                        dotSize: KIWIDesignTokens.stdDotSize,
                        dotSpacing: KIWIDesignTokens.stdDotGap,
                        accentColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity
                    )
                }

                HStack {
                    Text("CPU 负载")
                    Spacer()
                    Text(String(format: "%.1f / %.0f GB", telemetry.memoryUsedGB, telemetry.memoryTotalGB))
                }
                .font(KIWIDesignTokens.cardCaptionFont)
                .foregroundStyle(.white.opacity(0.50))
            }
        }
    }
}

// MARK: - 4. Luminous Dot-Matrix Weather Widget (Exact Same 7-Row Dot Pitch & Fonts!)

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
        let dot = (size == .small) ? KIWIDesignTokens.compactDotSize : KIWIDesignTokens.stdDotSize
        let gap = (size == .small) ? KIWIDesignTokens.compactDotGap : KIWIDesignTokens.stdDotGap

        VStack(alignment: .leading, spacing: 12) {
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
                    accentPunctuationColor: theme.accent.primaryColor,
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

            HStack {
                Text("\(weather.lowTemp)° ~ \(weather.highTemp)°")
                Spacer()
                Text("湿度 \(weather.humidity)%")
            }
            .font(KIWIDesignTokens.cardCaptionFont)
            .foregroundStyle(.white.opacity(0.50))
        }
    }
}

// MARK: - 5. Minimalist Month Calendar Widget (Unified Scale & Fonts)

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
        let dot = (size == .small) ? KIWIDesignTokens.compactDotSize : KIWIDesignTokens.stdDotSize
        let gap = (size == .small) ? KIWIDesignTokens.compactDotGap : KIWIDesignTokens.stdDotGap

        VStack(alignment: .leading, spacing: 12) {
            KIWIHeaderBadge(
                title: monthTitle,
                theme: theme,
                trailingText: weekday
            )

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: 16) {
                DotMatrixText(
                    String(format: "%02d", dayNum),
                    dotSize: dot,
                    dotSpacing: gap,
                    activeColor: .white,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )

                if size != .small {
                    Spacer(minLength: 8)
                    RectangularQuotaDotMatrix(
                        progress: metrics.monthFraction,
                        rows: KIWIDesignTokens.matrixRows,
                        columns: 16,
                        dotSize: dot,
                        dotSpacing: gap,
                        accentColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity
                    )
                }
            }

            HStack {
                if let first = events.first {
                    Text("\(first.timeText) \(first.title)")
                        .lineLimit(1)
                } else {
                    Text("今日无待办日程")
                }
                Spacer()
            }
            .font(KIWIDesignTokens.cardCaptionFont)
            .foregroundStyle(.white.opacity(0.50))
        }
    }
}

// MARK: - 6. Independently Customizable Large Folder Widget (Unified Header & App Label Fonts)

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
