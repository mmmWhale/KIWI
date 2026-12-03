import SwiftUI
import PhotosUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Large Folder Local App Configuration Studio
// Fixes:
// 1. Dedicated Folder Title & Grid Editor right at the top (smooth Chinese IME typing, zero focus loss!)
// 2. Crash-proof App Search & Icon Add (`@MainActor` state updates + bounds checks + deduplication)
// 3. Single-line buttons & labels everywhere (zero text wrapping!)

struct FolderBuilderView: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.openURL) private var openURL
    @Environment(\.kiwiIsWideCanvas) private var isWideCanvas
    @Environment(\.kiwiContentWidth) private var contentWidth
    @State private var selectedFolderIndex: Int = 0
    @State private var folderTitleDraft: String = ""
    @State private var titleSavedToast: Bool = false

    @State private var installedSchemes: Set<String> = []
    @State private var hasScannedDevice: Bool = false
    @State private var filterInstalledOnly: Bool = false
    @State private var localFilterKeyword: String = ""

    // App Store / Any Local App Search
    @State private var appStoreQuery: String = ""
    @State private var isSearchingStore: Bool = false
    @State private var searchResults: [AppStoreSearchCandidate] = []
    @State private var searchFeedback: String = ""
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

                    if isWideCanvas {
                        let colWidth = max(240, floor((contentWidth - 32 - 14) * 0.5))
                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 14) {
                                // 1. Live Folder Preview (Locked 1:1 / 2:1 iOS Widget Aspect Ratio — Never Stretches!)
                                liveFolderPreviewCard(currentFolder: currentFolder, previewTheme: previewTheme, availableWidth: colWidth)

                                // 2. Dedicated Folder Name & Grid Card
                                folderRenameAndGridCard(safeIdx: safeIdx)

                                // 6. Independent Folder Appearance Settings
                                independentAppearanceCard(safeIdx: safeIdx, currentFolder: currentFolder)
                            }
                            .frame(width: colWidth, alignment: .top)

                            VStack(spacing: 14) {
                                // 3. Configured Local Apps in Current Folder
                                configuredAppsCard(safeIdx: safeIdx, currentFolder: currentFolder)

                                // 4. Scan & Add Installed Local Apps on This iPhone
                                onDeviceScannerCard(safeIdx: safeIdx, currentFolder: currentFolder)

                                // 5. Search ANY iOS App & Pull Official App Icon
                                anyLocalAppSearchCard(safeIdx: safeIdx)
                            }
                            .frame(width: colWidth, alignment: .top)
                        }
                    } else {
                        // 1. Live Folder Preview (Locked iOS Widget Aspect Ratio)
                        liveFolderPreviewCard(currentFolder: currentFolder, previewTheme: previewTheme, availableWidth: max(240, contentWidth - 32))

                        // 2. Dedicated Folder Name & Grid Card (Top-level, IME-safe!)
                        folderRenameAndGridCard(safeIdx: safeIdx)

                        // 3. Configured Local Apps in Current Folder
                        configuredAppsCard(safeIdx: safeIdx, currentFolder: currentFolder)

                        // 4. Scan & Add Installed Local Apps on This iPhone
                        onDeviceScannerCard(safeIdx: safeIdx, currentFolder: currentFolder)

                        // 5. Search ANY iOS App & Pull Official App Icon
                        anyLocalAppSearchCard(safeIdx: safeIdx)

                        // 6. Independent Folder Appearance Settings
                        independentAppearanceCard(safeIdx: safeIdx, currentFolder: currentFolder)
                    }
                }

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { KIWIKeyboard.dismiss() }
            )
        }
        .kiwiDismissKeyboardOnTap()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                KIWIDotMatrixTitle("大文件夹", theme: store.theme)
            }
            .kiwiNoGlassPill()

            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    createNewFolder()
                } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .accessibilityLabel("新建文件夹")
            }

            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("收起键盘") {
                    KIWIKeyboard.dismiss()
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(store.theme.accent.primaryColor)
            }
        }
        .onAppear {
            syncTitleDraft(index: safeIdx)
            installedSchemes = LocalAppDiscoveryService.scanInstalledPresetSchemes()
            hasScannedDevice = true
        }
        .onChange(of: selectedFolderIndex) { _, newIdx in
            syncTitleDraft(index: newIdx)
        }
        .sheet(isPresented: $showEditAppSheet) {
            appEditorSheet(safeIdx: safeIdx)
        }
    }

    private func syncTitleDraft(index: Int) {
        guard !store.folders.isEmpty else { return }
        let clamped = min(max(0, index), store.folders.count - 1)
        folderTitleDraft = store.folders[clamped].title
    }

    private func commitFolderTitle(safeIdx: Int) {
        let clean = folderTitleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, safeIdx < store.folders.count else { return }
        store.folders[safeIdx].title = clean
        store.saveAndReloadWidgets()
        withAnimation { titleSavedToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation { titleSavedToast = false }
        }
    }

    private func createNewFolder() {
        KIWIKeyboard.dismiss()
        let newFolder = LauncherFolder(
            title: "本地应用 \(store.folders.count + 1)",
            gridLayout: .grid3x3,
            showAppLabels: true,
            apps: Array(KIWIStore.presetAppLibrary.prefix(9))
        )
        store.folders.append(newFolder)
        selectedFolderIndex = store.folders.count - 1
        syncTitleDraft(index: selectedFolderIndex)
        store.saveAndReloadWidgets()
    }

    private func liveFolderPreviewCard(currentFolder: LauncherFolder, previewTheme: KIWIThemeConfiguration, availableWidth: CGFloat) -> some View {
        let isWideMedium = (currentFolder.gridLayout == .grid2x4)
        let cardSize: KIWICardSize = isWideMedium ? .medium : .large
        let targetW = max(240, availableWidth)
        let targetH = isWideMedium ? round(targetW / 2.08) : targetW

        return KIWISurfaceCard(theme: previewTheme, cornerRadius: 26, padding: 18) {
            LargeFolderContentView(
                folder: currentFolder,
                theme: store.theme,
                size: cardSize,
                fitContainer: true
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: targetW, height: targetH)
    }

    private var headerBar: some View {
        Text("自定义文件夹名称、扫描本机已装应用或搜索拉取真实图标")
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.60))
            .lineLimit(1)
    }

    private func folderSlotTabs(safeIdx: Int) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(store.folders.enumerated()), id: \.element.id) { idx, folder in
                    let active = (idx == safeIdx)
                    Button {
                        selectedFolderIndex = idx
                    } label: {
                        Text("\(idx + 1) · \(folder.title)")
                            .font(.system(size: 12, weight: active ? .semibold : .medium))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.08)))
                            .foregroundStyle(active ? Color.black : Color.white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Top-Level IME-Safe Folder Rename & Grid Layout Card

    private func folderRenameAndGridCard(safeIdx: Int) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("文件夹名称与排版")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer()
                    Picker("网格", selection: Binding(
                        get: { safeIdx < store.folders.count ? store.folders[safeIdx].gridLayout : .grid3x3 },
                        set: { newVal in
                            guard safeIdx < store.folders.count else { return }
                            store.folders[safeIdx].gridLayout = newVal
                            store.saveAndReloadWidgets()
                        }
                    )) {
                        ForEach(FolderGridLayout.allCases) { layout in
                            Text(layout.rawValue).tag(layout)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(.white)
                }

                HStack(spacing: 8) {
                    TextField("输入自定义文件夹名称...", text: $folderTitleDraft)
                        .font(.system(size: 13, weight: .medium))
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.08)))
                        .submitLabel(.done)
                        .onSubmit {
                            commitFolderTitle(safeIdx: safeIdx)
                        }

                    Button {
                        commitFolderTitle(safeIdx: safeIdx)
                    } label: {
                        Text(titleSavedToast ? "已保存" : "保存名称")
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 11).fill(Color.white))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Configured Local Apps List

    private func configuredAppsCard(safeIdx: Int, currentFolder: LauncherFolder) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("当前应用 (\(currentFolder.apps.count))")
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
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
                        Label("手动新增", systemImage: "plus.circle.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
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
                                .lineLimit(1)
                            Text(app.urlScheme.isEmpty ? "快捷指令: \(app.shortcutName)" : app.urlScheme)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.45))
                                .lineLimit(1)
                        }

                        Spacer(minLength: 6)

                        Button {
                            openURL(app.launchURL)
                        } label: {
                            Text("测试")
                                .font(.system(size: 10.5, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.10)))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)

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

                        if idx > 0 {
                            Button {
                                guard safeIdx < store.folders.count, idx < store.folders[safeIdx].apps.count else { return }
                                store.folders[safeIdx].apps.swapAt(idx, idx - 1)
                                store.saveAndReloadWidgets()
                            } label: {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            .buttonStyle(.plain)
                        }

                        Button(role: .destructive) {
                            guard safeIdx < store.folders.count else { return }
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
        if let data = app.customIconData, let uiImg = KIWIFolderIconImageCache.image(for: app.id, data: data) {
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

    // MARK: - On-Device Installed Local App Scanner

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
                        Text("本机已装应用扫描")
                            .font(.system(size: 14, weight: .semibold))
                            .lineLimit(1)
                        Text(hasScannedDevice ? "已检测本机直连支持 \(installedSchemes.count) 款" : "点击扫描检测已安装应用")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.52))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Button {
                        installedSchemes = LocalAppDiscoveryService.scanInstalledPresetSchemes()
                        hasScannedDevice = true
                    } label: {
                        Label("重新扫描", systemImage: "iphone.radiowaves.left.and.right")
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6.5)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    TextField("筛选应用名或分类...", text: $localFilterKeyword)
                        .font(.system(size: 12))
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))

                    Button {
                        filterInstalledOnly.toggle()
                    } label: {
                        Text(filterInstalledOnly ? "仅已装" : "全部库")
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 10).fill(filterInstalledOnly ? Color.white : Color.white.opacity(0.08)))
                            .foregroundStyle(filterInstalledOnly ? Color.black : Color.white)
                    }
                    .buttonStyle(.plain)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                    ForEach(filteredCatalog) { preset in
                        let inFolder = currentFolder.apps.contains(where: { $0.name == preset.name })
                        let isInstalled = installedSchemes.contains(preset.urlScheme)

                        Button {
                            guard !inFolder, safeIdx < store.folders.count else { return }
                            var copy = preset
                            copy.id = UUID()
                            store.folders[safeIdx].apps.append(copy)
                            store.saveAndReloadWidgets()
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
                                    .foregroundStyle(isInstalled ? store.theme.accent.primaryColor : Color.white.opacity(0.42))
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

    // MARK: - Search ANY App on Phone & Auto-Pull Official Icon (Crash-Proof @MainActor!)

    private func anyLocalAppSearchCard(safeIdx: Int) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text("搜索任意本机应用（拉取真实图标）")
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                Text("支持搜索手机上的任意应用（如：米家、滴答清单、招商银行），自动拉取图标；无公开 URL Scheme 时自动绑定快捷指令。")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.54))

                HStack(spacing: 8) {
                    TextField("输入任意应用名称搜索...", text: $appStoreQuery)
                        .font(.system(size: 12.5))
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))
                        .submitLabel(.search)
                        .onSubmit {
                            triggerCatalogSearch()
                        }

                    Button {
                        triggerCatalogSearch()
                    } label: {
                        Text(isSearchingStore ? "搜索中" : "搜索")
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 11).fill(Color.white))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                    .disabled(isSearchingStore)
                }

                if !searchFeedback.isEmpty {
                    Text(searchFeedback)
                        .font(.system(size: 11))
                        .foregroundStyle(store.theme.accent.primaryColor)
                }

                if !searchResults.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(searchResults) { candidate in
                            HStack(spacing: 10) {
                                if let iconURL = URL(string: candidate.artworkUrl100), !candidate.artworkUrl100.isEmpty {
                                    AsyncImage(url: iconURL) { img in
                                        img.resizable().scaledToFill()
                                    } placeholder: {
                                        Color.white.opacity(0.1)
                                    }
                                    .frame(width: 34, height: 34)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                } else {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color.white.opacity(0.1))
                                        .frame(width: 34, height: 34)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(candidate.trackName)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .lineLimit(1)
                                    Text(candidate.bundleId)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.45))
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 6)

                                Button {
                                    addSearchedCandidate(candidate, folderIndex: safeIdx)
                                } label: {
                                    Text(addingTrackID == candidate.trackId ? "添加中" : "添加")
                                        .font(.system(size: 11, weight: .semibold))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(Color.white.opacity(0.16)))
                                        .foregroundStyle(.white)
                                }
                                .buttonStyle(.plain)
                                .disabled(addingTrackID != nil)
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
            }
        }
    }

    private func triggerCatalogSearch() {
        let q = appStoreQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        Task { @MainActor in
            isSearchingStore = true
            searchFeedback = ""
            let results = await LocalAppDiscoveryService.searchAppsCatalog(query: q)
            searchResults = results
            if results.isEmpty {
                searchFeedback = "未搜索到匹配应用，可尝试英文名或使用上方「手动新增」"
            }
            isSearchingStore = false
        }
    }

    private func addSearchedCandidate(_ candidate: AppStoreSearchCandidate, folderIndex: Int) {
        Task { @MainActor in
            addingTrackID = candidate.trackId
            let built = await LocalAppDiscoveryService.buildLauncherItem(from: candidate)
            if folderIndex < store.folders.count {
                store.folders[folderIndex].apps.append(built)
                store.saveAndReloadWidgets()
                searchFeedback = "已将「\(built.name)」添加至当前大文件夹"
            }
            addingTrackID = nil
        }
    }

    // MARK: - Independent Folder Appearance Panel

    private func independentAppearanceCard(safeIdx: Int, currentFolder: LauncherFolder) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("大文件夹独立外观", systemImage: "paintbrush.pointed.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(store.theme.accent.primaryColor)
                        .lineLimit(1)
                    Spacer()
                    Toggle("独立风格", isOn: Binding(
                        get: { safeIdx < store.folders.count ? store.folders[safeIdx].styleSettings.useIndependentStyle : false },
                        set: { newVal in
                            guard safeIdx < store.folders.count else { return }
                            store.folders[safeIdx].styleSettings.useIndependentStyle = newVal
                            store.saveAndReloadWidgets()
                        }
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
                                    guard safeIdx < store.folders.count else { return }
                                    store.folders[safeIdx].styleSettings.customStyle = st
                                    store.saveAndReloadWidgets()
                                } label: {
                                    Text(st.shortName)
                                        .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.08)))
                                        .foregroundStyle(active ? Color.black : Color.white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("文件夹底色浓度 (0% = 无框)")
                                .font(.system(size: 12))
                                .lineLimit(1)
                            Spacer()
                            Text("\(Int((currentFolder.styleSettings.backgroundOpacity * 100).rounded()))%")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(store.theme.accent.primaryColor)
                        }
                        Slider(
                            value: Binding(
                                get: { safeIdx < store.folders.count ? store.folders[safeIdx].styleSettings.backgroundOpacity : 0.03 },
                                set: { newVal in
                                    guard safeIdx < store.folders.count else { return }
                                    store.folders[safeIdx].styleSettings.backgroundOpacity = newVal
                                    store.saveAndReloadWidgets()
                                }
                            ),
                            in: 0.0...0.35
                        )
                        .tint(.white)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("图标圆角曲率")
                                .font(.system(size: 12))
                                .lineLimit(1)
                            Spacer()
                            Text(currentFolder.styleSettings.iconCornerRatio > 0.42 ? "圆形" : "超椭圆")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        Slider(
                            value: Binding(
                                get: { safeIdx < store.folders.count ? store.folders[safeIdx].styleSettings.iconCornerRatio : 0.28 },
                                set: { newVal in
                                    guard safeIdx < store.folders.count else { return }
                                    store.folders[safeIdx].styleSettings.iconCornerRatio = newVal
                                    store.saveAndReloadWidgets()
                                }
                            ),
                            in: 0.20...0.50
                        )
                        .tint(.white)
                    }

                    HStack(spacing: 16) {
                        Toggle("显示标题", isOn: Binding(
                            get: { safeIdx < store.folders.count ? store.folders[safeIdx].styleSettings.showFolderHeader : true },
                            set: { newVal in
                                guard safeIdx < store.folders.count else { return }
                                store.folders[safeIdx].styleSettings.showFolderHeader = newVal
                                store.saveAndReloadWidgets()
                            }
                        ))
                        .font(.system(size: 12))

                        Toggle("彩色符号", isOn: Binding(
                            get: { safeIdx < store.folders.count ? store.folders[safeIdx].styleSettings.coloredGlyphs : true },
                            set: { newVal in
                                guard safeIdx < store.folders.count else { return }
                                store.folders[safeIdx].styleSettings.coloredGlyphs = newVal
                                store.saveAndReloadWidgets()
                            }
                        ))
                        .font(.system(size: 12))
                    }
                    .tint(store.theme.accent.primaryColor)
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
                        Task { @MainActor in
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showEditAppSheet = false }
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.medium, .large])
    }
}
