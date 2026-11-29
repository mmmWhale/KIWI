import SwiftUI
import AppIntents

// MARK: - Authentic VTimer × Liquid Glass Widget Module Views
// Designed with editorial restraint:
// - Generous breathing room & clear hierarchy
// - Pure optical white 5x7 dot-matrix numerals + single Signal Accent focal point
// - Vertical micro-capsule time blocks, 365-dot grids, and 40-tick chronograph dials

public enum KIWICardSize: String, CaseIterable, Identifiable, Sendable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"

    public var id: String { rawValue }
}

// MARK: - 1. Codex & Antigravity AI Quota Widget (Clean Editorial Style)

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
        }
    }

    private var smallLayout: some View {
        let primary = activeList[0]
        let second = activeList.count > 1 ? activeList[1] : nil

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                KIWIHeaderBadge(title: primary.platform.displayName, icon: primary.platform.symbolName, theme: theme)
                Button(intent: RefreshKIWIWidgetsIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            if theme.chartMode == .ring {
                HStack(spacing: 10) {
                    KIWIRingGauge(
                        progress: primary.remainingFraction,
                        theme: theme,
                        size: 64,
                        lineWidth: 5.5,
                        centerText: "\(primary.remainingPercentInt)%",
                        subtitleText: "剩余"
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(primary.formattedResetCountdown(from: now))")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.88))
                        Text("窗口重置")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.white.opacity(0.45))
                        if let second {
                            Text("\(second.platform.shortCode) \(second.remainingPercentInt)%")
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(theme.accent.primaryColor)
                        }
                    }
                }
            } else {
                HStack(alignment: .lastTextBaseline) {
                    DotMatrixText(
                        "\(primary.remainingPercentInt)%",
                        dotSize: 3.5,
                        dotSpacing: 1.1,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.primaryColor,
                        enabled: theme.useDotMatrixDigits,
                        glow: theme.style == .liquidGlass
                    )
                    Spacer()
                    Text(primary.formattedResetCountdown(from: now))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.48))
                }

                KIWIProgressBar(
                    progress: primary.remainingFraction,
                    theme: theme,
                    height: 11,
                    segments: 16
                )

                if let second {
                    HStack {
                        Text(second.platform.displayName)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                        Spacer()
                        Text("\(second.remainingPercentInt)%")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
            }
        }
    }

    private var mediumLayout: some View {
        let topItems = Array(activeList.prefix(2))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                KIWIHeaderBadge(
                    title: "AI 额度感知",
                    icon: "sparkles",
                    theme: theme,
                    trailingText: "5H WINDOW"
                )
                Button(intent: RefreshKIWIWidgetsIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
            }

            if theme.chartMode == .ring {
                HStack(spacing: 16) {
                    ForEach(Array(activeList.prefix(3))) { item in
                        HStack(spacing: 8) {
                            KIWIRingGauge(
                                progress: item.remainingFraction,
                                theme: theme,
                                size: 62,
                                lineWidth: 5.5,
                                centerText: "\(item.remainingPercentInt)%",
                                subtitleText: item.platform.shortCode
                            )
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)
            } else {
                VStack(spacing: 11) {
                    ForEach(topItems) { item in
                        VStack(spacing: 5) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(item.platform.displayName)
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.92))
                                Text(item.secondaryLabel)
                                    .font(.system(size: 10, weight: .regular))
                                    .foregroundStyle(.white.opacity(0.42))
                                Spacer()
                                Text("重置 \(item.formattedResetCountdown(from: now))")
                                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.45))
                                Text("\(item.remainingPercentInt)%")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                            }
                            KIWIProgressBar(
                                progress: item.remainingFraction,
                                theme: theme,
                                height: 11,
                                segments: 28
                            )
                        }
                    }
                }
            }
        }
    }

    private var largeLayout: some View {
        let items = Array(activeList.prefix(4))
        let avgRemain = Int((items.map(\.remainingFraction).reduce(0, +) / Double(max(1, items.count)) * 100).rounded())

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                KIWIHeaderBadge(
                    title: "AI 额度矩阵 · CODEX & ANTIGRAVITY",
                    icon: "sparkles",
                    theme: theme,
                    trailingText: "5H ROLLING"
                )
                Button(intent: RefreshKIWIWidgetsIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("综合可用余量")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                    DotMatrixText(
                        "\(avgRemain)%",
                        dotSize: 4.2,
                        dotSpacing: 1.25,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.primaryColor,
                        enabled: theme.useDotMatrixDigits,
                        glow: true
                    )
                }
                Spacer()
                KIWIConcentricRings(
                    layers: items.prefix(3).map {
                        .init(id: $0.id.uuidString, progress: $0.remainingFraction, color: theme.accent.primaryColor)
                    },
                    size: 76,
                    ringWidth: 5.5,
                    ringSpacing: 4.0
                )
            }

            Divider().overlay(Color.white.opacity(0.09))

            VStack(spacing: 12) {
                ForEach(items) { item in
                    VStack(spacing: 5) {
                        HStack {
                            Text(item.platform.displayName)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(item.planLabel)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.42))
                            Spacer()
                            Text("\(item.formattedResetCountdown(from: now))")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.48))
                            Text("\(item.remainingPercentInt)%")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                        KIWIProgressBar(
                            progress: item.remainingFraction,
                            theme: theme,
                            height: 11,
                            segments: 32
                        )
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - 2. Authentic VTimer Time Progress & Countdown Widget

