import SwiftUI

enum KIWITab: String, CaseIterable, Identifiable {
    case gallery = "额度首页"
    case folders = "大文件夹"
    case quota = "额度配置"
    case studio = "透明与辉光"
    case tools = "时间与硬件"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .gallery: return "sparkles.rectangle.stack.fill"
        case .folders: return "square.grid.3x3.fill"
        case .quota: return "chart.bar.doc.horizontal.fill"
        case .studio: return "drop.halffull"
        case .tools: return "cpu"
        }
    }
}

// MARK: - iPhone Duo Adaptive Root Shell
// Automatically shifts between:
// - Unfolded 7.6" Inner Display: iOS 27 Side-Rail Liquid Glass Dock + Dual-Pane Book Workspace
// - Folded 5.4" Outer Display: Compact Floating Bottom Glass Capsule

struct MainTabView: View {
    @EnvironmentObject private var store: KIWIStore
    @State private var selectedTab: KIWITab = .gallery
    @State private var selectedWallpaperIndex: Int = 0

    var body: some View {
        GeometryReader { geo in
            let isUnfoldedCanvas = resolveUnfoldedState(width: geo.size.width)

            ZStack {
                SimulatedHomeWallpaper(presetIndex: selectedWallpaperIndex, accent: store.theme.accent.primaryColor)
                    .ignoresSafeArea()

                if isUnfoldedCanvas {
                    HStack(spacing: 0) {
                        duoSideRail
                            .padding(.leading, 14)
                            .padding(.vertical, 16)

                        activePage(isUnfolded: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    ZStack(alignment: .bottom) {
                        activePage(isUnfolded: false)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        compactBottomDock
                            .padding(.horizontal, 18)
                            .padding(.bottom, 6)
                    }
                }
            }
        }
    }

    private func resolveUnfoldedState(width: CGFloat) -> Bool {
        switch store.theme.duoPosture {
        case .auto: return width >= 600
        case .unfoldedInner: return true
        case .foldedOuter: return false
        }
    }

    @ViewBuilder
    private func activePage(isUnfolded: Bool) -> some View {
        switch selectedTab {
        case .gallery:
            WidgetGalleryView(wallpaperIndex: $selectedWallpaperIndex, isUnfoldedDuo: isUnfolded)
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

    /// iOS 27 iPhone Duo Unfolded Side-Rail Glass Navigation
    private var duoSideRail: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 30, padding: 8) {
            VStack(spacing: 12) {
                ForEach(KIWITab.allCases) { tab in
                    let isSelected = (selectedTab == tab)
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            selectedTab = tab
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                            Text(tab.rawValue)
                                .font(.system(size: 9.5, weight: isSelected ? .semibold : .medium))
                        }
                        .foregroundStyle(isSelected ? store.theme.accent.primaryColor : .white.opacity(0.55))
                        .frame(width: 58, height: 54)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(isSelected ? Color.white.opacity(0.12) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// Folded 5.4" Outer Display Floating Bottom Glass Capsule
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
                                .font(.system(size: 9.5, weight: isSelected ? .semibold : .medium))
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
