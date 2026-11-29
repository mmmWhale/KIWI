import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

public struct WidgetStudioView: View {
    @Bindable var model: DuoAppModel
    @State private var previewScale: PreviewSizeOption = .duoExtraLarge
    @State private var showHowToAddGuide: Bool = false

    public enum PreviewSizeOption: String, CaseIterable, Identifiable {
        case small = "外屏小号 1×1"
        case medium = "通用中号 2×1"
        case large = "大号面板 2×2"
        case duoExtraLarge = "Duo 内屏跨折痕 4×2"

        public var id: String { rawValue }

        public var cardScale: QuotaDotMatrixCardView.LayoutScale {
            switch self {
            case .small: return .compactSmall
            case .medium: return .mediumHorizontal
            case .large: return .largeDashboard
            case .duoExtraLarge: return .duoExtraLargeSplit
            }
        }
    }

    public init(model: DuoAppModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            DuoSplitContainer(primaryRatio: 0.50) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        presetSelectorStrip
                        livePreviewStage
                        installBannerCard
                    }
                    .padding(16)
                }
            } secondary: {
                Form {
                    Section("小组件标题与布局模板") {
                        TextField("预设名称", text: Binding(
                            get: { model.selectedPreset.title },
                            set: { var p = model.selectedPreset; p.title = $0; model.selectedPreset = p }
                        ))

                        Picker("内容模式", selection: Binding(
                            get: { model.selectedPreset.mode },
                            set: { var p = model.selectedPreset; p.mode = $0; model.selectedPreset = p }
                        )) {
                            ForEach(WidgetMetricMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }

                        Picker("主平台", selection: Binding(
                            get: { model.selectedPreset.primaryProvider },
                            set: { var p = model.selectedPreset; p.primaryProvider = $0; model.selectedPreset = p }
                        )) {
                            ForEach(AIProvider.allCases) { p in
                                Text(p.displayName).tag(p)
                            }
                        }

                        Picker("副平台 (双栏对照)", selection: Binding(
                            get: { model.selectedPreset.secondaryProvider },
                            set: { var p = model.selectedPreset; p.secondaryProvider = $0; model.selectedPreset = p }
                        )) {
                            ForEach(AIProvider.allCases) { p in
                                Text(p.displayName).tag(p)
                            }
                        }
                    }

                    Section("点阵数字 (Dot-Matrix) 像素与主题") {
                        Picker("点阵颗粒形态", selection: Binding(
                            get: { model.selectedPreset.pixelStyle },
                            set: { var p = model.selectedPreset; p.pixelStyle = $0; model.selectedPreset = p }
                        )) {
                            ForEach(DotPixelStyle.allCases) { style in
                                Text(style.title).tag(style)
                            }
                        }

                        Picker("色彩主题", selection: Binding(
                            get: { model.selectedPreset.theme },
                            set: { var p = model.selectedPreset; p.theme = $0; model.selectedPreset = p }
                        )) {
                            ForEach(DotColorTheme.allCases) { theme in
                                Text(theme.title).tag(theme)
                            }
                        }

                        Toggle("显示剩余额度 (LEFT%) 替代已用", isOn: Binding(
                            get: { model.selectedPreset.showRemainingInsteadOfUsed },
                            set: { var p = model.selectedPreset; p.showRemainingInsteadOfUsed = $0; model.selectedPreset = p }
                        ))

                        Toggle("显示未点亮暗格点阵底板", isOn: Binding(
                            get: { model.selectedPreset.showGhostMatrixDots },
                            set: { var p = model.selectedPreset; p.showGhostMatrixDots = $0; model.selectedPreset = p }
                        ))
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .background(Color(red: 0.04, green: 0.04, blue: 0.05).ignoresSafeArea())
            .navigationTitle("小组件工坊")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.addNewPreset()
                    } label: {
                        Label("新建预设", systemImage: "plus.square.on.square")
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button {
                        showHowToAddGuide = true
                    } label: {
                        Label("添加指南", systemImage: "rectangle.badge.plus")
                    }
                }
            }
            .sheet(isPresented: $showHowToAddGuide) {
                howToAddSheet
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Preset Strip

    private var presetSelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(model.presets) { preset in
                    let active = (preset.id == model.selectedPresetID)
                    Button {
                        model.selectedPresetID = preset.id
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(preset.theme.activeColor)
                                .frame(width: 8, height: 8)
                            Text(preset.title)
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(active ? Color.white.opacity(0.16) : Color.white.opacity(0.05), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Live Widget Stage (with iPhone Duo Crease Guide)

    private var livePreviewStage: some View {
        let preset = model.selectedPreset
        return VStack(alignment: .leading, spacing: 12) {
            Picker("预览尺寸", selection: $previewScale) {
                ForEach(PreviewSizeOption.allCases) { opt in
                    Text(opt.rawValue).tag(opt)
                }
            }
            .pickerStyle(.segmented)

            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(preset.theme.cardBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                    )

                // Show subtle center crease guide when previewing Duo 7.6" ExtraLarge split
                if previewScale == .duoExtraLarge {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [.clear, Color.white.opacity(0.07), .clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: 24)
                }

                QuotaDotMatrixCardView(
                    preset: preset,
                    snapshots: model.snapshots,
                    scale: previewScale.cardScale
                )
                .padding(18)
            }
            .frame(
                maxWidth: previewScale == .small ? 185 : .infinity,
                minHeight: previewHeight(for: previewScale)
            )
            .frame(maxWidth: .infinity)
        }
    }

    private var installBannerCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.title3)
                .foregroundStyle(model.selectedPreset.theme.activeColor)
            VStack(alignment: .leading, spacing: 3) {
                Text("已实时同步至 WidgetKit 共享组")
                    .font(.system(size: 13, weight: .bold))
                Text("在 iPhone Duo 外屏 (5.4\") 或展开内屏 (7.6\") 长按桌面 → 点击左上角 + → 搜索「DuoMatrix」并长按小组件选择当前预设。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
    }

    private var howToAddSheet: some View {
        NavigationStack {
            List {
                Section("iPhone Duo 双屏添加步骤") {
                    Label("1. 在外屏 (466×678) 或展开内屏 (951×669) 长按主屏幕空白处进入编辑模式。", systemImage: "1.circle.fill")
                    Label("2. 点击屏幕边栏/顶部的「+」添加按钮，搜索并选择「DuoMatrix」。", systemImage: "2.circle.fill")
                    Label("3. 推荐在内屏选择「超大号 4×2 (Extra Large)」：双栏自动避让中央 40pt 铰链折痕。", systemImage: "3.circle.fill")
                    Label("4. 添加后长按小组件 →「编辑小组件」，即可绑定你在工坊保存的任意点阵预设。", systemImage: "4.circle.fill")
                }
            }
            .navigationTitle("如何添加小组件")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    // Symbol + Title so iPhone Duo sheet doesn't reserve an empty vertical rail!
                    Button("完成", systemImage: "checkmark") {
                        showHowToAddGuide = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func previewHeight(for option: PreviewSizeOption) -> CGFloat {
        switch option {
        case .small: return 175
        case .medium: return 165
        case .large: return 310
        case .duoExtraLarge: return 195
        }
    }
}