public struct VTimerCountdownContentView: View {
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
            VStack(alignment: .leading, spacing: 7) {
                KIWIHeaderBadge(
                    title: event.title,
                    icon: "hourglass",
                    theme: theme
                )

                Spacer(minLength: 0)

                if theme.chartMode == .ring {
                    HStack {
                        Spacer()
                        KIWIRingGauge(
                            progress: event.progressFraction(at: now),
                            theme: theme,
                            size: 68,
                            lineWidth: 5.5,
                            centerText: "\(hms.days)",
                            subtitleText: "DAYS"
                        )
                        Spacer()
                    }
                } else {
                    HStack(alignment: .lastTextBaseline, spacing: 5) {
                        DotMatrixText(
                            "\(hms.days)",
                            dotSize: 4.3,
                            dotSpacing: 1.3,
                            activeColor: .white,
                            enabled: theme.useDotMatrixDigits,
                            glow: theme.style == .liquidGlass
                        )
                        Text("天")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(theme.accent.primaryColor)
                    }

                    KIWIProgressBar(
                        progress: event.progressFraction(at: now),
                        theme: theme,
                        height: 11,
                        segments: 16
                    )
                }

                HStack {
                    Text("已过 \(Int((event.progressFraction(at: now) * 100).rounded()))%")
                    Spacer()
                    Text("\(hms.hours)h \(hms.minutes)m")
                }
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.46))
            }

        case .medium:
            // Classic vTimer Split Layout: Left = Countdown + Capsule Bar, Right = Month 31-Dot Matrix!
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 7) {
                    KIWIHeaderBadge(title: event.title, icon: "timer", theme: theme)

                    Spacer(minLength: 0)

                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        DotMatrixText(
                            String(format: "%02d", min(999, hms.days)),
                            dotSize: 4.4,
                            dotSpacing: 1.3,
                            activeColor: .white,
                            enabled: theme.useDotMatrixDigits,
                            glow: true
                        )
                        Text("DAYS")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(theme.accent.primaryColor)
                        Spacer()
                        Text(String(format: "%02d:%02d", hms.hours, hms.minutes))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.5))
                    }

                    KIWIProgressBar(
                        progress: event.progressFraction(at: now),
                        theme: theme,
                        height: 11,
                        segments: 20
                    )
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("本月")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                        Spacer()
                        Text("\(metrics.dayOfMonth)/\(metrics.totalDaysInMonth)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    DotMatrixTimeGrid(
                        totalDots: metrics.totalDaysInMonth,
                        activeDots: metrics.dayOfMonth,
                        columns: 7,
                        accentColor: theme.accent.primaryColor
                    )
                }
                .frame(width: 114)
            }

        case .large:
            // Signature vTimer Full Year Perception Card (365-Day Matrix + Year/Month/Day Capsule Bars + Flip Cards)
            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .firstTextBaseline) {
                    DotMatrixText(
                        "\(yearNum)",
                        dotSize: 3.5,
                        dotSpacing: 1.1,
                        activeColor: .white,
                        enabled: theme.useDotMatrixDigits
                    )
                    Text("年度时间感知")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.52))
                    Spacer()
                    Text(String(format: "%.1f%%", metrics.yearFraction * 100))
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.accent.primaryColor)
                }

                // 365-Day Dot Matrix (25 columns x 15 rows = 375 capacity, renders exact 365/366 days!)
                DotMatrixTimeGrid(
                    totalDots: metrics.totalDaysInYear,
                    activeDots: metrics.dayOfYear,
                    columns: 25,
                    accentColor: theme.accent.primaryColor
                )
                .frame(height: 108)

                Divider().overlay(Color.white.opacity(0.09))

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.9))
                        Text("已度过 \(metrics.dayOfYear) 天 · 剩余 \(metrics.totalDaysInYear - metrics.dayOfYear) 天")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.46))
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        VTimerFlipCard(valueText: String(format: "%02d", hms.days), unitLabel: "DAYS", accentColor: theme.accent.primaryColor)
                        VTimerFlipCard(valueText: String(format: "%02d", hms.hours), unitLabel: "HRS", accentColor: .white.opacity(0.6))
                    }
                }

                VStack(spacing: 6) {
                    HStack {
                        Text("今日 24H 时间块")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.5))
                        Spacer()
                        Text("\(Int((metrics.dayFraction * 100).rounded()))%")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.82))
                    }
                    KIWIProgressBar(progress: metrics.dayFraction, theme: theme, height: 11, segments: 24)
                }
            }
        }
    }
}

