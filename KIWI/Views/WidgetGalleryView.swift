import SwiftUI

// MARK: - iPhone Duo Primary Home View
// Primarily focused on viewing 5H Rolling Quota + 7D Weekly Quota at a glance,
// alongside dual-pane unfolded widgets & independent Large Folder!

struct WidgetGalleryView: View {
    @EnvironmentObject private var store: KIWIStore
    @Binding var wallpaperIndex: Int
    var isUnfoldedDuo: Bool = false

    @State private var selectedWindowScope: QuotaWindowScope = .dual
    @State private var syncedToast: Bool = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                duoTopHeader

                quickStyleAndMatrixBar

                if isUnfoldedDuo {
                    // iPhone Duo 7.6" Unfolded Book Dual-Pane Layout!
                    HStack(alignment: .top, spacing: 18) {
                        VStack(spacing: 16) {
                            primaryQuotaHeroCard
                            countdownAndCalendarPair
                        }
                        .frame(maxWidth: .infinity)

                        VStack(spacing: 16) {
                            independentLargeFolderCard
                            telemetryAndWeatherPair
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    // iPhone Duo 5.4" Folded Outer Screen Layout (5H & Weekly Quota Hero on top!)
                    primaryQuotaHeroCard
                    independentLargeFolderCard
                    telemetryAndWeatherPair
                    countdownAndCalendarPair
                }

                Spacer(minLength: isUnfoldedDuo ? 32 : 96)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }

    // MARK: - Header with iPhone Duo Posture Switcher

    private var duoTopHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    DotMatrixText(
                        "KIWI",
                        dotSize: 3.4,
                        dotSpacing: 1.15,
                        activeColor: .white,
                        glowColor: store.theme.accent.primaryColor,
                        glowIntensity: store.theme.dotGlowIntensity,
                        inactiveOpacity: 0.0
                    )
                    Text("iPhone Duo · iOS 27")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.09)))
                        .foregroundStyle(store.theme.accent.primaryColor)
                }
                Text("5H 实时窗口 & 7D 周额度双维监控 · 极透液态玻璃")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.58))
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        store.theme.duoPosture = isUnfoldedDuo ? .foldedOuter : .unfoldedInner
                        store.saveAndReloadWidgets()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isUnfoldedDuo ? "rectangle.split.2x1.fill" : "iphone")
                            .font(.system(size: 11.5))
                        Text(isUnfoldedDuo ? "7.6″ 内屏" : "5.4″ 外屏")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Color.white.opacity(0.09)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button {
                    store.saveAndReloadWidgets()
                    withAnimation { syncedToast = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        withAnimation { syncedToast = false }
                    }
                } label: {
                    Text(syncedToast ? "已同步" : "同步组件")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Color.white))
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Style, 2D Matrix Shape & Wallpaper Controls

    private var quickStyleAndMatrixBar: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(KIWIVisualStyle.allCases) { style in
                        let active = (store.theme.style == style)
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                store.theme.style = style
                                store.saveAndReloadWidgets()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: style.iconName)
                                    .font(.system(size: 11.5))
                                Text(style.shortName)
                                    .font(.system(size: 12, weight: active ? .semibold : .medium))
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7.5)
                            .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.07)))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(active ? 0 : 0.18), lineWidth: 0.8))
                            .foregroundStyle(active ? .black : .white.opacity(0.88))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.35)) {
                            wallpaperIndex = (wallpaperIndex + 1) % SimulatedHomeWallpaper.presetNames.count
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Circle().fill(store.theme.accent.primaryColor).frame(width: 6, height: 6)
                            Text("壁纸: \(SimulatedHomeWallpaper.presetNames[wallpaperIndex % 4])")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7.5)
                        .background(Capsule().fill(Color.white.opacity(0.07)))
                        .foregroundStyle(.white.opacity(0.82))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 8) {
                ForEach(KIWITimeBlockShape.allCases) { shape in
                    let active = (store.theme.blockShape == shape)
                    Button {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            store.theme.blockShape = shape
                            store.saveAndReloadWidgets()
                        }
                    } label: {
                        Text(shape.displayName)
                            .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6.5)
                            .background(Capsule().fill(active ? Color.white.opacity(0.18) : Color.white.opacity(0.05)))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(active ? 0.38 : 0.10), lineWidth: 0.8))
                            .foregroundStyle(active ? .white : .white.opacity(0.60))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Primary Hero Card: 5H Rolling Quota + 7D Weekly Quota!

    private var primaryQuotaHeroCard: some View {
        let activeAccounts = store.quotaAccounts.filter(\.isEnabled)
        let list = activeAccounts.isEmpty ? KIWIStore.defaultSnapshot().quotaAccounts : activeAccounts
        let avg5H = Int((list.map(\.remainingFraction).reduce(0, +) / Double(max(1, list.count)) * 100).rounded())
        let avgWeek = Int((list.map(\.weeklyRemainingFraction).reduce(0, +) / Double(max(1, list.count)) * 100).rounded())

        return KIWISurfaceCard(theme: store.theme, cornerRadius: 30, padding: 20) {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    KIWIHeaderBadge(title: "AI 额度主控台 · 5H & 周额度", icon: "sparkles", theme: store.theme)
                    Picker("窗口", selection: $selectedWindowScope) {
                        ForEach(QuotaWindowScope.allCases) { sc in
                            Text(sc == .dual ? "双窗口" : (sc == .fiveHour ? "5H" : "周额度")).tag(sc)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 168)
                }

                // Luminous Glowing Dot-Matrix Dual Readout
                HStack(spacing: 22) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("5H 实时余量")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(store.theme.accent.primaryColor)
                        DotMatrixText(
                            "\(avg5H)%",
                            dotSize: 4.4,
                            dotSpacing: 1.4,
                            activeColor: .white,
                            accentPunctuationColor: store.theme.accent.primaryColor,
                            glowColor: store.theme.accent.primaryColor,
                            glowIntensity: store.theme.dotGlowIntensity,
                            enabled: store.theme.useDotMatrixDigits
                        )
                    }

                    Divider().frame(height: 46).overlay(Color.white.opacity(0.12))

                    VStack(alignment: .leading, spacing: 7) {
                        Text("7D 周额度余量")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.68))
                        DotMatrixText(
                            "\(avgWeek)%",
                            dotSize: 4.4,
                            dotSpacing: 1.4,
                            activeColor: .white,
                            accentPunctuationColor: store.theme.accent.secondaryColor,
                            glowColor: store.theme.accent.secondaryColor,
                            glowIntensity: store.theme.dotGlowIntensity,
                            enabled: store.theme.useDotMatrixDigits
                        )
                    }
                    Spacer()
                }

                Divider().overlay(Color.white.opacity(0.08))

                // Per-Platform 5H + Weekly 2D Matrix Tracks
                VStack(spacing: 16) {
                    ForEach(list.prefix(3)) { acc in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Image(systemName: acc.platform.symbolName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(acc.platform.brandColor)
                                Text(acc.platform.displayName)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(acc.planLabel)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.45))
                                Spacer()
                                Text("5H \(acc.remainingPercentInt)%")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(store.theme.accent.primaryColor)
                                Text("· 周 \(acc.weeklyRemainingPercentInt)%")
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.72))
                            }

                            if selectedWindowScope != .weekly {
                                VStack(spacing: 4) {
                                    HStack {
                                        Text("5H 窗口")
                                        Spacer()
                                        Text("\(acc.formattedResetCountdown()) 后重置")
                                    }
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.45))

                                    KIWIProgressBar(
                                        progress: acc.remainingFraction,
                                        theme: store.theme,
                                        tint: store.theme.accent.primaryColor,
                                        height: 11,
                                        segments: 22,
                                        matrixRows: 3
                                    )
                                }
                            }

                            if selectedWindowScope != .fiveHour {
                                VStack(spacing: 4) {
                                    HStack {
                                        Text("7D 周额度")
                                        Spacer()
                                        Text("\(acc.formattedWeeklyResetCountdown()) 后重置")
                                    }
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.42))

                                    KIWIProgressBar(
                                        progress: acc.weeklyRemainingFraction,
                                        theme: store.theme,
                                        tint: store.theme.accent.secondaryColor,
                                        height: 10,
                                        segments: 22,
                                        matrixRows: 2
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Independent Large Folder Card (Uses its OWN per-folder theme!)

    private var independentLargeFolderCard: some View {
        let folder = store.folders.first ?? KIWIStore.defaultSnapshot().folders[0]
        let folderTheme = folder.resolvedTheme(fallback: store.theme)

        return KIWISurfaceCard(theme: folderTheme, cornerRadius: 30, padding: 18) {
            LargeFolderContentView(folder: folder, theme: store.theme, size: .large)
        }
    }

    // MARK: - Secondary Duo Pairs

    private var telemetryAndWeatherPair: some View {
        HStack(spacing: 14) {
            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                SystemTelemetryContentView(telemetry: store.telemetry, theme: store.theme, size: .small)
                    .frame(height: 148)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                WeatherMatrixContentView(weather: store.weather, theme: store.theme, size: .small)
                    .frame(height: 148)
            }
        }
    }

    private var countdownAndCalendarPair: some View {
        let cd = store.countdowns.first ?? KIWIStore.defaultSnapshot().countdowns[0]
        return VStack(spacing: 14) {
            KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 18) {
                CountdownMatrixContentView(event: cd, theme: store.theme, size: .medium)
                    .frame(height: 138)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 18) {
                CalendarMatrixContentView(events: store.calendarEvents, theme: store.theme, size: .medium)
                    .frame(height: 142)
            }
        }
    }
}
