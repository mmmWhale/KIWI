import SwiftUI
import AppIntents

// MARK: - KIWI Widget Views Tailored for iPhone Duo (5.4" Outer & 7.6" Inner Canvas)
// Primary focus: 5H Rolling Quota + 7D Weekly Quota, Luminous Phosphor Dot-Matrix, True 2D Matrix Grids, and Independent Large Folders.

public enum KIWICardSize: String, CaseIterable, Identifiable, Sendable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"
    case extraLarge = "ExtraLarge" // Unfolded 7.6" iPhone Duo Wide Canvas!

    public var id: String { rawValue }
}

// MARK: - 1. 5H & Weekly (7D) Dual-Window AI Quota Widget

public struct QuotaWidgetContentView: View {
    public var accounts: [AIQuotaAccount]
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize
    public var now: Date

    public init(accounts: [AIQuotaAccount], theme: KIWIThemeConfiguration, size: KIWICardSize, now: Date = Date()) {
        self.accounts = accounts.filter(\.isEnabled)
        self.theme = theme
        self.size = size
        self.now = now
    }

    private var activeList: [AIQuotaAccount] {
        accounts.isEmpty ? KIWIStore.defaultSnapshot(now: now).quotaAccounts : accounts
    }

    public var body: some View {
        switch size {
        case .small: smallLayout
        case .medium: mediumLayout
        case .large: largeLayout
        case .extraLarge: duoExtraLargeLayout
        }
    }

