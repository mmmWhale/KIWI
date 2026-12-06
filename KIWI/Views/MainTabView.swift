import SwiftUI
import PhotosUI
#if canImport(CoreImage)
import CoreImage
import CoreImage.CIFilterBuiltins
#endif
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
    @EnvironmentObject private var store: KIWIStore
    @EnvironmentObject private var wallpaperManager: KIWIDeviceWallpaperManager
    let accentPreset: KIWIAccentPreset
    let pendingDeepLinkTab: String?
    let onConsumeDeepLink: () -> Void

    @State private var selectedTab: KIWITab = .gallery
    @State private var visitedTabs: Set<KIWITab> = [.gallery]

    private func isTabMounted(_ tab: KIWITab) -> Bool {
        selectedTab == tab || visitedTabs.contains(tab)
    }

    private var wallpaperPresetBinding: Binding<Int> {
        Binding(
            get: { store.theme.wallpaperPresetIndex },
            set: { newVal in
                store.theme.wallpaperPresetIndex = max(0, newVal)
                store.saveHostPreferencesAsync()
            }
        )
    }

    var body: some View {
        let wpIndex = store.theme.wallpaperPresetIndex
        let useDeviceWP = store.theme.useDeviceWallpaper
        let wpRevision = store.theme.wallpaperRevision
        #if canImport(UIKit)
        let blurredWP = wallpaperManager.blurredImage
        #endif

        TabView(selection: $selectedTab) {
            Tab("主页", image: "DuoTabIcon", value: KIWITab.gallery) {
                KIWINavigationTabHost(
                    isMounted: true,
                    wallpaperIndex: wpIndex,
                    useDeviceWallpaper: useDeviceWP,
                    wallpaperRevision: wpRevision,
                    blurredDeviceWallpaper: blurredWP,
                    accentPreset: accentPreset
                ) {
                    WidgetGalleryView(
                        wallpaperIndex: wallpaperPresetBinding,
                        selectedTab: $selectedTab
                    )
                }
            }
            Tab("文件夹", image: "FolderTabIcon", value: KIWITab.folders) {
                KIWINavigationTabHost(
                    isMounted: isTabMounted(.folders),
                    wallpaperIndex: wpIndex,
                    useDeviceWallpaper: useDeviceWP,
                    wallpaperRevision: wpRevision,
                    blurredDeviceWallpaper: blurredWP,
                    accentPreset: accentPreset
                ) {
                    FolderBuilderView()
                }
            }
            Tab("额度", image: "QuotaTabIcon", value: KIWITab.quota) {
                KIWINavigationTabHost(
                    isMounted: isTabMounted(.quota),
                    wallpaperIndex: wpIndex,
                    useDeviceWallpaper: useDeviceWP,
                    wallpaperRevision: wpRevision,
                    blurredDeviceWallpaper: blurredWP,
                    accentPreset: accentPreset
                ) {
                    QuotaConfigView()
                }
            }
            Tab("设置", image: "StudioTabIcon", value: KIWITab.studio) {
                KIWINavigationTabHost(
                    isMounted: isTabMounted(.studio),
                    wallpaperIndex: wpIndex,
                    useDeviceWallpaper: useDeviceWP,
                    wallpaperRevision: wpRevision,
                    blurredDeviceWallpaper: blurredWP,
                    accentPreset: accentPreset
                ) {
                    StyleStudioView()
                }
            }
            Tab("倒计时", image: "CountdownTabIcon", value: KIWITab.tools) {
                KIWINavigationTabHost(
                    isMounted: isTabMounted(.tools),
                    wallpaperIndex: wpIndex,
                    useDeviceWallpaper: useDeviceWP,
                    wallpaperRevision: wpRevision,
                    blurredDeviceWallpaper: blurredWP,
                    accentPreset: accentPreset
                ) {
                    CountdownAndToolsView()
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
    let isMounted: Bool
    let wallpaperIndex: Int
    let useDeviceWallpaper: Bool
    let wallpaperRevision: Int
    #if canImport(UIKit)
    let blurredDeviceWallpaper: UIImage?
    #endif
    let accentPreset: KIWIAccentPreset
    @ViewBuilder let content: () -> Content

    var body: some View {
        NavigationStack {
            if isMounted {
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
                        useDeviceWallpaper: useDeviceWallpaper,
                        wallpaperRevision: wallpaperRevision,
                        blurredDeviceWallpaper: blurredDeviceWallpaper,
                        accentPreset: accentPreset
                    )
                    .equatable()
                    .ignoresSafeArea()
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            } else {
                Color(red: 0.024, green: 0.039, blue: 0.078)
                    .ignoresSafeArea()
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            }
        }
    }
}

// MARK: - Device Wallpaper Async Cache & Pre-Rendered Gaussian Blur Store (Zero Main-Thread Cold-Launch Block!)

@MainActor
final class KIWIDeviceWallpaperManager: ObservableObject {
    static let shared = KIWIDeviceWallpaperManager()

    #if canImport(UIKit)
    @Published private(set) var crispImage: UIImage? = nil
    @Published private(set) var blurredImage: UIImage? = nil
    static var cachedRelayBackdropImage: UIImage? = nil
    private static var didStartRelayBackdropLoad: Bool = false
    #endif
    @Published private(set) var isProcessing: Bool = false
    @Published private(set) var lastStatusMessage: String = ""

    private var didStartInitialLoad: Bool = false

    private init() {}

    var hasSyncedWallpaper: Bool {
        #if canImport(UIKit)
        return crispImage != nil
        #else
        return false
        #endif
    }

    nonisolated private static func wallpaperFileURLs() -> (crisp: URL, blurred: URL)? {
        let baseDir: URL? = KIWIStore.sharedContainerURL
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        guard let baseDir else { return nil }
        try? FileManager.default.createDirectory(at: baseDir, withIntermediateDirectories: true)
        return (
            baseDir.appendingPathComponent("kiwi_device_wallpaper_crisp.jpg", isDirectory: false),
            baseDir.appendingPathComponent("kiwi_device_wallpaper_blur.jpg", isDirectory: false)
        )
    }

    #if canImport(UIKit)
    static func currentRelayBackdropImage() -> UIImage? {
        guard UserDefaults.standard.bool(forKey: "kiwi.fast.useDeviceWallpaper") else {
            cachedRelayBackdropImage = nil
            return nil
        }
        if let cached = cachedRelayBackdropImage {
            return cached
        }
        if !didStartRelayBackdropLoad {
            didStartRelayBackdropLoad = true
            if let urls = Self.wallpaperFileURLs(),
               let blurData = try? Data(contentsOf: urls.blurred),
               let decoded = UIImage(data: blurData) {
                cachedRelayBackdropImage = decoded
                return decoded
            }
        }
        return nil
    }
    #endif

    /// Lightweight off-main-thread preloader of the ~18 KB blurred wallpaper JPEG for zero-stall relay backdrops
    /// without instantiating `KIWIStore.shared` or decoding the full-res crisp image.
    static func preloadRelayBackdropIfNeeded() {
        #if canImport(UIKit)
        guard UserDefaults.standard.bool(forKey: "kiwi.fast.useDeviceWallpaper") else {
            cachedRelayBackdropImage = nil
            return
        }
        guard cachedRelayBackdropImage == nil, !didStartRelayBackdropLoad else { return }
        didStartRelayBackdropLoad = true
        Task.detached(priority: .userInitiated) {
            guard let urls = Self.wallpaperFileURLs(),
                  let blurData = try? Data(contentsOf: urls.blurred),
                  let decoded = UIImage(data: blurData)?.preparingForDisplay() ?? UIImage(data: blurData) else {
                return
            }
            await MainActor.run {
                Self.cachedRelayBackdropImage = decoded
            }
        }
        #endif
    }

    func loadCachedIfNeeded() {
        guard !didStartInitialLoad else { return }
        didStartInitialLoad = true
        #if canImport(UIKit)
        Task.detached(priority: .utility) {
            guard let urls = Self.wallpaperFileURLs() else { return }
            let crispData = try? Data(contentsOf: urls.crisp)
            let blurData = try? Data(contentsOf: urls.blurred)
            guard let crispData, let decodedCrisp = UIImage(data: crispData)?.preparingForDisplay() else {
                return
            }
            let decodedBlur = blurData.flatMap { UIImage(data: $0)?.preparingForDisplay() } ?? decodedCrisp
            await MainActor.run {
                self.crispImage = decodedCrisp
                self.blurredImage = decodedBlur
                Self.cachedRelayBackdropImage = decodedBlur
            }
        }
        #endif
    }

    @discardableResult
    func importWallpaperData(_ rawData: Data, store: KIWIStore) async -> Bool {
        #if canImport(UIKit)
        guard !isProcessing else { return false }
        isProcessing = true
        defer { isProcessing = false }

        let rendered: (crisp: UIImage, blurred: UIImage)? = await Task.detached(priority: .userInitiated) {
            Self.processAndPersistWallpaper(rawData: rawData)
        }.value

        guard let rendered else {
            lastStatusMessage = "无法解析该图片，请重新选择"
            return false
        }
        self.crispImage = rendered.crisp
        self.blurredImage = rendered.blurred
        Self.cachedRelayBackdropImage = rendered.blurred
        self.lastStatusMessage = "已同步本机壁纸（模型内清晰原图 · 模型外高斯模糊）"
        store.theme.useDeviceWallpaper = true
        store.theme.wallpaperRevision &+= 1
        store.saveHostPreferencesAsync()
        return true
        #else
        return false
        #endif
    }

    @discardableResult
    func importFromPasteboard(store: KIWIStore) async -> Bool {
        #if canImport(UIKit)
        if let img = UIPasteboard.general.image, let data = img.jpegData(compressionQuality: 0.90) {
            return await importWallpaperData(data, store: store)
        }
        lastStatusMessage = "剪贴板中未检测到图片，可先通过快捷指令拷贝当前墙纸"
        return false
        #else
        return false
        #endif
    }

    func clearWallpaper(store: KIWIStore) {
        #if canImport(UIKit)
        crispImage = nil
        blurredImage = nil
        Self.cachedRelayBackdropImage = nil
        Self.didStartRelayBackdropLoad = false
        #endif
        store.theme.useDeviceWallpaper = false
        store.theme.wallpaperRevision &+= 1
        store.saveHostPreferencesAsync()
        lastStatusMessage = "已恢复内置光学壁纸"
        Task.detached(priority: .utility) {
            if let urls = Self.wallpaperFileURLs() {
                try? FileManager.default.removeItem(at: urls.crisp)
                try? FileManager.default.removeItem(at: urls.blurred)
            }
        }
    }

    #if canImport(UIKit)
    nonisolated private static func processAndPersistWallpaper(rawData: Data) -> (crisp: UIImage, blurred: UIImage)? {
        guard let source = UIImage(data: rawData) else { return nil }
        let crisp = renderNormalizedImage(source, maxDimension: 1440)
        let smallForBlur = renderNormalizedImage(crisp, maxDimension: 420)
        let blurred = renderGaussianBlurImage(from: smallForBlur, radius: 24.0) ?? smallForBlur

        if let urls = wallpaperFileURLs() {
            if let crispJPG = crisp.jpegData(compressionQuality: 0.85) {
                try? crispJPG.write(to: urls.crisp, options: .atomic)
            }
            if let blurJPG = blurred.jpegData(compressionQuality: 0.82) {
                try? blurJPG.write(to: urls.blurred, options: .atomic)
            }
        }
        return (
            crisp.preparingForDisplay() ?? crisp,
            blurred.preparingForDisplay() ?? blurred
        )
    }

    nonisolated private static func renderNormalizedImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let origSize = image.size
        guard origSize.width > 1, origSize.height > 1 else { return image }
        let longest = max(origSize.width, origSize.height)
        let scaleFactor = longest > maxDimension ? (maxDimension / longest) : 1.0
        let targetSize = CGSize(
            width: max(1, (origSize.width * scaleFactor).rounded()),
            height: max(1, (origSize.height * scaleFactor).rounded())
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    nonisolated private static func renderGaussianBlurImage(from image: UIImage, radius: Double) -> UIImage? {
        #if canImport(CoreImage)
        guard let ciInput = CIImage(image: image) else { return nil }
        let clamped = ciInput.clampedToExtent()
        let filter = CIFilter.gaussianBlur()
        filter.inputImage = clamped
        filter.radius = Float(radius)
        guard let output = filter.outputImage?.cropped(to: ciInput.extent) else { return nil }
        let context = CIContext(options: [.useSoftwareRenderer: false])
        guard let cg = context.createCGImage(output, from: ciInput.extent) else { return nil }
        return UIImage(cgImage: cg, scale: 1.0, orientation: .up)
        #else
        return nil
        #endif
    }
    #endif
}

// MARK: - Device Wallpaper Sync & Preset Switcher Sheet

struct DeviceWallpaperSyncSheet: View {
    @EnvironmentObject private var store: KIWIStore
    @EnvironmentObject private var wallpaperManager: KIWIDeviceWallpaperManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var selectedPhotoItem: PhotosPickerItem? = nil

    var body: some View {
        NavigationStack {
            List {
                Section("本机壁纸双层映射预览（模型内原图 · 模型外高斯模糊）") {
                    #if canImport(UIKit)
                    if let crisp = wallpaperManager.crispImage, let blurred = wallpaperManager.blurredImage {
                        HStack(spacing: 12) {
                            VStack(spacing: 4) {
                                GeometryReader { g in
                                    Image(uiImage: crisp)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: g.size.width, height: g.size.height)
                                        .clipped()
                                }
                                .frame(height: 112)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                Text("模型内 · 与系统桌面一致")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            VStack(spacing: 4) {
                                GeometryReader { g in
                                    Image(uiImage: blurred)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: g.size.width, height: g.size.height)
                                        .clipped()
                                        .overlay(Color.black.opacity(0.18))
                                }
                                .frame(height: 112)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                Text("模型外 · 高斯模糊背景")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)

                        Toggle("显示本机同步壁纸", isOn: Binding(
                            get: { store.theme.useDeviceWallpaper },
                            set: { enabled in
                                store.theme.useDeviceWallpaper = enabled
                                store.theme.wallpaperRevision &+= 1
                                store.saveHostPreferencesAsync()
                            }
                        ))
                        .tint(store.theme.accent.primaryColor)
                    } else {
                        Text("导入当前系统桌面壁纸后，iPhone Duo 模型内将 1:1 清晰还原您的系统桌面壁纸，模型外背景则自动呈现基于该壁纸的平滑高斯模糊效果。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    #endif
                }

                Section("同步方式") {
                    let isProcessingWallpaper = wallpaperManager.isProcessing
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label(
                            isProcessingWallpaper ? "正在生成高斯模糊壁纸..." : "从相册选择本机桌面壁纸",
                            systemImage: "photo.on.rectangle.angled"
                        )
                    }
                    .disabled(isProcessingWallpaper)

                    Button {
                        Task { @MainActor in
                            _ = await wallpaperManager.importFromPasteboard(store: store)
                        }
                    } label: {
                        Label("从剪贴板一键同步壁纸", systemImage: "doc.on.clipboard")
                    }
                    .disabled(wallpaperManager.isProcessing)

                    Button {
                        if let url = URL(string: "shortcuts://create-shortcut") {
                            openURL(url)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Label("用系统「快捷指令」自动同步当前墙纸", systemImage: "square.stack.3d.up.fill")
                            Text("新建 2 步指令：① 获取所有墙纸(或当前墙纸) → 拷贝至剪贴板 ② 打开 URL：kiwi://sync-wallpaper")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if !wallpaperManager.lastStatusMessage.isEmpty {
                        Text(wallpaperManager.lastStatusMessage)
                            .font(.caption)
                            .foregroundStyle(store.theme.accent.primaryColor)
                    }
                }

                Section("内置光学壁纸快速切换") {
                    ForEach(Array(SimulatedHomeWallpaper.presetNames.enumerated()), id: \.offset) { idx, name in
                        Button {
                            store.theme.useDeviceWallpaper = false
                            store.theme.wallpaperPresetIndex = idx
                            store.theme.wallpaperRevision &+= 1
                            store.saveHostPreferencesAsync()
                        } label: {
                            HStack {
                                Text(name)
                                    .foregroundStyle(.white)
                                Spacer()
                                if !store.theme.useDeviceWallpaper && (store.theme.wallpaperPresetIndex % SimulatedHomeWallpaper.presetNames.count) == idx {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(store.theme.accent.primaryColor)
                                }
                            }
                        }
                    }

                    if wallpaperManager.hasSyncedWallpaper {
                        Button("清除已保存的本机壁纸", role: .destructive) {
                            wallpaperManager.clearWallpaper(store: store)
                        }
                    }
                }
            }
            .navigationTitle("本机壁纸同步与切换")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .preferredColorScheme(.dark)
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task { @MainActor in
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        _ = await wallpaperManager.importWallpaperData(data, store: store)
                    }
                    selectedPhotoItem = nil
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Optical Wallpapers + Pre-Rendered Gaussian-Blurred Device Wallpaper (Outer Stage)

struct SimulatedHomeWallpaper: View, Equatable {
    var presetIndex: Int
    var useDeviceWallpaper: Bool = false
    var wallpaperRevision: Int = 0
    #if canImport(UIKit)
    var blurredDeviceWallpaper: UIImage? = nil
    #endif
    var accentPreset: KIWIAccentPreset = .cyberCyan

    static let presetNames = ["极光丝绸", "冰川折射", "落日熔金", "极夜星尘"]

    static func == (lhs: SimulatedHomeWallpaper, rhs: SimulatedHomeWallpaper) -> Bool {
        #if canImport(UIKit)
        let imgPresenceEqual = (lhs.blurredDeviceWallpaper != nil) == (rhs.blurredDeviceWallpaper != nil)
        #else
        let imgPresenceEqual = true
        #endif
        return lhs.presetIndex == rhs.presetIndex
            && lhs.useDeviceWallpaper == rhs.useDeviceWallpaper
            && lhs.wallpaperRevision == rhs.wallpaperRevision
            && lhs.accentPreset == rhs.accentPreset
            && imgPresenceEqual
    }

    var body: some View {
        ZStack {
            #if canImport(UIKit)
            if useDeviceWallpaper, let blurred = blurredDeviceWallpaper {
                GeometryReader { geo in
                    Image(uiImage: blurred)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .overlay(Color.black.opacity(0.20))
                }
            } else {
                opticalPresetBackground
            }
            #else
            opticalPresetBackground
            #endif
        }
    }

    @ViewBuilder
    private var opticalPresetBackground: some View {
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
