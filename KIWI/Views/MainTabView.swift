import SwiftUI

enum KIWITab: String, CaseIterable, Identifiable {
    case gallery = "主页"
    case folders = "文件夹"
    case quota = "额度"
    case studio = "风格"
    case tools = "工具"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .gallery: return "square.grid.2x2.fill"
        case .folders: return "square.grid.3x3.fill"
        case .quota: return "cpu.fill"
        case .studio: return "drop.halffull"
        case .tools: return "clock.fill"
        }
    }
}

/// Resolved physical display mode for iPhone Duo
enum ResolvedDuoFormFactor: Equatable {
    case foldedOuter       // 5.4" Compact Outer Display
    case unfoldedBook      // 7.6" Unfolded Dual-Page Inner Canvas (Vertical Hinge)
    case tabletopFlex      // Half-Folded Desk Stand Mode (Horizontal Hinge: Upper HUD + Lower Touch Deck)
}

struct MainTabView: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var selectedTab: KIWITab = .gallery
    @State private var selectedWallpaperIndex: Int = 0

    var body: some View {
        GeometryReader { geo in
            let formFactor = resolveFormFactor(size: geo.size)

            Group {
                switch formFactor {
                case .unfoldedBook:
                    // iPhone Duo 7.6" Full-Screen Mode:
                    // Right-side floating Liquid Glass Navigation Rail anchored strictly BELOW the system status bar icons!
                    HStack(alignment: .top, spacing: 0) {
                        activePage(formFactor: .unfoldedBook)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        VStack(spacing: 0) {
                            duoSideRail
                            Spacer(minLength: 0)
                        }
                        .padding(.top, 10)
                        .padding(.trailing, 14)
                        .padding(.bottom, 14)
                    }

                case .tabletopFlex:
                    ZStack(alignment: .bottom) {
                        activePage(formFactor: .tabletopFlex)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        compactBottomDock
                            .padding(.horizontal, 24)
                            .padding(.bottom, 6)
                    }

                case .foldedOuter:
                    ZStack(alignment: .bottom) {
                        activePage(formFactor: .foldedOuter)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        compactBottomDock
                            .padding(.horizontal, 16)
                            .padding(.bottom, 6)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // Background placed outside GeometryReader so system status bar & Dynamic Island safe areas are strictly respected!
        .background {
            SimulatedHomeWallpaper(presetIndex: selectedWallpaperIndex, accent: store.theme.accent.primaryColor)
                .ignoresSafeArea()
        }
    }

    private func resolveFormFactor(size: CGSize) -> ResolvedDuoFormFactor {
        switch store.theme.duoPosture {
        case .foldedOuter:
            return .foldedOuter
        case .unfoldedInner:
            return .unfoldedBook
        case .tabletopFlex:
            return .tabletopFlex
        case .auto:
            if verticalSizeClass == .compact && size.width >= 560 {
                return .tabletopFlex
            }
            if horizontalSizeClass == .regular || size.width >= 600 {
                return .unfoldedBook
            }
            return .foldedOuter
        }
    }

    @ViewBuilder
    private func activePage(formFactor: ResolvedDuoFormFactor) -> some View {
        switch selectedTab {
        case .gallery:
            WidgetGalleryView(
                wallpaperIndex: $selectedWallpaperIndex,
                selectedTab: $selectedTab,
                formFactor: formFactor
            )
        case .folders:
            FolderBuilderView()
        case .quota:
            QuotaConfigView()
        case .studio:
            StyleStudioView()
        case .tools:
            CountdownAndToolsView()
        }
    }

    private var duoSideRail: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 7) {
            VStack(spacing: 8) {
                ForEach(KIWITab.allCases) { tab in
                    let isSelected = (selectedTab == tab)
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            selectedTab = tab
                        }
                    } label: {
                        VStack(spacing: 3.5) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 15, weight: isSelected ? .semibold : .regular))
                            Text(tab.rawValue)
                                .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(isSelected ? store.theme.accent.primaryColor : .white.opacity(0.55))
                        .frame(width: 54, height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(isSelected ? Color.white.opacity(0.13) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var compactBottomDock: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 30, padding: 7) {
            HStack(spacing: 4) {
                ForEach(KIWITab.allCases) { tab in
                    let isSelected = (selectedTab == tab)
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            selectedTab = tab
                        }
                    } label: {
                        VStack(spacing: 3.5) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 15, weight: isSelected ? .semibold : .regular))
                            Text(tab.rawValue)
                                .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(isSelected ? store.theme.accent.primaryColor : .white.opacity(0.52))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(isSelected ? Color.white.opacity(0.13) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Optical Wallpapers Tuned for Crystal-Clear Liquid Glass Refraction

struct SimulatedHomeWallpaper: View {
    var presetIndex: Int
    var accent: Color

    static let presetNames = ["极光丝绸", "冰川折射", "落日熔金", "极夜星尘"]

    var body: some View {
        ZStack {
            switch presetIndex % 4 {
            case 0:
                LinearGradient(
                    colors: [
                        Color(red: 0.06, green: 0.12, blue: 0.24),
                        Color(red: 0.09, green: 0.19, blue: 0.32),
                        Color(red: 0.04, green: 0.06, blue: 0.12)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Ellipse()
                    .fill(Color(red: 0.22, green: 0.72, blue: 0.98).opacity(0.46))
                    .frame(width: 380, height: 260)
                    .blur(radius: 80)
                    .offset(x: -95, y: -220)
                Ellipse()
                    .fill(Color(red: 0.48, green: 0.36, blue: 0.96).opacity(0.40))
                    .frame(width: 340, height: 300)
                    .blur(radius: 90)
                    .offset(x: 120, y: 120)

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
                Circle()
                    .fill(Color(red: 0.55, green: 0.90, blue: 1.00).opacity(0.24))
                    .frame(width: 340, height: 340)
                    .blur(radius: 85)
                    .offset(x: -60, y: -200)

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
                Circle()
                    .fill(Color(red: 1.0, green: 0.56, blue: 0.24).opacity(0.34))
                    .frame(width: 320, height: 320)
                    .blur(radius: 85)
                    .offset(x: 60, y: -190)

            default:
                Color(red: 0.045, green: 0.048, blue: 0.058)
                DotMatrixWallpaperBackdrop(opacity: 0.05)
            }
        }
    }
}
