import SwiftUI

// MARK: - Large Folder Builder (Multi-App Home Screen Launcher Manager)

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
                        Text("透明大文件夹 · LAUNCHER")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text("可添加多个应用/快捷指令，桌面点击图标直达启动")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    Spacer()
                    Button {
                        let newFolder = LauncherFolder(
                            title: "新建大文件夹 \(store.folders.count + 1)",
                            gridLayout: .grid3x3,
                            showAppLabels: true,
                            apps: Array(KIWIStore.presetAppLibrary.prefix(6))
                        )
                        store.folders.append(newFolder)
                        selectedFolderIndex = store.folders.count - 1
                        store.saveAndReloadWidgets()
                    } label: {
                        Label("新建", systemImage: "folder.badge.plus")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(store.theme.accent.primaryColor))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }

                // Folder Selector Tabs
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(store.folders.enumerated()), id: \.element.id) { idx, folder in
                            let active = (idx == safeIdx)
                            Button {
                                selectedFolderIndex = idx
                            } label: {
                                Text("槽位 \(idx + 1): \(folder.title)")
                                    .font(.system(size: 12, weight: .bold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        Capsule().fill(active ? store.theme.accent.primaryColor : Color.white.opacity(0.08))
                                    )
                                    .foregroundStyle(active ? .black : .white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !store.folders.isEmpty {
                    let currentFolder = store.folders[safeIdx]

                    // Live Large Folder Preview
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 16) {
                        LargeFolderContentView(folder: currentFolder, theme: store.theme, size: .large)
                    }

                    // Folder Settings
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("文件夹布局与标题")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)

                            TextField("文件夹名称", text: Binding(
                                get: { store.folders[safeIdx].title },
                                set: { store.folders[safeIdx].title = $0; store.saveAndReloadWidgets() }
                            ))
                            .font(.system(size: 13, weight: .semibold))
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

                            Picker("网格密度", selection: Binding(
                                get: { store.folders[safeIdx].gridLayout },
                                set: { store.folders[safeIdx].gridLayout = $0; store.saveAndReloadWidgets() }
                            )) {
                                ForEach(FolderGridLayout.allCases) { layout in
                                    Text(layout.displayName).tag(layout)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(store.theme.accent.primaryColor)

                            Toggle("显示应用文字名称", isOn: Binding(
                                get: { store.folders[safeIdx].showAppLabels },
                                set: { store.folders[safeIdx].showAppLabels = $0; store.saveAndReloadWidgets() }
                            ))
                            .font(.system(size: 13, weight: .semibold))
                            .tint(store.theme.accent.primaryColor)
                        }
                    }

                    // Current Apps in Folder (Tap to Remove)
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("已添加应用 (\(currentFolder.apps.count))")
                                    .font(.system(size: 14, weight: .bold))
                                Spacer()
                                Button {
                                    showAddCustomAppSheet = true
                                } label: {
                                    Label("自定义 URL Scheme", systemImage: "plus.circle")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundStyle(store.theme.accent.primaryColor)
                                }
                            }

                            ForEach(currentFolder.apps) { app in
                                HStack(spacing: 10) {
                                    Image(systemName: app.symbolName)
                                        .foregroundStyle(Color(kiwiHex: app.tintHex))
                                        .frame(width: 26)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(app.name)
                                            .font(.system(size: 13, weight: .semibold))
                                        Text(app.urlScheme)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(.white.opacity(0.5))
                                    }
                                    Spacer()
                                    Button(role: .destructive) {
                                        store.folders[safeIdx].apps.removeAll { $0.id == app.id }
                                        store.saveAndReloadWidgets()
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .foregroundStyle(.red.opacity(0.85))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 3)
                            }
                        }
                    }

                    // Preset 24-App Quick Add Library
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("点选添加常用应用库 (24 款预置)")
                                .font(.system(size: 14, weight: .bold))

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
                                                .font(.system(size: 11, weight: .semibold))
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .padding(.horizontal, 6)
                                        .background(
                                            RoundedRectangle(cornerRadius: 11)
                                                .fill(exists ? store.theme.accent.primaryColor.opacity(0.16) : Color.white.opacity(0.06))
                                        )
                                        .foregroundStyle(exists ? store.theme.accent.primaryColor : .white)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 95)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .sheet(isPresented: $showAddCustomAppSheet) {
            customAppSheet(folderIndex: safeIdx)
                .presentationDetents([.medium])
        }
    }

    private func customAppSheet(folderIndex: Int) -> some View {
        NavigationStack {
            Form {
                Section("应用信息") {
                    TextField("显示名称 (如: 豆包 / 飞书 / 扫一扫)", text: $customAppName)
                    TextField("URL Scheme (如: feishu://)", text: $customAppScheme)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("SF Symbol 图标名 (如: bolt.fill)", text: $customAppSymbol)
                        .textInputAutocapitalization(.never)
                }
                Section {
                    Button("添加到大文件夹") {
                        guard !customAppName.isEmpty, folderIndex < store.folders.count else { return }
                        let item = LauncherAppItem(
                            name: customAppName,
                            urlScheme: customAppScheme,
                            symbolName: customAppSymbol.isEmpty ? "app.fill" : customAppSymbol,
                            tintHex: "#A3E635"
                        )
                        store.folders[folderIndex].apps.append(item)
                        store.saveAndReloadWidgets()
                        customAppName = ""
                        showAddCustomAppSheet = false
                    }
                }
            }
            .navigationTitle("自定义跳转应用")
            .preferredColorScheme(.dark)
        }
    }
}