// MARK: - 3. Precision Chronograph CPU / Memory Telemetry Widget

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
            VStack(alignment: .leading, spacing: 8) {
                KIWIHeaderBadge(title: "性能监控", icon: "cpu", theme: theme, trailingText: telemetry.thermalLabel)

                HStack(spacing: 8) {
                    KIWIRingGauge(
                        progress: telemetry.cpuUsage,
                        theme: theme,
                        size: 58,
                        lineWidth: 5.0,
                        centerText: "\(cpuPct)%",
                        subtitleText: "CPU"
                    )
                    KIWIRingGauge(
                        progress: telemetry.memoryUsage,
                        theme: theme,
                        size: 58,
                        lineWidth: 5.0,
                        centerText: "\(ramPct)%",
                        subtitleText: "RAM"
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack {
                    Text(String(format: "%.1f / %.0fG", telemetry.memoryUsedGB, telemetry.memoryTotalGB))
                    Spacer()
                    Text("⚡\(batPct)%")
                }
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.48))
            }

        case .medium:
            VStack(alignment: .leading, spacing: 10) {
                KIWIHeaderBadge(
                    title: "iPhone 实时硬件状态",
                    icon: "memorychip",
                    theme: theme,
                    trailingText: String(format: "%.1f/%.0f GB", telemetry.memoryUsedGB, telemetry.memoryTotalGB)
                )

                HStack(spacing: 14) {
                    HStack(spacing: 10) {
                        KIWIRingGauge(
                            progress: telemetry.cpuUsage,
                            theme: theme,
                            size: 68,
                            lineWidth: 5.5,
                            centerText: "\(cpuPct)%",
                            subtitleText: "CPU"
                        )
                        KIWIRingGauge(
                            progress: telemetry.memoryUsage,
                            theme: theme,
                            size: 68,
                            lineWidth: 5.5,
                            centerText: "\(ramPct)%",
                            subtitleText: "RAM"
                        )
                    }

                    VStack(alignment: .leading, spacing: 9) {
                        cleanMetricRow(label: "空闲存储 \(Int(telemetry.storageFreeGB))G", pct: diskPct, value: telemetry.storageUsage)
                        cleanMetricRow(label: telemetry.isCharging ? "电池充电中" : "电池电量", pct: batPct, value: telemetry.batteryLevel)
                    }
                }
            }

        case .large:
            VStack(alignment: .leading, spacing: 14) {
                KIWIHeaderBadge(
                    title: "系统内核遥测 · CPU & MEMORY",
                    icon: "cpu",
                    theme: theme,
                    trailingText: telemetry.thermalLabel
                )

                HStack(spacing: 14) {
                    KIWIRingGauge(progress: telemetry.cpuUsage, theme: theme, size: 84, lineWidth: 6, centerText: "\(cpuPct)%", subtitleText: "CPU")
                    KIWIRingGauge(progress: telemetry.memoryUsage, theme: theme, size: 84, lineWidth: 6, centerText: "\(ramPct)%", subtitleText: "RAM")
                    KIWIRingGauge(progress: telemetry.batteryLevel, theme: theme, size: 84, lineWidth: 6, centerText: "\(batPct)%", subtitleText: "BAT")
                }
                .frame(maxWidth: .infinity)

                Divider().overlay(Color.white.opacity(0.09))

                VStack(spacing: 11) {
                    cleanMetricRow(label: "多核处理器负载", pct: cpuPct, value: telemetry.cpuUsage)
                    cleanMetricRow(label: String(format: "物理活跃内存 (%.2f / %.0f GB)", telemetry.memoryUsedGB, telemetry.memoryTotalGB), pct: ramPct, value: telemetry.memoryUsage)
                    cleanMetricRow(label: String(format: "闪存空间 (可用 %.1f GB)", telemetry.storageFreeGB), pct: diskPct, value: telemetry.storageUsage)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func cleanMetricRow(label: String, pct: Int, value: Double) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(label)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
                Spacer()
                Text("\(pct)%")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
            }
            KIWIProgressBar(progress: value, theme: theme, height: 9, segments: 18)
        }
    }
}

