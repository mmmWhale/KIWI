import SwiftUI

enum KIWITab: String, CaseIterable, Identifiable {
    case gallery = "桌面预览"
    case studio = "风格调校"
    case quota = "AI 额度"
    case folders = "大文件夹"
    case tools = "时间与气象"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .gallery: return "rectangle.3.group.fill"
        case .studio: return "slider.horizontal.below.square.and.square.filled"
        case .quota: return "sparkles"
        case .folders: return "square.grid.3x3.fill"
        case .tools: return "hourglass"
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject private var store: KIWIStore
    @State private var selectedTab: KIWITab = .gallery
    @State private var selectedWallpaperIndex: Int = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            SimulatedHomeWallpaper(presetIndex: selectedWallpaperIndex, accent: store.theme.accent.primaryColor)
                .ignoresSafeArea()

            TabView(selection: $selectedTab) {
                WidgetGalleryView(wallpaperIndex: $selectedWallpaperIndex)
                    .tag(KIWITab.gallery)
                    .toolbar(.hidden, for: .tabBar)

                StyleStudioView()
                    .tag(KIWITab.studio)
                    .toolbar(.hidden, for: .tabBar)

                QuotaConfigView()
                    .tag(KIWITab.quota)
                    .toolbar(.hidden, for: .tabBar)

                FolderBuilderView()
                    .tag(KIWITab.folders)
                    .toolbar(.hidden, for: .tabBar)

                CountdownAndToolsView()
                    .tag(KIWITab.tools)
                    .toolbar(.hidden, for: .tabBar)
            }

            floatingTabBar
                .padding(.horizontal, 18)
                .padding(.bottom, 6)
        }
    }

    private var floatingTabBar: some View {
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
                        .foregroundStyle(isSelected ? .white : .white.opacity(0.48))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(isSelected ? Color.white.opacity(0.14) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Rich Photographic-Grade Simulated iPhone Wallpapers (For Testing Liquid Glass Refraction)

struct SimulatedHomeWallpaper: View {
    var presetIndex: Int
    var accent: Color

    static let presetNames = ["液态流光", "冰川晨雾", "暖沙落日", "极夜点阵"]

    var body: some View {
        ZStack {
            switch presetIndex % 4 {
            case 0:
                // iOS 26 Silk Ribbon Wallpaper (Rich cyan/indigo/warm coral light blobs for optical glass refraction)
                LinearGradient(
                    colors: [
                        Color(red: 0.08, green: 0.13, blue: 0.24),
                        Color(red: 0.11, green: 0.19, blue: 0.30),
                        Color(red: 0.05, green: 0.07, blue: 0.12)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Ellipse()
                    .fill(Color(red: 0.24, green: 0.62, blue: 0.96).opacity(0.45))
                    .frame(width: 340, height: 240)
                    .blur(radius: 75)
                    .offset(x: -85, y: -230)
                Ellipse()
                    .fill(Color(red: 1.00, green: 0.38, blue: 0.30).opacity(0.34))
                    .frame(width: 280, height: 260)
                    .blur(radius: 85)
                    .offset(x: 115, y: -30)
                Ellipse()
                    .fill(Color(red: 0.36, green: 0.34, blue: 0.88).opacity(0.38))
                    .frame(width: 340, height: 300)
                    .blur(radius: 90)
                    .offset(x: -40, y: 240)

            case 1:
                // Alpine Glacier Mist
                LinearGradient(
                    colors: [
                        Color(red: 0.17, green: 0.26, blue: 0.34),
                        Color(red: 0.11, green: 0.17, blue: 0.23),
                        Color(red: 0.06, green: 0.09, blue: 0.13)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                Circle()
                    .fill(Color.white.opacity(0.18))
                    .frame(width: 320, height: 320)
                    .blur(radius: 85)
                    .offset(x: -70, y: -210)

            case 2:
                // Warm Desert Dusk
                LinearGradient(
                    colors: [
                        Color(red: 0.32, green: 0.17, blue: 0.15),
                        Color(red: 0.18, green: 0.12, blue: 0.16),
                        Color(red: 0.07, green: 0.06, blue: 0.09)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(Color(red: 1.0, green: 0.56, blue: 0.24).opacity(0.32))
                    .frame(width: 300, height: 300)
                    .blur(radius: 85)
                    .offset(x: 60, y: -200)

            default:
                // Pure Nothing / vTimer Matte Carbon Time-Wallpaper
                Color(red: 0.05, green: 0.052, blue: 0.058)
                DotMatrixWallpaperBackdrop(opacity: 0.05)
            }
        }
    }
}
