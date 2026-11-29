import SwiftUI
import AppIntents

// MARK: - KIWI Minimalist Widget Views for iPhone Duo (iOS 27 SDK)
// Signature AI Platform Card Layout:
// - Each AI platform (Antigravity, Codex, Claude, Cursor...) has its own standalone minimalist widget!
// - Left side: Platform name + Glowing Dot-Matrix `x%` showing 5H Usage
// - Right side: Weekly Usage `周 y%` label on top + Crisp 2D Rectangular Dot Matrix below!

public enum KIWICardSize: String, CaseIterable, Identifiable, Sendable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"
    case extraLarge = "ExtraLarge"

    public var id: String { rawValue }
}

// MARK: - Rectangular 2D Dot Matrix Specifically Tuned for Weekly Usage Display

public struct RectangularQuotaDotMatrix: View {
    public var progress: Double          // 0.0 ... 1.0 (Usage fraction)
    public var rows: Int
    public var columns: Int
    public var accentColor: Color
    public var glowIntensity: Double

    public init(
        progress: Double,
        rows: Int = 4,
        columns: Int = 10,
        accentColor: Color,
        glowIntensity: Double = 0.85
    ) {
        self.progress = min(max(progress, 0.0), 1.0)
        self.rows = max(2, rows)
        self.columns = max(4, columns)
        self.accentColor = accentColor
        self.glowIntensity = glowIntensity
    }

    public var body: some View {
        GeometryReader { geo in
            let total = rows * columns
            let litCount = Int((progress * Double(total)).rounded())
            let gap: CGFloat = 4.5
            let maxW = (geo.size.width - CGFloat(columns - 1) * gap) / CGFloat(columns)
            let maxH = (geo.size.height - CGFloat(rows - 1) * gap) / CGFloat(rows)
            let dot = max(3.4, min(maxW, maxH, 7.6))

            Canvas { context, size in
                let gridW = CGFloat(columns) * dot + CGFloat(columns - 1) * gap
                let gridH = CGFloat(rows) * dot + CGFloat(rows - 1) * gap
                let ox = max(0, size.width - gridW) // Right-aligned cleanly with header
                let oy = max(0, (size.height - gridH) * 0.5)

                for c in 0..<columns {
                    for r in 0..<rows {
                        // Column-by-column fill from left to right across the rectangle
                        let idx = c * rows + r
                        let rect = CGRect(
                            x: ox + CGFloat(c) * (dot + gap),
                            y: oy + CGFloat(r) * (dot + gap),
                            width: dot,
                            height: dot
                        )
                        let circle = Circle().path(in: rect)

                        if idx < litCount {
                            let isFrontier = (idx >= litCount - rows)
                            let fillCol: Color = isFrontier ? accentColor : .white.opacity(0.94)
                            if glowIntensity > 0.05 {
                                let halo = rect.insetBy(dx: -dot * 0.42, dy: -dot * 0.42)
                                context.fill(
                                    Circle().path(in: halo),
                                    with: .color((isFrontier ? accentColor : .white).opacity(0.24 * glowIntensity))
                                )
                            }
                            context.fill(circle, with: .color(fillCol))
                        } else {
                            context.fill(circle, with: .color(.white.opacity(0.14)))
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 1. Standalone Single-Platform AI Quota Card (Antigravity / Codex / Claude / Cursor)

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
            smallCard
        case .medium, .large, .extraLarge:
            mediumSignatureSplitCard
        }
    }

    /// Small Standalone Platform Widget
    private var smallCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Circle()
                    .fill(platformTint)
                    .frame(width: 6, height: 6)
                    .shadow(color: platformTint.opacity(0.7), radius: 4)
                Text(account.platform.displayName)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text("周 \(usedWeekPct)%")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
            }

            Spacer(minLength: 0)

            HStack(alignment: .lastTextBaseline, spacing: 6) {
                DotMatrixText(
                    "\(used5HPct)%",
                    dotSize: 3.8,
                    dotSpacing: 1.3,
                    activeColor: .white,
                    accentPunctuationColor: platformTint,
                    glowColor: platformTint,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                Text("5H")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
            }

            RectangularQuotaDotMatrix(
                progress: account.weeklyUsageFraction,
                rows: 3,
                columns: 9,
                accentColor: platformTint,
                glowIntensity: theme.dotGlowIntensity
            )
            .frame(height: 28)
        }
    }

    /// Signature Minimalist Split Layout:
    /// - Left: Platform Title + Glowing Dot-Matrix `x%` (5H Usage)
    /// - Right: `周 y%` label on top + Crisp 4×10 Rectangular Dot Matrix below!
    private var mediumSignatureSplitCard: some View {
        HStack(alignment: .center, spacing: 20) {
            // LEFT: Platform Name + 5H Glowing Dot-Matrix Usage %
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(platformTint)
                        .frame(width: 6, height: 6)
                        .shadow(color: platformTint.opacity(0.75), radius: 4)

                    Text(account.platform.displayName)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                DotMatrixText(
                    "\(used5HPct)%",
                    dotSize: 4.4,
                    dotSpacing: 1.4,
                    activeColor: .white,
                    accentPunctuationColor: platformTint,
                    glowColor: platformTint,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )

                Text("5H 用量")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.46))
            }

            Spacer(minLength: 4)

            // RIGHT: Weekly Usage % on top + Rectangular Dot Matrix below
            VStack(alignment: .trailing, spacing: 10) {
                HStack(spacing: 5) {
                    Text("周用")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.50))
                    Text("\(usedWeekPct)%")
                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.92))
                }

                Spacer(minLength: 0)

                if theme.chartMode == .ring {
                    KIWIRingGauge(
                        progress: account.weeklyUsageFraction,
                        theme: theme,
                        tint: platformTint,
                        size: 64,
                        lineWidth: 5.2,
                        centerText: "\(usedWeekPct)%",
                        subtitleText: "WEEK"
                    )
                } else {
                    RectangularQuotaDotMatrix(
                        progress: account.weeklyUsageFraction,
                        rows: 4,
                        columns: 10,
                        accentColor: platformTint,
                        glowIntensity: theme.dotGlowIntensity
                    )
                    .frame(width: 126, height: 48)
                }
            }
        }
    }
}

