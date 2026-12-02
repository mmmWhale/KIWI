import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Full-Page Realistic iPhone Duo Hardware Stage (120fps Smooth Morph & Crease-Free OLED)

struct WidgetGalleryView: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.openURL) private var openURL
    @Binding var wallpaperIndex: Int
    @Binding var selectedTab: KIWITab
    var formFactor: ResolvedDuoFormFactor = .foldedOuter

    // Local fast-animating stage state (decoupled from TabView & disk I/O for instant 120fps response)
    @State private var localPosture: iPhoneDuoPosture = .auto
    @State private var didSyncInitialPosture: Bool = false
    @State private var showLockScreenInsideDuo: Bool = false
    @State private var zoomUnfolded1to1: Bool = false
    @State private var hingeYawPulse: Double = 0
    @State private var hingePitchPulse: Double = 0

    @State private var syncedToast: Bool = false
    @State private var isSyncingNow: Bool = false

    @State private var showWeatherEditor: Bool = false
    @State private var showFolderQuickEditor: Bool = false
    @State private var showDotTextEditor: Bool = false
    @State private var folderRenameDraft: String = ""
    @State private var dotTextDraft: String = ""
    @State private var dotSubDraft: String = ""

    private enum ScreenStageKey: Hashable {
        case foldedHome
        case unfoldedHome
        case flexHome
        case foldedLock
        case unfoldedLock
    }

    private var enabledPlatforms: [AIQuotaAccount] {
        let enabled = store.quotaAccounts.filter(\.isEnabled)
        return enabled.isEmpty ? Array(KIWIStore.defaultSnapshot().quotaAccounts.prefix(3)) : enabled
    }

    private func resolvedFormFactor(for viewportSize: CGSize) -> ResolvedDuoFormFactor {
        switch localPosture {
        case .foldedOuter:
            return .foldedOuter
        case .unfoldedInner:
            return .unfoldedBook
        case .tabletopFlex:
            return .tabletopFlex
        case .auto:
            if viewportSize.width >= 560 && viewportSize.height < 450 {
                return .tabletopFlex
            }
            if viewportSize.width >= 600 {
                return .unfoldedBook
            }
            return .foldedOuter
        }
    }

    var body: some View {
        GeometryReader { viewport in
            let currentForm = resolvedFormFactor(for: viewport.size)
            let stageHeight = max(300, viewport.size.height - 86)
            let stageSize = CGSize(width: viewport.size.width, height: stageHeight)

            VStack(spacing: 8) {
                compactStudioHeader(currentForm: currentForm)
                    .padding(.horizontal, 14)

                duoModeControlStrip(viewportSize: viewport.size, currentForm: currentForm)
                    .padding(.horizontal, 14)

                // Continuous Morphing iPhone Duo Hardware Stage
                duoMorphingHardwareStage(stageSize: stageSize, currentForm: currentForm)
                    .frame(width: stageSize.width, height: stageSize.height)
                    .environment(\.kiwiInsideDeviceStage, true)
            }
            .padding(.top, 6)
            .padding(.bottom, 6)
            .frame(width: viewport.size.width, height: viewport.size.height, alignment: .top)
        }
        .onAppear {
            if !didSyncInitialPosture {
                localPosture = store.theme.duoPosture
                didSyncInitialPosture = true
            }
        }
        .sheet(isPresented: $showWeatherEditor) {
            WeatherQuickEditorSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $showFolderQuickEditor) {
            folderQuickEditorSheet
        }
        .sheet(isPresented: $showDotTextEditor) {
            dotTextQuickEditorSheet
        }
    }

    // MARK: - Smooth 3D Hinge Transition Trigger

    private func switchPostureSmoothly(to newPosture: iPhoneDuoPosture, viewportSize: CGSize) {
        let oldForm = resolvedFormFactor(for: viewportSize)
        let nextForm: ResolvedDuoFormFactor = {
            switch newPosture {
            case .foldedOuter: return .foldedOuter
            case .unfoldedInner: return .unfoldedBook
            case .tabletopFlex: return .tabletopFlex
            case .auto:
                if viewportSize.width >= 560 && viewportSize.height < 450 { return .tabletopFlex }
                return viewportSize.width >= 600 ? .unfoldedBook : .foldedOuter
            }
        }()

        // Pre-seed a tactile 3D hinge impulse before springing back to 0°
        if oldForm != nextForm || showLockScreenInsideDuo {
            if nextForm == .foldedOuter && oldForm == .unfoldedBook {
                hingeYawPulse = -18
            } else if nextForm == .unfoldedBook && oldForm == .foldedOuter {
                hingeYawPulse = 18
            } else if nextForm == .tabletopFlex {
                hingePitchPulse = 14
            } else if oldForm == .tabletopFlex {
                hingePitchPulse = -12
            } else {
                hingeYawPulse = 8
            }
        }

        withAnimation(.spring(response: 0.48, dampingFraction: 0.80)) {
            showLockScreenInsideDuo = false
            localPosture = newPosture
            hingeYawPulse = 0
            hingePitchPulse = 0
        }

        // Persist asynchronously off the animation frame without triggering redundant TabView rebuilds
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 480_000_000)
            if store.theme.duoPosture != localPosture {
                store.theme.duoPosture = localPosture
                store.saveHostPreferencesAsync()
            }
        }
    }

    private func toggleLockScreenSmoothly() {
        hingeYawPulse = showLockScreenInsideDuo ? -8 : 8
        withAnimation(.spring(response: 0.44, dampingFraction: 0.82)) {
            showLockScreenInsideDuo.toggle()
            hingeYawPulse = 0
        }
    }

    // MARK: - Top Compact Header & Mode Switcher

    private func activeStageTitle(currentForm: ResolvedDuoFormFactor) -> String {
        if showLockScreenInsideDuo {
            return "Duo 锁屏预览"
        }
        switch currentForm {
        case .foldedOuter: return "5.4″ 闭合外屏"
        case .unfoldedBook: return "7.6″ 展开双屏"
        case .tabletopFlex: return "90° 悬停支架"
        }
    }

    private func compactStudioHeader(currentForm: ResolvedDuoFormFactor) -> some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(spacing: 7) {
                Image("DuoTabIcon")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
                    .foregroundStyle(store.theme.accent.primaryColor)

                DotMatrixText(
                    "KIWI",
                    dotSize: 3.1,
                    dotSpacing: 1.1,
                    activeColor: store.theme.resolvedDotColor,
                    glowColor: store.theme.resolvedDotGlowColor,
                    glowIntensity: store.theme.dotGlowIntensity,
                    inactiveOpacity: 0.0
                )
                .fixedSize()

                Text("· \(activeStageTitle(currentForm: currentForm))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.56))
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Button {
                    let all = KIWIVisualStyle.allCases
                    let idx = all.firstIndex(of: store.theme.style) ?? 0
                    let next = all[(idx + 1) % all.count]
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        store.applyGlobalStyle(next)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "drop.halffull")
                            .font(.system(size: 10, weight: .semibold))
                        Text(store.theme.style.shortName)
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.white.opacity(0.09)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7))
                    .foregroundStyle(.white.opacity(0.88))
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.easeInOut(duration: 0.32)) {
                        wallpaperIndex = (wallpaperIndex + 1) % SimulatedHomeWallpaper.presetNames.count
                    }
                } label: {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(6.5)
                        .background(Circle().fill(Color.white.opacity(0.09)))
                        .foregroundStyle(.white.opacity(0.88))
                }
                .buttonStyle(.plain)

                Button {
                    Task { @MainActor in
                        await performDecoupledSync()
                    }
                } label: {
                    Text(isSyncingNow ? "同步中" : (syncedToast ? "已同步" : "同步桌面"))
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.white))
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
                .disabled(isSyncingNow)
            }
        }
        .frame(height: 32)
    }

    private func duoModeControlStrip(viewportSize: CGSize, currentForm: ResolvedDuoFormFactor) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(iPhoneDuoPosture.allCases) { pos in
                    let active = (!showLockScreenInsideDuo && localPosture == pos)
                    Button {
                        switchPostureSmoothly(to: pos, viewportSize: viewportSize)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: pos.symbolName)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(pos.displayName)
                                .font(.system(size: 11, weight: active ? .bold : .medium, design: .rounded))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(Capsule().fill(active ? store.theme.accent.primaryColor : Color.white.opacity(0.08)))
                        .foregroundStyle(active ? Color.black : Color.white.opacity(0.84))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    toggleLockScreenSmoothly()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "lock.iphone")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("锁屏组件")
                            .font(.system(size: 11, weight: showLockScreenInsideDuo ? .bold : .medium, design: .rounded))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .background(Capsule().fill(showLockScreenInsideDuo ? store.theme.accent.primaryColor : Color.white.opacity(0.08)))
                    .foregroundStyle(showLockScreenInsideDuo ? Color.black : Color.white.opacity(0.84))
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                        store.theme.combinePlatformsInOneCard.toggle()
                    }
                    store.saveAndReloadWidgets()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: store.theme.combinePlatformsInOneCard ? "rectangle.stack.fill" : "square.grid.2x2")
                            .font(.system(size: 10))
                        Text(store.theme.combinePlatformsInOneCard ? "同屏额度" : "独立分卡")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .background(Capsule().fill(Color.white.opacity(0.10)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7))
                    .foregroundStyle(.white.opacity(0.88))
                }
                .buttonStyle(.plain)

                if currentForm == .unfoldedBook && viewportSize.width < 620 && !showLockScreenInsideDuo {
                    Button {
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                            zoomUnfolded1to1.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: zoomUnfolded1to1 ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 10, weight: .bold))
                            Text(zoomUnfolded1to1 ? "全景双屏" : "1:1 滑动双屏")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(Capsule().fill(Color.white))
                        .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(height: 30)
    }

    // MARK: - Unified Continuous Morphing iPhone Duo Hardware Stage

    @ViewBuilder
    private func duoMorphingHardwareStage(stageSize: CGSize, currentForm: ResolvedDuoFormFactor) -> some View {
        let availW = max(240, stageSize.width - 16)
        let availH = max(280, stageSize.height - 8)

        let isFlex = (!showLockScreenInsideDuo && currentForm == .tabletopFlex)
        let isUnfolded = (currentForm == .unfoldedBook && !isFlex)
        let isFolded = !isUnfolded && !isFlex

        // Canonical geometry smoothly interpolates across all postures!
        let foldedScale = min(1.04, availW / 362.0)
        let foldedCanonH = min(640, max(486, availH / foldedScale))

        let canonW: CGFloat = isUnfolded ? 740 : (isFlex ? 548 : 362)
        let canonH: CGFloat = isUnfolded ? 524 : (isFlex ? 516 : foldedCanonH)

        let shouldPan1to1 = (isUnfolded && !showLockScreenInsideDuo && availW < 600 && zoomUnfolded1to1)
        let fitScale: CGFloat = shouldPan1to1
            ? min(0.96, availH / canonH)
            : min(1.04, min(availW / canonW, availH / canonH))

        let activeScreenKey: ScreenStageKey = {
            if showLockScreenInsideDuo {
                return isUnfolded ? .unfoldedLock : .foldedLock
            }
            switch currentForm {
            case .foldedOuter: return .foldedHome
            case .unfoldedBook: return .unfoldedHome
            case .tabletopFlex: return .flexHome
            }
        }()

        if shouldPan1to1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    unifiedDuoChassis(
                        canonW: canonW,
                        canonH: canonH,
                        isFolded: false,
                        isFlex: false,
                        screenKey: activeScreenKey
                    )
                    .scaleEffect(fitScale)
                    .frame(width: canonW * fitScale, height: canonH * fitScale)
                }
                .padding(.horizontal, 12)
                .frame(minHeight: stageSize.height)
            }
        } else {
            VStack(spacing: 10) {
                Spacer(minLength: 0)

                ZStack {
                    // Lightweight radial floor glow (Zero Gaussian blur pass!)
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [store.theme.accent.primaryColor.opacity(0.22), .clear],
                                center: .center,
                                startRadius: 4,
                                endRadius: max(90, canonW * fitScale * 0.44)
                            )
                        )
                        .frame(width: max(180, canonW * fitScale * 0.88), height: 54)
                        .offset(y: (canonH * fitScale) * 0.44)
                        .allowsHitTesting(false)

                    unifiedDuoChassis(
                        canonW: canonW,
                        canonH: canonH,
                        isFolded: isFolded,
                        isFlex: isFlex,
                        screenKey: activeScreenKey
                    )
                    .rotation3DEffect(
                        .degrees(hingeYawPulse),
                        axis: (x: 0, y: 1, z: 0),
                        anchor: isFolded ? .leading : .center,
                        perspective: 0.55
                    )
                    .rotation3DEffect(
                        .degrees(hingePitchPulse),
                        axis: (x: 1, y: 0, z: 0),
                        anchor: .center,
                        perspective: 0.55
                    )
                    .scaleEffect(fitScale)
                    .frame(width: canonW * fitScale, height: canonH * fitScale)
                }

                if isUnfolded && !showLockScreenInsideDuo && availW < 600 && (availH - canonH * fitScale) > 52 {
                    Button {
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                            zoomUnfolded1to1 = true
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "hand.draw.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text("7.6″ 展开双屏等比全景 · 点击切换 1:1 放大左右滑动预览")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Color.white.opacity(0.09)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                        .foregroundStyle(.white.opacity(0.86))
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                Spacer(minLength: 0)
            }
            .frame(width: stageSize.width, height: stageSize.height)
        }
    }

    // MARK: - Single Continuous Morphing Titanium Hardware Shell (Crease-Free!)

    private func unifiedDuoChassis(
        canonW: CGFloat,
        canonH: CGFloat,
        isFolded: Bool,
        isFlex: Bool,
        screenKey: ScreenStageKey
    ) -> some View {
        let leftOuterR: CGFloat = isFolded ? 15 : (isFlex ? 30 : 42)
        let rightOuterR: CGFloat = isFolded ? 40 : (isFlex ? 30 : 42)
        let leftScreenR: CGFloat = isFolded ? 10 : (isFlex ? 22 : 33)
        let rightScreenR: CGFloat = isFolded ? 32 : (isFlex ? 22 : 33)

        let outerShellShape = UnevenRoundedRectangle(
            topLeadingRadius: leftOuterR,
            bottomLeadingRadius: leftOuterR,
            bottomTrailingRadius: rightOuterR,
            topTrailingRadius: rightOuterR,
            style: .continuous
        )
        let innerScreenShape = UnevenRoundedRectangle(
            topLeadingRadius: leftScreenR,
            bottomLeadingRadius: leftScreenR,
            bottomTrailingRadius: rightScreenR,
            topTrailingRadius: rightScreenR,
            style: .continuous
        )

        let screenW: CGFloat = isFolded ? 336 : (canonW - 20)
        let screenH: CGFloat = canonH - 20
        let screenXOffset: CGFloat = isFolded ? 4 : 0

        return ZStack {
            // Folded rear titanium leaf peeking on the right edge (smoothly fades in when folded into D-shape)
            outerShellShape
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.25, green: 0.27, blue: 0.33),
                            Color(red: 0.12, green: 0.14, blue: 0.18),
                            Color(red: 0.20, green: 0.22, blue: 0.28)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(outerShellShape.strokeBorder(Color.white.opacity(0.30), lineWidth: 1.0))
                .frame(width: canonW - 4, height: canonH - 4)
                .offset(x: isFolded ? 5.5 : 0, y: isFolded ? 2 : 0)
                .opacity(isFolded ? 1.0 : 0.0)

            // Main Brushed Titanium Chassis
            outerShellShape
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.19, green: 0.21, blue: 0.27),
                            Color(red: 0.08, green: 0.09, blue: 0.13),
                            Color(red: 0.15, green: 0.17, blue: 0.23)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    outerShellShape.strokeBorder(
                        LinearGradient(
                            colors: [
                                .white.opacity(0.72),
                                store.theme.accent.primaryColor.opacity(0.40),
                                .white.opacity(0.24)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.55
                    )
                )
                .frame(width: isFolded ? (canonW - 3) : canonW, height: canonH)
                .offset(x: isFolded ? -1.5 : 0)
                .shadow(color: .black.opacity(0.50), radius: 22, x: 0, y: 12)

            // Folded Left Brushed Titanium Spine (smoothly morphs in for D-shape folded state)
            HStack(spacing: 0) {
                UnevenRoundedRectangle(
                    topLeadingRadius: 15,
                    bottomLeadingRadius: 15,
                    bottomTrailingRadius: 2,
                    topTrailingRadius: 2,
                    style: .continuous
                )
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.36, green: 0.39, blue: 0.46),
                            Color(red: 0.18, green: 0.20, blue: 0.25),
                            Color(red: 0.32, green: 0.35, blue: 0.42),
                            Color(red: 0.15, green: 0.17, blue: 0.22)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 9, height: canonH - 3)
                Spacer(minLength: 0)
            }
            .frame(width: canonW, height: canonH)
            .opacity(isFolded ? 1.0 : 0.0)
            .allowsHitTesting(false)

            // Internal Seamless Crease-Free OLED Viewport (Zero blur-pass GPU wallpaper!)
            ZStack {
                DuoFastGPUWallpaper(
                    presetIndex: wallpaperIndex,
                    accent: store.theme.accent.primaryColor
                )

                // Screen content smoothly transitions inside the morphing OLED viewport
                Group {
                    switch screenKey {
                    case .foldedHome:
                        foldedScreenWidgetCanvas(screenWidth: screenW, screenHeight: screenH)
                    case .unfoldedHome:
                        unfoldedScreenWidgetCanvas(screenWidth: screenW, screenHeight: screenH)
                    case .flexHome:
                        flexScreenWidgetCanvas(screenWidth: screenW, screenHeight: screenH)
                    case .foldedLock:
                        foldedDuoLockScreenContent(width: screenW, height: screenH)
                    case .unfoldedLock:
                        unfoldedDuoLockScreenContent(width: screenW, height: screenH)
                    }
                }
                .id(screenKey)
                .transition(
                    .asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.96)),
                        removal: .opacity.combined(with: .scale(scale: 1.02))
                    )
                )
            }
            .frame(width: screenW, height: screenH)
            .clipShape(innerScreenShape)
            .overlay(
                innerScreenShape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.85)
            )
            .offset(x: screenXOffset)
        }
        .frame(width: canonW, height: canonH)
    }

    // MARK: - 1. Folded 5.4" Screen Content

    private func foldedScreenWidgetCanvas(screenWidth: CGFloat, screenHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(Color.black)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6))
                    Text("iPhone Duo · 5.4″")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.62))
                }
                Spacer()
                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    HStack(spacing: 6) {
                        Image(systemName: "location.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                        Text(CalendarService.clockTimeString(for: ctx.date))
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        duoMini5GBadge
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 9)
            .padding(.bottom, 6)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 12) {
                    canonicalClockPairRow(smallSize: 150, spacing: 12)
                    canonicalQuotaCardsSection(cardWidth: 312)
                    canonicalDotTextAndBatteryRow(smallSize: 150, spacing: 12)
                    canonicalWorkTimerCard(cardWidth: 312, height: 140)
                    canonicalLargeFolderCard(cardWidth: 312, height: 298)
                    canonicalUtilityPairRow(smallSize: 150, spacing: 12)
                    canonicalCountdownCalendarRow(smallSize: 150, spacing: 12)

                    Button {
                        toggleLockScreenSmoothly()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "lock.iphone")
                                .font(.system(size: 11, weight: .semibold))
                            Text("切换预览 Duo 锁屏小组件 & 9H 快捷控件")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9.5, weight: .bold))
                        }
                        .foregroundStyle(.white.opacity(0.82))
                        .frame(width: 312)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.top, 4)
                .padding(.bottom, 16)
            }
            .refreshable {
                await performDecoupledSync()
            }

            Capsule()
                .fill(Color.white.opacity(0.45))
                .frame(width: 108, height: 4)
                .padding(.vertical, 6)
        }
        .frame(width: screenWidth, height: screenHeight)
    }

    // MARK: - 2. Unfolded 7.6" Seamless Crease-Free Dual-Page Screen Content

    private func unfoldedScreenWidgetCanvas(screenWidth: CGFloat, screenHeight: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            HStack(alignment: .top, spacing: 0) {
                // LEFT PAGE (308pt canonical widget column)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 12) {
                        canonicalQuotaCardsSection(cardWidth: 308)
                        canonicalWorkTimerCard(cardWidth: 308, height: 138)
                        canonicalDotTextAndBatteryRow(smallSize: 148, spacing: 12)
                        canonicalCountdownCalendarRow(smallSize: 148, spacing: 12)
                    }
                    .padding(.leading, 16)
                    .padding(.trailing, 8)
                    .padding(.top, 16)
                    .padding(.bottom, 30)
                }
                .frame(width: 332)

                Spacer().frame(width: 12)

                // RIGHT PAGE (308pt canonical widget column)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 12) {
                        canonicalClockPairRow(smallSize: 148, spacing: 12)
                        canonicalLargeFolderCard(cardWidth: 308, height: 294)
                        canonicalUtilityPairRow(smallSize: 148, spacing: 12)
                    }
                    .padding(.leading, 8)
                    .padding(.trailing, 10)
                    .padding(.top, 16)
                    .padding(.bottom, 30)
                }
                .frame(width: 326)

                // FAR-RIGHT iPhone Duo VERTICAL STATUS & DOCK RAIL (50pt)
                duoUnfoldedRightVerticalRail(height: screenHeight)
                    .frame(width: 50)
            }
            .frame(width: screenWidth, height: screenHeight)

            VStack(spacing: 5) {
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { idx in
                        Circle()
                            .fill(Color.white.opacity(idx == 1 ? 0.92 : 0.30))
                            .frame(width: 5.5, height: 5.5)
                    }
                }
                Capsule()
                    .fill(Color.white.opacity(0.45))
                    .frame(width: 148, height: 4)
            }
            .padding(.bottom, 7)
            .allowsHitTesting(false)
        }
        .frame(width: screenWidth, height: screenHeight)
    }

    private func duoUnfoldedRightVerticalRail(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: 15)) { ctx in
                VStack(spacing: 6) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                    Text(CalendarService.clockTimeString(for: ctx.date))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    duoLarge5GRingBadge
                }
            }
            .padding(.top, 18)

            Spacer()

            VStack(spacing: 12) {
                duoMiniDockIcon(symbol: "phone.fill", colors: [Color(red: 0.20, green: 0.86, blue: 0.38), Color(red: 0.10, green: 0.68, blue: 0.26)]) {
                    selectedTab = .folders
                }
                duoMiniDockIcon(symbol: "message.fill", colors: [Color(red: 0.18, green: 0.82, blue: 0.44), Color(red: 0.08, green: 0.62, blue: 0.32)]) {
                    selectedTab = .folders
                }
                duoMiniDockIcon(symbol: "camera.fill", colors: [Color(red: 0.34, green: 0.36, blue: 0.42), Color(red: 0.16, green: 0.18, blue: 0.22)]) {
                    selectedTab = .studio
                }
                duoMiniDockIcon(symbol: "lock.iphone", colors: [store.theme.accent.primaryColor, store.theme.accent.primaryColor.opacity(0.65)]) {
                    toggleLockScreenSmoothly()
                }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.14))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))
            )
            .padding(.bottom, 26)
        }
        .frame(height: height)
    }

    private func duoMiniDockIcon(symbol: String, colors: [Color], action: @escaping () -> Void) -> some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 30, height: 30)
                .overlay {
                    Image(systemName: symbol)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
        }
        .buttonStyle(.plain)
    }

    private var duoMini5GBadge: some View {
        let pct = min(max(store.telemetry.batteryLevel, 0.12), 1.0)
        return ZStack {
            Circle()
                .stroke(Color.white.opacity(0.22), lineWidth: 2.0)
            Circle()
                .trim(from: 0, to: pct)
                .stroke(Color(red: 0.25, green: 0.92, blue: 0.48), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("5G")
                .font(.system(size: 6.5, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: 18, height: 18)
    }

    private var duoLarge5GRingBadge: some View {
        let pct = min(max(store.telemetry.batteryLevel, 0.12), 1.0)
        return ZStack {
            Circle()
                .trim(from: 0.12, to: 0.88)
                .stroke(Color.white.opacity(0.22), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                .rotationEffect(.degrees(90))
            Circle()
                .trim(from: 0.12, to: 0.12 + 0.76 * pct)
                .stroke(Color(red: 0.25, green: 0.92, blue: 0.48), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                .rotationEffect(.degrees(90))
            VStack(spacing: 0) {
                Image(systemName: "cellularbars")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.white)
                Text("5G")
                    .font(.system(size: 6.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
            }
        }
        .frame(width: 28, height: 28)
    }

    // MARK: - 3. 90° Tabletop Flex Screen Content (Clean Upper HUD + Lower Touch Deck)

    private func flexScreenWidgetCanvas(screenWidth: CGFloat, screenHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            // Upper HUD Half
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    canonicalClockPairRow(smallSize: 148, spacing: 12)
                    canonicalWeatherSingleCard(smallSize: 148)
                    canonicalSystemSingleCard(smallSize: 148)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .frame(height: 182)

            // Subtle non-crease flex posture divider tag
            HStack(spacing: 10) {
                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(height: 0.8)
                Text("90° DESK STAND · UPPER HUD / LOWER DECK")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.42))
                    .fixedSize()
                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(height: 0.8)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 4)

            // Lower Touch Deck Half
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 12) {
                    HStack(alignment: .top, spacing: 12) {
                        canonicalWorkTimerCard(cardWidth: 324, height: 148)
                        minimalBatteryCard(side: 148)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        canonicalQuotaCardsSection(cardWidth: 324)
                        dotTextSquareCard(side: 148)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        canonicalLargeFolderCard(cardWidth: 324, height: 294)
                        VStack(spacing: 12) {
                            canonicalCountdownSingleCard(smallSize: 148)
                            canonicalCalendarSingleCard(smallSize: 148)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
        .frame(width: screenWidth, height: screenHeight)
    }

    // MARK: - 4. Lock Screen Preview Inside the iPhone Duo Screen (Monochrome SF Symbols Only)

    private func lockBatterySymbolName(level: Double, isCharging: Bool) -> String {
        if isCharging { return "bolt.batteryblock.fill" }
        if level >= 0.88 { return "battery.100percent" }
        if level >= 0.62 { return "battery.75percent" }
        if level >= 0.38 { return "battery.50percent" }
        if level >= 0.15 { return "battery.25percent" }
        return "battery.0percent"
    }

    private func foldedDuoLockScreenContent(width: CGFloat, height: CGFloat) -> some View {
        let batPct = Int((min(max(store.telemetry.batteryLevel, 0), 1) * 100).rounded())
        let cpuPct = Int((store.telemetry.cpuUsage * 100).rounded())
        let ramPct = Int((store.telemetry.memoryUsage * 100).rounded())
        let firstQuota = enabledPlatforms.first
        let isCounting = store.workTimer.isActivelyCounting()
        let batSym = lockBatterySymbolName(level: store.telemetry.batteryLevel, isCharging: store.telemetry.isCharging)

        return VStack(spacing: 0) {
            Image(systemName: "lock.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.78))
                .padding(.top, 16)
                .padding(.bottom, 8)

            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(CalendarService.weekdayCNTitle())
                Text("·")
                Text(store.weather.hasValidReading ? "\(store.weather.cityName) \(store.weather.temperature)°" : store.weather.cityName)
                Text("·")
                Image(systemName: batSym)
                    .font(.system(size: 12, weight: .semibold))
                Text("\(batPct)%")
            }
            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.90))
            .lineLimit(1)

            TimelineView(.periodic(from: .now, by: 15)) { ctx in
                Text(CalendarService.clockTimeString(for: ctx.date))
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.top, 2)
            }

            HStack(spacing: 16) {
                lockCircularGauge(
                    top: firstQuota?.platform.shortCode ?? "AGY",
                    value: firstQuota?.primaryDisplayString ?? "--%",
                    progress: firstQuota?.primaryRemainingFraction ?? 0.66
                )
                lockCircularBatteryGauge(
                    batPct: batPct,
                    isCharging: store.telemetry.isCharging,
                    progress: min(max(store.telemetry.batteryLevel, 0), 1)
                )
                lockCircularGauge(
                    top: "CPU",
                    value: "\(cpuPct)%",
                    progress: min(max(store.telemetry.cpuUsage, 0), 1)
                )
            }
            .padding(.top, 10)

            VStack(spacing: 10) {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let activeNow = store.workTimer.isActivelyCounting(at: ctx.date)
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Label("工作倒计时 9H", systemImage: "timer")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.92))
                                Spacer()
                                Text(activeNow ? (store.workTimer.endClockText.map { "下班 \($0)" } ?? "") : "待命")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.68))
                            }
                            Text(activeNow ? store.workTimer.formattedHMS(at: ctx.date) : "09:00:00")
                                .font(.system(size: 17, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                            ProgressView(value: activeNow ? store.workTimer.remainingFraction(at: ctx.date) : 1.0)
                                .tint(.white)
                        }
                    }
                    .padding(12)
                    .frame(width: 292)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                }

                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Image(systemName: "circle.grid.3x3.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text(store.dotBanner.text.isEmpty ? "KIWI" : store.dotBanner.text.uppercased())
                                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        }
                        .foregroundStyle(.white)
                        Text("CPU \(cpuPct)% · RAM \(ramPct)%")
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    Spacer()
                    Image(systemName: batSym)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                }
                .padding(12)
                .frame(width: 292)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.12)))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
            }
            .padding(.top, 14)

            Spacer(minLength: 8)

            HStack {
                Button {
                    toggleLockScreenSmoothly()
                } label: {
                    Circle()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: 46, height: 46)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))
                        .overlay {
                            Image(systemName: "lock.open.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    toggleWorkTimerFromPreview()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isCounting ? "timer" : "play.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text(isCounting ? (store.workTimer.endClockText.map { "下班 \($0)" } ?? "计时中") : "开始 9H")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .background(
                        Capsule().fill(isCounting ? store.theme.accent.primaryColor : Color.white.opacity(0.18))
                    )
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))
                    .foregroundStyle(isCounting ? Color.black : Color.white)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)

            Capsule()
                .fill(Color.white.opacity(0.5))
                .frame(width: 108, height: 4)
                .padding(.bottom, 7)
        }
        .frame(width: width, height: height)
    }

    private func unfoldedDuoLockScreenContent(width: CGFloat, height: CGFloat) -> some View {
        let batPct = Int((min(max(store.telemetry.batteryLevel, 0), 1) * 100).rounded())
        let cpuPct = Int((store.telemetry.cpuUsage * 100).rounded())
        let ramPct = Int((store.telemetry.memoryUsage * 100).rounded())
        let isCounting = store.workTimer.isActivelyCounting()
        let batSym = lockBatterySymbolName(level: store.telemetry.batteryLevel, isCharging: store.telemetry.isCharging)

        return HStack(spacing: 0) {
            VStack(spacing: 12) {
                Spacer()
                Image(systemName: "lock.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))

                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                    Text(CalendarService.weekdayCNTitle())
                    Text("·")
                    Text(store.weather.hasValidReading ? "\(store.weather.cityName) \(store.weather.temperature)°" : store.weather.cityName)
                    Text("·")
                    Image(systemName: batSym)
                    Text("\(batPct)%")
                }
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))

                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    Text(CalendarService.clockTimeString(for: ctx.date))
                        .font(.system(size: 76, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.94))
                }

                HStack(spacing: 18) {
                    ForEach(enabledPlatforms.prefix(2)) { acc in
                        lockCircularGauge(
                            top: acc.platform.shortCode,
                            value: acc.primaryDisplayString,
                            progress: acc.primaryRemainingFraction
                        )
                    }
                    lockCircularBatteryGauge(
                        batPct: batPct,
                        isCharging: store.telemetry.isCharging,
                        progress: min(max(store.telemetry.batteryLevel, 0), 1)
                    )
                    lockCircularGauge(
                        top: "CPU",
                        value: "\(cpuPct)%",
                        progress: min(max(store.telemetry.cpuUsage, 0), 1)
                    )
                }
                Spacer()
            }
            .frame(width: width / 2)

            VStack(spacing: 14) {
                Spacer()

                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let activeNow = store.workTimer.isActivelyCounting(at: ctx.date)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("工作倒计时 9H", systemImage: "timer")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                            Spacer()
                            Text(activeNow ? (store.workTimer.endClockText.map { "下班 \($0)" } ?? "") : "点击下方控件即刻开始")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        Text(activeNow ? store.workTimer.formattedHMS(at: ctx.date) : "09:00:00")
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                        ProgressView(value: activeNow ? store.workTimer.remainingFraction(at: ctx.date) : 1.0)
                            .tint(.white)
                    }
                    .padding(16)
                    .frame(width: 296)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: 0.9))
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "circle.grid.3x3.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text(store.dotBanner.text.isEmpty ? "KIWI" : store.dotBanner.text.uppercased())
                            .font(.system(size: 13, weight: .heavy, design: .monospaced))
                        Spacer()
                        Image(systemName: batSym)
                            .font(.system(size: 13, weight: .semibold))
                        Text("\(batPct)%")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(.white)

                    Text("系统遥测 · CPU \(cpuPct)% · RAM \(ramPct)%")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.78))
                    ProgressView(value: min(max(store.telemetry.memoryUsage, 0), 1))
                        .tint(store.theme.accent.primaryColor)
                }
                .padding(16)
                .frame(width: 296)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.12)))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: 0.9))

                HStack(spacing: 12) {
                    Button {
                        toggleLockScreenSmoothly()
                    } label: {
                        Label("解锁进入桌面", systemImage: "lock.open.fill")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .padding(.horizontal, 14)
                            .frame(height: 44)
                            .background(Capsule().fill(Color.white.opacity(0.16)))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    Button {
                        toggleWorkTimerFromPreview()
                    } label: {
                        Label(
                            isCounting ? (store.workTimer.endClockText.map { "下班 \($0)" } ?? "计时中") : "开始 9H 控件",
                            systemImage: isCounting ? "timer" : "play.fill"
                        )
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .background(Capsule().fill(isCounting ? store.theme.accent.primaryColor : Color.white))
                        .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()
            }
            .frame(width: width / 2)
        }
        .frame(width: width, height: height)
    }

    private func lockCircularGauge(top: String, value: String, progress: Double) -> some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.20), lineWidth: 4.5)
            Circle()
                .trim(from: 0, to: min(max(progress, 0.04), 1.0))
                .stroke(Color.white.opacity(0.94), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 1) {
                Text(top)
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.68))
                Text(value)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .padding(.horizontal, 4)
        }
        .frame(width: 58, height: 58)
    }

    private func lockCircularBatteryGauge(batPct: Int, isCharging: Bool, progress: Double) -> some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.20), lineWidth: 4.5)
            Circle()
                .trim(from: 0, to: min(max(progress, 0.04), 1.0))
                .stroke(Color.white.opacity(0.94), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 1.5) {
                Image(systemName: isCharging ? "bolt.fill" : "battery.100percent")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                Text("\(batPct)%")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 58, height: 58)
    }

    // MARK: - Canonical Zero-Deformation Widget Builders

    private func canonicalClockPairRow(smallSize: CGFloat, spacing: CGFloat) -> some View {
        TimelineView(.periodic(from: .now, by: store.theme.showClockSeconds ? 1.0 : 15.0)) { context in
            HStack(spacing: spacing) {
                KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
                    PureTimeMatrixContentView(theme: store.theme, size: .small, now: context.date)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: smallSize, height: smallSize)
                .onTapGesture { openSystemClockOrTools() }

                KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
                    ClockMatrixContentView(theme: store.theme, size: .small, now: context.date)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: smallSize, height: smallSize)
                .onTapGesture { openSystemClockOrTools() }
            }
        }
    }

    private func canonicalDotTextAndBatteryRow(smallSize: CGFloat, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            dotTextSquareCard(side: smallSize)
            minimalBatteryCard(side: smallSize)
        }
    }

    private func dotTextSquareCard(side: CGFloat) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
            DotTextMatrixContentView(
                text: store.dotBanner.text,
                subtitle: store.dotBanner.subtitle,
                theme: store.theme,
                size: .small
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: side, height: side)
        .onTapGesture {
            dotTextDraft = store.dotBanner.text
            dotSubDraft = store.dotBanner.subtitle
            showDotTextEditor = true
        }
    }

    private func minimalBatteryCard(side: CGFloat) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
            MinimalBatteryContentView(
                telemetry: store.telemetry,
                theme: store.theme,
                size: .small
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: side, height: side)
        .onTapGesture { selectedTab = .tools }
    }

    private func canonicalWorkTimerCard(cardWidth: CGFloat, height: CGFloat) -> some View {
        TimelineView(.periodic(from: .now, by: store.workTimer.isActivelyCounting() ? 1.0 : 30.0)) { context in
            KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                WorkTimerContentView(
                    workTimer: store.workTimer,
                    theme: store.theme,
                    size: .medium,
                    now: context.date
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: cardWidth, height: height)
        }
    }

    @ViewBuilder
    private func canonicalQuotaCardsSection(cardWidth: CGFloat) -> some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if store.theme.combinePlatformsInOneCard {
                KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                    MultiPlatformQuotaCardView(accounts: enabledPlatforms, theme: store.theme, size: .large, now: context.date)
                }
                .frame(width: cardWidth)
                .onTapGesture { selectedTab = .quota }
            } else {
                VStack(spacing: 12) {
                    ForEach(enabledPlatforms) { account in
                        KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                            SinglePlatformQuotaView(account: account, theme: store.theme, size: .medium, now: context.date)
                                .frame(height: store.theme.showQuotaResetTime ? 98 : 84)
                        }
                        .frame(width: cardWidth)
                        .onTapGesture { selectedTab = .quota }
                    }
                }
            }
        }
    }

    private func canonicalLargeFolderCard(cardWidth: CGFloat, height: CGFloat) -> some View {
        let folder = store.folders.first ?? KIWIStore.defaultSnapshot().folders[0]
        let folderTheme = folder.resolvedTheme(fallback: store.theme)

        return KIWISurfaceCard(theme: folderTheme, cornerRadius: 26, padding: 16) {
            LargeFolderContentView(
                folder: folder,
                theme: store.theme,
                size: .large,
                fitContainer: true
            )
        }
        .frame(width: cardWidth, height: height)
        .contentShape(Rectangle())
        .onTapGesture {
            folderRenameDraft = folder.title
            showFolderQuickEditor = true
        }
    }

    private func canonicalUtilityPairRow(smallSize: CGFloat, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            canonicalSystemSingleCard(smallSize: smallSize)
            canonicalWeatherSingleCard(smallSize: smallSize)
        }
    }

    private func canonicalSystemSingleCard(smallSize: CGFloat) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
            SystemTelemetryContentView(telemetry: store.telemetry, theme: store.theme, size: .small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: smallSize, height: smallSize)
        .onTapGesture { selectedTab = .tools }
    }

    private func canonicalWeatherSingleCard(smallSize: CGFloat) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
            WeatherMatrixContentView(weather: store.weather, theme: store.theme, size: .small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: smallSize, height: smallSize)
        .onTapGesture { showWeatherEditor = true }
    }

    private func canonicalCountdownCalendarRow(smallSize: CGFloat, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            canonicalCountdownSingleCard(smallSize: smallSize)
            canonicalCalendarSingleCard(smallSize: smallSize)
        }
    }

    private func canonicalCountdownSingleCard(smallSize: CGFloat) -> some View {
        let firstCountdown = store.countdowns.first
        return KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
            CountdownMatrixContentView(event: firstCountdown, theme: store.theme, size: .small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: smallSize, height: smallSize)
        .onTapGesture { selectedTab = .tools }
    }

    private func canonicalCalendarSingleCard(smallSize: CGFloat) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
            CalendarMatrixContentView(events: store.calendarEvents, theme: store.theme, size: .small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: smallSize, height: smallSize)
        .onTapGesture { openSystemCalendarOrTools() }
    }

    // MARK: - Interactive Actions & Quick Editor Sheets

    private func toggleWorkTimerFromPreview() {
        let now = Date()
        if store.workTimer.isActivelyCounting(at: now) {
            store.workTimer = WorkTimerState(isRunning: false)
        } else {
            store.workTimer = WorkTimerState(
                isRunning: true,
                startDate: now,
                targetEndDate: now.addingTimeInterval(WorkTimerState.defaultNineHours),
                durationSeconds: WorkTimerState.defaultNineHours
            )
        }
        store.saveAndReloadWidgets()
        #if canImport(WidgetKit)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
    }

    private func openSystemClockOrTools() {
        if let url = URL(string: "clock-alarm://") {
            openURL(url) { accepted in
                if !accepted {
                    selectedTab = .tools
                }
            }
        } else {
            selectedTab = .tools
        }
    }

    private func openSystemCalendarOrTools() {
        let secs = Int(Date().timeIntervalSinceReferenceDate)
        if let url = URL(string: "calshow:\(secs)") {
            openURL(url) { accepted in
                if !accepted {
                    selectedTab = .tools
                }
            }
        } else {
            selectedTab = .tools
        }
    }

    private var folderQuickEditorSheet: some View {
        NavigationStack {
            Form {
                Section("修改文件夹名称") {
                    TextField("输入文件夹名称", text: $folderRenameDraft)
                        .onSubmit { saveQuickFolderName() }
                    Button("保存名称") {
                        saveQuickFolderName()
                    }
                    .disabled(folderRenameDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                Section {
                    Button("前往配置本机应用与独立外观") {
                        showFolderQuickEditor = false
                        selectedTab = .folders
                    }
                }
            }
            .navigationTitle("大文件夹快捷设置")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { showFolderQuickEditor = false }
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.medium])
    }

    private var dotTextQuickEditorSheet: some View {
        NavigationStack {
            Form {
                Section("点阵文字内容 (5×7 辉光点阵)") {
                    TextField("输入英文/数字/符号 (如 KIWI / FOCUS)", text: $dotTextDraft)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    TextField("可选副标题 (留空则纯居中放大)", text: $dotSubDraft)
                }
                Section {
                    Button("保存到点阵文字组件") {
                        let clean = dotTextDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.dotBanner.text = clean.isEmpty ? "KIWI" : clean
                        store.dotBanner.subtitle = dotSubDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.saveAndReloadWidgets()
                        showDotTextEditor = false
                    }
                }
            }
            .navigationTitle("编辑点阵文字")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showDotTextEditor = false }
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.medium])
    }

    private func saveQuickFolderName() {
        let clean = folderRenameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !store.folders.isEmpty else { return }
        store.folders[0].title = clean
        store.saveAndReloadWidgets()
        showFolderQuickEditor = false
    }

    @MainActor
    private func performDecoupledSync() async {
        guard !isSyncingNow else { return }
        isSyncingNow = true

        let initialWeather = store.weather
        let initialAccounts = store.quotaAccounts
        let bridgeURL = store.quotaBridgeURL
        let initialEvents = store.calendarEvents

        var telemetry = SystemTelemetryService.shared.sampleNow()
        telemetry.sampledAt = Date()
        store.telemetry = telemetry
        store.applyRefreshedRuntimeData(telemetry: telemetry)

        let quotaTask = Task { @MainActor in
            let quotas = await QuotaMonitorService.refreshAccounts(
                existing: initialAccounts,
                bridgeURLString: bridgeURL
            )
            store.applyRefreshedRuntimeData(
                refreshedQuotas: quotas,
                requestedBridgeURL: bridgeURL
            )
        }
        let eventsTask = Task { @MainActor in
            let events = await CalendarService.fetchUpcomingSystemEvents(fallback: initialEvents)
            store.applyRefreshedRuntimeData(calendarEvents: events)
        }
        let weatherTask = Task { @MainActor in
            let weather = await WeatherService.fetchWeather(
                cityName: initialWeather.cityName,
                latitude: initialWeather.latitude,
                longitude: initialWeather.longitude,
                fallback: initialWeather
            )
            store.applyRefreshedRuntimeData(
                weather: weather,
                weatherRequestedCity: initialWeather.cityName
            )
        }

        _ = await quotaTask.value
        _ = await eventsTask.value
        _ = await weatherTask.value

        isSyncingNow = false
        withAnimation { syncedToast = true }
        try? await Task.sleep(nanoseconds: 1_400_000_000)
        withAnimation { syncedToast = false }
    }
}

