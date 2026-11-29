import SwiftUI

// MARK: - Minimalist iPhone Duo Home View Adapting Across All 3 Foldable Postures:
// 1. Folded 5.4" Outer Screen: Clean vertical stack of standalone AI platform cards
// 2. Unfolded 7.6" Book Inner Screen: Hinge-safe Left/Right dual-page canvas
// 3. 90° Tabletop Flex Stand Mode: Upper display ambient quota HUD + Lower display touch launcher deck

struct WidgetGalleryView: View {
    @EnvironmentObject private var store: KIWIStore
    @Binding var wallpaperIndex: Int
    var formFactor: ResolvedDuoFormFactor = .foldedOuter

    @State private var syncedToast: Bool = false

    private var enabledPlatforms: [AIQuotaAccount] {
        let enabled = store.quotaAccounts.filter(\.isEnabled)
        return enabled.isEmpty ? Array(KIWIStore.defaultSnapshot().quotaAccounts.prefix(3)) : enabled
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                minimalTopBar

                postureAndStyleBar

                switch formFactor {
                case .unfoldedBook:
                    unfoldedBookCanvas
                case .tabletopFlex:
                    tabletopFlexCanvas
                case .foldedOuter:
                    foldedOuterCanvas
                }

                Spacer(minLength: formFactor == .unfoldedBook ? 30 : 96)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }

    // MARK: - 1. Unfolded 7.6" Book Dual-Page Layout (Hinge-Safe 22pt Center Gutter)

