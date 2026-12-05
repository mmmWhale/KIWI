import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum KIWIKeyboard {
    @MainActor
    static func dismiss() {
        #if canImport(UIKit)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif
    }
}

extension View {
    /// Dismisses keyboard cleanly when tapping non-control background regions or scrolling,
    /// plus provides a convenient "收起" button above the system keyboard.
    func kiwiDismissKeyboardOnTap() -> some View {
        self
            .scrollDismissesKeyboard(.immediately)
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        KIWIKeyboard.dismiss()
                    }
            )
    }
}

enum KIWITab: String, CaseIterable, Identifiable, Hashable {
    case gallery = "主页"
    case folders = "文件夹"
    case quota = "额度"
    case studio = "设置"
    case tools = "倒计时"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .gallery: return "square.grid.2x2.fill"
        case .folders: return "square.grid.3x3.fill"
        case .quota: return "cpu.fill"
        case .studio: return "drop.halffull"
        case .tools: return "timer"
        }
    }
}

/// Resolved physical display mode for iPhone Duo card canvas layout
enum ResolvedDuoFormFactor: Equatable {
    case foldedOuter       // 5.4" Compact Outer Display
    case unfoldedBook      // 7.6" Unfolded Dual-Page Inner Canvas
    case tabletopFlex      // Half-Folded Desk Stand Mode (Upper HUD + Lower Touch Deck)
}

private struct KIWIWideCanvasKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct KIWIContentWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 390
}

private struct KIWIContentSizeKey: EnvironmentKey {
    static let defaultValue: CGSize = CGSize(width: 390, height: 780)
}

extension EnvironmentValues {
    /// True when the app is running on an unfolded iPhone Duo inner screen or wide landscape viewport,
    /// telling card pages to switch to multi-column side-by-side cards instead of stretching a single card.
    var kiwiIsWideCanvas: Bool {
        get { self[KIWIWideCanvasKey.self] }
        set { self[KIWIWideCanvasKey.self] = newValue }
    }

    /// Exact available horizontal content width (excluding system Vertical Bar / trailing rail)
    /// so unfolded multi-column masonry cards lock to pixel-identical 50/50 widths even with TextFields.
    var kiwiContentWidth: CGFloat {
        get { self[KIWIContentWidthKey.self] }
        set { self[KIWIContentWidthKey.self] = newValue }
    }

    /// Exact available content size (excluding trailing Vertical Bar) passed down read-only so views
    /// never need GeometryReader -> @State -> ToolbarItem feedback loops!
    var kiwiContentSize: CGSize {
        get { self[KIWIContentSizeKey.self] }
        set { self[KIWIContentSizeKey.self] = newValue }
    }
}

extension ToolbarContent {
    @ToolbarContentBuilder
    func kiwiNoGlassPill() -> some ToolbarContent {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
        #else
        self
        #endif
    }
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
    let accentPreset: KIWIAccentPreset
    let pendingDeepLinkTab: String?
    let onConsumeDeepLink: () -> Void

    @State private var selectedTab: KIWITab = .gallery
    @State private var visitedTabs: Set<KIWITab> = [.gallery]
    @State private var selectedWallpaperIndex: Int = 0