// MARK: - Multi-Platform Stack Wrapper (Used only for Large / ExtraLarge overview widget)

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
                        .frame(height: 112)
                }
            }
        }
    }
}

// MARK: - 2. Countdown & Time Matrix Widget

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
            VStack(alignment: .leading, spacing: 10) {
                KIWIHeaderBadge(title: event.title, icon: "hourglass", theme: theme)
                Spacer(minLength: 0)
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    DotMatrixText(
                        "\(hms.days)",
                        dotSize: 4.3,
                        dotSpacing: 1.4,
                        activeColor: .white,
                        glowColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity,
                        enabled: theme.useDotMatrixDigits
                    )
                    Text("天")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.accent.primaryColor)
                }
                Text("已过 \(Int((event.progressFraction(at: now) * 100).rounded()))%")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.46))
            }

        case .medium, .large, .extraLarge:
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    KIWIHeaderBadge(title: event.title, icon: "timer", theme: theme)
                    Spacer(minLength: 0)
                    HStack(alignment: .lastTextBaseline, spacing: 7) {
                        DotMatrixText(
                            String(format: "%02d", min(999, hms.days)),
                            dotSize: 4.6,
                            dotSpacing: 1.4,
                            activeColor: .white,
                            glowColor: theme.accent.primaryColor,
                            glowIntensity: theme.dotGlowIntensity,
                            enabled: theme.useDotMatrixDigits
                        )
                        Text("DAYS")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(theme.accent.primaryColor)
                    }
                    Text("剩余 \(hms.hours)h \(hms.minutes)m")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.46))
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 10) {
                    Text("本月 \(metrics.dayOfMonth)/\(metrics.totalDaysInMonth)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.60))

                    RectangularQuotaDotMatrix(
                        progress: metrics.monthFraction,
                        rows: 5,
                        columns: 6,
                        accentColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity
                    )
                    .frame(width: 96, height: 56)
                }
            }
        }
    }
}

