import SwiftUI

// MARK: - Large Folder Independent Studio (Dedicated Per-Folder Theme, Opacity, Shape & App Builder)

struct FolderBuilderView: View {
    @EnvironmentObject private var store: KIWIStore
    @State private var selectedFolderIndex: Int = 0
    @State private var showAddCustomAppSheet: Bool = false
    @State private var customAppName: String = ""
    @State private var customAppScheme: String = "shortcuts://run-shortcut?name="
    @State private var customAppSymbol: String = "bolt.fill"

    var body: some View {
        let safeIdx = min(max(0, selectedFolderIndex), max(0, store.folders.count - 1))

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("大文件夹 · 独立设置")
                            .font(.system(size: 21, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("每个大文件夹可单独配置材质风格、极透明度、圆角曲率与应用列表")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.60))
                    }
                    Spacer()
                    Button {
                        let newFolder = LauncherFolder(
                            title: "应用矩阵 \(store.folders.count + 1)",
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

                // Folder Slot Tabs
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

                if !store.folders.isEmpty {
                    let currentFolder = store.folders[safeIdx]
                    let previewTheme = currentFolder.resolvedTheme(fallback: store.theme)

                    // Live Preview Reflecting Independent Folder Appearance!
                    KIWISurfaceCard(theme: previewTheme, cornerRadius: 30, padding: 18) {
                        LargeFolderContentView(folder: currentFolder, theme: store.theme, size: .large)
                    }

                    // Independent Appearance Panel (Specifically for this Large Folder!)
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Label("大文件夹独立外观", systemImage: "paintbrush.pointed.fill")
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

                                    Toggle("彩色应用图标", isOn: Binding(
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

                    // Manage Apps List
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("已添加应用 (\(currentFolder.apps.count))")
                                    .font(.system(size: 14, weight: .semibold))
                                Spacer()
                                Button {
                                    showAddCustomAppSheet = true
                                } label: {
                                    Label("自定义 URL Scheme", systemImage: "plus.circle")
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(store.theme.accent.primaryColor)
                                }
                            }

                            ForEach(currentFolder.apps) { app in
                                HStack(spacing: 10) {
                                    Image(systemName: app.symbolName)
                                        .foregroundStyle(Color(kiwiHex: app.tintHex))
                                        .frame(width: 26)
                                    Text(app.name)
                                        .font(.system(size: 13, weight: .medium))
                                    Spacer()
                                    Text(app.urlScheme)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.42))
                                    Button(role: .destructive) {
                                        store.folders[safeIdx].apps.removeAll { $0.id == app.id }
                                        store.saveAndReloadWidgets()
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .foregroundStyle(.red.opacity(0.8))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 3)
                            }
                        }
                    }

                    // 24-App Preset Library
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("点选快速添加常用应用")
                                .font(.system(size: 14, weight: .semibold))

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                                ForEach(KIWIStore.presetAppLibrary) { preset in
                                    let exists = currentFolder.apps.contains(where: { $0.name == preset.name })
                                    Button {
                                        if !exists {
                                            var copy = preset
                                            copy.id = UUID()
                                            store.folders[safeIdx].apps.append(copy)
                                            store.saveAndReloadWidgets()
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: preset.symbolName)
                                                .font(.system(size: 12))
                                                .foregroundStyle(Color(kiwiHex: preset.tintHex))
                                            Text(preset.name)
                                                .font(.system(size: 11, weight: .medium))
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .padding(.horizontal, 6)
                                        .background(
                                            RoundedRectangle(cornerRadius: 11)
                                                .fill(exists ? Color.white.opacity(0.18) : Color.white.opacity(0.06))
                                        )
                                        .foregroundStyle(.white)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 96)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .sheet(isPresented: $showAddCustomAppSheet) {
            NavigationStack {
                Form {
                    Section("应用信息") {
                        TextField("名称 (如: 飞书 / 豆包)", text: $customAppName)
                        TextField("URL Scheme (如: feishu://)", text: $customAppScheme)
                            .textInputAutocapitalization(.never)
                        TextField("SF Symbol 图标名", text: $customAppSymbol)
                            .textInputAutocapitalization(.never)
                    }
                    Section {
                        Button("添加至当前大文件夹") {
                            guard !customAppName.isEmpty, safeIdx < store.folders.count else { return }
                            store.folders[safeIdx].apps.append(
                                LauncherAppItem(name: customAppName, urlScheme: customAppScheme, symbolName: customAppSymbol, tintHex: "#5CE1F5")
                            )
                            store.saveAndReloadWidgets()
                            customAppName = ""
                            showAddCustomAppSheet = false
                        }
                    }
                }
                .navigationTitle("自定义跳转应用")
                .preferredColorScheme(.dark)
            }
            .presentationDetents([.medium])
        }
    }
}