// MARK: - 4. Nothing / VTimer Dot-Matrix Weather Widget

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
            VStack(alignment: .leading, spacing: 6) {
                KIWIHeaderBadge(title: weather.cityName, icon: "location.fill", theme: theme, trailingText: weather.condition.labelCN)
                Spacer(minLength: 0)
                HStack(alignment: .center) {
                    DotMatrixText(
                        "\(weather.temperature)°",
                        dotSize: 4.1,
                        dotSpacing: 1.25,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.primaryColor,
                        enabled: theme.useDotMatrixDigits,
                        glow: theme.style == .liquidGlass
                    )
                    Spacer()
                    DotMatrixWeatherGlyph(condition: weather.condition, accentColor: theme.accent.primaryColor, size: 36)
                }
                HStack {
                    Text("最高 \(weather.highTemp)°")
                    Spacer()
                    Text("最低 \(weather.lowTemp)°")
                }
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))
            }

        case .medium:
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 5) {
                        KIWIHeaderBadge(title: weather.cityName, icon: "location.fill", theme: theme)
                        HStack(alignment: .lastTextBaseline, spacing: 10) {
                            DotMatrixText(
                                "\(weather.temperature)°",
                                dotSize: 3.9,
                                dotSpacing: 1.2,
                                activeColor: .white,
                                accentPunctuationColor: theme.accent.primaryColor,
                                enabled: theme.useDotMatrixDigits
                            )
                            Text("\(weather.condition.labelCN)  \(weather.lowTemp)° / \(weather.highTemp)°")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                    }
                    Spacer()
                    DotMatrixWeatherGlyph(condition: weather.condition, accentColor: theme.accent.primaryColor, size: 42)
                }

                Divider().overlay(Color.white.opacity(0.08))

                HStack(spacing: 0) {
                    ForEach(weather.hourly.prefix(5)) { item in
                        VStack(spacing: 4) {
                            Text(item.hourLabel)
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.45))
                            Image(systemName: item.condition.sfSymbol)
                                .font(.system(size: 11.5))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(.white.opacity(0.88))
                            Text("\(item.temperature)°")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }

        case .large:
            VStack(alignment: .leading, spacing: 14) {
                KIWIHeaderBadge(title: weather.cityName, icon: "location.fill", theme: theme, trailingText: "AQI \(weather.aqi)")

                HStack(alignment: .center) {
                    DotMatrixText(
                        "\(weather.temperature)°",
                        dotSize: 5.0,
                        dotSpacing: 1.45,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.primaryColor,
                        enabled: theme.useDotMatrixDigits,
                        glow: true
                    )
                    Spacer()
                    DotMatrixWeatherGlyph(condition: weather.condition, accentColor: theme.accent.primaryColor, size: 54)
                }

                HStack(spacing: 14) {
                    KIWIRingGauge(
                        progress: Double(weather.humidity) / 100.0,
                        theme: theme,
                        size: 62,
                        lineWidth: 5,
                        centerText: "\(weather.humidity)%",
                        subtitleText: "湿度"
                    )
                    KIWIRingGauge(
                        progress: min(1.0, Double(weather.uvIndex) / 11.0),
                        theme: theme,
                        size: 62,
                        lineWidth: 5,
                        centerText: "\(weather.uvIndex)",
                        subtitleText: "UV"
                    )
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(weather.condition.labelCN) · 体感 \(weather.feelsLike)°")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(String(format: "风速 %.1f km/h · 温差 %d°~%d°", weather.windSpeedKph, weather.lowTemp, weather.highTemp))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.52))
                        KIWIProgressBar(
                            progress: Double(weather.temperature - weather.lowTemp + 2) / Double(max(6, weather.highTemp - weather.lowTemp + 4)),
                            theme: theme,
                            height: 9,
                            segments: 16
                        )
                    }
                }

                Divider().overlay(Color.white.opacity(0.09))

                HStack(spacing: 0) {
                    ForEach(weather.hourly.prefix(5)) { item in
                        VStack(spacing: 6) {
                            Text(item.hourLabel)
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.48))
                            Image(systemName: item.condition.sfSymbol)
                                .font(.system(size: 14))
                                .foregroundStyle(.white.opacity(0.9))
                            Text("\(item.temperature)°")
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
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

// MARK: - 5. Editorial Month Calendar & Schedule Widget (vTimer Month Matrix)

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
            VStack(alignment: .leading, spacing: 6) {
                KIWIHeaderBadge(title: monthTitle, icon: "calendar", theme: theme, trailingText: weekday)
                Spacer(minLength: 0)
                DotMatrixText(
                    String(format: "%02d", dayNum),
                    dotSize: 4.6,
                    dotSpacing: 1.35,
                    activeColor: .white,
                    enabled: theme.useDotMatrixDigits,
                    glow: theme.style == .liquidGlass
                )
                if let next = events.first {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(theme.accent.primaryColor)
                            .frame(width: 5, height: 5)
                        Text("\(next.timeText) \(next.title)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(1)
                    }
                }
            }

        case .medium:
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    KIWIHeaderBadge(title: monthTitle, icon: "calendar", theme: theme, trailingText: weekday)
                    DotMatrixText(
                        String(format: "%02d", dayNum),
                        dotSize: 4.0,
                        dotSpacing: 1.2,
                        activeColor: .white,
                        enabled: theme.useDotMatrixDigits
                    )
                    Spacer(minLength: 2)
                    ForEach(events.prefix(2)) { ev in
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(theme.accent.primaryColor)
                                .frame(width: 2.5, height: 11)
                            Text(ev.timeText)
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.55))
                            Text(ev.title)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)
                        }
                    }
                }

                monthGridCompact(cells: cells)
                    .frame(width: 148)
            }

        case .large:
            VStack(alignment: .leading, spacing: 12) {
                KIWIHeaderBadge(title: monthTitle, icon: "calendar", theme: theme, trailingText: weekday)
                monthGridCompact(cells: cells)
                Divider().overlay(Color.white.opacity(0.09))
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(events.prefix(3)) { ev in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(theme.accent.primaryColor)
                                .frame(width: 5.5, height: 5.5)
                            Text(ev.timeText)
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.55))
                                .frame(width: 48, alignment: .leading)
                            Text(ev.title)
                                .font(.system(size: 12, weight: .medium))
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
        let cols = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

        return LazyVGrid(columns: cols, spacing: 3) {
            ForEach(0..<7, id: \.self) { idx in
                Text(headers[idx])
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(idx >= 5 ? theme.accent.primaryColor.opacity(0.85) : .white.opacity(0.38))
            }
            ForEach(cells) { cell in
                if let d = cell.dayNumber {
                    Text("\(d)")
                        .font(.system(size: 9.5, weight: cell.isToday ? .bold : .medium, design: .rounded))
                        .monospacedDigit()
                        .frame(width: 19, height: 17)
                        .background(
                            Circle()
                                .fill(cell.isToday ? theme.accent.primaryColor : Color.clear)
                        )
                        .foregroundStyle(
                            cell.isToday
                                ? Color.white
                                : (cell.isPastInMonth ? .white.opacity(0.32) : .white.opacity(0.88))
                        )
                } else {
                    Color.clear.frame(width: 19, height: 17)
                }
            }
        }
    }
}