    /// Small: Shows primary platform's 5H Window + Weekly % side-by-side cleanly
    private var smallLayout: some View {
        let primary = activeList[0]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                KIWIHeaderBadge(title: primary.platform.displayName, icon: primary.platform.symbolName, theme: theme)
                Button(intent: RefreshKIWIWidgetsIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            HStack(alignment: .lastTextBaseline, spacing: 6) {
                DotMatrixText(
                    "\(primary.remainingPercentInt)%",
                    dotSize: 3.6,
                    dotSpacing: 1.25,
                    activeColor: .white,
                    accentPunctuationColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                Text("5H")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(theme.accent.primaryColor)
            }

            KIWIProgressBar(
                progress: primary.remainingFraction,
                theme: theme,
                height: 11,
                segments: 12,
                matrixRows: 2
            )

            HStack {
                Text("周额度 \(primary.weeklyRemainingPercentInt)%")
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                Text(primary.formattedResetCountdown(from: now))
            }
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(.white.opacity(0.46))
        }
    }

    /// Medium: Primary 5H & Weekly Quota Dual-Window Comparison
    private var mediumLayout: some View {
        let topItems = Array(activeList.prefix(2))
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                KIWIHeaderBadge(title: "5H · 周额度监控", icon: "sparkles", theme: theme, trailingText: "DUAL WINDOW")
                Button(intent: RefreshKIWIWidgetsIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
            }

            if theme.chartMode == .ring {
                HStack(spacing: 18) {
                    ForEach(topItems) { item in
                        HStack(spacing: 12) {
                            ZStack {
                                KIWIConcentricRings(
                                    layers: [
                                        .init(id: "5h", progress: item.remainingFraction, color: theme.accent.primaryColor),
                                        .init(id: "7d", progress: item.weeklyRemainingFraction, color: .white)
                                    ],
                                    size: 66,
                                    ringWidth: 5.2,
                                    ringSpacing: 4.8
                                )
                                Text("\(item.remainingPercentInt)%")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.platform.displayName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text("5H \(item.remainingPercentInt)%")
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(theme.accent.primaryColor)
                                Text("周 \(item.weeklyRemainingPercentInt)%")
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.62))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(maxHeight: .infinity)
            } else {
                VStack(spacing: 12) {
                    ForEach(topItems) { item in
                        VStack(spacing: 5) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(item.platform.displayName)
                                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.94))
                                Spacer()
                                Text("周 \(item.weeklyRemainingPercentInt)%")
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.55))
                                Text("5H \(item.remainingPercentInt)%")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(theme.accent.primaryColor)
                                    .padding(.leading, 8)
                            }
                            KIWIProgressBar(
                                progress: item.remainingFraction,
                                theme: theme,
                                height: 11,
                                segments: 20,
                                matrixRows: 3
                            )
                        }
                    }
                }
            }
        }
    }

    /// Large: Full 5H & 7D Weekly Dual-Column Matrix Dashboard
    private var largeLayout: some View {
        let items = Array(activeList.prefix(3))
        let avg5H = Int((items.map(\.remainingFraction).reduce(0, +) / Double(max(1, items.count)) * 100).rounded())
        let avgWeek = Int((items.map(\.weeklyRemainingFraction).reduce(0, +) / Double(max(1, items.count)) * 100).rounded())

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                KIWIHeaderBadge(title: "5H & 周额度双窗口", icon: "sparkles", theme: theme, trailingText: "IPHONE DUO")
                Button(intent: RefreshKIWIWidgetsIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
            }

            // Dual Luminous Hero Readout: 5H Window vs 7D Weekly
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("5H 实时余量")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(theme.accent.primaryColor)
                    DotMatrixText(
                        "\(avg5H)%",
                        dotSize: 4.1,
                        dotSpacing: 1.35,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity,
                        enabled: theme.useDotMatrixDigits
                    )
                }
                Divider().frame(height: 42).overlay(Color.white.opacity(0.10))
                VStack(alignment: .leading, spacing: 6) {
                    Text("7D 周额度余量")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.58))
                    DotMatrixText(
                        "\(avgWeek)%",
                        dotSize: 4.1,
                        dotSpacing: 1.35,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.secondaryColor,
                        glowIntensity: theme.dotGlowIntensity,
                        enabled: theme.useDotMatrixDigits
                    )
                }
                Spacer()
            }

            Divider().overlay(Color.white.opacity(0.08))

            VStack(spacing: 14) {
                ForEach(items) { item in
                    VStack(spacing: 6) {
                        HStack {
                            Text(item.platform.displayName)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("5H \(item.remainingPercentInt)% (\(item.formattedResetCountdown(from: now)))")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(theme.accent.primaryColor)
                            Text("· 周 \(item.weeklyRemainingPercentInt)%")
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                        KIWIProgressBar(
                            progress: item.remainingFraction,
                            theme: theme,
                            height: 11,
                            segments: 22,
                            matrixRows: 3
                        )
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// ExtraLarge: Tailored for Unfolded 7.6" iPhone Duo Wide Split-Screen Canvas
    private var duoExtraLargeLayout: some View {
        HStack(spacing: 26) {
            largeLayout
            Divider().overlay(Color.white.opacity(0.10))
            VStack(alignment: .leading, spacing: 16) {
                KIWIHeaderBadge(title: "7D 周额度分布矩阵", icon: "calendar.badge.clock", theme: theme)
                ForEach(Array(activeList.prefix(3))) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.platform.displayName)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text("重置 \(item.formattedWeeklyResetCountdown(from: now)) · \(item.weeklyRemainingPercentInt)%")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                        KIWIProgressBar(
                            progress: item.weeklyRemainingFraction,
                            theme: theme,
                            tint: theme.accent.secondaryColor,
                            height: 11,
                            segments: 22,
                            matrixRows: 3
                        )
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - 2. KIWI Time Perception & Countdown Matrix Widget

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
        let yearNum = Calendar.current.component(.year, from: now)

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
                KIWIProgressBar(progress: event.progressFraction(at: now), theme: theme, height: 11, segments: 12, matrixRows: 2)
                Text("已过 \(Int((event.progressFraction(at: now) * 100).rounded()))%")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.46))
            }

        case .medium:
            HStack(spacing: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    KIWIHeaderBadge(title: event.title, icon: "timer", theme: theme)
                    Spacer(minLength: 0)
                    HStack(alignment: .lastTextBaseline, spacing: 7) {
                        DotMatrixText(
                            String(format: "%02d", min(999, hms.days)),
                            dotSize: 4.8,
                            dotSpacing: 1.45,
                            activeColor: .white,
                            glowColor: theme.accent.primaryColor,
                            glowIntensity: theme.dotGlowIntensity,
                            enabled: theme.useDotMatrixDigits
                        )
                        Text("DAYS")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(theme.accent.primaryColor)
                    }
                    Text("剩余 \(hms.hours) 小时 \(hms.minutes) 分")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.48))
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("本月矩阵")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                        Spacer()
                        Text("\(metrics.dayOfMonth)/\(metrics.totalDaysInMonth)")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.82))
                    }
                    DotMatrixTimeGrid(
                        totalDots: metrics.totalDaysInMonth,
                        activeDots: metrics.dayOfMonth,
                        columns: 6,
                        accentColor: theme.accent.primaryColor
                    )
                }
                .frame(width: 122)
            }

        case .large, .extraLarge:
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    DotMatrixText(
                        "\(yearNum)",
                        dotSize: 3.8,
                        dotSpacing: 1.25,
                        activeColor: .white,
                        glowColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity,
                        enabled: theme.useDotMatrixDigits
                    )
                    Spacer()
                    Text(String(format: "%.1f%%", metrics.yearFraction * 100))
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.accent.primaryColor)
                }

                DotMatrixTimeGrid(
                    totalDots: 100,
                    activeDots: max(1, Int((metrics.yearFraction * 100).rounded())),
                    columns: 20,
                    accentColor: theme.accent.primaryColor
                )
                .frame(height: 82)

                Divider().overlay(Color.white.opacity(0.08))

                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(event.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                        Text("今年已度过 \(metrics.dayOfYear) 天 · 剩 \(metrics.totalDaysInYear - metrics.dayOfYear) 天")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.46))
                    }
                    Spacer()
                    KIWIFlipCard(
                        valueText: String(format: "%02d", hms.days),
                        unitLabel: "DAYS",
                        accentColor: theme.accent.primaryColor
                    )
                }

                VStack(spacing: 7) {
                    HStack {
                        Text("今日 24H 矩阵")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                        Spacer()
                        Text("\(Int((metrics.dayFraction * 100).rounded()))%")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.84))
                    }
                    KIWIProgressBar(progress: metrics.dayFraction, theme: theme, height: 11, segments: 20, matrixRows: 3)
                }
            }
        }
    }
}