    private func isTabMounted(_ tab: KIWITab) -> Bool {
        selectedTab == tab || visitedTabs.contains(tab)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("主页", image: "DuoTabIcon", value: KIWITab.gallery) {
                KIWINavigationTabHost(wallpaperIndex: selectedWallpaperIndex, accentPreset: accentPreset) {
                    WidgetGalleryView(
                        wallpaperIndex: $selectedWallpaperIndex,
                        selectedTab: $selectedTab
                    )
                }
            }
            Tab("文件夹", image: "FolderTabIcon", value: KIWITab.folders) {
                KIWINavigationTabHost(wallpaperIndex: selectedWallpaperIndex, accentPreset: accentPreset) {
                    if isTabMounted(.folders) {
                        FolderBuilderView()
                    } else {
                        Color.clear
                    }
                }
            }
            Tab("额度", image: "QuotaTabIcon", value: KIWITab.quota) {
                KIWINavigationTabHost(wallpaperIndex: selectedWallpaperIndex, accentPreset: accentPreset) {
                    if isTabMounted(.quota) {
                        QuotaConfigView()
                    } else {
                        Color.clear
                    }
                }
            }
            Tab("设置", image: "StudioTabIcon", value: KIWITab.studio) {
                KIWINavigationTabHost(wallpaperIndex: selectedWallpaperIndex, accentPreset: accentPreset) {
                    if isTabMounted(.studio) {
                        StyleStudioView()
                    } else {
                        Color.clear
                    }
                }
            }
            Tab("倒计时", image: "CountdownTabIcon", value: KIWITab.tools) {
                KIWINavigationTabHost(wallpaperIndex: selectedWallpaperIndex, accentPreset: accentPreset) {
                    if isTabMounted(.tools) {
                        CountdownAndToolsView()
                    } else {
                        Color.clear
                    }
                }
            }
        }
        .tint(accentPreset.primaryColor)
        .onChange(of: selectedTab) { _, newTab in
            if !visitedTabs.contains(newTab) {
                visitedTabs.insert(newTab)
            }
        }
        .onChange(of: pendingDeepLinkTab, initial: true) { _, target in
            guard let target else { return }
            let resolved: KIWITab
            switch target.lowercased() {
            case "quota": resolved = .quota
            case "tools", "countdown", "timer": resolved = .tools
            case "folders": resolved = .folders
            case "studio": resolved = .studio
            default: resolved = .gallery
            }
            visitedTabs.insert(resolved)
            selectedTab = resolved
            onConsumeDeepLink()
        }
        #if DEBUG
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if let idx = args.firstIndex(of: "-kiwiTab"), idx + 1 < args.count {
                let resolved: KIWITab
                switch args[idx + 1].lowercased() {
                case "folders": resolved = .folders
                case "quota": resolved = .quota
                case "studio": resolved = .studio
                case "tools": resolved = .tools
                default: resolved = .gallery
                }
                visitedTabs.insert(resolved)
                selectedTab = resolved
            }
            if let idx = args.firstIndex(of: "-kiwiFolderLayout"),
               idx + 1 < args.count,
               let layout = FolderGridLayout(rawValue: args[idx + 1]),
               !KIWIStore.shared.folders.isEmpty {
                KIWIStore.shared.folders[0].gridLayout = layout
            }
        }
        #endif
    }
}

/// Hosts each tab inside a direct-child `NavigationStack` so iOS 27's iPhone Duo Vertical Bar
/// keeps `.topBarLeading` titles clear of physical screen corners and docks `.topBarTrailing`
/// buttons directly below the signal bar, while isolating concrete tab types from 5×5 generic blowup.
private struct KIWINavigationTabHost<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let wallpaperIndex: Int
    let accentPreset: KIWIAccentPreset
    @ViewBuilder let content: () -> Content

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let trailingRailInset: CGFloat = (horizontalSizeClass == .regular && geo.safeAreaInsets.trailing < 44) ? 58 : 0
                let effectiveContentWidth = max(0, geo.size.width - trailingRailInset)
                let isWide = effectiveContentWidth >= 560 || (horizontalSizeClass == .regular && geo.size.width >= 600)

                content()
                    .environment(\.kiwiIsWideCanvas, isWide)
                    .environment(\.kiwiContentWidth, effectiveContentWidth)
                    .environment(\.kiwiContentSize, CGSize(width: effectiveContentWidth, height: geo.size.height))
                    .padding(.trailing, trailingRailInset)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                SimulatedHomeWallpaper(
                    presetIndex: wallpaperIndex,
                    accentPreset: accentPreset
                )
                .equatable()
                .ignoresSafeArea()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        }
    }
}

// MARK: - Optical Wallpapers Tuned for Crystal-Clear Liquid Glass Refraction

struct SimulatedHomeWallpaper: View, Equatable {
    var presetIndex: Int
    var accentPreset: KIWIAccentPreset = .cyberCyan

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
                RadialGradient(
                    colors: [Color(red: 0.22, green: 0.72, blue: 0.98).opacity(0.36), .clear],
                    center: UnitPoint(x: 0.22, y: 0.18),
                    startRadius: 12,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [Color(red: 0.48, green: 0.36, blue: 0.96).opacity(0.32), .clear],
                    center: UnitPoint(x: 0.80, y: 0.72),
                    startRadius: 12,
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
                    center: UnitPoint(x: 0.36, y: 0.18),
                    startRadius: 10,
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
                    center: UnitPoint(x: 0.68, y: 0.20),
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
