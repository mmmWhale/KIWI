import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if canImport(AVFoundation)
import AVFoundation
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - iPhone Duo Full-Screen Immersive Desk HUD Cockpit (90° Flex · ∧ Tent Mode · 📖 Book Mode)

struct DuoDeskHUDView: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var isSyncingAll: Bool = false
    @State private var toastMessage: String? = nil
    @State private var toastTask: Task<Void, Never>? = nil

    /// Resolves effective theme honoring optional Braun/Nixie warm amber night-vision mode
    private var hudTheme: KIWIThemeConfiguration {
        var copy = store.theme
        if store.deskHUD.nightAmberMode {
            copy.dotColor = .warmAmber
            copy.accent = .warmAmber
        }
        return copy
    }

    private var enabledQuotas: [AIQuotaAccount] {
        let enabled = store.quotaAccounts.filter(\.isEnabled)
        return enabled.isEmpty ? Array(store.quotaAccounts.prefix(3)) : enabled
    }

    var body: some View {
        let theme = hudTheme
        let accent = theme.resolvedAccentColor
        let isAudioPlaying = store.nowPlaying.effectiveIsPlaying
        let tickCadence: TimeInterval = isAudioPlaying ? 0.12 : 1.0

        GeometryReader { geo in
            TimelineView(.periodic(from: .now, by: tickCadence)) { context in
                let now = context.date
                let shiftOffset = computePixelShift(at: now, enabled: store.deskHUD.oledPixelShift)
                let liveReelRadians = isAudioPlaying
                    ? (now.timeIntervalSinceReferenceDate * 1.75).truncatingRemainder(dividingBy: .pi * 2.0)
                    : Double(store.nowPlaying.reelPhaseStep) * (.pi / 4.0)

                ZStack {
                    // Pure OLED Obsidian + Subtle Technical Dot Grid Backdrop
                    Color(red: 0.014, green: 0.017, blue: 0.024)
                        .ignoresSafeArea()

                    DotMatrixWallpaperBackdrop(
                        opacity: store.deskHUD.nightAmberMode ? 0.08 : 0.11,
                        step: 11,
                        dotSize: 1.35
                    )
                    .ignoresSafeArea()

                    RadialGradient(
                        colors: [accent.opacity(store.deskHUD.nightAmberMode ? 0.14 : 0.18), .clear],
                        center: .top,
                        startRadius: 12,
                        endRadius: max(geo.size.width, geo.size.height) * 0.68
                    )
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                    VStack(spacing: 0) {
                        topCockpitControlBar(theme: theme, accent: accent)
                            .padding(.horizontal, 18)
                            .padding(.top, 8)
                            .padding(.bottom, 8)

                        switch store.deskHUD.posture {
                        case .tabletopFlex:
                            flexCockpitBody(
                                size: CGSize(width: geo.size.width, height: max(240, geo.size.height - 52)),
                                now: now,
                                theme: theme,
                                accent: accent,
                                reelRadians: liveReelRadians
                            )

                        case .tentMode:
                            tentModeBody(
                                size: CGSize(width: geo.size.width, height: max(240, geo.size.height - 52)),
                                now: now,
                                theme: theme,
                                accent: accent,
                                reelRadians: liveReelRadians
                            )

                        case .bookMode:
                            bookModeBody(
                                size: CGSize(width: geo.size.width, height: max(240, geo.size.height - 52)),
                                now: now,
                                theme: theme,
                                accent: accent,
                                reelRadians: liveReelRadians
                            )
                        }
                    }
                    .offset(shiftOffset)
                    .rotationEffect(
                        .degrees(store.deskHUD.posture == .tentMode && store.deskHUD.isTentInverted ? 180 : 0)
                    )

                    if let toastMessage {
                        VStack {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(accent)
                                Text(toastMessage)
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                Capsule()
                                    .fill(Color.black.opacity(0.82))
                                    .overlay(Capsule().strokeBorder(accent.opacity(0.45), lineWidth: 0.9))
                            )
                            .padding(.top, 52)
                            Spacer()
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                        .allowsHitTesting(false)
                    }
                }
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .onAppear {
            #if canImport(UIKit)
            UIApplication.shared.isIdleTimerDisabled = true
            #endif
            var snap = store.nowPlaying
            snap = NowPlayingAndSoundService.shared.sampleSystemMusic(existing: snap)
            store.nowPlaying = snap
        }
        .onDisappear {
            #if canImport(UIKit)
            UIApplication.shared.isIdleTimerDisabled = false
            #endif
            store.saveHostPreferencesAsync()
        }
    }

    private func computePixelShift(at now: Date, enabled: Bool) -> CGSize {
        guard enabled else { return .zero }
        let minutePhase = (now.timeIntervalSinceReferenceDate / 60.0) * (.pi / 3.0)
        return CGSize(
            width: CGFloat(sin(minutePhase)) * 2.0,
            height: CGFloat(cos(minutePhase * 0.8)) * 1.6
        )
    }

    // MARK: - Top Posture & Cockpit Bar (90° Flex | ∧ Tent | 📖 Book + Exit)

    private func topCockpitControlBar(theme: KIWIThemeConfiguration, accent: Color) -> some View {
        HStack(spacing: 8) {
            // Left Status Sign Pill
            Button {
                cycleStatusSign()
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(accent)
                        .frame(width: 6.5, height: 6.5)
                        .shadow(color: accent.opacity(0.8), radius: 4)
                    Text(store.deskHUD.statusSignText)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.resolvedWidgetPrimaryText)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.08)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.15), lineWidth: 0.75))
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            // Center 3-Posture Hardware Mode Switcher
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(DuoDeskHUDPosture.allCases) { mode in
                        let active = (store.deskHUD.posture == mode)
                        Button {
                            triggerHaptic(.light)
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                                store.deskHUD.posture = mode
                            }
                            store.saveHostPreferencesAsync()
                        } label: {
                            HStack(spacing: 4.5) {
                                Image(systemName: mode.symbolName)
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(mode.displayName)
                                    .font(.system(size: 11.5, weight: active ? .bold : .medium, design: .rounded))
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(active ? accent : Color.white.opacity(0.08)))
                            .foregroundStyle(active ? Color.black.opacity(0.92) : .white.opacity(0.84))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 4)

            // Tent 180° Flip Button (Shown prominently in Tent Mode!)
            if store.deskHUD.posture == .tentMode {
                Button {
                    triggerHaptic(.medium)
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                        store.deskHUD.isTentInverted.toggle()
                    }
                    showHUDToast(store.deskHUD.isTentInverted ? "帐篷屏幕已翻转 180°" : "已恢复正向视角")
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 10.5, weight: .bold))
                        Text("180°")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(store.deskHUD.isTentInverted ? Color.black : accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(store.deskHUD.isTentInverted ? accent : accent.opacity(0.16)))
                }
                .buttonStyle(.plain)
            }

            // Close Cockpit Button
            Button {
                triggerHaptic(.light)
                store.isPresentingDeskHUD = false
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.86))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.white.opacity(0.11)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("退出全屏副屏舱")
        }
    }

    // MARK: - MODE 1: 90° Tabletop Flex Mode (Upper HUD + Hinge Rail + Lower Stream Deck)

    private func flexCockpitBody(
        size: CGSize,
        now: Date,
        theme: KIWIThemeConfiguration,
        accent: Color,
        reelRadians: Double
    ) -> some View {
        let upperH = max(130, size.height * 0.45)
        let lowerH = max(140, size.height - upperH - 34)

        return VStack(spacing: 0) {
            // 1A. Upper Vertical Viewing HUD
            upperFlexHUDStage(
                now: now,
                theme: theme,
                accent: accent,
                reelRadians: reelRadians,
                isWide: size.width >= 520
            )
            .padding(.horizontal, 18)
            .frame(height: upperH)

            // 1B. Physical 90° Hinge Seam + Scene Selector Strip
            HStack(spacing: 8) {
                Rectangle()
                    .fill(accent.opacity(0.28))
                    .frame(width: 18, height: 1)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(DuoDeskHUDScene.allCases) { scene in
                            let selected = (store.deskHUD.activeScene == scene)
                            Button {
                                triggerHaptic(.light)
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    store.deskHUD.activeScene = scene
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: scene.symbolName)
                                        .font(.system(size: 9.5, weight: .semibold))
                                    Text(scene.displayName)
                                        .font(.system(size: 10.5, weight: selected ? .bold : .medium, design: .rounded))
                                }
                                .padding(.horizontal, 9.5)
                                .padding(.vertical, 4.5)
                                .background(Capsule().fill(selected ? Color.white : Color.white.opacity(0.07)))
                                .foregroundStyle(selected ? Color.black : .white.opacity(0.75))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Rectangle()
                    .fill(accent.opacity(0.28))
                    .frame(maxWidth: .infinity)
                    .frame(height: 1)
            }
            .padding(.horizontal, 18)
            .frame(height: 34)

            // 1C. Lower Flat Touch Deck (Braun Transport Strip + 2x4 Mechanical Macro Keys)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    compactBraunTransportBar(theme: theme, accent: accent, reelRadians: reelRadians)
                    tactileMacroKeyGrid(theme: theme, accent: accent, columnsCount: size.width >= 520 ? 4 : 2)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
            }
            .frame(height: lowerH)
        }
    }

    @ViewBuilder
    private func upperFlexHUDStage(
        now: Date,
        theme: KIWIThemeConfiguration,
        accent: Color,
        reelRadians: Double,
        isWide: Bool
    ) -> some View {
        switch store.deskHUD.activeScene {
        case .clockAndQuota:
            KIWISurfaceCard(theme: theme, cornerRadius: 28, padding: 18) {
                if isWide {
                    HStack(alignment: .center, spacing: 20) {
                        heroClockReadoutBlock(now: now, theme: theme, largeScale: false)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Rectangle()
                            .fill(Color.white.opacity(0.10))
                            .frame(width: 1)
                        MultiPlatformQuotaCardView(
                            accounts: enabledQuotas,
                            theme: theme,
                            size: .medium,
                            now: now
                        )
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        heroClockReadoutBlock(now: now, theme: theme, largeScale: false)
                        if let primaryAcc = enabledQuotas.first {
                            SinglePlatformQuotaView(
                                account: primaryAcc,
                                theme: theme,
                                size: .medium,
                                rowSpacing: 8,
                                now: now
                            )
                        }
                    }
                }
            }

        case .cassetteAndFocus:
            KIWISurfaceCard(theme: theme, cornerRadius: 28, padding: 18) {
                if isWide {
                    HStack(alignment: .center, spacing: 18) {
                        NowPlayingMatrixContentView(
                            nowPlaying: store.nowPlaying,
                            theme: theme,
                            size: .medium,
                            liveReelRadiansOverride: reelRadians
                        )
                        .frame(maxWidth: .infinity)
                        Rectangle()
                            .fill(Color.white.opacity(0.10))
                            .frame(width: 1)
                        WorkTimerContentView(
                            workTimer: store.workTimer,
                            theme: theme,
                            size: .medium,
                            now: now
                        )
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    NowPlayingMatrixContentView(
                        nowPlaying: store.nowPlaying,
                        theme: theme,
                        size: .medium,
                        liveReelRadiansOverride: reelRadians
                    )
                }
            }

        case .aiPricingTicker:
            KIWISurfaceCard(theme: theme, cornerRadius: 28, padding: 18) {
                AIPricingMatrixContentView(
                    pricing: store.aiPricing,
                    theme: theme,
                    size: isWide ? .large : .medium
                )
            }

        case .telemetryAndSchedule:
            KIWISurfaceCard(theme: theme, cornerRadius: 28, padding: 18) {
                if isWide {
                    HStack(alignment: .center, spacing: 18) {
                        SystemTelemetryContentView(
                            telemetry: store.telemetry,
                            theme: theme,
                            size: .medium
                        )
                        .frame(maxWidth: .infinity)
                        Rectangle()
                            .fill(Color.white.opacity(0.10))
                            .frame(width: 1)
                        TodoListMatrixContentView(
                            events: store.calendarEvents,
                            theme: theme,
                            size: .medium,
                            pageIndex: store.todoWidgetPage
                        )
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    SystemTelemetryContentView(
                        telemetry: store.telemetry,
                        theme: theme,
                        size: .medium
                    )
                }
            }
        }
    }

    // MARK: - MODE 2: ∧ Tent Mode (Far-Field Giant Readout + 3-Module Horizon Dock)

    private func tentModeBody(
        size: CGSize,
        now: Date,
        theme: KIWIThemeConfiguration,
        accent: Color,
        reelRadians: Double
    ) -> some View {
        let isWide = size.width >= 540
        return VStack(spacing: 14) {
            Spacer(minLength: 0)

            // Far-Field Hero Luminous Clock + Work Timer Ribbon
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Text(CalendarService.fullDateHeaderTitle(for: now, compact: false))
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.resolvedWidgetSecondaryText)
                    Text("·")
                        .foregroundStyle(accent)
                    Text(CalendarService.weekdayCNTitle(for: now))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(accent)
                }

                DotMatrixText(
                    Self.hmsFormatter.string(from: now),
                    dotSize: isWide ? 6.2 : 4.5,
                    dotSpacing: isWide ? 2.1 : 1.5,
                    activeColor: theme.resolvedDotColor,
                    accentPunctuationColor: theme.resolvedPunctuationColor,
                    glowColor: theme.resolvedDotGlowColor,
                    glowIntensity: theme.resolvedGlowMultiplier,
                    inactiveOpacity: 0.08,
                    enabled: theme.useDotMatrixDigits
                )
                .lineLimit(1)
                .minimumScaleFactor(0.6)

                if store.workTimer.isActivelyCounting(at: now) {
                    HStack(spacing: 8) {
                        Image(systemName: "timer")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(accent)
                        Text("专注剩余 \(store.workTimer.formattedHMS(at: now)) · 下班 \(store.workTimer.endClockText ?? "--:--")")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.88))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(accent.opacity(0.15)))
                }
            }
            .padding(.horizontal, 18)

            Spacer(minLength: 0)

            // Bottom Far-Field Horizon Strip (Quota | Braun Cassette | AI Market)
            if isWide {
                HStack(alignment: .top, spacing: 12) {
                    KIWISurfaceCard(theme: theme, cornerRadius: 24, padding: 15) {
                        MultiPlatformQuotaCardView(
                            accounts: enabledQuotas,
                            theme: theme,
                            size: .medium,
                            now: now
                        )
                    }
                    .frame(maxWidth: .infinity)

                    KIWISurfaceCard(theme: theme, cornerRadius: 24, padding: 15) {
                        NowPlayingMatrixContentView(
                            nowPlaying: store.nowPlaying,
                            theme: theme,
                            size: .medium,
                            liveReelRadiansOverride: reelRadians
                        )
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        KIWISurfaceCard(theme: theme, cornerRadius: 24, padding: 15) {
                            MultiPlatformQuotaCardView(
                                accounts: enabledQuotas,
                                theme: theme,
                                size: .medium,
                                now: now
                            )
                        }
                        .frame(width: min(330, size.width - 36))

                        KIWISurfaceCard(theme: theme, cornerRadius: 24, padding: 15) {
                            NowPlayingMatrixContentView(
                                nowPlaying: store.nowPlaying,
                                theme: theme,
                                size: .medium,
                                liveReelRadiansOverride: reelRadians
                            )
                        }
                        .frame(width: min(330, size.width - 36))

                        KIWISurfaceCard(theme: theme, cornerRadius: 24, padding: 15) {
                            AIPricingMatrixContentView(
                                pricing: store.aiPricing,
                                theme: theme,
                                size: .medium
                            )
                        }
                        .frame(width: min(330, size.width - 36))
                    }
                    .padding(.horizontal, 18)
                }
                .padding(.bottom, 12)
            }
        }
    }

    // MARK: - MODE 3: 📖 Book Mode (Dual-Page Open Hardcover Layout: Left Time/Audio | Spine | Right AI/Market)

    private func bookModeBody(
        size: CGSize,
        now: Date,
        theme: KIWIThemeConfiguration,
        accent: Color,
        reelRadians: Double
    ) -> some View {
        let isDualLeafWide = size.width >= 560

        return Group {
            if isDualLeafWide {
                let leafW = max(240, (size.width - 36 - 22) * 0.5)
                HStack(alignment: .top, spacing: 0) {
                    // Left Book Leaf: Time + Braun Cassette Soundscape + Work Countdown
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 12) {
                            KIWISurfaceCard(theme: theme, cornerRadius: 26, padding: 16) {
                                heroClockReadoutBlock(now: now, theme: theme, largeScale: false)
                            }

                            KIWISurfaceCard(theme: theme, cornerRadius: 26, padding: 16) {
                                NowPlayingMatrixContentView(
                                    nowPlaying: store.nowPlaying,
                                    theme: theme,
                                    size: .medium,
                                    liveReelRadiansOverride: reelRadians
                                )
                            }

                            KIWISurfaceCard(theme: theme, cornerRadius: 26, padding: 16) {
                                WorkTimerContentView(
                                    workTimer: store.workTimer,
                                    theme: theme,
                                    size: .medium,
                                    now: now
                                )
                            }
                        }
                        .padding(.bottom, 14)
                    }
                    .frame(width: leafW)

                    // Center Optical Book Spine Crease + Hardware Telemetry Indicators
                    VStack(spacing: 8) {
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [.clear, accent.opacity(0.42), .white.opacity(0.18), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 1.5)
                        Text("B\nO\nO\nK")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.38))
                            .multilineTextAlignment(.center)
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [.clear, .white.opacity(0.18), accent.opacity(0.42), .clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 1.5)
                    }
                    .frame(width: 22)
                    .padding(.vertical, 12)

                    // Right Book Leaf: AI Multi-Platform Quotas + AI Subscription/Token Market + Quick Keys
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 12) {
                            KIWISurfaceCard(theme: theme, cornerRadius: 26, padding: 16) {
                                MultiPlatformQuotaCardView(
                                    accounts: enabledQuotas,
                                    theme: theme,
                                    size: .large,
                                    now: now
                                )
                            }

                            KIWISurfaceCard(theme: theme, cornerRadius: 26, padding: 16) {
                                AIPricingMatrixContentView(
                                    pricing: store.aiPricing,
                                    theme: theme,
                                    size: .medium
                                )
                            }

                            tactileMacroKeyGrid(theme: theme, accent: accent, columnsCount: 2)
                        }
                        .padding(.bottom, 14)
                    }
                    .frame(width: leafW)
                }
                .padding(.horizontal, 18)
            } else {
                // Compact Portrait Book Scroll (Left Page Cards -> Spine Divider -> Right Page Cards)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 12) {
                        KIWISurfaceCard(theme: theme, cornerRadius: 26, padding: 16) {
                            heroClockReadoutBlock(now: now, theme: theme, largeScale: false)
                        }
                        KIWISurfaceCard(theme: theme, cornerRadius: 26, padding: 16) {
                            NowPlayingMatrixContentView(
                                nowPlaying: store.nowPlaying,
                                theme: theme,
                                size: .medium,
                                liveReelRadiansOverride: reelRadians
                            )
                        }
                        HStack(spacing: 8) {
                            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
                            Text("📖 BOOK RIGHT PAGE · AI & MARKET")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.45))
                            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
                        }
                        KIWISurfaceCard(theme: theme, cornerRadius: 26, padding: 16) {
                            MultiPlatformQuotaCardView(
                                accounts: enabledQuotas,
                                theme: theme,
                                size: .large,
                                now: now
                            )
                        }
                        KIWISurfaceCard(theme: theme, cornerRadius: 26, padding: 16) {
                            AIPricingMatrixContentView(
                                pricing: store.aiPricing,
                                theme: theme,
                                size: .medium
                            )
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 16)
                }
            }
        }
    }

    // MARK: - Shared Cockpit Building Blocks

    private static let hmsFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "HH:mm:ss"
        return df
    }()

    private func heroClockReadoutBlock(now: Date, theme: KIWIThemeConfiguration, largeScale: Bool) -> some View {
        let batPct = Int((store.telemetry.batteryLevel * 100).rounded())
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Text("\(CalendarService.fullDateHeaderTitle(for: now, compact: true)) · \(CalendarService.weekdayCNTitle(for: now))")
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(theme.resolvedWidgetSecondaryText)
                Spacer()
                Label("\(batPct)%", systemImage: store.telemetry.isCharging ? "bolt.fill" : "battery.100")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(theme.resolvedAccentColor)
            }

            DotMatrixText(
                Self.hmsFormatter.string(from: now),
                dotSize: largeScale ? 5.4 : 4.2,
                dotSpacing: largeScale ? 1.8 : 1.4,
                activeColor: theme.resolvedDotColor,
                accentPunctuationColor: theme.resolvedPunctuationColor,
                glowColor: theme.resolvedDotGlowColor,
                glowIntensity: theme.resolvedGlowMultiplier,
                inactiveOpacity: 0.08,
                enabled: theme.useDotMatrixDigits
            )
            .lineLimit(1)
            .minimumScaleFactor(0.65)
        }
    }

    private func compactBraunTransportBar(
        theme: KIWIThemeConfiguration,
        accent: Color,
        reelRadians: Double
    ) -> some View {
        let isPlaying = store.nowPlaying.effectiveIsPlaying
        return HStack(spacing: 12) {
            DotMatrixCassetteDeckView(
                progress: store.nowPlaying.progressFraction,
                reelPhaseRadians: reelRadians,
                isPlaying: isPlaying,
                primaryColor: theme.resolvedDotColor,
                accentColor: accent,
                glowIntensity: theme.resolvedGlowMultiplier
            )
            .frame(width: 112, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text(store.nowPlaying.displayTitle)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(theme.resolvedWidgetPrimaryText)
                    .lineLimit(1)
                Text(store.nowPlaying.displaySubtitle)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.resolvedWidgetSecondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Button {
                    triggerHaptic(.rigid)
                    toggleCockpitAudio()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.92))
                        .frame(width: 34, height: 32)
                        .background(Capsule().fill(accent))
                }
                .buttonStyle(.plain)

                Button {
                    triggerHaptic(.light)
                    cycleCockpitSoundscape()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(accent)
                        .frame(width: 32, height: 32)
                        .background(Capsule().fill(accent.opacity(0.18)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.white.opacity(0.055))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.85)
                )
        )
    }

    private struct MacroKeyItem: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let icon: String
        let isHighlighted: Bool
        let isSpinning: Bool
        let action: () -> Void
    }

    private func tactileMacroKeyGrid(theme: KIWIThemeConfiguration, accent: Color, columnsCount: Int) -> some View {
        let folderApps = store.folders.first?.apps ?? []
        let quickApp1 = folderApps.first
        let quickApp2 = folderApps.dropFirst().first
        let isTimerCounting = store.workTimer.isActivelyCounting()

        let keys: [MacroKeyItem] = [
            MacroKeyItem(
                id: "sync",
                title: "刷新配额与行情",
                subtitle: isSyncingAll ? "SYNCING..." : "AI + FX LIVE",
                icon: "arrow.clockwise",
                isHighlighted: false,
                isSpinning: isSyncingAll
            ) {
                Task { @MainActor in await syncAllFromCockpit() }
            },
            MacroKeyItem(
                id: "timer",
                title: isTimerCounting ? "结束专注计时" : "开始 \(store.workTimer.durationLabelShort) 专注",
                subtitle: isTimerCounting ? (store.workTimer.endClockText.map { "下班 \($0)" } ?? "计时中") : "联动声景",
                icon: isTimerCounting ? "stop.fill" : "timer",
                isHighlighted: isTimerCounting,
                isSpinning: false
            ) {
                toggleWorkTimerFromCockpit()
            },
            MacroKeyItem(
                id: "amber",
                title: store.deskHUD.nightAmberMode ? "琥珀夜视：开" : "琥珀夜视滤镜",
                subtitle: "NIXIE AMBER",
                icon: "sun.max.trianglebadge.exclamationmark.fill",
                isHighlighted: store.deskHUD.nightAmberMode,
                isSpinning: false
            ) {
                store.deskHUD.nightAmberMode.toggle()
                showHUDToast(store.deskHUD.nightAmberMode ? "已开启辉光管琥珀夜视" : "已恢复主题原色")
            },
            MacroKeyItem(
                id: "sign",
                title: "切换状态灯牌",
                subtitle: store.deskHUD.statusSignText,
                icon: "sparkles.rectangle.stack.fill",
                isHighlighted: false,
                isSpinning: false
            ) {
                cycleStatusSign()
            },
            MacroKeyItem(
                id: "pricing",
                title: "AI 订阅行情",
                subtitle: store.aiPricing.preferCNYDisplay ? "切换为 $ USD" : "切换为 ¥ CNY",
                icon: "chart.bar.xaxis",
                isHighlighted: store.deskHUD.activeScene == .aiPricingTicker,
                isSpinning: false
            ) {
                if store.deskHUD.posture == .tabletopFlex && store.deskHUD.activeScene != .aiPricingTicker {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        store.deskHUD.activeScene = .aiPricingTicker
                    }
                } else {
                    store.aiPricing.preferCNYDisplay.toggle()
                    store.saveAndReloadWidgets()
                }
            },
            MacroKeyItem(
                id: "sound",
                title: "切专注声景磁带",
                subtitle: store.nowPlaying.selectedSoundscape.displayName,
                icon: store.nowPlaying.selectedSoundscape.symbolName,
                isHighlighted: store.nowPlaying.isSoundscapePlaying,
                isSpinning: false
            ) {
                cycleCockpitSoundscape(forcePlay: true)
            },
            MacroKeyItem(
                id: "app1",
                title: quickApp1?.name ?? "快捷指令",
                subtitle: "QUICK LAUNCH 1",
                icon: quickApp1?.symbolName ?? "bolt.fill",
                isHighlighted: false,
                isSpinning: false
            ) {
                if let app = quickApp1 {
                    openURL(app.launchURL)
                }
            },
            MacroKeyItem(
                id: "app2",
                title: quickApp2?.name ?? "系统时钟",
                subtitle: "QUICK LAUNCH 2",
                icon: quickApp2?.symbolName ?? "clock.fill",
                isHighlighted: false,
                isSpinning: false
            ) {
                if let app = quickApp2 {
                    openURL(app.launchURL)
                } else {
                    KIWILaunchRelayCoordinator.shared.openSystemClock(fallbackToCountdown: false)
                }
            }
        ]

        let cols = Array(repeating: GridItem(.flexible(), spacing: 9), count: max(2, columnsCount))

        return LazyVGrid(columns: cols, spacing: 9) {
            ForEach(keys) { key in
                Button {
                    triggerHaptic(.rigid)
                    key.action()
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: key.icon)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(key.isHighlighted ? Color.black : accent)
                                .symbolEffect(.rotate, options: .repeating, isActive: key.isSpinning)
                            Spacer()
                        }
                        Text(key.title)
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(key.isHighlighted ? Color.black.opacity(0.92) : .white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                        Text(key.subtitle)
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(key.isHighlighted ? Color.black.opacity(0.68) : .white.opacity(0.50))
                            .lineLimit(1)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(key.isHighlighted ? accent : Color.white.opacity(0.065))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(
                                        key.isHighlighted ? Color.white.opacity(0.45) : Color.white.opacity(0.14),
                                        lineWidth: 0.9
                                    )
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Cockpit Actions

    private func triggerHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: style).impactOccurred()
        #endif
    }

    private func showHUDToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
            toastMessage = text
        }
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                toastMessage = nil
            }
        }
    }

    private func cycleStatusSign() {
        let presets = DuoDeskHUDConfig.statusSignPresets
        let cur = presets.firstIndex(of: store.deskHUD.statusSignText) ?? 0
        let next = presets[(cur + 1) % presets.count]
        store.deskHUD.statusSignText = next
        store.saveHostPreferencesAsync()
        showHUDToast("灯牌：\(next)")
    }

    private func toggleCockpitAudio() {
        if store.nowPlaying.sourceMode == .focusSoundscape || !store.nowPlaying.hasSystemTrack {
            store.nowPlaying.sourceMode = .focusSoundscape
            store.nowPlaying.isSoundscapePlaying.toggle()
            store.nowPlaying.reelPhaseStep = (store.nowPlaying.reelPhaseStep + 1) % 8
            #if canImport(AVFoundation)
            KIWIFocusSoundEngine.shared.syncWithSnapshot(store.nowPlaying)
            #endif
            store.saveAndReloadWidgets()
        } else {
            NowPlayingAndSoundService.shared.performSystemTransport(.togglePlayPause)
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 160_000_000)
                store.nowPlaying = NowPlayingAndSoundService.shared.sampleSystemMusic(existing: store.nowPlaying)
                store.saveAndReloadWidgets()
            }
        }
    }

    private func cycleCockpitSoundscape(forcePlay: Bool = false) {
        let all = FocusSoundscapePreset.allCases
        let idx = all.firstIndex(of: store.nowPlaying.selectedSoundscape) ?? 0
        let next = all[(idx + 1) % all.count]
        store.nowPlaying.sourceMode = .focusSoundscape
        store.nowPlaying.selectedSoundscape = next
        if forcePlay {
            store.nowPlaying.isSoundscapePlaying = true
        }
        store.nowPlaying.reelPhaseStep = (store.nowPlaying.reelPhaseStep + 2) % 8
        #if canImport(AVFoundation)
        KIWIFocusSoundEngine.shared.syncWithSnapshot(store.nowPlaying)
        #endif
        store.saveAndReloadWidgets()
        showHUDToast("磁带：\(next.displayName)")
    }

    private func toggleWorkTimerFromCockpit() {
        let now = Date()
        let dur = max(60, store.workTimer.durationSeconds)
        if store.workTimer.isActivelyCounting(at: now) {
            store.workTimer = WorkTimerState(isRunning: false, startDate: nil, targetEndDate: nil, durationSeconds: dur)
            if store.nowPlaying.syncSoundscapeWithWorkTimer {
                store.nowPlaying.isSoundscapePlaying = false
                #if canImport(AVFoundation)
                KIWIFocusSoundEngine.shared.syncWithSnapshot(store.nowPlaying)
                #endif
            }
            showHUDToast("专注计时已重置")
        } else {
            store.workTimer = WorkTimerState(
                isRunning: true,
                startDate: now,
                targetEndDate: now.addingTimeInterval(dur),
                durationSeconds: dur
            )
            if store.nowPlaying.syncSoundscapeWithWorkTimer {
                store.nowPlaying.sourceMode = .focusSoundscape
                store.nowPlaying.isSoundscapePlaying = true
                #if canImport(AVFoundation)
                KIWIFocusSoundEngine.shared.syncWithSnapshot(store.nowPlaying)
                #endif
            }
            showHUDToast("已开启 \(store.workTimer.durationLabelCN) 专注")
        }
        store.saveAndReloadWidgets()
        #if canImport(WidgetKit)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
    }

    @MainActor
    private func syncAllFromCockpit() async {
        guard !isSyncingAll else { return }
        isSyncingAll = true
        defer { isSyncingAll = false }

        let initialAccounts = store.quotaAccounts
        let bridge = store.quotaBridgeURL
        let initialPricing = store.aiPricing

        async let quotasTask = QuotaMonitorService.refreshAccounts(existing: initialAccounts, bridgeURLString: bridge)
        async let telTask = SystemTelemetryService.shared.sampleLiveAsync()
        async let marketTask = AIPricingMarketService.fetchLiveMarketData(existing: initialPricing)

        let (quotas, tel, market) = await (quotasTask, telTask, marketTask)
        store.applyRefreshedRuntimeData(
            telemetry: tel,
            refreshedQuotas: quotas,
            requestedBridgeURL: bridge
        )
        let mergedMarket = KIWIStore.mergeAIPricingRuntime(
            quotes: market.quotes,
            usdToCnyRate: market.usdToCnyRate,
            fxSourceDate: market.fxDate,
            errorMessage: market.errorMessage
        )
        store.aiPricing.marketQuotes = mergedMarket.aiPricing.marketQuotes
        store.aiPricing.usdToCnyRate = mergedMarket.aiPricing.usdToCnyRate
        store.aiPricing.fxSourceDate = mergedMarket.aiPricing.fxSourceDate
        store.aiPricing.lastSyncedAt = mergedMarket.aiPricing.lastSyncedAt
        store.aiPricing.lastSyncError = mergedMarket.aiPricing.lastSyncError
        showHUDToast("AI 配额与汇率行情已同步")
    }
}