// MARK: - 6. Optical Glass Large Folder (Multi-App Launcher)

public struct LargeFolderContentView: View {
    public var folder: LauncherFolder
    public var theme: KIWIThemeConfiguration
    public var size: KIWICardSize

    public init(folder: LauncherFolder, theme: KIWIThemeConfiguration, size: KIWICardSize) {
        self.folder = folder
        self.theme = theme
        self.size = size
    }

    private var effectiveCols: Int {
        switch size {
        case .small: return 2
        case .medium: return 4
        case .large: return folder.gridLayout.columns
        }
    }

    private var effectiveMaxItems: Int {
        switch size {
        case .small: return 4
        case .medium: return 8
        case .large: return folder.gridLayout.maxItems
        }
    }

    public var body: some View {
        let items = Array(folder.apps.prefix(effectiveMaxItems))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: effectiveCols)

        VStack(alignment: .leading, spacing: size == .small ? 8 : 11) {
            KIWIHeaderBadge(
                title: folder.title,
                icon: folder.iconName,
                theme: theme,
                trailingText: "\(items.count)"
            )

            LazyVGrid(columns: columns, spacing: size == .large ? 13 : 9) {
                ForEach(items) { app in
                    Link(destination: app.launchURL) {
                        VStack(spacing: 5) {
                            appGlassSquircle(app: app)
                            if folder.showAppLabels && size != .small {
                                Text(app.name)
                                    .font(.system(size: 10, weight: .medium))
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

    private func appGlassSquircle(app: LauncherAppItem) -> some View {
        let boxSize: CGFloat = (size == .small) ? 44 : (size == .medium ? 43 : 54)
        let radius: CGFloat = theme.style == .materialYou ? boxSize * 0.46 : boxSize * 0.27

        return ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    theme.style == .materialYou
                        ? theme.accent.md3SecondaryContainer
                        : Color.white.opacity(theme.style == .liquidGlass ? 0.08 : 0.11)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.42), .white.opacity(0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.85
                        )
                )

            Image(systemName: app.symbolName)
                .font(.system(size: boxSize * 0.40, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
        }
        .frame(width: boxSize, height: boxSize)
    }
}

// MARK: - 7. Editorial KIWI Bento All-in-One Dashboard (Large)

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
        let metrics = CalendarService.computeTimeProgress(for: now)

        VStack(alignment: .leading, spacing: 12) {
            // Row 1: Dot-Matrix Clock + Weather
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(CalendarService.monthHeaderTitle(for: now) + " · " + CalendarService.weekdayShortTitle(for: now))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.52))
                    DotMatrixText(
                        clockString,
                        dotSize: 4.3,
                        dotSpacing: 1.3,
                        activeColor: .white,
                        accentPunctuationColor: theme.accent.primaryColor,
                        enabled: theme.useDotMatrixDigits,
                        glow: true
                    )
                }
                Spacer()
                HStack(spacing: 10) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(snapshot.weather.temperature)°")
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("\(snapshot.weather.cityName) · \(snapshot.weather.condition.labelCN)")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    DotMatrixWeatherGlyph(condition: snapshot.weather.condition, accentColor: theme.accent.primaryColor, size: 36)
                }
            }