// MARK: - 3. Precision System CPU / Memory Telemetry Widget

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
        let diskPct = Int((telemetry.storageUsage * 100).rounded())
        let batPct = Int((telemetry.batteryLevel * 100).rounded())

        switch size {
        case .small:
            VStack(alignment: .leading, spacing: 10) {
                KIWIHeaderBadge(title: "A20 性能监控", icon: "cpu", theme: theme)
                HStack {
                    Spacer()
                    ZStack {
                        KIWIConcentricRings(
                            layers: [
                                .init(id: "ram", progress: telemetry.memoryUsage, color: theme.accent.primaryColor),
                                .init(id: "cpu", progress: telemetry.cpuUsage, color: .white)
                            ],
                            size: 74,
                            ringWidth: 6.0,
                            ringSpacing: 5.5
                        )
                        Text("\(cpuPct)%")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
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
                .foregroundStyle(.white.opacity(0.6))
            }

        case .medium:
            VStack(alignment: .leading, spacing: 14) {
                KIWIHeaderBadge(
                    title: "iPhone Duo 硬件遥测",
                    icon: "memorychip",
                    theme: theme,
                    trailingText: String(format: "%.1f / %.0f GB", telemetry.memoryUsedGB, telemetry.memoryTotalGB)
                )

                HStack(spacing: 18) {
                    HStack(spacing: 14) {
                        KIWIRingGauge(progress: telemetry.cpuUsage, theme: theme, size: 68, lineWidth: 5.5, centerText: "\(cpuPct)%", subtitleText: "CPU")
                        KIWIRingGauge(progress: telemetry.memoryUsage, theme: theme, size: 68, lineWidth: 5.5, centerText: "\(ramPct)%", subtitleText: "RAM")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        cleanMetricRow(label: "空闲 \(Int(telemetry.storageFreeGB))G", pct: diskPct, value: telemetry.storageUsage)
                        cleanMetricRow(label: telemetry.isCharging ? "双芯快充" : "双电池电量", pct: batPct, value: telemetry.batteryLevel)
                    }
                }
            }

        case .large, .extraLarge:
            VStack(alignment: .leading, spacing: 16) {
                KIWIHeaderBadge(title: "系统内核性能矩阵", icon: "cpu", theme: theme, trailingText: telemetry.thermalLabel)

                HStack(spacing: 18) {
                    KIWIRingGauge(progress: telemetry.cpuUsage, theme: theme, size: 84, lineWidth: 6, centerText: "\(cpuPct)%", subtitleText: "CPU")
                    KIWIRingGauge(progress: telemetry.memoryUsage, theme: theme, size: 84, lineWidth: 6, centerText: "\(ramPct)%", subtitleText: "RAM")
                    KIWIRingGauge(progress: telemetry.batteryLevel, theme: theme, size: 84, lineWidth: 6, centerText: "\(batPct)%", subtitleText: "BAT")
                }
                .frame(maxWidth: .infinity)

                Divider().overlay(Color.white.opacity(0.08))

                VStack(spacing: 14) {
                    cleanMetricRow(label: "多核处理器负载", pct: cpuPct, value: telemetry.cpuUsage)
                    cleanMetricRow(label: String(format: "活跃内存 (%.1f / %.0f GB)", telemetry.memoryUsedGB, telemetry.memoryTotalGB), pct: ramPct, value: telemetry.memoryUsage)
                    cleanMetricRow(label: String(format: "闪存空间 (可用 %.0f GB)", telemetry.storageFreeGB), pct: diskPct, value: telemetry.storageUsage)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func cleanMetricRow(label: String, pct: Int, value: Double) -> some View {
        VStack(spacing: 5) {
            HStack {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.64))
                    .lineLimit(1)
                Spacer()
                Text("\(pct)%")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.92))
            }
            KIWIProgressBar(progress: value, theme: theme, height: 9, segments: 14, matrixRows: 2)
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
        switch size {
        case .small:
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
                    DotMatrixWeatherGlyph(condition: weather.condition, accentColor: theme.accent.primaryColor, size: 36)
                }
                HStack {
                    Text("\(weather.lowTemp)°")
                    Spacer()
                    Text("\(weather.highTemp)°")
                }
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.48))
            }

        case .medium:
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 7) {
                        KIWIHeaderBadge(title: weather.cityName, icon: "location.fill", theme: theme)
                        HStack(alignment: .lastTextBaseline, spacing: 12) {
                            DotMatrixText(
                                "\(weather.temperature)°",
                                dotSize: 4.0,
                                dotSpacing: 1.3,
                                activeColor: .white,
                                accentPunctuationColor: theme.accent.primaryColor,
                                glowColor: theme.accent.primaryColor,
                                glowIntensity: theme.dotGlowIntensity,
                                enabled: theme.useDotMatrixDigits
                            )
                            Text("\(weather.condition.labelCN) · \(weather.lowTemp)°/\(weather.highTemp)°")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.64))
                        }
                    }
                    Spacer()
                    DotMatrixWeatherGlyph(condition: weather.condition, accentColor: theme.accent.primaryColor, size: 42)
                }

                Divider().overlay(Color.white.opacity(0.08))

                HStack(spacing: 0) {
                    ForEach(weather.hourly.prefix(4)) { item in
                        VStack(spacing: 5) {
                            Text(item.hourLabel)
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.46))
                            Image(systemName: item.condition.sfSymbol)
                                .font(.system(size: 12.5))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(.white.opacity(0.9))
                            Text("\(item.temperature)°")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }

        case .large, .extraLarge:
            VStack(alignment: .leading, spacing: 18) {
                KIWIHeaderBadge(title: weather.cityName, icon: "location.fill", theme: theme, trailingText: "AQI \(weather.aqi)")
                HStack(alignment: .center) {
                    DotMatrixText(
                        "\(weather.temperature)°",
                        dotSize: 5.2,
                        dotSpacing: 1.5,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.primaryColor,
                        glowColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity,
                        enabled: theme.useDotMatrixDigits
                    )
                    Spacer()
                    DotMatrixWeatherGlyph(condition: weather.condition, accentColor: theme.accent.primaryColor, size: 54)
                }
                HStack(spacing: 18) {
                    KIWIRingGauge(progress: Double(weather.humidity) / 100.0, theme: theme, size: 66, lineWidth: 5, centerText: "\(weather.humidity)%", subtitleText: "湿度")
                    KIWIRingGauge(progress: min(1.0, Double(weather.uvIndex) / 11.0), theme: theme, size: 66, lineWidth: 5, centerText: "\(weather.uvIndex)", subtitleText: "UV")
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(weather.condition.labelCN) · 体感 \(weather.feelsLike)°")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("温差 \(weather.lowTemp)° ~ \(weather.highTemp)°")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.52))
                    }
                }
                Divider().overlay(Color.white.opacity(0.08))
                HStack(spacing: 0) {
                    ForEach(weather.hourly.prefix(4)) { item in
                        VStack(spacing: 6) {
                            Text(item.hourLabel)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.46))
                            Image(systemName: item.condition.sfSymbol)
                                .font(.system(size: 15))
                                .foregroundStyle(.white.opacity(0.9))
                            Text("\(item.temperature)°")
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - 5. Editorial Month Calendar & Schedule Widget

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
        let cells = CalendarService.generateMonthGrid(for: now)

        switch size {
        case .small:
            VStack(alignment: .leading, spacing: 10) {
                KIWIHeaderBadge(title: monthTitle, icon: "calendar", theme: theme, trailingText: weekday)
                Spacer(minLength: 0)
                DotMatrixText(
                    String(format: "%02d", dayNum),
                    dotSize: 4.8,
                    dotSpacing: 1.45,
                    activeColor: .white,
                    glowColor: theme.accent.primaryColor,
                    glowIntensity: theme.dotGlowIntensity,
                    enabled: theme.useDotMatrixDigits
                )
                if let next = events.first {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(theme.accent.primaryColor)
                            .frame(width: 5, height: 5)
                        Text("\(next.timeText) \(next.title)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.76))
                            .lineLimit(1)
                    }
                }
            }

        case .medium:
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    KIWIHeaderBadge(title: monthTitle, icon: "calendar", theme: theme)
                    Spacer(minLength: 0)
                    DotMatrixText(
                        String(format: "%02d", dayNum),
                        dotSize: 4.3,
                        dotSpacing: 1.35,
                        activeColor: .white,
                        glowColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity,
                        enabled: theme.useDotMatrixDigits
                    )
                    if let first = events.first {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(theme.accent.primaryColor)
                                .frame(width: 5, height: 5)
                            Text("\(first.timeText) \(first.title)")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.78))
                                .lineLimit(1)
                        }
                    }
                }
                monthGridCompact(cells: cells)
                    .frame(width: 158)
            }

        case .large, .extraLarge:
            VStack(alignment: .leading, spacing: 16) {
                KIWIHeaderBadge(title: monthTitle, icon: "calendar", theme: theme, trailingText: weekday)
                monthGridCompact(cells: cells)
                Divider().overlay(Color.white.opacity(0.08))
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(events.prefix(3)) { ev in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(theme.accent.primaryColor)
                                .frame(width: 5.5, height: 5.5)
                            Text(ev.timeText)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.5))
                                .frame(width: 48, alignment: .leading)
                            Text(ev.title)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                            Spacer()
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func monthGridCompact(cells: [CalendarGridCell]) -> some View {
        let headers = ["一", "二", "三", "四", "五", "六", "日"]
        let cols = Array(repeating: GridItem(.flexible(), spacing: 3), count: 7)

        return LazyVGrid(columns: cols, spacing: 5) {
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
                        .frame(width: 20, height: 19)
                        .background(
                            Circle()
                                .fill(cell.isToday ? theme.accent.primaryColor : Color.clear)
                        )
                        .foregroundStyle(
                            cell.isToday
                                ? Color.black
                                : (cell.isPastInMonth ? .white.opacity(0.30) : .white.opacity(0.88))
                        )
                } else {
                    Color.clear.frame(width: 20, height: 19)
                }
            }
        }
    }
}