// MARK: - Zero-Blur Pure GPU Radial Aurora Wallpaper (120fps Resize & Morph Safe!)

private struct DuoFastGPUWallpaper: View {
    var presetIndex: Int
    var accent: Color

    var body: some View {
        ZStack {
            switch presetIndex % 4 {
            case 0:
                LinearGradient(
                    colors: [
                        Color(red: 0.06, green: 0.13, blue: 0.26),
                        Color(red: 0.09, green: 0.20, blue: 0.34),
                        Color(red: 0.04, green: 0.06, blue: 0.13)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color(red: 0.22, green: 0.72, blue: 0.98).opacity(0.38), .clear],
                    center: .topLeading,
                    startRadius: 10,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [Color(red: 0.48, green: 0.36, blue: 0.96).opacity(0.32), .clear],
                    center: .bottomTrailing,
                    startRadius: 10,
                    endRadius: 360
                )

            case 1:
                LinearGradient(
                    colors: [
                        Color(red: 0.15, green: 0.27, blue: 0.36),
                        Color(red: 0.10, green: 0.18, blue: 0.25),
                        Color(red: 0.05, green: 0.09, blue: 0.14)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                RadialGradient(
                    colors: [Color(red: 0.55, green: 0.90, blue: 1.00).opacity(0.24), .clear],
                    center: .top,
                    startRadius: 8,
                    endRadius: 320
                )

            case 2:
                LinearGradient(
                    colors: [
                        Color(red: 0.30, green: 0.16, blue: 0.15),
                        Color(red: 0.17, green: 0.11, blue: 0.17),
                        Color(red: 0.06, green: 0.05, blue: 0.09)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Color(red: 1.0, green: 0.56, blue: 0.24).opacity(0.30), .clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 320
                )

            default:
                Color(red: 0.045, green: 0.048, blue: 0.058)
                DotMatrixWallpaperBackdrop(opacity: 0.05)
            }
        }
    }
}

// MARK: - Reusable Weather City Editor Sheet

struct WeatherQuickEditorSheet: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.dismiss) private var dismiss

    @State private var cityQuery: String = ""
    @State private var searchResults: [WeatherCityPreset] = []
    @State private var isSearching: Bool = false
    @State private var isFetchingWeather: Bool = false
    @State private var statusText: String = ""

    var body: some View {
        NavigationStack {
            List {
                Section("当前天气组件") {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.weather.cityName)
                                .font(.headline)
                            Text(store.weather.hasValidReading
                                 ? "\(store.weather.condition.labelCN) · \(store.weather.temperature)°C (最高 \(store.weather.highTemp)° / 最低 \(store.weather.lowTemp)°)"
                                 : "离线 · 暂无该地区实况天气")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if isFetchingWeather {
                            ProgressView()
                        } else {
                            Button {
                                refreshCurrentWeather()
                            } label: {
                                Label("刷新", systemImage: "arrow.clockwise")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    Button {
                        locateAndSelectCity()
                    } label: {
                        Label("使用当前 GPS 定位城市", systemImage: "location.fill")
                            .font(.subheadline)
                            .foregroundStyle(store.theme.accent.primaryColor)
                    }
                    .disabled(isFetchingWeather)

                    if !statusText.isEmpty {
                        Text(statusText)
                            .font(.caption)
                            .foregroundStyle(store.theme.accent.primaryColor)
                    }
                }

                Section("搜索全球/全国任意城市或区县") {
                    HStack {
                        TextField("输入城市名 (如: 南京 / 青岛 / 三亚 / Osaka)", text: $cityQuery)
                            .onSubmit { runCitySearch() }
                        Button(isSearching ? "搜索中" : "搜索") {
                            runCitySearch()
                        }
                        .disabled(cityQuery.trimmingCharacters(in: .whitespaces).isEmpty || isSearching)
                    }

                    ForEach(searchResults) { city in
                        Button {
                            selectCity(city)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(city.name).foregroundStyle(.white)
                                    if !city.subtitle.isEmpty {
                                        Text(city.subtitle).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text(String(format: "%.2f, %.2f", city.latitude, city.longitude))
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("热门城市快速切换") {
                    ForEach(WeatherCityPreset.presets) { preset in
                        Button {
                            selectCity(preset)
                        } label: {
                            HStack {
                                Text(preset.name).foregroundStyle(.white)
                                Text(preset.subtitle).font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                if store.weather.cityName == preset.name {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(store.theme.accent.primaryColor)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("修改天气地区")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.medium, .large])
        .task {
            if !store.weather.hasValidReading || Date().timeIntervalSince(store.weather.updatedAt) > 90 {
                refreshCurrentWeather()
            }
        }
    }

    private func runCitySearch() {
        let q = cityQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        Task { @MainActor in
            isSearching = true
            searchResults = await WeatherService.searchCities(query: q)
            statusText = searchResults.isEmpty ? "未找到匹配城市，请尝试输入地级市名称" : "找到 \(searchResults.count) 个地区，点击即可切换"
            isSearching = false
        }
    }

    private func selectCity(_ preset: WeatherCityPreset) {
        Task { @MainActor in
            isFetchingWeather = true
            if let cached = WeatherService.cachedWeather(cityName: preset.name, latitude: preset.latitude, longitude: preset.longitude) {
                store.weather = cached
            } else {
                store.weather = WeatherSnapshot(
                    cityName: preset.name,
                    latitude: preset.latitude,
                    longitude: preset.longitude,
                    temperature: 0,
                    highTemp: 0,
                    lowTemp: 0,
                    feelsLike: 0,
                    humidity: 0,
                    uvIndex: 0,
                    windSpeedKph: 0,
                    aqi: 0,
                    condition: .cloudy,
                    hourly: [],
                    hasValidReading: false,
                    updatedAt: Date()
                )
            }
            store.saveAndReloadWidgets()

            let fresh = await WeatherService.fetchWeather(
                cityName: preset.name,
                latitude: preset.latitude,
                longitude: preset.longitude,
                fallback: store.weather
            )
            store.applyRefreshedRuntimeData(weather: fresh, weatherRequestedCity: preset.name)
            if store.weather.cityName == preset.name {
                statusText = fresh.hasValidReading
                    ? "已切换至 \(fresh.cityName) · \(fresh.temperature)°C (\(fresh.condition.labelCN))"
                    : "已切换至 \(fresh.cityName)（网络离线，暂无该地区实况）"
            }
            isFetchingWeather = false
        }
    }

    private func refreshCurrentWeather() {
        let cur = store.weather
        Task { @MainActor in
            isFetchingWeather = true
            let fresh = await WeatherService.fetchWeather(
                cityName: cur.cityName,
                latitude: cur.latitude,
                longitude: cur.longitude,
                fallback: cur
            )
            store.applyRefreshedRuntimeData(weather: fresh, weatherRequestedCity: cur.cityName)
            statusText = fresh.hasValidReading
                ? "已更新 \(fresh.cityName) 实况 · \(fresh.temperature)°C (\(fresh.condition.labelCN))"
                : "网络请求失败，暂未获取到实况数据"
            isFetchingWeather = false
        }
    }

    private func locateAndSelectCity() {
        Task { @MainActor in
            isFetchingWeather = true
            switch await WeatherService.resolveCurrentDeviceCity() {
            case .success(let preset):
                isFetchingWeather = false
                selectCity(preset)
            case .failure(let err):
                statusText = err.message
                isFetchingWeather = false
            }
        }
    }
}
