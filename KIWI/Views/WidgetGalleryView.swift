import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Full-Page Realistic iPhone Duo Hardware Stage (120fps Smooth Morph & Crease-Free OLED)

struct WidgetGalleryView: View {
    @EnvironmentObject private var store: KIWIStore
    @EnvironmentObject private var wallpaperManager: KIWIDeviceWallpaperManager
    @ObservedObject private var liveDeviceStatus = KIWILiveDeviceStatusMonitor.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.kiwiContentSize) private var envContentSize
    @Binding var wallpaperIndex: Int
    @Binding var selectedTab: KIWITab
    var formFactor: ResolvedDuoFormFactor = .foldedOuter

    // Local fast-animating stage state (decoupled from TabView & disk I/O for instant 120fps response)
    @State private var localPosture: iPhoneDuoPosture = .auto
    @State private var didSyncInitialPosture: Bool = false
    @State private var hasSettledInitialLayout: Bool = false
    @State private var lastObservedForm: ResolvedDuoFormFactor? = nil
    @State private var lastViewportWidth: CGFloat = 0
    @State private var showLockScreenInsideDuo: Bool = false
    @State private var zoomUnfolded1to1: Bool = false
    @State private var isUnfoldedFullscreen: Bool = false
    @State private var unfoldedLeftLastScrollY: CGFloat = 0
    @State private var unfoldedRightLastScrollY: CGFloat = 0
    @State private var hingeYawPulse: Double = 0
    @State private var hingePitchPulse: Double = 0
    @State private var bookFoldAngle: Double = 0
    @State private var flexFoldAngle: Double = 0
    @State private var hingeSpineGlow: Double = 0
    @State private var hingeLeafShade: Double = 0
    @State private var unfoldAnimationTask: Task<Void, Never>? = nil

    @State private var syncedToast: Bool = false
    @State private var isSyncingNow: Bool = false
    @State private var statusBannerMessage: String? = nil
    @State private var statusBannerTask: Task<Void, Never>? = nil

    private var effectivePosture: iPhoneDuoPosture {
        didSyncInitialPosture ? localPosture : store.theme.duoPosture
    }

    private struct DuoStageMetrics {
        let availW: CGFloat
        let availH: CGFloat
        let isFlex: Bool
        let isUnfolded: Bool
        let isFolded: Bool
        let canonW: CGFloat
        let canonH: CGFloat
        let shouldPan1to1: Bool
        let fitScale: CGFloat

        var modelWidth: CGFloat { canonW * fitScale }
        var modelHeight: CGFloat { canonH * fitScale }
    }

    private func computeStageMetrics(stageSize: CGSize, currentForm: ResolvedDuoFormFactor) -> DuoStageMetrics {
        let isFlex = (!showLockScreenInsideDuo && currentForm == .tabletopFlex)
        let isUnfolded = (currentForm == .unfoldedBook && !isFlex)
        let isFolded = !isUnfolded && !isFlex
        let isWideViewport = (stageSize.width >= 560)

        // Lock strictly to real iPhone Duo hardware aspect ratios (never stretch or squash canonH!):
        // - Folded 5.4" outer display: 362 × 524 (~1 : 1.45 compact passport proportion)
        // - Unfolded 7.6" dual-page book: 740 × 524 (~1.41 : 1, exact 2× width at identical height)
        // - 90° Tabletop Flex stand: 548 × 516
        let canonW: CGFloat = isUnfolded ? 740 : (isFlex ? 548 : 362)
        let canonH: CGFloat = isFlex ? 516 : 524

        let horizMargin: CGFloat = isWideViewport ? 16 : 8
        let availW = max(240, stageSize.width - horizMargin * 2)
        let availH = max(280, stageSize.height - 8)

        let shouldPan1to1 = (isUnfolded && !showLockScreenInsideDuo && availW < 600 && zoomUnfolded1to1)
        let fitScale: CGFloat = shouldPan1to1
            ? min(1.04, availH / canonH)
            : min(1.48, min(availW / canonW, availH / canonH))

        return DuoStageMetrics(
            availW: availW,
            availH: availH,
            isFlex: isFlex,
            isUnfolded: isUnfolded,
            isFolded: isFolded,
            canonW: canonW,
            canonH: canonH,
            shouldPan1to1: shouldPan1to1,
            fitScale: fitScale
        )
    }

    @State private var showWeatherEditor: Bool = false
    @State private var showFolderQuickEditor: Bool = false
    @State private var showDotTextEditor: Bool = false
    @State private var showWallpaperSyncSheet: Bool = false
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
        switch effectivePosture {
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

    private func computeTitleLeadingDelta(
        viewportWidth: CGFloat,
        alignedStripWidth: CGFloat,
        isUnfoldedWide: Bool
    ) -> CGFloat {
        guard isUnfoldedWide, viewportWidth > 1 else { return 0 }
        let stripLeadingX = max(16, (viewportWidth - alignedStripWidth) * 0.5)
        // UINavigationBar leading margin (~20pt on regular horizontalSizeClass) + KIWIDotMatrixTitle visual 'K' inset (6.5pt)
        let navBarVisualLeadingX: CGFloat = 26.5
        return stripLeadingX - navBarVisualLeadingX
    }

    /// Pure read-only leading delta derived from parent `kiwiContentSize` (ZERO `@State` feedback loop into `ToolbarItem`!)
    private var derivedUnfoldedTitleLeadingDelta: CGFloat {
        let size = envContentSize
        guard size.width >= 560 else { return 0 }
        let currentForm = resolvedFormFactor(for: size)
        guard currentForm == .unfoldedBook else { return 0 }
        let stageH = max(280, size.height - 46)
        let metrics = computeStageMetrics(stageSize: CGSize(width: size.width, height: stageH), currentForm: currentForm)
        let maxStripW = max(240, size.width - 32)
        let alignedStripWidth: CGFloat = metrics.shouldPan1to1 ? maxStripW : min(maxStripW, metrics.modelWidth)
        return computeTitleLeadingDelta(
            viewportWidth: size.width,
            alignedStripWidth: alignedStripWidth,
            isUnfoldedWide: true
        )
    }

        var body: some View {
        GeometryReader { viewport in
            let currentForm = resolvedFormFactor(for: viewport.size)
            let showFullscreenStage = (currentForm == .unfoldedBook && !showLockScreenInsideDuo && isUnfoldedFullscreen)
            let topStripReserve: CGFloat = showFullscreenStage ? 8 : 46
            let stageHeight = max(280, viewport.size.height - topStripReserve)
            let stageSize = CGSize(width: viewport.size.width, height: stageHeight)
            let metrics = computeStageMetrics(stageSize: stageSize, currentForm: currentForm)
            let maxStripW = max(240, viewport.size.width - 32)
            let alignedStripWidth: CGFloat = metrics.shouldPan1to1
                ? maxStripW
                : min(maxStripW, metrics.modelWidth)

            VStack(alignment: .center, spacing: showFullscreenStage ? 0 : 8) {
                if !showFullscreenStage {
                    duoModeControlStrip(
                        viewportSize: viewport.size,
                        currentForm: currentForm,
                        stripWidth: alignedStripWidth
                    )
                    .frame(width: alignedStripWidth, height: 30)
                    .animation(
                        hasSettledInitialLayout ? .spring(response: 0.52, dampingFraction: 0.84) : nil,
                        value: alignedStripWidth
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                // Continuous Morphing iPhone Duo Hardware Stage
                ZStack(alignment: .top) {
                    duoMorphingHardwareStage(stageSize: stageSize, currentForm: currentForm, metrics: metrics)
                        .frame(width: stageSize.width, height: stageSize.height)
                        .environment(\.kiwiInsideDeviceStage, true)

                    if let statusBannerMessage {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(store.theme.resolvedAccentColor)
                            Text(statusBannerMessage)
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(Color.black.opacity(0.68))
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.7))
                        )
                        .padding(.top, 6)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                        .allowsHitTesting(false)
                    }
                }
                .frame(width: stageSize.width, height: stageSize.height)
            }
            .padding(.top, showFullscreenStage ? 2 : 4)
            .padding(.bottom, showFullscreenStage ? 2 : 6)
            .frame(width: viewport.size.width, height: viewport.size.height, alignment: .top)
            .onAppear {
                liveDeviceStatus.refreshNow()
                if !didSyncInitialPosture {
                    localPosture = store.theme.duoPosture
                    #if DEBUG
                    let args = ProcessInfo.processInfo.arguments
                    if let idx = args.firstIndex(of: "-kiwiPosture"), idx + 1 < args.count {
                        switch args[idx + 1].lowercased() {
                        case "unfolded", "book": localPosture = .unfoldedInner
                        case "folded", "outer": localPosture = .foldedOuter
                        case "flex", "stand": localPosture = .tabletopFlex
                        default: localPosture = .auto
                        }
                    }
                    if let idx = args.firstIndex(of: "-kiwiStyle"), idx + 1 < args.count {
                        switch args[idx + 1].lowercased() {
                        case "pure", "dotmatrixpure": store.applyGlobalStyle(.dotMatrixPure)
                        case "frosted", "frostedblur": store.applyGlobalStyle(.frostedBlur)
                        case "md3", "materialyou": store.applyGlobalStyle(.materialYou)
                        case "glass", "liquidglass": store.applyGlobalStyle(.liquidGlass)
                        default: break
                        }
                    }
                    #endif
                    didSyncInitialPosture = true
                }
                if viewport.size.width > 1 {
                    lastObservedForm = resolvedFormFactor(for: viewport.size)
                    lastViewportWidth = viewport.size.width
                    DispatchQueue.main.async {
                        hasSettledInitialLayout = true
                    }
                }
            }
            .onChange(of: viewport.size.width) { _, newWidth in
                guard newWidth > 1 else { return }
                if !hasSettledInitialLayout {
                    lastObservedForm = resolvedFormFactor(for: viewport.size)
                    lastViewportWidth = newWidth
                    DispatchQueue.main.async {
                        hasSettledInitialLayout = true
                    }
                }
            }
            .onChange(of: currentForm) { oldForm, newForm in
                guard viewport.size.width > 1 else { return }
                let isPhysical = lastViewportWidth > 1 && abs(viewport.size.width - lastViewportWidth) > 120
                lastViewportWidth = viewport.size.width
                // Reset unfolded fullscreen & scroll baselines cleanly on every posture switch
                // so the VERY FIRST unfold immediately responds to left/right vertical swipes!
                unfoldedLeftLastScrollY = 0
                unfoldedRightLastScrollY = 0
                if newForm != .unfoldedBook && isUnfoldedFullscreen {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        isUnfoldedFullscreen = false
                    }
                }
                guard hasSettledInitialLayout, let prev = lastObservedForm else {
                    lastObservedForm = newForm
                    return
                }
                guard prev != newForm, oldForm != newForm else { return }
                lastObservedForm = newForm
                playHingeMorphAnimation(from: oldForm, to: newForm, isPhysicalTransition: isPhysical)
            }
        }
        .toolbarVisibility(isUnfoldedFullscreen ? .hidden : .visible, for: .navigationBar, .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                let visualKInset: CGFloat = 6.5
                let delta = derivedUnfoldedTitleLeadingDelta
                let positivePad: CGFloat = min(max(0, delta), 220)
                let negativeShift: CGFloat = max(-visualKInset, min(0, delta))

                HStack(spacing: 0) {
                    KIWIDotMatrixTitle("KIWI", theme: store.theme)
                        .offset(x: negativeShift)
                }
                .padding(.leading, positivePad)
            }
            .kiwiNoGlassPill()

            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    cycleOrSyncWallpaper()
                } label: {
                    Image(systemName: store.theme.useDeviceWallpaper && wallpaperManager.hasSyncedWallpaper ? "photo" : "sparkles")
                }
                .contextMenu {
                    Button {
                        showWallpaperSyncSheet = true
                    } label: {
                        Label(
                            wallpaperManager.hasSyncedWallpaper ? "更换本机壁纸..." : "导入本机壁纸...",
                            systemImage: "photo.on.rectangle.angled"
                        )
                    }
                    if wallpaperManager.hasSyncedWallpaper {
                        Button(role: .destructive) {
                            wallpaperManager.clearWallpaper(store: store)
                            showStatusBanner("已清除本机壁纸")
                        } label: {
                            Label("清除本机壁纸", systemImage: "trash")
                        }
                    }
                }
                .accessibilityLabel("切换或同步本机壁纸")

                Button {
                    Task { @MainActor in
                        await performDecoupledSync()
                    }
                } label: {
                    // Single stable SF Symbol identity (no ProgressView swap!) avoids iOS 27 Liquid Glass toolbar giant-dot glitch
                    Image(systemName: syncedToast ? "checkmark" : "arrow.clockwise")
                        .symbolEffect(.rotate, options: .repeating, isActive: isSyncingNow)
                        .contentTransition(.symbolEffect(.replace))
                }
                .disabled(isSyncingNow)
                .accessibilityLabel("同步桌面")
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
        .sheet(isPresented: $showWallpaperSyncSheet) {
            DeviceWallpaperSyncSheet()
                .environmentObject(store)
                .environmentObject(wallpaperManager)
        }
    }

    @MainActor
    private func cycleOrSyncWallpaper() {
        let presetCount = SimulatedHomeWallpaper.presetNames.count
        if store.theme.useDeviceWallpaper && wallpaperManager.hasSyncedWallpaper {
            store.theme.useDeviceWallpaper = false
            wallpaperIndex = 0
            store.theme.wallpaperRevision &+= 1
            store.saveHostPreferencesAsync()
            showStatusBanner("壁纸：\(SimulatedHomeWallpaper.presetNames[0])")
            return
        }

        let nextIdx = wallpaperIndex + 1
        if nextIdx >= presetCount {
            wallpaperManager.loadCachedIfNeeded()
            if wallpaperManager.hasSyncedWallpaper {
                store.theme.useDeviceWallpaper = true
                store.theme.wallpaperRevision &+= 1
                store.saveHostPreferencesAsync()
                showStatusBanner("壁纸：本机同步壁纸")
            } else {
                showWallpaperSyncSheet = true
            }
        } else {
            store.theme.useDeviceWallpaper = false
            wallpaperIndex = nextIdx
            store.theme.wallpaperRevision &+= 1
            store.saveHostPreferencesAsync()
            showStatusBanner("壁纸：\(SimulatedHomeWallpaper.presetNames[nextIdx])")
        }
    }

    @MainActor
    private func showStatusBanner(_ message: String) {
        statusBannerTask?.cancel()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            statusBannerMessage = message
        }
        statusBannerTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                statusBannerMessage = nil
            }
        }
    }

    // MARK: - True Foldable Dual-Leaf 3D Book-Unfold & Flex-Fold Transition Engine (Zero-DrawingGroup, 120fps Safe!)

    @MainActor
    private func playHingeMorphAnimation(
        from oldForm: ResolvedDuoFormFactor,
        to newForm: ResolvedDuoFormFactor,
        isPhysicalTransition: Bool = false
    ) {
        unfoldAnimationTask?.cancel()

        let isOpeningBook = (newForm == .unfoldedBook && oldForm == .foldedOuter)

        // 1. Pre-seed physical foldable leaf starting keyframe with zero implicit animation
        var noAnimTx = Transaction(animation: nil)
        noAnimTx.disablesAnimations = true
        withTransaction(noAnimTx) {
            if isOpeningBook {
                #if canImport(UIKit)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                #endif
                bookFoldAngle = isPhysicalTransition ? 58 : 50
                flexFoldAngle = 0
                hingeYawPulse = -14
                hingePitchPulse = 0
                hingeSpineGlow = 1.0
                hingeLeafShade = 1.0
            } else if newForm == .foldedOuter && oldForm == .unfoldedBook {
                #if canImport(UIKit)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                #endif
                bookFoldAngle = 36
                flexFoldAngle = 0
                hingeYawPulse = 18
                hingePitchPulse = 0
                hingeSpineGlow = 0.85
                hingeLeafShade = 0.65
            } else if newForm == .tabletopFlex || oldForm == .tabletopFlex {
                bookFoldAngle = 0
                flexFoldAngle = (newForm == .tabletopFlex) ? 46 : 36
                hingeYawPulse = 0
                hingePitchPulse = (newForm == .tabletopFlex) ? 16 : -14
                hingeSpineGlow = 0.85
                hingeLeafShade = 0.70
            } else {
                bookFoldAngle = 28
                flexFoldAngle = 0
                hingeYawPulse = -10
                hingePitchPulse = 0
                hingeSpineGlow = 0.60
                hingeLeafShade = 0.45
            }
        }

        // 2. After brief wake-up beat (60ms on hardware outer->inner unfold, 16ms on tap),
        //    spring open smoothly into flat 180° crease-free posture!
        let leadDelayNs: UInt64 = isPhysicalTransition ? 60_000_000 : 16_000_000

        unfoldAnimationTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: leadDelayNs)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: isOpeningBook ? 0.78 : 0.58, dampingFraction: isOpeningBook ? 0.78 : 0.82)) {
                bookFoldAngle = 0
                flexFoldAngle = 0
                hingeYawPulse = 0
                hingePitchPulse = 0
                hingeLeafShade = 0
            }
            withAnimation(.easeOut(duration: isOpeningBook ? 0.82 : 0.56)) {
                hingeSpineGlow = 0
            }
        }
    }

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

        withAnimation(.spring(response: 0.62, dampingFraction: 0.80)) {
            showLockScreenInsideDuo = false
            didSyncInitialPosture = true
            localPosture = newPosture
        }
        if oldForm == nextForm && showLockScreenInsideDuo {
            hingeYawPulse = 10
            withAnimation(.spring(response: 0.44, dampingFraction: 0.82)) {
                hingeYawPulse = 0
            }
        }

        // Persist asynchronously off the animation frame without triggering redundant TabView rebuilds
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 520_000_000)
            if store.theme.duoPosture != localPosture {
                store.theme.duoPosture = localPosture
                store.saveHostPreferencesAsync()
            }
        }
    }

    private func toggleLockScreenSmoothly() {
        hingeYawPulse = showLockScreenInsideDuo ? -10 : 10
        withAnimation(.spring(response: 0.44, dampingFraction: 0.82)) {
            isUnfoldedFullscreen = false
            showLockScreenInsideDuo.toggle()
            hingeYawPulse = 0
        }
    }

    /// Synchronizes vertical scroll gestures from BOTH the Left and Right unfolded dual-screen columns
    /// so swiping up/down on the left side immediately toggles immersive fullscreen even on the very first unfold.
    private func handleUnfoldedColumnScroll(isLeftColumn: Bool, newY: CGFloat) {
        let prevY = isLeftColumn ? unfoldedLeftLastScrollY : unfoldedRightLastScrollY
        let delta = newY - prevY
        if isLeftColumn {
            unfoldedLeftLastScrollY = newY
        } else {
            unfoldedRightLastScrollY = newY
        }
        guard !showLockScreenInsideDuo else { return }

        if newY <= 4 {
            if isUnfoldedFullscreen {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                    isUnfoldedFullscreen = false
                }
            }
            return
        }

        if delta > 8 && newY > 18 && !isUnfoldedFullscreen {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                isUnfoldedFullscreen = true
            }
        } else if delta < -10 && isUnfoldedFullscreen {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                isUnfoldedFullscreen = false
            }
        }
    }

    // MARK: - Top Mode & Quick-Style Switcher Strip (Flush-Aligned to KIWI Title & Duo Model)

    @ViewBuilder
    private func duoModeControlStrip(
        viewportSize: CGSize,
        currentForm: ResolvedDuoFormFactor,
        stripWidth: CGFloat
    ) -> some View {
        let splitWide = (stripWidth >= 696)
        if splitWide {
            duoModeControlButtonsRow(
                viewportSize: viewportSize,
                currentForm: currentForm,
                splitWithSpacer: true
            )
            .frame(width: stripWidth, height: 30, alignment: .leading)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                duoModeControlButtonsRow(
                    viewportSize: viewportSize,
                    currentForm: currentForm,
                    splitWithSpacer: false
                )
                .padding(.trailing, 14)
                .frame(minWidth: stripWidth, alignment: .leading)
            }
            .frame(width: stripWidth, height: 30)
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0.0),
                        .init(color: .black, location: 0.92),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
    }

    private func duoModeControlButtonsRow(
        viewportSize: CGSize,
        currentForm: ResolvedDuoFormFactor,
        splitWithSpacer: Bool
    ) -> some View {
        let hPad: CGFloat = splitWithSpacer ? 10 : 8.5
        return HStack(spacing: splitWithSpacer ? 6 : 5) {
            ForEach(iPhoneDuoPosture.allCases) { pos in
                let active = (!showLockScreenInsideDuo && effectivePosture == pos)
                Button {
                    switchPostureSmoothly(to: pos, viewportSize: viewportSize)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: pos.symbolName)
                            .font(.system(size: 10.5, weight: .semibold))
                            .frame(width: 12, height: 12)
                        Text(pos.displayName)
                            .font(.system(size: 11, weight: active ? .bold : .medium, design: .rounded))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, hPad)
                    .frame(height: 28)
                    .background(Capsule().fill(active ? store.theme.accent.primaryColor : Color.white.opacity(0.08)))
                    .overlay(Capsule().strokeBorder(active ? Color.clear : Color.white.opacity(0.14), lineWidth: 0.7))
                    .foregroundStyle(active ? Color.black : Color.white.opacity(0.86))
                }
                .buttonStyle(.plain)
            }

            Button {
                toggleLockScreenSmoothly()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "lock.iphone")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 12, height: 12)
                    Text("锁屏组件")
                        .font(.system(size: 11, weight: showLockScreenInsideDuo ? .bold : .medium, design: .rounded))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, hPad)
                .frame(height: 28)
                .background(Capsule().fill(showLockScreenInsideDuo ? store.theme.accent.primaryColor : Color.white.opacity(0.08)))
                .overlay(Capsule().strokeBorder(showLockScreenInsideDuo ? Color.clear : Color.white.opacity(0.14), lineWidth: 0.7))
                .foregroundStyle(showLockScreenInsideDuo ? Color.black : Color.white.opacity(0.86))
            }
            .buttonStyle(.plain)

            if splitWithSpacer {
                Spacer(minLength: 8)
            }

            Button {
                let all = KIWIVisualStyle.allCases
                let idx = all.firstIndex(of: store.theme.style) ?? 0
                let next = all[(idx + 1) % all.count]
                withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                    store.applyGlobalStyle(next)
                }
                showStatusBanner("风格：\(next.shortName)")
            } label: {
                HStack(spacing: 4) {
                    Image("StudioTabIcon")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 12, height: 12)
                    Text(store.theme.style.shortName)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Capsule().fill(Color.white.opacity(0.08)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.7))
                .foregroundStyle(.white.opacity(0.86))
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
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 12, height: 12)
                    Text(store.theme.combinePlatformsInOneCard ? "同屏额度" : "独立分卡")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Capsule().fill(Color.white.opacity(0.08)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.7))
                .foregroundStyle(.white.opacity(0.86))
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
                            .font(.system(size: 10.5, weight: .bold))
                            .frame(width: 12, height: 12)
                        Text(zoomUnfolded1to1 ? "全景双屏" : "1:1 滑动双屏")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Capsule().fill(Color.white))
                    .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Unified Continuous Morphing iPhone Duo Hardware Stage (Single Persistent Hierarchy — Zero DrawingGroup!)

    @ViewBuilder
    private func foldableChassisStage(
        canonW: CGFloat,
        canonH: CGFloat,
        isFolded: Bool,
        isFlex: Bool,
        screenKey: ScreenStageKey,
        fitScale: CGFloat
    ) -> some View {
        let foldWidthCos = max(0.56, CGFloat(cos(bookFoldAngle * .pi / 180.0)))
        let foldHeightCos = max(0.68, CGFloat(cos(flexFoldAngle * .pi / 180.0)))

        unifiedDuoChassis(
            canonW: canonW,
            canonH: canonH,
            isFolded: isFolded,
            isFlex: isFlex,
            screenKey: screenKey
        )
        .scaleEffect(
            x: isFlex ? 1.0 : foldWidthCos,
            y: isFlex ? foldHeightCos : (0.95 + 0.05 * foldWidthCos),
            anchor: .center
        )
        .rotation3DEffect(
            .degrees(hingeYawPulse),
            axis: (x: 0, y: 1, z: 0),
            anchor: isFolded ? .leading : .center,
            perspective: 0.48
        )
        .rotation3DEffect(
            .degrees(hingePitchPulse),
            axis: (x: 1, y: 0, z: 0),
            anchor: .center,
            perspective: 0.50
        )
        .scaleEffect(fitScale)
        .frame(width: canonW * fitScale, height: canonH * fitScale)
    }

    @ViewBuilder
    private func duoMorphingHardwareStage(
        stageSize: CGSize,
        currentForm: ResolvedDuoFormFactor,
        metrics: DuoStageMetrics
    ) -> some View {
        let availW = metrics.availW
        let availH = metrics.availH
        let isFlex = metrics.isFlex
        let isUnfolded = metrics.isUnfolded
        let isFolded = metrics.isFolded
        let canonW = metrics.canonW
        let canonH = metrics.canonH
        let shouldPan1to1 = metrics.shouldPan1to1
        let fitScale = metrics.fitScale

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
            let foldWidthCos = max(0.38, CGFloat(cos(bookFoldAngle * .pi / 180.0)))
            VStack(spacing: 10) {
                Spacer(minLength: 0)

                ZStack {
                    // Lightweight radial floor glow (expands organically as the two leaves open!)
                    Ellipse()
                        .fill(
                            RadialGradient(
                                colors: [store.theme.accent.primaryColor.opacity(0.22 + 0.14 * hingeSpineGlow), .clear],
                                center: .center,
                                startRadius: 4,
                                endRadius: max(90, canonW * fitScale * 0.44)
                            )
                        )
                        .frame(width: max(180, canonW * fitScale * 0.88 * foldWidthCos), height: 54)
                        .offset(y: (canonH * fitScale) * 0.44)
                        .allowsHitTesting(false)

                    foldableChassisStage(
                        canonW: canonW,
                        canonH: canonH,
                        isFolded: isFolded,
                        isFlex: isFlex,
                        screenKey: activeScreenKey,
                        fitScale: fitScale
                    )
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

            // Internal Seamless Crease-Free OLED Viewport (Crisp Device Wallpaper Inside Model!)
            ZStack {
                DuoFastGPUWallpaper(
                    presetIndex: wallpaperIndex,
                    useDeviceWallpaper: store.theme.useDeviceWallpaper,
                    crispDeviceWallpaper: wallpaperManager.crispImage,
                    screenSize: CGSize(width: screenW, height: screenH),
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

                // Authentic iPhone Duo Front Camera Punch-Hole (Shown ONLY on Folded 5.4" Outer Display;
                // Hidden on Unfolded Dual-Screen! Diameter 14.0pt matches duoMini5GBadge inner circle 1:1.)
                if isFolded {
                    VStack {
                        HStack {
                            Spacer()
                            duoRightCameraPunchHole(diameter: 14.0)
                                .padding(.top, 11.0)
                                .padding(.trailing, 12.0)
                        }
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }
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

    private func duoRightCameraPunchHole(diameter: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.015, green: 0.018, blue: 0.028))
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.09, green: 0.16, blue: 0.32),
                            Color(red: 0.03, green: 0.05, blue: 0.11),
                            Color(red: 0.01, green: 0.015, blue: 0.025)
                        ],
                        center: .center,
                        startRadius: 0.5,
                        endRadius: diameter * 0.34
                    )
                )
                .frame(width: diameter * 0.56, height: diameter * 0.56)
            Circle()
                .fill(Color.white.opacity(0.45))
                .frame(width: max(1.6, diameter * 0.14), height: max(1.6, diameter * 0.14))
                .offset(x: -diameter * 0.11, y: -diameter * 0.11)
            Circle()
                .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8)
        }
        .frame(width: diameter, height: diameter)
    }

    // MARK: - 1. Folded 5.4" Screen Content

    private func foldedScreenWidgetCanvas(screenWidth: CGFloat, screenHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    Text(CalendarService.clockTimeString(for: ctx.date))
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                duoMini5GBadge
                    .padding(.trailing, 20)
            }
            .padding(.horizontal, 16)
            .padding(.top, 7.5)
            .padding(.bottom, 6)

            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 12) {
                    canonicalClockPairRow(smallSize: 150, spacing: 12)
                    canonicalQuotaCardsSection(cardWidth: 312)
                    canonicalNowPlayingCard(cardWidth: 312, height: 138)
                    canonicalAIPricingCard(cardWidth: 312, height: 134)
                    canonicalDotTextAndBatteryRow(smallSize: 150, spacing: 12)
                    canonicalWorkTimerCard(cardWidth: 312, height: 140)
                    canonicalLargeFolderCard(cardWidth: 312, height: 298)
                    canonicalUtilityPairRow(smallSize: 150, spacing: 12)
                    canonicalCountdownCalendarRow(smallSize: 150, spacing: 12)
                    canonicalCircularClockAndDayCalendarRow(smallSize: 150, spacing: 12)
                    canonicalMonthCalendarAndTodoRow(smallSize: 150, spacing: 12)

                    Button {
                        toggleLockScreenSmoothly()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "lock.iphone")
                                .font(.system(size: 11, weight: .semibold))
                            Text("切换预览 Duo 锁屏小组件 & 下班倒计时")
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
                // LEFT PAGE (308pt canonical widget column — swings from center book spine!)
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        canonicalQuotaCardsSection(cardWidth: 308)
                        canonicalAIPricingCard(cardWidth: 308, height: 134)
                        canonicalWorkTimerCard(cardWidth: 308, height: 138)
                        canonicalDotTextAndBatteryRow(smallSize: 148, spacing: 12)
                        canonicalCountdownCalendarRow(smallSize: 148, spacing: 12)
                        canonicalMonthCalendarAndTodoRow(smallSize: 148, spacing: 12)
                    }
                    .padding(.leading, 16)
                    .padding(.trailing, 8)
                    .padding(.top, 16)
                    .padding(.bottom, 30)
                }
                .onScrollGeometryChange(for: CGFloat.self) { geo in
                    geo.contentOffset.y + geo.contentInsets.top
                } action: { _, newY in
                    handleUnfoldedColumnScroll(isLeftColumn: true, newY: newY)
                }
                .frame(width: 332)
                .overlay {
                    if hingeLeafShade > 0.005 {
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(0.07 * hingeLeafShade), location: 0.0),
                                .init(color: .clear, location: 0.50),
                                .init(color: Color.black.opacity(0.32 * hingeLeafShade), location: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .allowsHitTesting(false)
                    }
                }
                .rotation3DEffect(
                    .degrees(bookFoldAngle * 0.50),
                    axis: (x: 0, y: 1, z: 0),
                    anchor: .trailing,
                    perspective: 0.42
                )

                Spacer().frame(width: 12)

                // RIGHT PAGE + FAR-RIGHT VERTICAL RAIL (swings symmetrically from center book spine!)
                HStack(alignment: .top, spacing: 0) {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 12) {
                            canonicalClockPairRow(smallSize: 148, spacing: 12)
                            canonicalNowPlayingCard(cardWidth: 308, height: 138)
                            canonicalLargeFolderCard(cardWidth: 308, height: 294)
                            canonicalUtilityPairRow(smallSize: 148, spacing: 12)
                            canonicalCircularClockAndDayCalendarRow(smallSize: 148, spacing: 12)
                        }
                        .padding(.leading, 8)
                        .padding(.trailing, 10)
                        .padding(.top, 16)
                        .padding(.bottom, 30)
                    }
                    .onScrollGeometryChange(for: CGFloat.self) { geo in
                        geo.contentOffset.y + geo.contentInsets.top
                    } action: { _, newY in
                        handleUnfoldedColumnScroll(isLeftColumn: false, newY: newY)
                    }
                    .frame(width: 326)

                    // FAR-RIGHT iPhone Duo VERTICAL STATUS & DOCK RAIL (50pt)
                    duoUnfoldedRightVerticalRail(height: screenHeight)
                        .frame(width: 50)
                }
                .overlay {
                    if hingeLeafShade > 0.005 {
                        LinearGradient(
                            stops: [
                                .init(color: Color.black.opacity(0.38 * hingeLeafShade), location: 0.0),
                                .init(color: Color.black.opacity(0.12 * hingeLeafShade), location: 0.48),
                                .init(color: Color.white.opacity(0.12 * hingeLeafShade), location: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .allowsHitTesting(false)
                    }
                }
                .rotation3DEffect(
                    .degrees(-bookFoldAngle * 0.50),
                    axis: (x: 0, y: 1, z: 0),
                    anchor: .leading,
                    perspective: 0.42
                )
            }
            .frame(width: screenWidth, height: screenHeight)

            // Center titanium hinge specular light band catching light as both OLED halves flatten open
            if hingeSpineGlow > 0.005 {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: Color.black.opacity(0.34 * hingeSpineGlow), location: 0.42),
                        .init(color: Color.white.opacity(0.46 * hingeSpineGlow), location: 0.50),
                        .init(color: store.theme.accent.primaryColor.opacity(0.34 * hingeSpineGlow), location: 0.55),
                        .init(color: Color.black.opacity(0.22 * hingeSpineGlow), location: 0.62),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 44, height: screenHeight)
                .allowsHitTesting(false)
            }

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
                    Text(CalendarService.clockTimeString(for: ctx.date))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    duoLarge5GRingBadge
                }
            }
            .padding(.top, 22)

            // Equal flexible spacers above & below position the authentic iPhone Duo Vertical Rail
            // icons directly below the battery/signal ring in native circular Liquid Glass style.
            Spacer(minLength: 0)

            VStack(spacing: 9) {
                duoMiniTabRailIcon(assetName: "DuoTabIcon", isActive: true) {
                    selectedTab = .gallery
                }
                duoMiniTabRailIcon(assetName: "FolderTabIcon", isActive: false) {
                    selectedTab = .folders
                }
                duoMiniTabRailIcon(assetName: "QuotaTabIcon", isActive: false) {
                    selectedTab = .quota
                }
                duoMiniTabRailIcon(assetName: "StudioTabIcon", isActive: false) {
                    selectedTab = .studio
                }
                duoMiniTabRailIcon(assetName: "CountdownTabIcon", isActive: false) {
                    selectedTab = .tools
                }
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 4.5)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.08))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75))
            )

            Spacer(minLength: 0)

            Button {
                store.isPresentingDeskHUD = true
            } label: {
                Circle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 28, height: 28)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.20), lineWidth: 0.7))
                    .overlay {
                        Image(systemName: "display")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("进入全屏副屏舱")
            .padding(.bottom, 14)
        }
        .frame(height: height)
    }

    private func duoMiniTabRailIcon(assetName: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(isActive ? store.theme.accent.primaryColor.opacity(0.24) : Color.white.opacity(0.07))
                .frame(width: 29, height: 29)
                .overlay(
                    Circle()
                        .strokeBorder(
                            isActive ? store.theme.accent.primaryColor.opacity(0.62) : Color.white.opacity(0.16),
                            lineWidth: 0.75
                        )
                )
                .overlay {
                    Image(assetName)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 14.5, height: 14.5)
                        .foregroundStyle(isActive ? store.theme.accent.primaryColor : Color.white.opacity(0.88))
                }
        }
        .buttonStyle(.plain)
    }

    private var effectiveLiveBatteryLevel: Double {
        if liveDeviceStatus.hasLiveBatteryReading {
            return liveDeviceStatus.batteryLevel
        }
        return store.telemetry.batteryLevel
    }

    private var effectiveLiveIsCharging: Bool {
        if liveDeviceStatus.hasLiveBatteryReading {
            return liveDeviceStatus.isCharging
        }
        return store.telemetry.isCharging
    }

    /// Unified iOS 27 / iPhone Duo system battery + live signal strength & network ring badge
    /// shared identically by both Folded 5.4" Outer Display and Unfolded 7.6" Dual Display.
    /// Matches real iPhone Duo hardware status ring across ALL states:
    /// - Wi-Fi: open-bottom C-arc + Wi-Fi icon inside + 4 curved cellular signal dots at the 6 o'clock gap
    /// - Cellular Data (5G/4G/3G/2G): open-bottom C-arc + variable cellular bars inside + `5G`/`4G` straddling the gap
    /// - Cellular Voice Only (Wi-Fi & Data off): open-bottom C-arc + variable cellular bars inside + clean empty gap
    /// - Offline (No Service / Airplane): open-bottom C-arc + dimmed signal icon + clean empty gap
    private func duo5GBatteryRingBadge(diameter: CGFloat) -> some View {
        let rawPct = min(max(effectiveLiveBatteryLevel, 0.0), 1.0)
        let pct = CGFloat(max(rawPct, 0.02))
        let charging = effectiveLiveIsCharging
        let net = liveDeviceStatus.networkKind
        let signalVal = min(max(liveDeviceStatus.signalStrength, 0.0), 1.0)
        let cellSignalVal = min(max(liveDeviceStatus.cellularSignalStrength, 0.0), 1.0)
        let scale = diameter / 28.0
        let ringWidth = max(1.9, 2.6 * scale)
        let ringRadius = (diameter - ringWidth) * 0.5
        let isWiFi = (net == .wifi)
        let gapTrim: CGFloat = 0.145
        let arcSpan: CGFloat = 1.0 - gapTrim * 2.0
        let gapLabel = net.badgeGapText
        let font5GSize: CGFloat = (gapLabel.count >= 4 ? 6.2 : 7.4) * scale
        let activeRingColor: Color = {
            if charging {
                return Color(red: 0.26, green: 0.90, blue: 0.52)
            }
            if rawPct <= 0.20 {
                return Color(red: 1.0, green: 0.36, blue: 0.33)
            }
            return Color.white.opacity(0.96)
        }()
        let litCellularDots: Int = {
            if cellSignalVal <= 0.01 { return 0 }
            if cellSignalVal <= 0.25 { return 1 }
            if cellSignalVal <= 0.50 { return 2 }
            if cellSignalVal <= 0.75 { return 3 }
            return 4
        }()

        return ZStack {
            // Open-bottom C-arc battery track & active fill (always open at 6 o'clock on real iPhone Duo)
            Circle()
                .inset(by: ringWidth * 0.5)
                .trim(from: gapTrim, to: 1.0 - gapTrim)
                .stroke(Color.white.opacity(0.22), style: StrokeStyle(lineWidth: ringWidth, lineCap: .round))
                .rotationEffect(.degrees(90))
            Circle()
                .inset(by: ringWidth * 0.5)
                .trim(from: gapTrim, to: gapTrim + arcSpan * pct)
                .stroke(activeRingColor, style: StrokeStyle(lineWidth: ringWidth, lineCap: .round))
                .rotationEffect(.degrees(90))

            // Center live signal icon
            if net.isOffline {
                Image(systemName: "cellularbars", variableValue: 0.0)
                    .font(.system(size: 10.4 * scale, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.36))
                    .offset(y: -ringRadius * 0.05)
            } else {
                Image(systemName: net.badgeSymbolName, variableValue: signalVal)
                    .font(.system(size: (isWiFi ? 10.2 : 10.6) * scale, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(y: -ringRadius * 0.06)
            }

            // 6 o'clock gap indicator:
            // - On Wi-Fi: 4 subtle curved cellular signal dots matching real iPhone Duo
            // - On 5G/4G/3G/2G/LAN: network generation label straddling the gap
            // - On Cellular-No-Data or Offline: clean empty gap (no "无网" clutter)
            if isWiFi {
                let dotSize = max(1.6, 2.25 * scale)
                let xOffsets: [CGFloat] = [-4.2, -1.4, 1.4, 4.2]
                let yCurveOffsets: [CGFloat] = [-0.85, 0.0, 0.0, -0.85]
                ZStack {
                    ForEach(0..<4, id: \.self) { idx in
                        Circle()
                            .fill(idx < litCellularDots ? Color.white.opacity(0.95) : Color.white.opacity(0.32))
                            .frame(width: dotSize, height: dotSize)
                            .offset(x: xOffsets[idx] * scale, y: yCurveOffsets[idx] * scale)
                    }
                }
                .offset(y: ringRadius * 0.95)
            } else if !gapLabel.isEmpty {
                HStack(spacing: 1.0 * scale) {
                    Text(gapLabel)
                        .font(.system(size: font5GSize, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.96))
                        .lineLimit(1)
                        .fixedSize()
                }
                .offset(y: ringRadius * 0.92 - font5GSize * 0.02)
            }
        }
        .frame(width: diameter, height: diameter)
    }

    private var duoMini5GBadge: some View {
        duo5GBatteryRingBadge(diameter: 21)
    }

    private var duoLarge5GRingBadge: some View {
        duo5GBatteryRingBadge(diameter: 30)
    }

    // MARK: - 3. 90° Tabletop Flex Screen Content (Clean Upper HUD + Lower Touch Deck)

    private func flexScreenWidgetCanvas(screenWidth: CGFloat, screenHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            // Upper HUD Half (tilts cleanly along horizontal flex seam)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    canonicalClockPairRow(smallSize: 148, spacing: 12)
                    canonicalWeatherSingleCard(smallSize: 148)
                    canonicalSystemSingleCard(smallSize: 148)
                }
                .padding(.horizontal, 16)
                .padding(.top, 22)
                .padding(.bottom, 10)
            }
            .frame(height: 184)
            .rotation3DEffect(
                .degrees(-flexFoldAngle * 0.48),
                axis: (x: 1, y: 0, z: 0),
                anchor: .bottom,
                perspective: 0.42
            )

            // Subtle non-crease flex posture divider tag
            HStack(spacing: 10) {
                Rectangle()
                    .fill(Color.white.opacity(0.10 + 0.35 * hingeSpineGlow))
                    .frame(height: 0.8)
                Text("90° DESK STAND · UPPER HUD / LOWER DECK")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.42 + 0.35 * hingeSpineGlow))
                    .fixedSize()
                Rectangle()
                    .fill(Color.white.opacity(0.10 + 0.35 * hingeSpineGlow))
                    .frame(height: 0.8)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 4)

            // Lower Touch Deck Half
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 12) {
                    Button {
                        store.deskHUD.posture = .tabletopFlex
                        store.isPresentingDeskHUD = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.black.opacity(0.92))
                            Text("开启全屏沉浸副屏舱 · 支持 90° 悬停 / 帐篷 / 书本模式")
                                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.black.opacity(0.92))
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color.black.opacity(0.75))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9.5)
                        .frame(width: 484)
                        .background(Capsule().fill(store.theme.resolvedAccentColor))
                    }
                    .buttonStyle(.plain)

                    HStack(alignment: .top, spacing: 12) {
                        canonicalWorkTimerCard(cardWidth: 324, height: 148)
                        minimalBatteryCard(side: 148)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        canonicalNowPlayingCard(cardWidth: 324, height: 142)
                        canonicalAIPricingSmallCard(side: 148)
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
            .rotation3DEffect(
                .degrees(flexFoldAngle * 0.48),
                axis: (x: 1, y: 0, z: 0),
                anchor: .top,
                perspective: 0.42
            )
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
        let liveBatLevel = effectiveLiveBatteryLevel
        let liveCharging = effectiveLiveIsCharging
        let batPct = Int((min(max(liveBatLevel, 0), 1) * 100).rounded())
        let cpuPct = Int((store.telemetry.cpuUsage * 100).rounded())
        let ramPct = Int((store.telemetry.memoryUsage * 100).rounded())
        let firstQuota = enabledPlatforms.first
        let isCounting = store.workTimer.isActivelyCounting()
        let batSym = lockBatterySymbolName(level: liveBatLevel, isCharging: liveCharging)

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
                    isCharging: liveCharging,
                    progress: min(max(liveBatLevel, 0), 1)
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
                    let finishedNow = store.workTimer.isFinished(at: ctx.date)
                    let pct = store.workTimer.progressFraction(at: ctx.date)
                    let pctInt = finishedNow ? 100 : (activeNow ? min(99, Int((pct * 100).rounded(.down))) : 0)
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            if activeNow, let endText = store.workTimer.endClockText {
                                HStack {
                                    Text("下班 \(endText)")
                                        .font(.system(size: 17, weight: .bold, design: .monospaced))
                                    Spacer()
                                    Text("\(pctInt)%")
                                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.86))
                                }
                                .foregroundStyle(.white)
                                ProgressView(value: pct)
                                    .tint(.white)
                            } else if finishedNow {
                                HStack {
                                    Label("已到下班时间", systemImage: "checkmark.circle.fill")
                                        .font(.system(size: 14, weight: .bold, design: .rounded))
                                    Spacer()
                                    Text("100%")
                                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                                }
                                .foregroundStyle(.white)
                                ProgressView(value: 1.0)
                                    .tint(.white)
                            } else {
                                HStack(spacing: 6) {
                                    Image(systemName: "play.circle.fill")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.9))
                                    Text("下班倒计时")
                                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Text("0%")
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.65))
                                }
                                ProgressView(value: 0.0)
                                    .tint(.white.opacity(0.45))
                            }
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
                        Text(isCounting ? (store.workTimer.endClockText.map { "下班 \($0)" } ?? "计时中") : "下班倒计时")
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
        let liveBatLevel = effectiveLiveBatteryLevel
        let liveCharging = effectiveLiveIsCharging
        let batPct = Int((min(max(liveBatLevel, 0), 1) * 100).rounded())
        let cpuPct = Int((store.telemetry.cpuUsage * 100).rounded())
        let ramPct = Int((store.telemetry.memoryUsage * 100).rounded())
        let isCounting = store.workTimer.isActivelyCounting()
        let batSym = lockBatterySymbolName(level: liveBatLevel, isCharging: liveCharging)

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
                        isCharging: liveCharging,
                        progress: min(max(liveBatLevel, 0), 1)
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
                    let finishedNow = store.workTimer.isFinished(at: ctx.date)
                    let pct = store.workTimer.progressFraction(at: ctx.date)
                    let pctInt = finishedNow ? 100 : (activeNow ? min(99, Int((pct * 100).rounded(.down))) : 0)
                    VStack(alignment: .leading, spacing: 6) {
                        if activeNow, let endText = store.workTimer.endClockText {
                            HStack {
                                Text("下班 \(endText)")
                                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                                Spacer()
                                Text("\(pctInt)%")
                                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.86))
                            }
                            .foregroundStyle(.white)
                            ProgressView(value: pct)
                                .tint(.white)
                        } else if finishedNow {
                            HStack {
                                Label("已到下班时间", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 16, weight: .bold, design: .rounded))
                                Spacer()
                                Text("100%")
                                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                            }
                            .foregroundStyle(.white)
                            ProgressView(value: 1.0)
                                .tint(.white)
                        } else {
                            HStack(spacing: 7) {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.92))
                                Text("下班倒计时")
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("0%")
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                            ProgressView(value: 0.0)
                                .tint(.white.opacity(0.45))
                        }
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
                            isCounting ? (store.workTimer.endClockText.map { "下班 \($0)" } ?? "计时中") : "下班倒计时",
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
        var liveTelemetry = store.telemetry
        liveTelemetry.batteryLevel = effectiveLiveBatteryLevel
        liveTelemetry.isCharging = effectiveLiveIsCharging
        return KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
            MinimalBatteryContentView(
                telemetry: liveTelemetry,
                theme: store.theme,
                size: .small
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: side, height: side)
        .onTapGesture { selectedTab = .studio }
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

    private func canonicalNowPlayingCard(cardWidth: CGFloat, height: CGFloat) -> some View {
        let isPlaying = store.nowPlaying.effectiveIsPlaying
        return TimelineView(.periodic(from: .now, by: isPlaying ? 0.14 : 30.0)) { context in
            let liveRadians = isPlaying
                ? (context.date.timeIntervalSinceReferenceDate * 1.65).truncatingRemainder(dividingBy: .pi * 2.0)
                : Double(store.nowPlaying.reelPhaseStep) * (.pi / 4.0)
            KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                NowPlayingMatrixContentView(
                    nowPlaying: store.nowPlaying,
                    theme: store.theme,
                    size: .medium,
                    liveReelRadiansOverride: liveRadians,
                    now: context.date
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: cardWidth, height: height)
            .onTapGesture {
                store.pendingQuickAction = "musicCassette"
                selectedTab = .studio
            }
        }
    }

    private func canonicalAIPricingCard(cardWidth: CGFloat, height: CGFloat) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
            AIPricingMatrixContentView(
                pricing: store.aiPricing,
                theme: store.theme,
                size: .medium
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: cardWidth, height: height)
        .onTapGesture {
            store.pendingQuickAction = "pricingMarket"
            selectedTab = .quota
        }
    }

    private func canonicalAIPricingSmallCard(side: CGFloat) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
            AIPricingMatrixContentView(
                pricing: store.aiPricing,
                theme: store.theme,
                size: .small
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: side, height: 142)
        .onTapGesture {
            store.pendingQuickAction = "pricingMarket"
            selectedTab = .quota
        }
    }

    @ViewBuilder
    private func canonicalQuotaCardsSection(cardWidth: CGFloat) -> some View {
        if store.theme.showQuotaResetTime {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                quotaCardsBody(cardWidth: cardWidth, now: context.date)
            }
        } else {
            quotaCardsBody(cardWidth: cardWidth, now: Date())
        }
    }

    @ViewBuilder
    private func quotaCardsBody(cardWidth: CGFloat, now: Date) -> some View {
        if store.theme.combinePlatformsInOneCard {
            KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                MultiPlatformQuotaCardView(accounts: enabledPlatforms, theme: store.theme, size: .large, now: now)
            }
            .frame(width: cardWidth)
            .onTapGesture { selectedTab = .quota }
        } else {
            VStack(spacing: 12) {
                ForEach(enabledPlatforms) { account in
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                        SinglePlatformQuotaView(account: account, theme: store.theme, size: .medium, now: now)
                            .frame(height: store.theme.showQuotaResetTime ? 98 : 84)
                    }
                    .frame(width: cardWidth)
                    .onTapGesture { selectedTab = .quota }
                }
            }
        }
    }

    private func canonicalLargeFolderCard(cardWidth: CGFloat, height: CGFloat) -> some View {
        let baseFolder = store.folders.first ?? KIWIStore.defaultSnapshot().folders[0]
        let syncedState = store.syncedFolderShortcuts[baseFolder.id.uuidString]
        let folder = baseFolder.applyingSyncedShortcuts(
            syncedState,
            presetLibrary: KIWIStore.presetAppLibrary
        ).folder
        let folderTheme = folder.resolvedTheme(fallback: store.theme)
        let isTextOnly = folder.styleSettings.textOnlyDotMatrix
        let cardPad: CGFloat = (folder.gridLayout == .grid1x1 && !isTextOnly)
            ? 0
            : (folder.gridLayout == .grid1x2 ? 6 : (isTextOnly || folder.gridLayout == .grid4x2 ? 12 : 16))

        return KIWISurfaceCard(theme: folderTheme, cornerRadius: 26, padding: cardPad) {
            LargeFolderContentView(
                folder: folder,
                theme: folderTheme,
                size: .large,
                fitContainer: true,
                ignoreFolderStyleOverride: true
            )
        }
        .frame(width: cardWidth, height: height)
        .contentShape(Rectangle())
        .onTapGesture {
            folderRenameDraft = baseFolder.title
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
        .onTapGesture { selectedTab = .studio }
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

    private func canonicalCircularClockAndDayCalendarRow(smallSize: CGFloat, spacing: CGFloat) -> some View {
        TimelineView(.periodic(from: .now, by: store.theme.showClockSeconds ? 1.0 : 15.0)) { context in
            HStack(spacing: spacing) {
                KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 12) {
                    CircularDotMatrixClockView(theme: store.theme, size: .small, now: context.date)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: smallSize, height: smallSize)
                .onTapGesture { openSystemClockOrTools() }

                KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
                    DayNumberCalendarContentView(theme: store.theme, size: .small, now: context.date)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: smallSize, height: smallSize)
                .onTapGesture { openSystemCalendarOrTools() }
            }
        }
    }

    private func canonicalMonthCalendarAndTodoRow(smallSize: CGFloat, spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 12) {
                MonthCalendarMatrixContentView(events: store.calendarEvents, theme: store.theme, size: .small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: smallSize, height: smallSize)
            .onTapGesture { openSystemCalendarOrTools() }

            KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
                TodoListMatrixContentView(
                    events: store.calendarEvents,
                    theme: store.theme,
                    size: .small,
                    pageIndex: store.todoWidgetPage
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: smallSize, height: smallSize)
            .onTapGesture {
                openSystemRemindersOrStudio()
            }
        }
    }

    private func openSystemRemindersOrStudio() {
        if let url = URL(string: "x-apple-reminderkit://") {
            openURL(url) { accepted in
                if !accepted {
                    store.pendingQuickAction = "addTodo"
                    selectedTab = .studio
                }
            }
        } else {
            store.pendingQuickAction = "addTodo"
            selectedTab = .studio
        }
    }

    // MARK: - Interactive Actions & Quick Editor Sheets

    private func toggleWorkTimerFromPreview() {
        let now = Date()
        let savedDuration = max(60, store.workTimer.durationSeconds)
        if store.workTimer.isActivelyCounting(at: now) {
            store.workTimer = WorkTimerState(isRunning: false, durationSeconds: savedDuration)
        } else {
            store.workTimer = WorkTimerState(
                isRunning: true,
                startDate: now,
                targetEndDate: now.addingTimeInterval(savedDuration),
                durationSeconds: savedDuration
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
        KIWILaunchRelayCoordinator.shared.openSystemClock(fallbackToCountdown: false) { accepted in
            if !accepted {
                selectedTab = .tools
            }
        }
    }

    private func openSystemCalendarOrTools() {
        let secs = Int(Date().timeIntervalSinceReferenceDate)
        if let url = URL(string: "calshow:\(secs)") {
            openURL(url) { accepted in
                if !accepted {
                    selectedTab = .studio
                }
            }
        } else {
            selectedTab = .studio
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
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
        withAnimation(.easeInOut(duration: 0.16)) {
            syncedToast = false
            isSyncingNow = true
        }

        // 1. Immediately flush the entire current config (theme, folders, countdowns, work timer, banner)
        //    to the shared App Group and reload widgets/controls so tapping "同步桌面" works even offline!
        store.saveAndReloadWidgets()
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif

        let initialWeather = store.weather
        let initialAccounts = store.quotaAccounts
        let bridgeURL = store.quotaBridgeURL
        let initialEvents = store.calendarEvents

        // 2. Refresh live sensors & remote APIs with a strict 6-second timeout guard so slow/offline endpoints
        //    can never freeze the sync button indefinitely!
        let fetched: (TelemetrySnapshot, [AIQuotaAccount], [CalendarEventSummary], WeatherSnapshot)? =
            await withTaskGroup(
                of: (TelemetrySnapshot, [AIQuotaAccount], [CalendarEventSummary], WeatherSnapshot)?.self
            ) { group in
                group.addTask(priority: .userInitiated) {
                    async let telemetryTask = SystemTelemetryService.shared.sampleLiveAsync()
                    async let quotaTask = QuotaMonitorService.refreshAccounts(
                        existing: initialAccounts,
                        bridgeURLString: bridgeURL
                    )
                    async let eventsTask = CalendarService.fetchUpcomingSystemEvents(fallback: initialEvents)
                    async let weatherTask = WeatherService.fetchWeather(
                        cityName: initialWeather.cityName,
                        latitude: initialWeather.latitude,
                        longitude: initialWeather.longitude,
                        fallback: initialWeather
                    )
                    return await (telemetryTask, quotaTask, eventsTask, weatherTask)
                }
                group.addTask {
                    try? await Task.sleep(nanoseconds: 6_000_000_000)
                    return nil
                }
                let first = await group.next() ?? nil
                group.cancelAll()
                return first
            }

        if let fetched {
            var telemetry = fetched.0
            telemetry.sampledAt = Date()
            store.applyRefreshedRuntimeData(
                telemetry: telemetry,
                refreshedQuotas: fetched.1,
                requestedBridgeURL: bridgeURL,
                weather: fetched.3,
                weatherRequestedCity: initialWeather.cityName,
                calendarEvents: fetched.2
            )
        } else {
            // Even on timeout, sample fresh local hardware telemetry & push reload cleanly
            let localTelemetry = await SystemTelemetryService.shared.sampleLiveAsync()
            store.applyRefreshedRuntimeData(telemetry: localTelemetry)
        }

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif

        withAnimation(.easeInOut(duration: 0.20)) {
            isSyncingNow = false
            syncedToast = true
        }
        showStatusBanner("已同步桌面小组件")
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        withAnimation(.easeInOut(duration: 0.25)) {
            syncedToast = false
        }
    }
}

// MARK: - Zero-Blur Pure GPU Radial Aurora Wallpaper (120fps Resize & Morph Safe!)

private struct DuoFastGPUWallpaper: View {
    var presetIndex: Int
    var useDeviceWallpaper: Bool = false
    #if canImport(UIKit)
    var crispDeviceWallpaper: UIImage? = nil
    #endif
    var screenSize: CGSize = CGSize(width: 336, height: 504)
    var accent: Color

    var body: some View {
        ZStack {
            #if canImport(UIKit)
            if useDeviceWallpaper, let crisp = crispDeviceWallpaper {
                Image(uiImage: crisp)
                    .resizable()
                    .scaledToFill()
                    .frame(width: screenSize.width, height: screenSize.height)
                    .clipped()
            } else {
                presetBackdrop
            }
            #else
            presetBackdrop
            #endif
        }
    }

    @ViewBuilder
    private var presetBackdrop: some View {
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