    private var unfoldedBookCanvas: some View {
        HStack(alignment: .top, spacing: 22) {
            // Left Book Page: Standalone Cards OR Combined Multi-Platform Single Widget
            quotaSection
                .frame(maxWidth: .infinity)

            // Right Book Page: Independent Large Folder + Minimalist Status Pair
            VStack(spacing: 14) {
                independentLargeFolderCard
                minimalUtilityPair
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - 2. 90° Half-Folded Tabletop Flex Mode (Upper Ambient HUD + Hinge Crease + Lower Touch Deck)

    private var tabletopFlexCanvas: some View {
        VStack(spacing: 16) {
            // Upper Screen (angled toward user on desk): Combined Single Widget or Side-by-Side Platform Cards
            if store.theme.combinePlatformsInOneCard {
                KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.cardPadding) {
                    MultiPlatformQuotaCardView(accounts: enabledPlatforms, theme: store.theme, size: .extraLarge)
                }
            } else {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: min(2, max(1, enabledPlatforms.count)))
                LazyVGrid(columns: cols, spacing: 14) {
                    ForEach(enabledPlatforms.prefix(4)) { account in
                        standalonePlatformCard(account: account)
                    }
                }
            }

            // Horizontal Foldable Hinge Safe Zone Indicator
            HStack(spacing: 10) {
                Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)
                Text("DUO HINGE · 90° FLEX")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.36))
                Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)
            }
            .padding(.vertical, 2)

            // Lower Screen (flat on desk for touch): Independent Quick App Dock + Telemetry/Weather
            HStack(alignment: .top, spacing: 14) {
                independentLargeFolderCard
                    .frame(maxWidth: .infinity)
                VStack(spacing: 14) {
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                        WeatherMatrixContentView(weather: store.weather, theme: store.theme, size: .small)
                            .frame(height: 102)
                    }
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                        SystemTelemetryContentView(telemetry: store.telemetry, theme: store.theme, size: .small)
                            .frame(height: 102)
                    }
                }
                .frame(width: 176)
            }
        }
    }

    // MARK: - 3. Folded 5.4" Compact Outer Screen Layout

    private var foldedOuterCanvas: some View {
        VStack(spacing: 14) {
            quotaSection
            independentLargeFolderCard
            minimalUtilityPair
        }
    }

    // MARK: - Reusable Quota Section (Standalone Cards vs Multi-Platform Single Widget)

    @ViewBuilder
    private var quotaSection: some View {
        if store.theme.combinePlatformsInOneCard {
            KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.cardPadding) {
                MultiPlatformQuotaCardView(accounts: enabledPlatforms, theme: store.theme, size: .large)
            }
        } else {
            VStack(spacing: 14) {
                ForEach(enabledPlatforms) { account in
                    standalonePlatformCard(account: account)
                }
            }
        }
    }

    private func standalonePlatformCard(account: AIQuotaAccount) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.cardPadding) {
            SinglePlatformQuotaView(account: account, theme: store.theme, size: .medium)
                .frame(height: 76)
        }
    }

    private var independentLargeFolderCard: some View {
        let folder = store.folders.first ?? KIWIStore.defaultSnapshot().folders[0]
        let folderTheme = folder.resolvedTheme(fallback: store.theme)

        return KIWISurfaceCard(theme: folderTheme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.cardPadding) {
            LargeFolderContentView(folder: folder, theme: store.theme, size: .large)
        }
    }

    private var minimalUtilityPair: some View {
        HStack(spacing: 14) {
            KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.smallCardPadding) {
                SystemTelemetryContentView(telemetry: store.telemetry, theme: store.theme, size: .small)
                    .frame(height: 88)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.smallCardPadding) {
                WeatherMatrixContentView(weather: store.weather, theme: store.theme, size: .small)
                    .frame(height: 88)
            }
        }
    }

    // MARK: - Clean Minimal Top Controls

    private var minimalTopBar: some View {
        HStack(alignment: .center) {
            HStack(spacing: 8) {
                DotMatrixText(
                    "KIWI",
                    dotSize: 3.3,
                    dotSpacing: 1.15,
                    activeColor: .white,
                    glowColor: store.theme.accent.primaryColor,
                    glowIntensity: store.theme.dotGlowIntensity,
                    inactiveOpacity: 0.0
                )
                Text("iPhone Duo")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.48))
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        wallpaperIndex = (wallpaperIndex + 1) % SimulatedHomeWallpaper.presetNames.count
                    }
                } label: {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .medium))
                        .padding(7.5)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .buttonStyle(.plain)

                Button {
                    store.saveAndReloadWidgets()
                    withAnimation { syncedToast = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                        withAnimation { syncedToast = false }
                    }
                } label: {
                    Text(syncedToast ? "已同步" : "同步桌面")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 13)
                        .padding(.vertical, 6.5)
                        .background(Capsule().fill(Color.white))
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var postureAndStyleBar: some View {
        VStack(spacing: 9) {
            // Foldable Posture Switcher (Auto / 7.6" Book / 5.4" Outer / 90° Flex)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(iPhoneDuoPosture.allCases) { pos in
                        let active = (store.theme.duoPosture == pos)
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                store.theme.duoPosture = pos
                                store.saveAndReloadWidgets()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: pos.symbolName)
                                    .font(.system(size: 11))
                                Text(pos.displayName)
                                    .font(active ? KIWIDesignTokens.pillActiveFont : KIWIDesignTokens.pillFont)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6.5)
                            .background(Capsule().fill(active ? store.theme.accent.primaryColor : Color.white.opacity(0.07)))
                            .foregroundStyle(active ? .black : .white.opacity(0.82))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Glass Material + Standalone / Multi-Platform Widget Mode Switcher
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            store.theme.combinePlatformsInOneCard.toggle()
                            store.saveAndReloadWidgets()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: store.theme.combinePlatformsInOneCard ? "rectangle.stack.fill" : "square.grid.2x2")
                                .font(.system(size: 11))
                            Text(store.theme.combinePlatformsInOneCard ? "多平台同屏" : "独立分卡")
                                .font(KIWIDesignTokens.pillActiveFont)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6.5)
                        .background(Capsule().fill(store.theme.combinePlatformsInOneCard ? Color.white : Color.white.opacity(0.11)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                        .foregroundStyle(store.theme.combinePlatformsInOneCard ? .black : .white.opacity(0.90))
                    }
                    .buttonStyle(.plain)

                    ForEach(KIWIVisualStyle.allCases) { style in
                        let active = (store.theme.style == style)
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                store.theme.style = style
                                store.saveAndReloadWidgets()
                            }
                        } label: {
                            Text(style.shortName)
                                .font(active ? KIWIDesignTokens.pillActiveFont : KIWIDesignTokens.pillFont)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 6.5)
                                .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.06)))
                                .overlay(Capsule().strokeBorder(Color.white.opacity(active ? 0 : 0.14), lineWidth: 0.8))
                                .foregroundStyle(active ? .black : .white.opacity(0.78))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
