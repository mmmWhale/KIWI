import SwiftUI

enum KIWITab: String, CaseIterable, Identifiable, Hashable {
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

/// Resolved physical display mode for iPhone Duo card canvas layout
enum ResolvedDuoFormFactor: Equatable {
    case foldedOuter       // 5.4" Compact Outer Display
    case unfoldedBook      // 7.6" Unfolded Dual-Page Inner Canvas
    case tabletopFlex      // Half-Folded Desk Stand Mode (Upper HUD + Lower Touch Deck)
}

// MARK: - Official Apple iPhone Duo / iOS 27 Adaptive Native TabView
// Follows Apple's official iOS 27.1+ iPhone Duo Vertical Bar rules:
// - Uses native SwiftUI `TabView` + `Tab(...)` (NO custom fake sidebars or bottom docks!)
// - On iPhone Duo (Outer Display & Unfolded Landscape), iOS 27 automatically docks all tabs into the
//   system shared trailing Vertical Rail DIRECTLY BELOW the Battery / 5G status bar cluster in native Liquid Glass!
// - On Portrait Inner Display / standard iPhones, iOS automatically displays the native floating bottom Tab Bar.
// - Each tab owns a full-bleed `.background { ... .ignoresSafeArea() }` so the optical wallpaper flows
//   seamlessly behind the vertical rail & status bar while content respects asymmetric safe areas automatically.

struct MainTabView: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var selectedTab: KIWITab = .gallery
    @State private var selectedWallpaperIndex: Int = 0

    var body: some View {
        if #available(iOS 18.0, *) {
            TabView(selection: $selectedTab) {
                Tab("主页", systemImage: KIWITab.gallery.symbol, value: KIWITab.gallery) {
                    tabContent(for: .gallery)
                }
                Tab("文件夹", systemImage: KIWITab.folders.symbol, value: KIWITab.folders) {
                    tabContent(for: .folders)
                }
                Tab("额度", systemImage: KIWITab.quota.symbol, value: KIWITab.quota) {
                    tabContent(for: .quota)
                }
                Tab("风格", systemImage: KIWITab.studio.symbol, value: KIWITab.studio) {
                    tabContent(for: .studio)
                }
                Tab("工具", systemImage: KIWITab.tools.symbol, value: KIWITab.tools) {
                    tabContent(for: .tools)
                }
            }
            .tint(store.theme.accent.primaryColor)
        } else {
            TabView(selection: $selectedTab) {
                ForEach(KIWITab.allCases) { tab in
                    tabContent(for: tab)
                        .tabItem {
                            Label(tab.rawValue, systemImage: tab.symbol)
                        }
                        .tag(tab)
                }
            }
            .tint(store.theme.accent.primaryColor)
        }
    }

    @ViewBuilder
    private func tabContent(for tab: KIWITab) -> some View {
        Group {
            switch tab {
            case .gallery:
                GeometryReader { geo in
                    WidgetGalleryView(
                        wallpaperIndex: $selectedWallpaperIndex,
                        selectedTab: $selectedTab,
                        formFactor: resolveFormFactor(size: geo.size)
                    )
                }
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            SimulatedHomeWallpaper(
                presetIndex: selectedWallpaperIndex,
                accent: store.theme.accent.primaryColor
            )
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
