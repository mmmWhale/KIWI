import SwiftUI
import PhotosUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Streamlined Large Folder Studio (Delete Folder + 1×1 / 2×8 Shortcuts Grid + Dot-Matrix Font + Clean 3-Tab UX)

struct FolderBuilderView: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.openURL) private var openURL
    @Environment(\.kiwiIsWideCanvas) private var isWideCanvas
    @Environment(\.kiwiContentWidth) private var contentWidth

    private enum FolderSubPanel: String, CaseIterable, Identifiable {
        case apps = "已配应用"
        case add = "添加应用"
        case style = "外观定制"

        var id: String { rawValue }
    }

    @State private var selectedFolderIndex: Int = 0
    @State private var activeSubPanel: FolderSubPanel = .apps
    @State private var folderTitleDraft: String = ""
    @State private var titleSavedToast: Bool = false
    @State private var showDeleteFolderConfirm: Bool = false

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
    @State private var draftApp: LauncherAppItem = LauncherAppItem(name: "", urlScheme: "")
    @State private var universalLinkVerifyMessage: String = ""

    var body: some View {
        let safeIdx = min(max(0, selectedFolderIndex), max(0, store.folders.count - 1))
        let safeContentW = contentWidth > 0 ? contentWidth : 362
        let singleColW = max(240, safeContentW - 32)

        ScrollViewReader { scrollProxy in
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                folderSlotStrip(safeIdx: safeIdx)

                if !store.folders.isEmpty {
                    let currentFolder = store.folders[safeIdx]
                    let syncedState = store.syncedFolderShortcuts[currentFolder.id.uuidString]
                    let syncedPreview = currentFolder.applyingSyncedShortcuts(
                        syncedState,
                        presetLibrary: KIWIStore.presetAppLibrary
                    )
                    let previewTheme = currentFolder.resolvedTheme(fallback: store.theme)
                    let totalDisplayCount = syncedPreview.folder.apps.count

                    if isWideCanvas {
                        let colWidth = max(240, floor((safeContentW - 32 - 14) * 0.5))
                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 14) {
                                heroPreviewAndRatioCard(
                                    safeIdx: safeIdx,
                                    currentFolder: currentFolder,
                                    previewFolder: syncedPreview.folder,
                                    syncedCount: syncedState?.items.count ?? 0,
                                    previewTheme: previewTheme,
                                    availableWidth: colWidth
                                )
                            }
                            .frame(width: colWidth, alignment: .top)

                            // Unified right workspace card whose top edge aligns pixel-flush with the left preview card!
                            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                                VStack(alignment: .leading, spacing: 12) {
                                    subPanelSegmentedBar(appCount: totalDisplayCount)
                                    activeSubPanelInnerContent(
                                        safeIdx: safeIdx,
                                        currentFolder: currentFolder,
                                        syncedState: syncedState,
                                        syncedAppIDs: syncedPreview.syncedAppIDs,
                                        widgetOnlyItems: syncedPreview.widgetOnlyItems
                                    )
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(width: colWidth, alignment: .top)
                        }
                    } else {
                        heroPreviewAndRatioCard(
                            safeIdx: safeIdx,
                            currentFolder: currentFolder,
                            previewFolder: syncedPreview.folder,
                            syncedCount: syncedState?.items.count ?? 0,
                            previewTheme: previewTheme,
                            availableWidth: singleColW
                        )
                        .frame(width: singleColW, alignment: .topLeading)

                        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                            VStack(alignment: .leading, spacing: 12) {
                                subPanelSegmentedBar(appCount: totalDisplayCount)
                                activeSubPanelInnerContent(
                                    safeIdx: safeIdx,
                                    currentFolder: currentFolder,
                                    syncedState: syncedState,
                                    syncedAppIDs: syncedPreview.syncedAppIDs,
                                    widgetOnlyItems: syncedPreview.widgetOnlyItems
                                )
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(width: singleColW, alignment: .topLeading)
                        .id("folderSubPanelCard")
                    }
                } else {
                    emptyFoldersPlaceholder
                        .frame(width: singleColW, alignment: .topLeading)
                }

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .frame(width: safeContentW, alignment: .topLeading)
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

            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    createNewFolder()
                } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .accessibilityLabel("新建文件夹")

                Button(role: .destructive) {
                    KIWIKeyboard.dismiss()
                    showDeleteFolderConfirm = true
                } label: {
                    Image(systemName: "trash")
                }
                .disabled(store.folders.isEmpty)
                .accessibilityLabel("删除当前文件夹")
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
        .confirmationDialog(
            safeIdx < store.folders.count
                ? "确认删除文件夹「\(store.folders[safeIdx].title)」？"
                : "确认删除当前文件夹？",
            isPresented: $showDeleteFolderConfirm,
            titleVisibility: .visible
        ) {
            Button("删除此文件夹", role: .destructive) {
                deleteCurrentFolder(safeIdx: safeIdx)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(store.folders.count <= 1
                ? "删除后将重置为一个空白新文件夹，已添加桌面小组件不会崩溃。"
                : "删除后其余文件夹序号会自动前移。")
        }
        .onAppear {
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let idx = args.firstIndex(of: "-kiwiFolderSubPanel"), idx + 1 < args.count {
                switch args[idx + 1].lowercased() {
                case "add", "library":
                    activeSubPanel = .add
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        scrollProxy.scrollTo("folderSubPanelCard", anchor: .top)
                    }
                case "style": activeSubPanel = .style
                default: activeSubPanel = .apps
                }
            }
            #endif
            syncTitleDraft(index: safeIdx)
            store.syncWidgetShortcutsIfInstalled(force: false)
        }
        .onChange(of: activeSubPanel) { _, newPanel in
            guard newPanel == .add, !hasScannedDevice else { return }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 60_000_000)
                guard !hasScannedDevice else { return }
                installedSchemes = LocalAppDiscoveryService.scanInstalledPresetSchemes()
                hasScannedDevice = true
            }
        }
        .onChange(of: selectedFolderIndex) { _, newIdx in
            syncTitleDraft(index: newIdx)
        }
        .sheet(isPresented: $showEditAppSheet) {
            appEditorSheet(safeIdx: safeIdx)
        }
        }
    }

    // MARK: - Folder Create / Delete / Rename Actions

    private func syncTitleDraft(index: Int) {
        guard !store.folders.isEmpty else {
            folderTitleDraft = ""
            return
        }
        let clamped = min(max(0, index), store.folders.count - 1)
        folderTitleDraft = store.folders[clamped].title
    }

    private func commitFolderTitle(safeIdx: Int) {
        let clean = folderTitleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, safeIdx < store.folders.count else { return }
        store.folders[safeIdx].title = clean
        store.saveAndReloadWidgets()
        withAnimation { titleSavedToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) {
            withAnimation { titleSavedToast = false }
        }
    }

    private func createNewFolder() {
        KIWIKeyboard.dismiss()
        let newFolder = LauncherFolder(
            title: "快捷文件夹 \(store.folders.count + 1)",
            gridLayout: .grid2x4,
            showAppLabels: true,
            apps: Array(KIWIStore.presetAppLibrary.prefix(8))
        )
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            store.folders.append(newFolder)
            selectedFolderIndex = store.folders.count - 1
        }
        syncTitleDraft(index: selectedFolderIndex)
        store.saveAndReloadWidgets()
    }

    private func deleteCurrentFolder(safeIdx: Int) {
        KIWIKeyboard.dismiss()
        guard safeIdx < store.folders.count else { return }
        let deletedFolderID = store.folders[safeIdx].id.uuidString
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            store.folders.remove(at: safeIdx)
            if store.folders.isEmpty {
                store.folders = [
                    LauncherFolder(
                        title: "新建文件夹",
                        gridLayout: .grid2x2,
                        showAppLabels: true,
                        apps: []
                    )
                ]
                selectedFolderIndex = 0
            } else {
                selectedFolderIndex = min(safeIdx, store.folders.count - 1)
            }
        }
        store.removeSyncedFolderShortcuts(for: deletedFolderID)
        syncTitleDraft(index: selectedFolderIndex)
        store.saveAndReloadWidgets()
    }

    // MARK: - Top Folder Slot Pills + Delete Button

    private func folderSlotStrip(safeIdx: Int) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(store.folders.enumerated()), id: \.element.id) { idx, folder in
                    let active = (idx == safeIdx)
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                            selectedFolderIndex = idx
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text("#\(idx + 1)")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .opacity(active ? 0.72 : 0.55)
                            Text(folder.title)
                                .font(.system(size: 12, weight: active ? .bold : .medium, design: .rounded))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7.5)
                        .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.08)))
                        .foregroundStyle(active ? Color.black : Color.white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var emptyFoldersPlaceholder: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 24) {
            VStack(spacing: 12) {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(store.theme.accent.primaryColor)
                Text("暂无文件夹")
                    .font(.system(size: 15, weight: .semibold))
                Button {
                    createNewFolder()
                } label: {
                    Text("创建第一个大文件夹")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(store.theme.accent.primaryColor))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Unified Hero Preview + Grid Ratio Chips + Dot-Matrix Font Toggle

    private func heroPreviewAndRatioCard(
        safeIdx: Int,
        currentFolder: LauncherFolder,
        previewFolder: LauncherFolder,
        syncedCount: Int,
        previewTheme: KIWIThemeConfiguration,
        availableWidth: CGFloat
    ) -> some View {
        let layout = currentFolder.gridLayout
        let isStripAspect = (layout == .grid2x4 || layout == .grid2x8)
        let isCompactSingle = (layout == .grid1x1 || layout == .grid1x2 || layout == .grid2x2)
        let cardSize: KIWICardSize = isStripAspect ? .medium : (isCompactSingle ? .small : .large)
        let innerMaxW = max(180, availableWidth - 28)
        let previewW: CGFloat = isCompactSingle ? min(innerMaxW, 184) : innerMaxW
        let previewH: CGFloat = isStripAspect
            ? round(previewW / 2.08)
            : (isCompactSingle ? previewW : min(innerMaxW, 316))
        let previewPad: CGFloat = (layout == .grid1x1 && !currentFolder.styleSettings.textOnlyDotMatrix)
            ? 0
            : (layout == .grid1x2 ? 6 : (currentFolder.styleSettings.textOnlyDotMatrix || layout == .grid4x2 ? 12 : 16))

        return VStack(spacing: 12) {
            // 1. True-Proportion Shortcuts-Style Borderless Preview Stage (Wrapped in flush-top card when wide so left/right cards align!)
            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 14) {
                VStack(spacing: 12) {
                    if syncedCount > 0 {
                        HStack(spacing: 6) {
                            Image(systemName: "bolt.horizontal.circle.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(store.theme.accent.primaryColor)
                            Text("已同步桌面 \(syncedCount) 个原生零闪直达应用")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.84))
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Button {
                                store.requestWidgetShortcutSync()
                            } label: {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundStyle(store.theme.accent.primaryColor)
                                    .symbolEffect(.rotate, isActive: store.isSyncingWidgetShortcuts)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(store.theme.accent.primaryColor.opacity(0.12)))
                    }

                    HStack {
                        Spacer(minLength: 0)
                        KIWISurfaceCard(theme: previewTheme, cornerRadius: 24, padding: previewPad) {
                            LargeFolderContentView(
                                folder: previewFolder,
                                theme: previewTheme,
                                size: cardSize,
                                fitContainer: true,
                                ignoreFolderStyleOverride: true
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .frame(width: previewW, height: previewH)
                        Spacer(minLength: 0)
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    // 2. Inline Controls: Ratio Chips (1×1 .. 1×2 .. 2×8 .. 4×4) + Quick Rename + 点阵风格 Toggle
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("图标排列比例")
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.90))
                            Spacer()
                            Text(layout.displayName)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(store.theme.accent.primaryColor)
                                .lineLimit(1)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(FolderGridLayout.allCases) { itemLayout in
                                    let active = (currentFolder.gridLayout == itemLayout)
                                    Button {
                                        guard safeIdx < store.folders.count else { return }
                                        store.folders[safeIdx].gridLayout = itemLayout
                                        store.saveAndReloadWidgets()
                                    } label: {
                                        Text(itemLayout.shortLabel)
                                            .font(.system(size: 11.5, weight: active ? .bold : .semibold, design: .monospaced))
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 6.5)
                                            .background(
                                                Capsule().fill(active ? store.theme.accent.primaryColor : Color.white.opacity(0.08))
                                            )
                                            .foregroundStyle(active ? Color.black : Color.white.opacity(0.88))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        HStack(spacing: 8) {
                            TextField("文件夹名称...", text: $folderTitleDraft)
                                .font(.system(size: 12.5, weight: .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8.5)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))
                                .submitLabel(.done)
                                .onSubmit { commitFolderTitle(safeIdx: safeIdx) }

                            Button {
                                commitFolderTitle(safeIdx: safeIdx)
                            } label: {
                                Text(titleSavedToast ? "已存" : "改名")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8.5)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.16)))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                        }

                        HStack(spacing: 8) {
                            let dotIconActive = currentFolder.styleSettings.useDotMatrixFont && !currentFolder.styleSettings.textOnlyDotMatrix
                            let textOnlyActive = currentFolder.styleSettings.textOnlyDotMatrix

                            Button {
                                guard safeIdx < store.folders.count else { return }
                                KIWIKeyboard.dismiss()
                                if store.folders[safeIdx].styleSettings.textOnlyDotMatrix {
                                    store.folders[safeIdx].styleSettings.textOnlyDotMatrix = false
                                    store.folders[safeIdx].styleSettings.useDotMatrixFont = true
                                } else {
                                    store.folders[safeIdx].styleSettings.useDotMatrixFont.toggle()
                                }
                                store.saveAndReloadWidgets()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "circle.grid.3x3.fill")
                                        .font(.system(size: 10.5, weight: .bold))
                                    Text("点阵图标")
                                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(dotIconActive ? store.theme.accent.primaryColor : Color.white.opacity(0.08))
                                )
                                .foregroundStyle(dotIconActive ? Color.black : Color.white.opacity(0.85))
                            }
                            .buttonStyle(.plain)

                            Button {
                                guard safeIdx < store.folders.count else { return }
                                KIWIKeyboard.dismiss()
                                let nextTextOnly = !store.folders[safeIdx].styleSettings.textOnlyDotMatrix
                                store.folders[safeIdx].styleSettings.textOnlyDotMatrix = nextTextOnly
                                if nextTextOnly {
                                    store.folders[safeIdx].styleSettings.useDotMatrixFont = true
                                }
                                store.saveAndReloadWidgets()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "textformat")
                                        .font(.system(size: 10.5, weight: .bold))
                                    Text("纯点阵名")
                                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(textOnlyActive ? store.theme.accent.primaryColor : Color.white.opacity(0.08))
                                )
                                .foregroundStyle(textOnlyActive ? Color.black : Color.white.opacity(0.85))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 3-Tab Sub-Panel Switcher

    private func subPanelSegmentedBar(appCount: Int) -> some View {
        HStack(spacing: 7) {
            ForEach(FolderSubPanel.allCases) { panel in
                let active = (activeSubPanel == panel)
                let labelText = panel == .apps ? "已配应用 (\(appCount))" : panel.rawValue
                Button {
                    KIWIKeyboard.dismiss()
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                        activeSubPanel = panel
                    }
                } label: {
                    Text(labelText)
                        .font(.system(size: 12, weight: active ? .bold : .medium, design: .rounded))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.08)))
                        .foregroundStyle(active ? Color.black : Color.white.opacity(0.82))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func activeSubPanelInnerContent(
        safeIdx: Int,
        currentFolder: LauncherFolder,
        syncedState: SyncedFolderShortcutState?,
        syncedAppIDs: Set<UUID>,
        widgetOnlyItems: [SyncedSystemShortcutItem]
    ) -> some View {
        switch activeSubPanel {
        case .apps:
            configuredAppsBody(
                safeIdx: safeIdx,
                currentFolder: currentFolder,
                syncedState: syncedState,
                syncedAppIDs: syncedAppIDs,
                widgetOnlyItems: widgetOnlyItems
            )
        case .add:
            VStack(alignment: .leading, spacing: 14) {
                anyLocalAppSearchBody(safeIdx: safeIdx)
                Divider().overlay(Color.white.opacity(0.10))
                onDeviceScannerBody(safeIdx: safeIdx, currentFolder: currentFolder)
            }
        case .style:
            independentAppearanceBody(safeIdx: safeIdx, currentFolder: currentFolder)
        }
    }

    // MARK: - Panel 1: Configured Local Apps List (+ Live Synced iOS 27 RunSystemShortcutIntent Apps)

    private func configuredAppsBody(
        safeIdx: Int,
        currentFolder: LauncherFolder,
        syncedState: SyncedFolderShortcutState?,
        syncedAppIDs: Set<UUID>,
        widgetOnlyItems: [SyncedSystemShortcutItem]
    ) -> some View {
        let isIOS27OrNewer: Bool = {
            if #available(iOS 27.0, *) { return true }
            return false
        }()

        return VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("当前应用列表 · 前 \(currentFolder.gridLayout.maxItems) 项")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.86))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    Spacer(minLength: 4)
                    if isIOS27OrNewer {
                        Button {
                            store.requestWidgetShortcutSync()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .symbolEffect(.rotate, isActive: store.isSyncingWidgetShortcuts)
                                Text(store.isSyncingWidgetShortcuts ? "同步中" : "同步小组件")
                                    .font(.system(size: 11, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(store.theme.accent.primaryColor)
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        editingAppIndex = nil
                        universalLinkVerifyMessage = ""
                        draftApp = LauncherAppItem(
                            name: "",
                            urlScheme: "",
                            shortcutName: "",
                            symbolName: "app.fill",
                            tintHex: "#5CE1F5"
                        )
                        showEditAppSheet = true
                    } label: {
                        Label("新增", systemImage: "plus.circle.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(store.theme.accent.primaryColor)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                }

                if isIOS27OrNewer {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: KIWIStore.isAppGroupContainerAvailable ? "bolt.horizontal.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(KIWIStore.isAppGroupContainerAvailable ? store.theme.accent.primaryColor : .orange)
                            .padding(.top, 1)
                        Text(
                            !KIWIStore.isAppGroupContainerAvailable
                                ? "未检测到共享 App Group（\(KIWIStore.appGroupID)），主应用与小组件无法跨进程同步；请在 Xcode Signing & Capabilities 为主应用与 KIWIWidgets 勾选同一 App Group。"
                                : ((syncedState?.items.isEmpty == false)
                                    ? "已读取桌面「零闪直达应用 / 快捷指令」\(syncedState?.items.count ?? 0) 项；下方标有「原生直达」的图标均通过 RunSystemShortcutIntent 零闪打开。"
                                    : "长按桌面「透明大文件夹」→「编辑小组件」→ 添加「零闪直达应用 / 快捷指令」，保存后会自动同步显示在此处并实现 100% 零闪直跳。")
                        )
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.72))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(store.theme.accent.primaryColor.opacity(0.08))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(store.theme.accent.primaryColor.opacity(0.22), lineWidth: 0.7)
                            )
                    )
                }

                if !widgetOnlyItems.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("桌面小组件同步直达 (\(widgetOnlyItems.count))")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(store.theme.accent.primaryColor)

                        ForEach(widgetOnlyItems) { item in
                            let synthesized = KIWISystemShortcutNameMatcher.synthesizeAppItem(
                                slotIndex: item.slotIndex,
                                displayName: item.displayName,
                                rawTitle: item.rawTitle,
                                fallbackSymbolName: item.symbolName,
                                fallbackTintHex: item.tintHex,
                                presetLibrary: KIWIStore.presetAppLibrary
                            )
                            HStack(spacing: 8) {
                                appThumbnail(app: synthesized)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 5) {
                                        Text(synthesized.name)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Text("原生直达")
                                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                            .fixedSize(horizontal: true, vertical: false)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1.5)
                                            .background(Capsule().fill(store.theme.accent.primaryColor.opacity(0.20)))
                                            .foregroundStyle(store.theme.accent.primaryColor)
                                    }
                                    Text("由桌面小组件同步 · 点击直接零闪打开")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.54))
                                        .lineLimit(1)
                                }
                                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                                Button {
                                    guard safeIdx < store.folders.count else { return }
                                    var copy = synthesized
                                    copy.id = UUID()
                                    store.folders[safeIdx].apps.append(copy)
                                    store.saveAndReloadWidgets()
                                } label: {
                                    Text("自定义图标")
                                        .font(.system(size: 10, weight: .semibold))
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(Color.white.opacity(0.12)))
                                        .foregroundStyle(.white.opacity(0.9))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 3)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.04))
                    )
                }

                if currentFolder.apps.isEmpty && widgetOnlyItems.isEmpty {
                    VStack(spacing: 8) {
                        Text("当前文件夹暂无应用")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                        Button {
                            activeSubPanel = .add
                        } label: {
                            Text("去「添加应用」添加图标，或在桌面编辑小组件直选 →")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(store.theme.accent.primaryColor)
                                .multilineTextAlignment(.center)
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                } else if !currentFolder.apps.isEmpty {
                    ForEach(Array(currentFolder.apps.enumerated()), id: \.element.id) { idx, app in
                        let hasTarget = app.hasConfiguredLaunchTarget
                        let isSystemShortcutBound = syncedAppIDs.contains(app.id)
                        HStack(spacing: 8) {
                            appThumbnail(app: app)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 5) {
                                    Text(app.name)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    if idx >= currentFolder.gridLayout.maxItems {
                                        Text("超出\(currentFolder.gridLayout.shortLabel)")
                                            .font(.system(size: 8.5, weight: .semibold))
                                            .fixedSize(horizontal: true, vertical: false)
                                            .foregroundStyle(.orange)
                                    }
                                    if isSystemShortcutBound {
                                        Text("原生直达")
                                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                            .fixedSize(horizontal: true, vertical: false)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1.5)
                                            .background(Capsule().fill(store.theme.accent.primaryColor.opacity(0.20)))
                                            .foregroundStyle(store.theme.accent.primaryColor)
                                    } else if !isIOS27OrNewer {
                                        if currentFolder.styleSettings.preferUniversalLinks,
                                           app.resolvedUniversalLinkURL != nil {
                                            Text("UL 免中转")
                                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                                .fixedSize(horizontal: true, vertical: false)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Capsule().fill(store.theme.accent.primaryColor.opacity(0.18)))
                                                .foregroundStyle(store.theme.accent.primaryColor)
                                        } else if hasTarget {
                                            Text("Scheme 直连")
                                                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                                .fixedSize(horizontal: true, vertical: false)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Capsule().fill(Color.white.opacity(0.09)))
                                                .foregroundStyle(.white.opacity(0.62))
                                        }
                                    }
                                }

                                if isIOS27OrNewer {
                                    Text(
                                        isSystemShortcutBound
                                            ? "已绑定桌面 RunSystemShortcutIntent · 零闪直跳"
                                            : "已在文件夹就绪 · 桌面编辑小组件可绑定原生直达"
                                    )
                                    .font(.system(size: 10))
                                    .foregroundStyle(isSystemShortcutBound ? store.theme.accent.primaryColor.opacity(0.85) : .white.opacity(0.46))
                                    .lineLimit(1)
                                } else if let uURL = app.resolvedUniversalLinkURL,
                                          currentFolder.styleSettings.preferUniversalLinks {
                                    Text(uURL.absoluteString)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(store.theme.accent.primaryColor.opacity(0.75))
                                        .lineLimit(1)
                                } else if !app.urlScheme.isEmpty {
                                    Text(app.urlScheme)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.45))
                                        .lineLimit(1)
                                } else if !app.shortcutName.isEmpty {
                                    Text("快捷指令: \(app.shortcutName)")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(store.theme.accent.primaryColor.opacity(0.85))
                                        .lineLimit(1)
                                } else {
                                    Text("未配跳转协议 · 点右侧设置绑定快捷指令或 Scheme")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.orange)
                                        .lineLimit(1)
                                }
                            }
                            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                            if !isIOS27OrNewer && hasTarget {
                                Button {
                                    openURL(app.launchURL)
                                } label: {
                                    Text("测试")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(Color.white.opacity(0.10)))
                                        .foregroundStyle(.white.opacity(0.85))
                                }
                                .buttonStyle(.plain)
                            }

                            Button {
                                editingAppIndex = idx
                                universalLinkVerifyMessage = ""
                                draftApp = app
                                showEditAppSheet = true
                            } label: {
                                Image(systemName: (isIOS27OrNewer || hasTarget) ? "slider.horizontal.3" : "wrench.and.screwdriver.fill")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle((isIOS27OrNewer || hasTarget) ? .white.opacity(0.75) : .orange)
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
                                    .foregroundStyle(.red.opacity(0.82))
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
        let iconTint = store.theme.resolvedAccentColor
        #if canImport(UIKit)
        if let data = app.customIconData, let uiImg = KIWIFolderIconImageCache.image(for: app.id, data: data) {
            Image(uiImage: uiImg)
                .resizable()
                .scaledToFill()
                .frame(width: 28, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(iconTint.opacity(0.16))
                .frame(width: 28, height: 28)
                .overlay {
                    Image(systemName: app.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(iconTint)
                }
        }
        #else
        Image(systemName: app.symbolName)
            .foregroundStyle(iconTint)
            .frame(width: 28, height: 28)
        #endif
    }

    // MARK: - Panel 2A: Search ANY App & Auto-Bind Native URL Scheme

    private func anyLocalAppSearchBody(safeIdx: Int) -> some View {
        let isIOS27OrNewer: Bool = {
            if #available(iOS 27.0, *) { return true }
            return false
        }()

        return VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("搜索任意应用（点阵风格自动绘制）", systemImage: "magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Spacer()
                    Text(isIOS27OrNewer ? "自动点阵图标" : "170+ 原生协议")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(store.theme.accent.primaryColor)
                }

                HStack(spacing: 8) {
                    TextField("搜索如：米家、滴答清单、招商银行、剪映...", text: $appStoreQuery)
                        .font(.system(size: 12.5))
                        .padding(9.5)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))
                        .submitLabel(.search)
                        .onSubmit { triggerCatalogSearch() }

                    Button {
                        triggerCatalogSearch()
                    } label: {
                        Text(isSearchingStore ? "搜索中" : "搜索")
                            .font(.system(size: 12, weight: .semibold))
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9.5)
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
                            let matchedScheme = LocalAppDiscoveryService.bundleToSchemeMap[candidate.bundleId] ?? ""
                            let matchedUL = LauncherAppItem.builtInUniversalLink(
                                bundleIdentifier: candidate.bundleId,
                                urlScheme: matchedScheme,
                                name: candidate.trackName
                            )
                            HStack(spacing: 10) {
                                if let iconURL = URL(string: candidate.artworkUrl100), !candidate.artworkUrl100.isEmpty {
                                    AsyncImage(url: iconURL) { img in
                                        img.resizable().scaledToFill()
                                    } placeholder: {
                                        Color.white.opacity(0.1)
                                    }
                                    .frame(width: 34, height: 34)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(candidate.trackName)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .lineLimit(1)
                                    Text(
                                        isIOS27OrNewer
                                            ? "自动提取 11×11 点阵图标 · 桌面小组件可绑原生直达"
                                            : (matchedUL != nil
                                                ? "✓ UL 免唤醒直连 · \(matchedScheme.isEmpty ? "Universal Link" : matchedScheme)"
                                                : (matchedScheme.isEmpty ? "添加后可配置 URL Scheme 或已有快捷指令" : "✓ Scheme 直连 \(matchedScheme)"))
                                    )
                                        .font(.system(size: 10, design: isIOS27OrNewer ? .rounded : .monospaced))
                                        .foregroundStyle((isIOS27OrNewer || matchedUL != nil || !matchedScheme.isEmpty) ? store.theme.accent.primaryColor : .white.opacity(0.48))
                                        .lineLimit(1)
                                }
                                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

                                Button {
                                    addSearchedCandidate(candidate, folderIndex: safeIdx)
                                } label: {
                                    Text(addingTrackID == candidate.trackId ? "添加中" : "添加")
                                        .font(.system(size: 11, weight: .semibold))
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(Color.white.opacity(0.16)))
                                        .foregroundStyle(.white)
                                }
                                .buttonStyle(.plain)
                                .disabled(addingTrackID != nil)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
    }

    private func triggerCatalogSearch() {
        let q = appStoreQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        KIWIKeyboard.dismiss()
        Task { @MainActor in
            isSearchingStore = true
            searchFeedback = ""
            let results = await LocalAppDiscoveryService.searchAppsCatalog(query: q)
            searchResults = results
            if results.isEmpty {
                searchFeedback = "未搜到匹配项，可尝试英文名或在「已配应用 → 手动新增」添加"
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
                if #available(iOS 27.0, *) {
                    searchFeedback = "✓ 已添加「\(built.name)」图标；长按桌面小组件「编辑小组件」绑定即可 100% 零闪直跳"
                } else if let uURL = built.resolvedUniversalLinkURL {
                    searchFeedback = "✓ 已添加「\(built.name)」并自动匹配免唤醒 Universal Link (\(uURL.host ?? "https"))"
                } else if !built.urlScheme.isEmpty {
                    searchFeedback = "✓ 已添加「\(built.name)」并自动绑定极速中转协议 \(built.urlScheme)"
                } else {
                    searchFeedback = "已添加「\(built.name)」图标；该应用暂无公开协议，切回「已配应用」点扳手可绑定快捷指令"
                    if let newIdx = store.folders[folderIndex].apps.indices.last {
                        editingAppIndex = newIdx
                        universalLinkVerifyMessage = ""
                        draftApp = store.folders[folderIndex].apps[newIdx]
                        showEditAppSheet = true
                    }
                }
            }
            addingTrackID = nil
        }
    }

    // MARK: - Panel 2B: On-Device Installed Local App Scanner (79 System + Top Third-Party Apps)

    private func onDeviceScannerBody(safeIdx: Int, currentFolder: LauncherFolder) -> some View {
        let filteredCatalog = KIWIStore.presetAppLibrary
            .filter { item in
                let matchesInstall = !filterInstalledOnly || installedSchemes.contains(item.urlScheme)
                let kw = localFilterKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
                let matchesKeyword = kw.isEmpty
                    || item.name.localizedCaseInsensitiveContains(kw)
                    || item.category.localizedCaseInsensitiveContains(kw)
                return matchesInstall && matchesKeyword
            }
            .sorted { lhs, rhs in
                let lInst = installedSchemes.contains(lhs.urlScheme)
                let rInst = installedSchemes.contains(rhs.urlScheme)
                if lInst != rInst { return lInst }
                return false
            }

        let themeTint = store.theme.resolvedAccentColor

        return VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("本机应用快速添加")
                            .font(.system(size: 13, weight: .semibold))
                        Text(hasScannedDevice
                            ? "已检测 \(installedSchemes.count) 款可用直连（系统限制自动检测 50 款三方 + 全部系统应用，更多请用上方搜索）"
                            : "点击右侧扫描本机已安装应用")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.52))
                    }
                    Spacer(minLength: 6)
                    Button {
                        installedSchemes = LocalAppDiscoveryService.scanInstalledPresetSchemes(forceRefresh: true)
                        hasScannedDevice = true
                    } label: {
                        Label("重扫", systemImage: "iphone.radiowaves.left.and.right")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    TextField("筛选应用名或分类...", text: $localFilterKeyword)
                        .font(.system(size: 12))
                        .padding(8.5)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))

                    Button {
                        filterInstalledOnly.toggle()
                    } label: {
                        Text(filterInstalledOnly ? "仅已装" : "全部 \(KIWIStore.presetAppLibrary.count)")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8.5)
                            .background(RoundedRectangle(cornerRadius: 10).fill(filterInstalledOnly ? Color.white : Color.white.opacity(0.08)))
                            .foregroundStyle(filterInstalledOnly ? Color.black : Color.white)
                    }
                    .buttonStyle(.plain)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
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
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(currentFolder.styleSettings.coloredGlyphs ? Color(kiwiHex: preset.tintHex) : themeTint)
                                    Text(preset.name)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .lineLimit(1)
                                }
                                Text(inFolder ? "✓ 已添加" : (isInstalled ? "● 已安装" : preset.category))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(inFolder ? .white.opacity(0.6) : (isInstalled ? themeTint : Color.white.opacity(0.42)))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 8.5)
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

    // MARK: - Panel 3: Independent Folder Appearance & Dot-Matrix Style Settings

    private func independentAppearanceBody(safeIdx: Int, currentFolder: LauncherFolder) -> some View {
        VStack(alignment: .leading, spacing: 14) {
                Toggle(isOn: Binding(
                    get: { safeIdx < store.folders.count ? store.folders[safeIdx].styleSettings.textOnlyDotMatrix : false },
                    set: { newVal in
                        guard safeIdx < store.folders.count else { return }
                        store.folders[safeIdx].styleSettings.textOnlyDotMatrix = newVal
                        if newVal {
                            store.folders[safeIdx].styleSettings.useDotMatrixFont = true
                        }
                        store.saveAndReloadWidgets()
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("仅显示点阵字体应用名（快捷指令极简风）")
                            .font(.system(size: 13, weight: .semibold))
                        Text("隐藏软件图标，以极透毛玻璃卡片仅呈现发光点阵应用名（搭配 4×2 比例最佳）")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.52))
                    }
                }
                .tint(store.theme.accent.primaryColor)

                Toggle(isOn: Binding(
                    get: {
                        guard safeIdx < store.folders.count else { return true }
                        let s = store.folders[safeIdx].styleSettings
                        return s.useDotMatrixFont && !s.textOnlyDotMatrix
                    },
                    set: { newVal in
                        guard safeIdx < store.folders.count else { return }
                        store.folders[safeIdx].styleSettings.textOnlyDotMatrix = false
                        store.folders[safeIdx].styleSettings.useDotMatrixFont = newVal
                        store.saveAndReloadWidgets()
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("点阵图标风格（默认开启）")
                            .font(.system(size: 13, weight: .semibold))
                        Text("自动将内置及搜索添加的应用图标绘制为 11×11 发光点阵图标，并同步主题配色")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.52))
                    }
                }
                .tint(store.theme.accent.primaryColor)

                Divider().overlay(Color.white.opacity(0.10))

                HStack(spacing: 16) {
                    Toggle("显示标题", isOn: Binding(
                        get: { safeIdx < store.folders.count ? store.folders[safeIdx].styleSettings.showFolderHeader : true },
                        set: { newVal in
                            guard safeIdx < store.folders.count else { return }
                            store.folders[safeIdx].styleSettings.showFolderHeader = newVal
                            store.saveAndReloadWidgets()
                        }
                    ))
                    .font(.system(size: 12.5))

                    Toggle("显示应用名", isOn: Binding(
                        get: { safeIdx < store.folders.count ? store.folders[safeIdx].showAppLabels : true },
                        set: { newVal in
                            guard safeIdx < store.folders.count else { return }
                            store.folders[safeIdx].showAppLabels = newVal
                            store.saveAndReloadWidgets()
                        }
                    ))
                    .font(.system(size: 12.5))
                }
                .tint(store.theme.accent.primaryColor)

                Toggle("使用各应用独立彩色（关闭则与全局主题色一致）", isOn: Binding(
                    get: { safeIdx < store.folders.count ? store.folders[safeIdx].styleSettings.coloredGlyphs : false },
                    set: { newVal in
                        guard safeIdx < store.folders.count else { return }
                        store.folders[safeIdx].styleSettings.coloredGlyphs = newVal
                        store.saveAndReloadWidgets()
                    }
                ))
                .font(.system(size: 12))
                .tint(store.theme.accent.primaryColor)

                if #available(iOS 27.0, *) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "bolt.horizontal.circle.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(store.theme.accent.primaryColor)
                            .padding(.top, 1)
                        Text("桌面长按「透明大文件夹」→「编辑小组件」→ 在「零闪直达应用 / 快捷指令」中添加微信、小红书、抖音、支付宝等任意应用，即可通过系统原生 RunSystemShortcutIntent 零闪直跳并自动同步至本页。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.68))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(store.theme.accent.primaryColor.opacity(0.08))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(store.theme.accent.primaryColor.opacity(0.22), lineWidth: 0.7)
                            )
                    )
                } else {
                    Toggle(isOn: Binding(
                        get: { safeIdx < store.folders.count ? store.folders[safeIdx].styleSettings.preferUniversalLinks : true },
                        set: { newVal in
                            guard safeIdx < store.folders.count else { return }
                            store.folders[safeIdx].styleSettings.preferUniversalLinks = newVal
                            store.saveAndReloadWidgets()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("优先使用 Universal Links 免唤起直跳 (iOS 18.1+)")
                                .font(.system(size: 12.5, weight: .semibold))
                            Text("支持原生 AASA 的应用（Apple 原生、Instagram/YouTube/Spotify/ChatGPT/X、飞书/钉钉/知乎等）零中转直达；小红书/抖音/支付宝/微信等无通用 UL 首页的应用默认走纯黑极速中转")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.52))
                        }
                    }
                    .tint(store.theme.accent.primaryColor)
                }

                Divider().overlay(Color.white.opacity(0.10))

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("文件夹视觉风格（支持毛玻璃 / 纯粹点阵等）", systemImage: "paintbrush.pointed.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(store.theme.accent.primaryColor)
                        Spacer()
                        Text(currentFolder.styleSettings.useIndependentStyle ? currentFolder.styleSettings.customStyle.shortName : "跟随全局")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.66))
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            let isFollowingGlobal = !currentFolder.styleSettings.useIndependentStyle
                            Button {
                                guard safeIdx < store.folders.count else { return }
                                store.folders[safeIdx].styleSettings.useIndependentStyle = false
                                store.saveAndReloadWidgets()
                            } label: {
                                Text("跟随全局")
                                    .font(.system(size: 11.5, weight: isFollowingGlobal ? .bold : .medium))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(isFollowingGlobal ? store.theme.accent.primaryColor : Color.white.opacity(0.08)))
                                    .foregroundStyle(isFollowingGlobal ? Color.black : Color.white)
                            }
                            .buttonStyle(.plain)

                            ForEach(KIWIVisualStyle.allCases) { st in
                                let active = (currentFolder.styleSettings.useIndependentStyle && currentFolder.styleSettings.customStyle == st)
                                Button {
                                    guard safeIdx < store.folders.count else { return }
                                    store.folders[safeIdx].styleSettings.useIndependentStyle = true
                                    store.folders[safeIdx].styleSettings.customStyle = st
                                    store.saveAndReloadWidgets()
                                } label: {
                                    Text(st.shortName)
                                        .font(.system(size: 11.5, weight: active ? .bold : .medium))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.08)))
                                        .foregroundStyle(active ? Color.black : Color.white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Text("长按桌面「透明大文件夹」小组件可直接按「文件夹名称」切换展示目标，且自动同步此处的视觉风格。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.48))
                }

                if currentFolder.styleSettings.useIndependentStyle {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("独立焦点色（可选，默认跟随全局配色）")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                let followAccent = !currentFolder.styleSettings.useIndependentAccent
                                Button {
                                    guard safeIdx < store.folders.count else { return }
                                    store.folders[safeIdx].styleSettings.useIndependentAccent = false
                                    store.saveAndReloadWidgets()
                                } label: {
                                    Text("跟随全局")
                                        .font(.system(size: 10.5, weight: followAccent ? .bold : .medium))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(followAccent ? Color.white : Color.white.opacity(0.08)))
                                        .foregroundStyle(followAccent ? Color.black : Color.white)
                                }
                                .buttonStyle(.plain)

                                ForEach(KIWIAccentPreset.allCases) { preset in
                                    let active = (currentFolder.styleSettings.useIndependentAccent && currentFolder.styleSettings.customAccent == preset)
                                    Button {
                                        guard safeIdx < store.folders.count else { return }
                                        store.folders[safeIdx].styleSettings.useIndependentAccent = true
                                        store.folders[safeIdx].styleSettings.customAccent = preset
                                        store.saveAndReloadWidgets()
                                    } label: {
                                        HStack(spacing: 4) {
                                            Circle()
                                                .fill(preset.primaryColor)
                                                .frame(width: 8, height: 8)
                                            Text(preset.displayName)
                                                .font(.system(size: 10.5, weight: active ? .bold : .medium))
                                        }
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(active ? Color.white.opacity(0.22) : Color.white.opacity(0.07)))
                                        .overlay(Capsule().strokeBorder(active ? preset.primaryColor : Color.clear, lineWidth: 1.0))
                                        .foregroundStyle(.white)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("文件夹底色浓度")
                                .font(.system(size: 12))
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
                            Text("无边框图标圆角曲率")
                                .font(.system(size: 12))
                            Spacer()
                            Text(currentFolder.styleSettings.iconCornerRatio > 0.42 ? "圆形" : "快捷指令超椭圆")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        Slider(
                            value: Binding(
                                get: { safeIdx < store.folders.count ? store.folders[safeIdx].styleSettings.iconCornerRatio : 0.24 },
                                set: { newVal in
                                    guard safeIdx < store.folders.count else { return }
                                    store.folders[safeIdx].styleSettings.iconCornerRatio = newVal
                                    store.saveAndReloadWidgets()
                                }
                            ),
                            in: 0.18...0.50
                        )
                        .tint(.white)
                    }
                }
            }
    }

    // MARK: - Local App Editor & Custom Photo Icon Sheet

    private func appEditorSheet(safeIdx: Int) -> some View {
        NavigationStack {
            Form {
                Section("应用名称") {
                    TextField("显示名称 (如: 微信 / 小红书 / 米家)", text: $draftApp.name)
                    if #available(iOS 27.0, *) {
                        Text("桌面长按小组件 →「编辑小组件」→「零闪直达应用 / 快捷指令」选择同名应用即可自动绑定此图标并零闪打开。")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    } else {
                        TextField("直接 URL Scheme (如: mihome://，不支持 UL 时走极速中转)", text: $draftApp.urlScheme)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField(
                            "Universal Link (可选 https://...，iOS 18.1+ 免唤起直跳)",
                            text: Binding(
                                get: { draftApp.isUniversalLinkExplicitlyDisabled ? "" : draftApp.universalLink },
                                set: { draftApp.universalLink = $0 }
                            )
                        )
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)

                        if let builtInUL = draftApp.builtInUniversalLinkString {
                            if draftApp.isUniversalLinkExplicitlyDisabled {
                                HStack {
                                    Text("已禁用内置 Universal Link，当前强制走极速 Scheme 中转")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Button("恢复内置") {
                                        draftApp.universalLink = ""
                                    }
                                    .font(.system(size: 12, weight: .semibold))
                                }
                            } else if draftApp.universalLink.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("已自动命中内置 Universal Link (免唤起宿主)")
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(store.theme.accent.primaryColor)
                                        Text(builtInUL)
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Button("改用极速中转") {
                                        draftApp.universalLink = LauncherAppItem.disabledUniversalLinkSentinel
                                    }
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.orange)
                                }
                            }
                        }

                        if let resolvedUL = draftApp.resolvedUniversalLinkURL {
                            #if canImport(UIKit)
                            Button {
                                universalLinkVerifyMessage = "正在通过系统 AASA 验证..."
                                UIApplication.shared.open(resolvedUL, options: [.universalLinksOnly: true]) { ok in
                                    Task { @MainActor in
                                        universalLinkVerifyMessage = ok
                                            ? "✓ 本机 AASA 已命中，桌面点击可免唤醒宿主直达！"
                                            : "未命中本机 AASA（可能未安装或路径变更），建议点上方「改用极速中转」避免跳浏览器"
                                    }
                                }
                            } label: {
                                Label("本机验证免唤醒直达 (Universal Link Only)", systemImage: "bolt.shield.fill")
                                    .font(.system(size: 12.5, weight: .semibold))
                            }
                            #endif
                        }

                        if !universalLinkVerifyMessage.isEmpty {
                            Text(universalLinkVerifyMessage)
                                .font(.system(size: 11))
                                .foregroundStyle(universalLinkVerifyMessage.hasPrefix("✓") ? .green : .orange)
                        }

                        TextField("已创建的快捷指令名 (仅在手机「快捷指令」已建同名指令时填写)", text: $draftApp.shortcutName)
                        Button {
                            if let url = URL(string: "shortcuts://create-shortcut") {
                                openURL(url)
                            }
                        } label: {
                            Label("前往系统「快捷指令」创建打开 App 指令", systemImage: "square.stack.3d.up.fill")
                                .font(.system(size: 13))
                        }
                    }
                }

                Section("图标外观") {
                    TextField("SF Symbol 符号名 (如: app.fill / house.fill)", text: $draftApp.symbolName)
                        .textInputAutocapitalization(.never)

                    FolderPhotoIconPickerRow(customIconData: $draftApp.customIconData)

                    if draftApp.customIconData != nil {
                        Button("清除图片图标，改用无边框符号/点阵图标", role: .destructive) {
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

private struct FolderPhotoIconPickerRow: View {
    @Binding var customIconData: Data?
    @State private var selectedPhotoItem: PhotosPickerItem? = nil

    var body: some View {
        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
            Label("从手机相册选择自定义图标", systemImage: "photo.badge.plus")
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task { @MainActor in
                if let raw = try? await newItem.loadTransferable(type: Data.self),
                   let compressed = LocalAppDiscoveryService.downscaleImageData(raw) {
                    customIconData = compressed
                }
            }
        }
    }
}
