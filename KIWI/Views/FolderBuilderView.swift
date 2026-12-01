import SwiftUI
import PhotosUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Large Folder Local App Configuration Studio
// 1. Scans physical iPhone installed apps (`UIApplication.shared.canOpenURL` via 48 `LSApplicationQueriesSchemes`)
// 2. Searches ANY iOS app by name (`iTunes Search API`), auto-fetching real App Icons & Bundle IDs
// 3. Supports Apple Shortcuts (`shortcuts://run-shortcut?name=...`) + custom local Photo Library icons so 100% of local apps work!

struct FolderBuilderView: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.openURL) private var openURL
    @State private var selectedFolderIndex: Int = 0
    @State private var installedSchemes: Set<String> = []
    @State private var hasScannedDevice: Bool = false
    @State private var filterInstalledOnly: Bool = false
    @State private var localFilterKeyword: String = ""

    // App Store / Any Local App Search
    @State private var appStoreQuery: String = ""
    @State private var isSearchingStore: Bool = false
    @State private var searchResults: [AppStoreSearchCandidate] = []
    @State private var addingTrackID: Int? = nil

    // Custom / Edit App Sheet
    @State private var showEditAppSheet: Bool = false
    @State private var editingAppIndex: Int? = nil
    @State private var draftApp: LauncherAppItem = LauncherAppItem(name: "", urlScheme: "shortcuts://")
    @State private var selectedPhotoItem: PhotosPickerItem? = nil

    var body: some View {
        let safeIdx = min(max(0, selectedFolderIndex), max(0, store.folders.count - 1))

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                headerBar

                folderSlotTabs(safeIdx: safeIdx)

                if !store.folders.isEmpty {
                    let currentFolder = store.folders[safeIdx]
                    let previewTheme = currentFolder.resolvedTheme(fallback: store.theme)

                    // 1. Live Folder Preview
                    KIWISurfaceCard(theme: previewTheme, cornerRadius: 30, padding: 18) {
                        LargeFolderContentView(folder: currentFolder, theme: store.theme, size: .large)
                    }

                    // 2. Configured Local Apps in Current Folder (Reorder / Edit / Test Launch / Delete)
                    configuredAppsCard(safeIdx: safeIdx, currentFolder: currentFolder)

                    // 3. Scan & Add Installed Local Apps on This iPhone
                    onDeviceScannerCard(safeIdx: safeIdx, currentFolder: currentFolder)

                    // 4. Search ANY iOS App & Pull Official App Icon
                    anyLocalAppSearchCard(safeIdx: safeIdx)

                    // 5. Independent Folder Appearance Settings
                    independentAppearanceCard(safeIdx: safeIdx, currentFolder: currentFolder)
                }

                Spacer(minLength: 96)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .onAppear {
            installedSchemes = LocalAppDiscoveryService.scanInstalledPresetSchemes()
            hasScannedDevice = true
        }
        .sheet(isPresented: $showEditAppSheet) {
            appEditorSheet(safeIdx: safeIdx)
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("大文件夹 · 本地应用配置")
                    .font(KIWIDesignTokens.pageTitleFont)
                    .foregroundStyle(.white)
                Text("自动检测本机已安装应用，支持搜索任意本地应用拉取真实图标或绑定快捷指令")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.60))
            }
            Spacer()
            Button {
                let newFolder = LauncherFolder(
                    title: "本地应用 \(store.folders.count + 1)",
                    gridLayout: .grid3x3,
                    showAppLabels: true,
                    apps: Array(KIWIStore.presetAppLibrary.prefix(9))
                )
                store.folders.append(newFolder)
                selectedFolderIndex = store.folders.count - 1
                store.saveAndReloadWidgets()
            } label: {
                Label("新建文件夹", systemImage: "folder.badge.plus")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.white))
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
        }
    }

    private func folderSlotTabs(safeIdx: Int) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(store.folders.enumerated()), id: \.element.id) { idx, folder in
                    let active = (idx == safeIdx)
                    Button {
                        selectedFolderIndex = idx
                    } label: {
                        Text("文件夹 \(idx + 1) · \(folder.title)")
                            .font(.system(size: 12, weight: active ? .semibold : .medium))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.08)))
                            .foregroundStyle(active ? .black : .white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Configured Local Apps List (Edit, Reorder, Test Open)

    private func configuredAppsCard(safeIdx: Int, currentFolder: LauncherFolder) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("当前文件夹应用 (\(currentFolder.apps.count))")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Button {
                        editingAppIndex = nil
                        draftApp = LauncherAppItem(
                            name: "",
                            urlScheme: "",
                            shortcutName: "",
                            symbolName: "app.fill",
                            tintHex: "#5CE1F5"
                        )
                        showEditAppSheet = true
                    } label: {
                        Label("手动新增本地应用", systemImage: "plus.circle.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(store.theme.accent.primaryColor)
                    }
                    .buttonStyle(.plain)
                }

                ForEach(Array(currentFolder.apps.enumerated()), id: \.element.id) { idx, app in
                    HStack(spacing: 10) {
                        appThumbnail(app: app)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white)
                            Text(app.urlScheme.isEmpty ? "快捷指令: \(app.shortcutName)" : app.urlScheme)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.45))
                                .lineLimit(1)
                        }

                        Spacer()

                        // Test Open on Device via SwiftUI Environment openURL
                        Button {
                            openURL(app.launchURL)
                        } label: {
                            Text("测试")
                                .font(.system(size: 10.5, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.10)))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)

                        // Edit App Config & Icon
                        Button {
                            editingAppIndex = idx
                            draftApp = app
                            showEditAppSheet = true
                        } label: {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                        .buttonStyle(.plain)

                        // Move Up
                        if idx > 0 {
                            Button {
                                store.folders[safeIdx].apps.swapAt(idx, idx - 1)
                                store.saveAndReloadWidgets()
                            } label: {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            .buttonStyle(.plain)
                        }

                        // Remove
                        Button(role: .destructive) {
                            store.folders[safeIdx].apps.removeAll { $0.id == app.id }
                            store.saveAndReloadWidgets()
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(.red.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    @ViewBuilder
    private func appThumbnail(app: LauncherAppItem) -> some View {
        #if canImport(UIKit)
        if let data = app.customIconData, let uiImg = UIImage(data: data) {
            Image(uiImage: uiImg)
                .resizable()
                .scaledToFill()
                .frame(width: 28, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        } else {
            Image(systemName: app.symbolName)
                .foregroundStyle(Color(kiwiHex: app.tintHex))
                .frame(width: 28, height: 28)
        }
        #else
        Image(systemName: app.symbolName)
            .foregroundStyle(Color(kiwiHex: app.tintHex))
            .frame(width: 28, height: 28)
        #endif
    }

    // MARK: - On-Device Installed Local App Scanner (48 Preset Schemes)

    private func onDeviceScannerCard(safeIdx: Int, currentFolder: LauncherFolder) -> some View {
        let filteredCatalog = KIWIStore.presetAppLibrary.filter { item in
            let matchesInstall = !filterInstalledOnly || installedSchemes.contains(item.urlScheme)
            let kw = localFilterKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesKeyword = kw.isEmpty || item.name.localizedCaseInsensitiveContains(kw) || item.category.localizedCaseInsensitiveContains(kw)
            return matchesInstall && matchesKeyword
        }

        return KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("本机已装应用扫描与快速添加")
                            .font(.system(size: 14, weight: .semibold))
                        Text(hasScannedDevice ? "已检测到本机支持直连唤起 \(installedSchemes.count) 款常用应用" : "点击扫描检测当前 iPhone 已安装应用")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.52))
                    }
                    Spacer()
                    Button {
                        installedSchemes = LocalAppDiscoveryService.scanInstalledPresetSchemes()
                        hasScannedDevice = true
                    } label: {
                        Label("重新扫描本机", systemImage: "iphone.radiowaves.left.and.right")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6.5)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    TextField("筛选应用名或分类 (如: 微信 / AI / 系统原生)", text: $localFilterKeyword)
                        .font(.system(size: 12))
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))

                    Button {
                        filterInstalledOnly.toggle()
                    } label: {
                        Text(filterInstalledOnly ? "仅看本机已装" : "全部应用库")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 10).fill(filterInstalledOnly ? Color.white : Color.white.opacity(0.08)))
                            .foregroundStyle(filterInstalledOnly ? .black : .white)
                    }
                    .buttonStyle(.plain)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                    ForEach(filteredCatalog) { preset in
                        let inFolder = currentFolder.apps.contains(where: { $0.name == preset.name })
                        let isInstalled = installedSchemes.contains(preset.urlScheme)

                        Button {
                            if !inFolder {
                                var copy = preset
                                copy.id = UUID()
                                store.folders[safeIdx].apps.append(copy)
                                store.saveAndReloadWidgets()
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 5) {
                                    Image(systemName: preset.symbolName)
                                        .font(.system(size: 12))
                                        .foregroundStyle(Color(kiwiHex: preset.tintHex))
                                    Text(preset.name)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .lineLimit(1)
                                }
                                Text(inFolder ? "已在文件夹" : (isInstalled ? "● 本机已装" : preset.category))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(isInstalled ? store.theme.accent.primaryColor : .white.opacity(0.42))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(inFolder ? Color.white.opacity(0.18) : Color.white.opacity(0.06))
                            )
                            .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Search ANY App on Phone & Auto-Pull Official Icon

    private func anyLocalAppSearchCard(safeIdx: Int) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text("搜索任意本机应用（自动拉取真实图标）")
                    .font(.system(size: 14, weight: .semibold))
                Text("输入手机上安装的任意应用名（如：米家、滴答清单、招商银行、1Password），自动获取真实图标与 Bundle ID；无公开 URL Scheme 的应用会自动绑定快捷指令唤起。")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.54))

                HStack(spacing: 8) {
                    TextField("输入任意应用名称搜索...", text: $appStoreQuery)
                        .font(.system(size: 12.5))
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))
                        .onSubmit {
                            triggerCatalogSearch()
                        }

                    Button {
                        triggerCatalogSearch()
                    } label: {
                        Text(isSearchingStore ? "搜索中..." : "搜索")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 11).fill(Color.white))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }

                if !searchResults.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(searchResults) { candidate in
                            HStack(spacing: 10) {
                                AsyncImage(url: URL(string: candidate.artworkUrl100)) { img in
                                    img.resizable().scaledToFill()
                                } placeholder: {
                                    Color.white.opacity(0.1)
                                }
                                .frame(width: 34, height: 34)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(candidate.trackName)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .lineLimit(1)
                                    Text(candidate.bundleId)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.45))
                                        .lineLimit(1)
                                }

                                Spacer()

                                Button {
                                    Task {
                                        addingTrackID = candidate.trackId
                                        let built = await LocalAppDiscoveryService.buildLauncherItem(from: candidate)
                                        store.folders[safeIdx].apps.append(built)
                                        store.saveAndReloadWidgets()
                                        addingTrackID = nil
                                    }
                                } label: {
                                    Text(addingTrackID == candidate.trackId ? "添加中..." : "添加图标")
                                        .font(.system(size: 11, weight: .semibold))
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(Color.white.opacity(0.16)))
                                        .foregroundStyle(.white)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
            }
        }
    }

    private func triggerCatalogSearch() {
        Task {
            isSearchingStore = true
            searchResults = await LocalAppDiscoveryService.searchAppsCatalog(query: appStoreQuery)
            isSearchingStore = false
        }
    }

    // MARK: - Independent Folder Appearance Panel

    private func independentAppearanceCard(safeIdx: Int, currentFolder: LauncherFolder) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("大文件夹独立外观设置", systemImage: "paintbrush.pointed.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(store.theme.accent.primaryColor)
                    Spacer()
                    Toggle("独立于全局风格", isOn: Binding(
                        get: { store.folders[safeIdx].styleSettings.useIndependentStyle },
                        set: { store.folders[safeIdx].styleSettings.useIndependentStyle = $0; store.saveAndReloadWidgets() }
                    ))
                    .font(.system(size: 12))
                    .tint(store.theme.accent.primaryColor)
                }

                if currentFolder.styleSettings.useIndependentStyle {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(KIWIVisualStyle.allCases) { st in
                                let active = (currentFolder.styleSettings.customStyle == st)
                                Button {
                                    store.folders[safeIdx].styleSettings.customStyle = st
                                    store.saveAndReloadWidgets()
                                } label: {
                                    Text(st.shortName)
                                        .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.08)))
                                        .foregroundStyle(active ? .black : .white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("文件夹底色浓度 (0% = 全透明无底框)")
                                .font(.system(size: 12))
                            Spacer()
                            Text("\(Int((currentFolder.styleSettings.backgroundOpacity * 100).rounded()))%")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(store.theme.accent.primaryColor)
                        }
                        Slider(
                            value: Binding(
                                get: { store.folders[safeIdx].styleSettings.backgroundOpacity },
                                set: { store.folders[safeIdx].styleSettings.backgroundOpacity = $0; store.saveAndReloadWidgets() }
                            ),
                            in: 0.0...0.35
                        )
                        .tint(.white)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("应用图标圆角曲率")
                                .font(.system(size: 12))
                            Spacer()
                            Text(currentFolder.styleSettings.iconCornerRatio > 0.42 ? "圆形胶囊" : "iOS 超椭圆")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        Slider(
                            value: Binding(
                                get: { store.folders[safeIdx].styleSettings.iconCornerRatio },
                                set: { store.folders[safeIdx].styleSettings.iconCornerRatio = $0; store.saveAndReloadWidgets() }
                            ),
                            in: 0.20...0.50
                        )
                        .tint(.white)
                    }

                    HStack(spacing: 16) {
                        Toggle("显示顶部标题", isOn: Binding(
                            get: { store.folders[safeIdx].styleSettings.showFolderHeader },
                            set: { store.folders[safeIdx].styleSettings.showFolderHeader = $0; store.saveAndReloadWidgets() }
                        ))
                        .font(.system(size: 12))

                        Toggle("彩色符号图标", isOn: Binding(
                            get: { store.folders[safeIdx].styleSettings.coloredGlyphs },
                            set: { store.folders[safeIdx].styleSettings.coloredGlyphs = $0; store.saveAndReloadWidgets() }
                        ))
                        .font(.system(size: 12))
                    }
                    .tint(store.theme.accent.primaryColor)
                }

                Divider().overlay(Color.white.opacity(0.08))

                HStack {
                    TextField("文件夹标题", text: Binding(
                        get: { store.folders[safeIdx].title },
                        set: { store.folders[safeIdx].title = $0; store.saveAndReloadWidgets() }
                    ))
                    .font(.system(size: 13, weight: .medium))
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))

                    Picker("网格", selection: Binding(
                        get: { store.folders[safeIdx].gridLayout },
                        set: { store.folders[safeIdx].gridLayout = $0; store.saveAndReloadWidgets() }
                    )) {
                        ForEach(FolderGridLayout.allCases) { layout in
                            Text(layout.rawValue).tag(layout)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(.white)
                }
            }
        }
    }

    // MARK: - Local App Editor & Custom Photo Icon Sheet

    private func appEditorSheet(safeIdx: Int) -> some View {
        NavigationStack {
            Form {
                Section("本机应用信息") {
                    TextField("显示名称 (如: 米家 / 滴答清单)", text: $draftApp.name)
                    TextField("直接 URL Scheme (如: mijia://，可留空)", text: $draftApp.urlScheme)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("快捷指令名称 (无 Scheme 时填，如: 打开米家)", text: $draftApp.shortcutName)
                    TextField("SF Symbol 备用符号 (如: house.fill)", text: $draftApp.symbolName)
                        .textInputAutocapitalization(.never)
                }

                Section("本机相册自定义图标") {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("从手机相册选择应用图标", systemImage: "photo.badge.plus")
                    }
                    .onChange(of: selectedPhotoItem) { _, newItem in
                        guard let newItem else { return }
                        Task {
                            if let raw = try? await newItem.loadTransferable(type: Data.self),
                               let compressed = LocalAppDiscoveryService.downscaleImageData(raw) {
                                draftApp.customIconData = compressed
                            }
                        }
                    }

                    if draftApp.customIconData != nil {
                        Button("清除自定义图片图标，恢复矢量符号", role: .destructive) {
                            draftApp.customIconData = nil
                        }
                    }
                }

                Section {
                    Button(editingAppIndex == nil ? "添加至当前大文件夹" : "保存本地应用修改") {
                        guard !draftApp.name.trimmingCharacters(in: .whitespaces).isEmpty,
                              safeIdx < store.folders.count else { return }
                        if let idx = editingAppIndex, idx < store.folders[safeIdx].apps.count {
                            store.folders[safeIdx].apps[idx] = draftApp
                        } else {
                            draftApp.id = UUID()
                            store.folders[safeIdx].apps.append(draftApp)
                        }
                        store.saveAndReloadWidgets()
                        showEditAppSheet = false
                    }
                }
            }
            .navigationTitle(editingAppIndex == nil ? "新增本地应用" : "编辑本地应用")
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.medium, .large])
    }
}