            Divider().overlay(Color.white.opacity(0.08))

            // Row 2: Codex & Antigravity Capsule Bars + CPU/RAM Chronograph Rings
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(quotas.prefix(2)) { item in
                        VStack(spacing: 4) {
                            HStack {
                                Text(item.platform.displayName)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.88))
                                Spacer()
                                Text("\(item.remainingPercentInt)%")
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                            }
                            KIWIProgressBar(progress: item.remainingFraction, theme: theme, height: 9, segments: 14)
                        }
                    }
                }

                HStack(spacing: 8) {
                    KIWIRingGauge(
                        progress: snapshot.telemetry.cpuUsage,
                        theme: theme,
                        size: 56,
                        lineWidth: 4.8,
                        centerText: "\(Int((snapshot.telemetry.cpuUsage * 100).rounded()))%",
                        subtitleText: "CPU"
                    )
                    KIWIRingGauge(
                        progress: snapshot.telemetry.memoryUsage,
                        theme: theme,
                        size: 56,
                        lineWidth: 4.8,
                        centerText: "\(Int((snapshot.telemetry.memoryUsage * 100).rounded()))%",
                        subtitleText: "RAM"
                    )
                }
            }

            // Row 3: Year Time Progress Strip
            VStack(spacing: 4) {
                HStack {
                    Text("年度时间进度 · \(metrics.dayOfYear)/\(metrics.totalDaysInYear) 天")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.52))
                    Spacer()
                    if let cd = snapshot.countdowns.first {
                        Text("\(cd.title) · \(cd.daysRemaining(from: now))天")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.accent.primaryColor)
                    }
                }
                KIWIProgressBar(progress: metrics.yearFraction, theme: theme, height: 9, segments: 28)
            }

            // Row 4: Clean 4-App Optical Dock
            HStack(spacing: 9) {
                ForEach(folderApps.prefix(4)) { app in
                    Link(destination: app.launchURL) {
                        HStack(spacing: 5) {
                            Image(systemName: app.symbolName)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.9))
                            Text(app.name)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.white.opacity(0.82))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.white.opacity(0.07))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7)
                                )
                        )
                    }
                }
            }
        }
    }
}