// MARK: - 3. Minimalist System CPU / Memory Telemetry Widget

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
            VStack(alignment: .leading, spacing: 10) {
                KIWIHeaderBadge(title: "硬件遥测", icon: "cpu", theme: theme)
                HStack {
                    Spacer()
                    ZStack {
                        KIWIConcentricRings(
                            layers: [
                                .init(id: "ram", progress: telemetry.memoryUsage, color: theme.accent.primaryColor),
                                .init(id: "cpu", progress: telemetry.cpuUsage, color: .white)
                            ],
                            size: 72,
                            ringWidth: 5.8,
                            ringSpacing: 5.2
                        )
                        Text("\(cpuPct)%")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                    Spacer()
                }
                .frame(maxHeight: .infinity)

                HStack {
                    Text("CPU \(cpuPct)%")
                    Spacer()
                    Text("RAM \(ramPct)%")
                        .foregroundStyle(theme.accent.primaryColor)
                }
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.58))
            }

        default:
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    KIWIHeaderBadge(title: "CPU 负载", icon: "cpu", theme: theme)
                    Spacer(minLength: 0)
                    DotMatrixText(
                        "\(cpuPct)%",
                        dotSize: 4.2,
                        dotSpacing: 1.35,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.primaryColor,
                        glowColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity,
                        enabled: theme.useDotMatrixDigits
                    )
                    Text(String(format: "%.1f / %.0f GB", telemetry.memoryUsedGB, telemetry.memoryTotalGB))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.46))
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 10) {
                    Text("内存 \(ramPct)%")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                    Spacer(minLength: 0)
                    RectangularQuotaDotMatrix(
                        progress: telemetry.memoryUsage,
                        rows: 4,
                        columns: 10,
                        accentColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity
                    )
                    .frame(width: 126, height: 48)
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
        VStack(alignment: .leading, spacing: 10) {
            KIWIHeaderBadge(title: weather.cityName, icon: "location.fill", theme: theme, trailingText: weather.condition.labelCN)
            Spacer(minLength: 0)
            HStack(alignment: .center) {
                DotMatrixText(
                    "\(weather.temperature)°",
                    dotSize: 4.2,
                    dotSpacing: 1.35,
                    activeColor: .white,
                    accentPunctuationColor: theme.accent.primaryColor,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                Spacer()
                DotMatrixWeatherGlyph(condition: weather.condition, accentColor: theme.accent.primaryColor, size: 38)
            }
            HStack {
                Text("\(weather.lowTemp)° ~ \(weather.highTemp)°")
                Spacer()
                Text("湿度 \(weather.humidity)%")
            }
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(.white.opacity(0.48))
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
        let cells = CalendarService.generateMonthGrid(for: now)

        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                KIWIHeaderBadge(title: monthTitle, icon: "calendar", theme: theme)
                Spacer(minLength: 0)
                DotMatrixText(
                    String(format: "%02d", dayNum),
                    dotSize: 4.4,
                    dotSpacing: 1.4,
                    activeColor: .white,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                if let first = events.first {
                    Text("\(first.timeText) \(first.title)")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                }
            }
            if size != .small {
                monthGridCompact(cells: cells)
                    .frame(width: 156)
            }
        }
    }

    private func monthGridCompact(cells: [CalendarGridCell]) -> some View {
        let headers = ["一", "二", "三", "四", "五", "六", "日"]
        let cols = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)

        return LazyVGrid(columns: cols, spacing: 4) {
            ForEach(0..<7, id: \.self) { idx in
                Text(headers[idx])
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(idx >= 5 ? theme.accent.primaryColor.opacity(0.85) : .white.opacity(0.36))
            }
            ForEach(cells) { cell in
                if let d = cell.dayNumber {
                    Text("\(d)")
                        .font(.system(size: 10, weight: cell.isToday ? .bold : .medium, design: .rounded))
                        .monospacedDigit()
                        .frame(width: 20, height: 18)
                        .background(Circle().fill(cell.isToday ? theme.accent.primaryColor : Color.clear))
                        .foregroundStyle(cell.isToday ? Color.black : (cell.isPastInMonth ? .white.opacity(0.30) : .white.opacity(0.88)))
                } else {
                    Color.clear.frame(width: 20, height: 18)
                }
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

        VStack(alignment: .leading, spacing: size == .small ? 10 : 14) {
            if folder.styleSettings.showFolderHeader {
                KIWIHeaderBadge(
                    title: folder.title,
                    icon: folder.iconName,
                    theme: fTheme,
                    trailingText: folder.styleSettings.useIndependentStyle ? fTheme.style.shortName : nil
                )
            }

            LazyVGrid(columns: columns, spacing: size == .large ? 15 : 12) {
                ForEach(items) { app in
                    Link(destination: app.launchURL) {
                        VStack(spacing: 6) {
                            appGlassSquircle(app: app, fTheme: fTheme)
                            if folder.showAppLabels && size != .small {
                                Text(app.name)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.78))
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
        let boxSize: CGFloat = (size == .small) ? 46 : (size == .medium ? 46 : 54)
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

// MARK: - 7. Minimalist Bento Overview

public struct KIWIBentoDashboardContentView: View {
    public var snapshot: KIWIDashboardSnapshot
    public var theme: KIWIThemeConfiguration
    public var now: Date

    public init(snapshot: KIWIDashboardSnapshot, theme: KIWIThemeConfiguration, now: Date = Date()) {
        self.snapshot = snapshot
        self.theme = theme
        self.now = now
    }

    public var body: some View {
        let quotas = snapshot.quotaAccounts.filter(\.isEnabled)
        let list = quotas.isEmpty ? KIWIStore.defaultSnapshot(now: now).quotaAccounts : quotas

        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(list.prefix(2))) { acc in
                SinglePlatformQuotaView(account: acc, theme: theme, size: .medium)
                Divider().overlay(Color.white.opacity(0.08))
            }

            HStack {
                WeatherMatrixContentView(weather: snapshot.weather, theme: theme, size: .small)
                Spacer(minLength: 16)
                SystemTelemetryContentView(telemetry: snapshot.telemetry, theme: theme, size: .small)
            }
        }
    }
}