// MARK: - 6. Independently Customizable Large Folder Widget (Supports Per-Folder Style & Transparency!)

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
                    trailingText: folder.styleSettings.useIndependentStyle ? fTheme.style.shortName : "\(items.count)"
                )
            }

            LazyVGrid(columns: columns, spacing: size == .large ? 16 : 12) {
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
        let boxSize: CGFloat = (size == .small) ? 46 : (size == .medium ? 46 : 56)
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

// MARK: - 7. iPhone Duo Bento Dashboard Widget

public struct KIWIBentoDashboardContentView: View {
    public var snapshot: KIWIDashboardSnapshot
    public var theme: KIWIThemeConfiguration
    public var now: Date

    public init(snapshot: KIWIDashboardSnapshot, theme: KIWIThemeConfiguration, now: Date = Date()) {
        self.snapshot = snapshot
        self.theme = theme
        self.now = now
    }

    private var clockString: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: now)
    }

    public var body: some View {
        let quotas = snapshot.quotaAccounts.filter(\.isEnabled)
        let folderApps = snapshot.folders.first?.apps ?? KIWIStore.presetAppLibrary

        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(CalendarService.monthHeaderTitle(for: now) + " · " + CalendarService.weekdayShortTitle(for: now))
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.48))
                    DotMatrixText(
                        clockString,
                        dotSize: 4.5,
                        dotSpacing: 1.4,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.primaryColor,
                        glowColor: theme.accent.primaryColor,
                        glowIntensity: theme.dotGlowIntensity,
                        enabled: theme.useDotMatrixDigits
                    )
                }
                Spacer()
                HStack(spacing: 12) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(snapshot.weather.temperature)°")
                            .font(.system(size: 21, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("\(snapshot.weather.cityName) · \(snapshot.weather.condition.labelCN)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.52))
                    }
                    DotMatrixWeatherGlyph(condition: snapshot.weather.condition, accentColor: theme.accent.primaryColor, size: 38)
                }
            }

            Divider().overlay(Color.white.opacity(0.08))

            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(quotas.prefix(2)) { item in
                        VStack(spacing: 5) {
                            HStack {
                                Text(item.platform.displayName)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.9))
                                Spacer()
                                Text("5H \(item.remainingPercentInt)% · 周 \(item.weeklyRemainingPercentInt)%")
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(theme.accent.primaryColor)
                            }
                            KIWIProgressBar(progress: item.remainingFraction, theme: theme, height: 10, segments: 12, matrixRows: 2)
                        }
                    }
                }

                VStack(spacing: 5) {
                    ZStack {
                        KIWIConcentricRings(
                            layers: [
                                .init(id: "ram", progress: snapshot.telemetry.memoryUsage, color: theme.accent.primaryColor),
                                .init(id: "cpu", progress: snapshot.telemetry.cpuUsage, color: .white)
                            ],
                            size: 68,
                            ringWidth: 5.5,
                            ringSpacing: 5.0
                        )
                        Text("\(Int((snapshot.telemetry.cpuUsage * 100).rounded()))%")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    Text("CPU · RAM")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                ForEach(folderApps.prefix(4)) { app in
                    Link(destination: app.launchURL) {
                        HStack(spacing: 6) {
                            Image(systemName: app.symbolName)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.92))
                            Text(app.name)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.84))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(0.06))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75)
                                )
                        )
                    }
                }
            }
        }
    }
}
