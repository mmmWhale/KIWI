import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - KIWI Optical Transparency, Phosphor Glow & Merged Widget Settings Studio

struct StyleStudioView: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.openURL) private var openURL
    @Environment(\.kiwiIsWideCanvas) private var isWideCanvas
    @Environment(\.kiwiContentWidth) private var contentWidth

    private enum StudioFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case appearance = "外观材质"
        case components = "组件配置"

        var id: String { rawValue }
    }

    @State private var activeFilter: StudioFilter = .all

    // Clock Jump Feedback
    @State private var clockJumpStatus: String = ""

    // Calendar & Manual To-Do
    @State private var newTodoTitle: String = ""
    @State private var newTodoTimeLabel: String = "今日"

    // Weather City Search & Switching
    @State private var citySearchQuery: String = ""
    @State private var citySearchResults: [WeatherCityPreset] = []
    @State private var isSearchingCity: Bool = false
    @State private var isRefreshingWeather: Bool = false
    @State private var weatherStatusMessage: String = ""

    private let dotTextPresets = ["KIWI", "FOCUS", "SHIP IT", "HELLO!", "COFFEE", "STAY COOL"]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                headerAndFilterBar

                let colWidth = max(240, floor((contentWidth - 32 - 14) * 0.5))

                if activeFilter == .all || activeFilter == .appearance {
                    if isWideCanvas {
                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 14) {
                                liveSpecimenCard
                                dotColorPickerCard
                                accentPresetsCard
                            }
                            .frame(width: colWidth, alignment: .top)

                            VStack(spacing: 14) {
                                visualMaterialsCard
                                progressGeometryCard
                                opticalSlidersCard
                            }
                            .frame(width: colWidth, alignment: .top)
                        }
                    } else {
                        liveSpecimenCard
                        visualMaterialsCard
                        dotColorPickerCard
                        progressGeometryCard
                        opticalSlidersCard
                        accentPresetsCard
                    }
                }

                if activeFilter == .all || activeFilter == .components {
                    if activeFilter == .all {
                        sectionDividerTitle("组件内容与系统联动")
                    }
                    if isWideCanvas {
                        // Balanced 2-column masonry (~824pt Left vs ~840pt Right — zero blank trailing void!)
                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 14) {
                                clockAndJumpSection
                                dotTextStudioCard
                            }
                            .frame(width: colWidth, alignment: .top)

                            VStack(spacing: 14) {
                                weatherStudioCard
                                calendarTodoCard
                                batteryAndTelemetrySection
                            }
                            .frame(width: colWidth, alignment: .top)
                        }
                    } else {
                        clockAndJumpSection
                        dotTextStudioCard
                        weatherStudioCard
                        calendarTodoCard
                        batteryAndTelemetrySection
                    }
                }

                Spacer(minLength: 28)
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
                KIWIDotMatrixTitle("效果调校", theme: store.theme)
            }
            .kiwiNoGlassPill()

            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("收起键盘") {
                    KIWIKeyboard.dismiss()
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(store.theme.accent.primaryColor)
            }
        }
    }

    // MARK: - Header & Filter Strip

    private var headerAndFilterBar: some View {
        HStack(spacing: 8) {
            ForEach(StudioFilter.allCases) { tab in
                let active = (activeFilter == tab)
                Button {
                    KIWIKeyboard.dismiss()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                        activeFilter = tab
                    }
                } label: {
                    Text(tab.rawValue)
                        .font(active ? KIWIDesignTokens.pillActiveFont : KIWIDesignTokens.pillFont)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            Capsule().fill(active ? Color.white : Color.white.opacity(0.08))
                        )
                        .foregroundStyle(active ? Color.black : Color.white.opacity(0.84))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func sectionDividerTitle(_ title: String) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(KIWIDesignTokens.sectionTitleFont)
                .foregroundStyle(.white.opacity(0.88))
            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(height: 0.8)
        }
        .padding(.top, 6)
    }

    // MARK: - Appearance Section

    private var liveSpecimenCard: some View {
        TimelineView(.periodic(from: .now, by: store.theme.showClockSeconds ? 1.0 : 15.0)) { context in
            KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 20) {
                VStack(alignment: .leading, spacing: 14) {
                    KIWIHeaderBadge(
                        title: store.theme.style.displayName,
                        icon: store.theme.style.iconName,
                        theme: store.theme,
                        trailingText: store.theme.dotColor.displayName
                    )
                    HStack(alignment: .center) {
                        DotMatrixText(
                            store.theme.showClockSeconds
                                ? CalendarService.clockTimeWithSecondsString(for: context.date)
                                : CalendarService.clockTimeString(for: context.date),
                            dotSize: store.theme.showClockSeconds ? 3.1 : KIWIDesignTokens.stdDotSize,
                            dotSpacing: store.theme.showClockSeconds ? 1.1 : KIWIDesignTokens.stdDotGap,
                            activeColor: store.theme.resolvedDotColor,
                            accentPunctuationColor: store.theme.resolvedPunctuationColor,
                            glowColor: store.theme.resolvedDotGlowColor,
                            glowIntensity: store.theme.resolvedGlowMultiplier,
                            inactiveOpacity: store.theme.style == .dotMatrixPure ? 0.12 : 0.075,
                            enabled: store.theme.useDotMatrixDigits
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            triggerClockAppJump()
                        }

                        Spacer()
                        KIWIRingGauge(
                            progress: 0.72,
                            theme: store.theme,
                            tint: store.theme.resolvedDotColor,
                            size: 60,
                            lineWidth: 5.2,
                            centerText: "72%",
                            subtitleText: "5H"
                        )
                    }
                    KIWIProgressBar(progress: 0.72, theme: store.theme, tint: store.theme.resolvedDotColor, height: 11, segments: 20, matrixRows: 3)
                    Text(store.theme.style.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(store.theme.resolvedWidgetSecondaryText)
                }
            }
        }
    }

    private var visualMaterialsCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("全局玻璃与材质引擎")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))

                ForEach(KIWIVisualStyle.allCases) { style in
                    let selected = (store.theme.style == style)
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            store.applyGlobalStyle(style)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: style.iconName)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(selected ? Color.black : Color.white)
                                .frame(width: 34, height: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(selected ? Color.white : Color.white.opacity(0.08))
                                )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(style.displayName)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(style.subtitle)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.white.opacity(0.52))
                                    .lineLimit(1)
                            }
                            Spacer()
                            Circle()
                                .fill(selected ? store.theme.accent.primaryColor : Color.white.opacity(0.12))
                                .frame(width: 8, height: 8)
                        }
                        .padding(9)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(selected ? Color.white.opacity(0.08) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var dotColorPickerCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("点阵数字与矩阵颜色")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                    Spacer()
                    Text(store.theme.dotColor.displayName)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(store.theme.resolvedDotColor)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                    ForEach(KIWIDotColorPreset.allCases) { preset in
                        let selected = (store.theme.dotColor == preset)
                        let swatchColor: Color = preset == .auto ? store.theme.accent.primaryColor : preset.color
                        Button {
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                store.theme.dotColor = preset
                                store.saveAndReloadWidgets()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(swatchColor)
                                    .frame(width: 10, height: 10)
                                    .overlay(
                                        Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.6)
                                    )
                                    .shadow(color: swatchColor.opacity(0.65), radius: 3.5)
                                Text(preset.displayName)
                                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .padding(.horizontal, 6)
                            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Color.white.opacity(0.18) : Color.white.opacity(0.05)))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? swatchColor.opacity(0.75) : Color.clear, lineWidth: 1.0))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("已适配系统「透明 / 色调」主屏幕全彩渲染：点阵数字、矩阵、电量与天气图标均会保留所选颜色；长按单个桌面组件也可独立改色。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.48))
            }
        }
    }

    private var progressGeometryCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("进度矩阵几何形态")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))

                HStack(spacing: 8) {
                    ForEach(KIWITimeBlockShape.allCases) { shape in
                        let active = (store.theme.blockShape == shape)
                        Button {
                            withAnimation {
                                store.theme.blockShape = shape
                                store.saveAndReloadWidgets()
                            }
                        } label: {
                            Text(shape.displayName)
                                .font(.system(size: 12, weight: active ? .semibold : .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(RoundedRectangle(cornerRadius: 12).fill(active ? Color.white : Color.white.opacity(0.07)))
                                .foregroundStyle(active ? Color.black : Color.white.opacity(0.82))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var opticalSlidersCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 15) {
                Toggle(isOn: Binding(
                    get: { store.theme.showQuotaResetTime },
                    set: { store.theme.showQuotaResetTime = $0; store.saveAndReloadWidgets() }
                )) {
                    Text("AI 控件显示额度重置时间")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .tint(store.theme.accent.primaryColor)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("点阵数字荧光辉光强度")
                            .font(.system(size: 12.5, weight: .medium))
                        Spacer()
                        Text("\(Int((store.theme.dotGlowIntensity * 100).rounded()))%")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(store.theme.accent.primaryColor)
                    }
                    Slider(
                        value: Binding(
                            get: { store.theme.dotGlowIntensity },
                            set: { store.theme.dotGlowIntensity = $0; store.saveAndReloadWidgets() }
                        ),
                        in: 0.0...1.0
                    )
                    .tint(store.theme.accent.primaryColor)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Liquid Glass 玻璃底色浓度 (越低越透明)")
                            .font(.system(size: 12.5))
                        Spacer()
                        Text("\(Int((store.theme.glassOpacityLevel * 100).rounded()))%")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Slider(
                        value: Binding(
                            get: { store.theme.glassOpacityLevel },
                            set: { store.theme.glassOpacityLevel = $0; store.saveAndReloadWidgets() }
                        ),
                        in: 0.01...0.35
                    )
                    .tint(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("棱镜边缘高光折射强度")
                            .font(.system(size: 12.5))
                        Spacer()
                        Text("\(Int((store.theme.specularRimIntensity * 100).rounded()))%")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Slider(
                        value: Binding(
                            get: { store.theme.specularRimIntensity },
                            set: { store.theme.specularRimIntensity = $0; store.saveAndReloadWidgets() }
                        ),
                        in: 0.2...1.0
                    )
                    .tint(.white)
                }
            }
        }
    }

    private var accentPresetsCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("辉光与焦点色彩")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                    ForEach(KIWIAccentPreset.allCases) { preset in
                        let selected = (store.theme.accent == preset)
                        Button {
                            withAnimation {
                                store.theme.accent = preset
                                store.saveAndReloadWidgets()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(preset.primaryColor)
                                    .frame(width: 10, height: 10)
                                    .shadow(color: preset.primaryColor.opacity(0.7), radius: 4)
                                Text(preset.displayName)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .padding(.horizontal, 6)
                            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Color.white.opacity(0.16) : Color.white.opacity(0.05)))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? Color.white.opacity(0.45) : Color.clear, lineWidth: 0.9))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Merged Widget Settings (Moved from Tools Page)

    private var clockAndJumpSection: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("时间组件与时钟跳转", systemImage: "clock.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        KIWIKeyboard.dismiss()
                        triggerClockAppJump()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.forward.app.fill")
                                .font(.system(size: 10.5, weight: .bold))
                            Text("打开时钟")
                                .font(.system(size: 11.5, weight: .bold))
                        }
                        .foregroundStyle(.black.opacity(0.9))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(Capsule().fill(store.theme.resolvedAccentColor))
                    }
                    .buttonStyle(.plain)
                }

                Toggle(isOn: Binding(
                    get: { store.theme.showClockSeconds },
                    set: { newVal in
                        store.theme.showClockSeconds = newVal
                        store.saveAndReloadWidgets()
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("时间组件显示秒数 (HH:mm:ss)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("关闭秒数时在系统「透明 / 色调」模式下支持全彩点阵；长按桌面时钟组件可独立开关")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.50))
                    }
                }
                .tint(store.theme.accent.primaryColor)

                TimelineView(.periodic(from: .now, by: store.theme.showClockSeconds ? 1.0 : 15.0)) { context in
                    VStack(spacing: 12) {
                        PureTimeMatrixContentView(theme: store.theme, size: .medium, now: context.date)
                            .frame(height: 84)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))
                            .contentShape(RoundedRectangle(cornerRadius: 20))
                            .onTapGesture { triggerClockAppJump() }

                        ClockMatrixContentView(theme: store.theme, size: .medium, now: context.date)
                            .frame(height: 82)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))
                            .contentShape(RoundedRectangle(cornerRadius: 20))
                            .onTapGesture { triggerClockAppJump() }
                    }
                }

                Divider().overlay(Color.white.opacity(0.10))

                // Optional Apple Shortcuts bridge for 100% reliable Clock launch on iOS 18+
                VStack(alignment: .leading, spacing: 8) {
                    Text("系统时钟跳转桥接（快捷指令名称，可选）")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.86))

                    TextField(
                        "例如：打开时钟（在快捷指令中新建「打开 App → 时钟」）",
                        text: Binding(
                            get: { store.theme.clockShortcutName },
                            set: { newVal in
                                store.theme.clockShortcutName = newVal
                                store.saveAndReloadWidgets()
                            }
                        )
                    )
                    .font(.system(size: 12))
                    .submitLabel(.done)
                    .onSubmit { KIWIKeyboard.dismiss() }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))

                    HStack(spacing: 8) {
                        Button {
                            KIWIKeyboard.dismiss()
                            store.theme.clockShortcutName = "打开时钟"
                            store.saveAndReloadWidgets()
                            clockJumpStatus = "已绑定快捷指令「打开时钟」，点击时间将优先通过快捷指令打开系统时钟。"
                        } label: {
                            Text("填入「打开时钟」")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Color.white.opacity(0.10)))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)

                        Button {
                            KIWIKeyboard.dismiss()
                            if let url = URL(string: "shortcuts://create-shortcut") {
                                openURL(url)
                            }
                        } label: {
                            Label("去快捷指令创建", systemImage: "square.stack.3d.up.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(store.theme.resolvedAccentColor.opacity(0.16)))
                                .foregroundStyle(store.theme.resolvedAccentColor)
                        }
                        .buttonStyle(.plain)

                        Spacer()
                    }

                    Text(
                        clockJumpStatus.isEmpty
                            ? "点击桌面或 App 内时间组件时会自动尝试唤起系统「时钟」；若当前 iOS 版本拦截了私有协议，在「快捷指令」建一个「打开 App → 时钟」并填入同名即可 100% 稳定直达。"
                            : clockJumpStatus
                    )
                    .font(.system(size: 10.5))
                    .foregroundStyle(clockJumpStatus.isEmpty ? .white.opacity(0.48) : store.theme.resolvedAccentColor)
                }
            }
        }
    }

    private func triggerClockAppJump() {
        KIWILaunchRelayCoordinator.shared.openSystemClock(fallbackToCountdown: false) { success in
            if success {
                clockJumpStatus = ""
            } else {
                clockJumpStatus = "当前系统限制了第三方直跳私有 clock 协议，建议点上方「去快捷指令创建」新建 1 步「打开 App → 时钟」并命名为「打开时钟」。"
            }
        }
    }

    private var dotTextStudioCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("点阵文字小组件", systemImage: "circle.grid.3x3.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer()
                    Text("5×7 辉光点阵")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(store.theme.accent.primaryColor)
                }

                DotTextMatrixContentView(
                    text: store.dotBanner.text,
                    subtitle: store.dotBanner.subtitle,
                    theme: store.theme,
                    size: .medium
                )
                .frame(height: 92)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))

                TextField(
                    "输入点阵英文/数字/符号 (如: KIWI / FOCUS / SHIP IT)",
                    text: Binding(
                        get: { store.dotBanner.text },
                        set: { newVal in
                            store.dotBanner.text = newVal
                            store.saveAndReloadWidgets()
                        }
                    )
                )
                .font(.system(size: 12.5, design: .monospaced))
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { KIWIKeyboard.dismiss() }
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))

                TextField(
                    "顶部小标题（留空则纯居中放大显示点阵文字）",
                    text: Binding(
                        get: { store.dotBanner.subtitle },
                        set: { newVal in
                            store.dotBanner.subtitle = newVal
                            store.saveAndReloadWidgets()
                        }
                    )
                )
                .font(.system(size: 12))
                .submitLabel(.done)
                .onSubmit { KIWIKeyboard.dismiss() }
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(dotTextPresets, id: \.self) { preset in
                            let active = store.dotBanner.text.uppercased() == preset
                            Button {
                                KIWIKeyboard.dismiss()
                                store.dotBanner.text = preset
                                store.saveAndReloadWidgets()
                            } label: {
                                Text(preset)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(active ? store.theme.accent.primaryColor : Color.white.opacity(0.08)))
                                    .foregroundStyle(active ? Color.black : Color.white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Text("提示：桌面可添加多个「点阵文字组件」，长按单个小组件 → 编辑小组件可分别输入不同的文字与点阵颜色。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
    }

    private var weatherStudioCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("点阵天气地区设置", systemImage: "cloud.sun.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    if isRefreshingWeather {
                        ProgressView().scaleEffect(0.8)
                    } else {
                        Text(store.weather.hasValidReading ? "\(store.weather.cityName) · \(store.weather.temperature)°C" : "\(store.weather.cityName) · --°")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(store.theme.accent.primaryColor)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        KIWIKeyboard.dismiss()
                        locateCurrentCity()
                    } label: {
                        Label("当前定位", systemImage: "location.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6.5)
                            .background(Capsule().fill(Color.white.opacity(0.11)))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(isRefreshingWeather)

                    Button {
                        KIWIKeyboard.dismiss()
                        refreshCurrentCityWeather()
                    } label: {
                        Label("立即刷新", systemImage: "arrow.clockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6.5)
                            .background(Capsule().fill(Color.white.opacity(0.11)))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(isRefreshingWeather)

                    Spacer()
                }

                HStack(spacing: 8) {
                    TextField("搜索任意城市/区县 (如: 南京 / 青岛 / 东京)", text: $citySearchQuery)
                        .font(.system(size: 12))
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))
                        .submitLabel(.search)
                        .onSubmit {
                            KIWIKeyboard.dismiss()
                            performCitySearch()
                        }

                    Button {
                        KIWIKeyboard.dismiss()
                        performCitySearch()
                    } label: {
                        Text(isSearchingCity ? "搜索中" : "搜索")
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                    .disabled(isSearchingCity)
                }

                if !citySearchResults.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(citySearchResults) { found in
                            Button {
                                KIWIKeyboard.dismiss()
                                switchToCity(found)
                                citySearchResults = []
                                citySearchQuery = ""
                            } label: {
                                HStack {
                                    Text(found.name)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    if !found.subtitle.isEmpty {
                                        Text(found.subtitle)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.white.opacity(0.5))
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Text("切换")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(store.theme.accent.primaryColor)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !weatherStatusMessage.isEmpty {
                    Text(weatherStatusMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(2)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(WeatherCityPreset.presets) { preset in
                            let active = (store.weather.cityName == preset.name)
                            Button {
                                KIWIKeyboard.dismiss()
                                switchToCity(preset)
                            } label: {
                                Text(preset.name)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(
                                        Capsule().fill(active ? store.theme.accent.primaryColor : Color.white.opacity(0.08))
                                    )
                                    .foregroundStyle(active ? Color.black : Color.white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var calendarTodoCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Label("日历日程与待办事项", systemImage: "checklist")
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                    Spacer()
                    Button("同步日历与提醒") {
                        KIWIKeyboard.dismiss()
                        let fallbackEvents = store.calendarEvents
                        Task { @MainActor in
                            let events = await CalendarService.fetchUpcomingSystemEvents(
                                fallback: fallbackEvents
                            )
                            store.applyRefreshedRuntimeData(calendarEvents: events)
                        }
                    }
                    .font(.system(size: 11.5, weight: .bold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(store.theme.accent.primaryColor)
                }

                Toggle(isOn: Binding(
                    get: { store.theme.showCalendarTodos },
                    set: { store.theme.showCalendarTodos = $0; store.saveAndReloadWidgets() }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("日历小组件中间显示待办提醒")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("也可长按桌面单个日历小组件单独开启或关闭")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.48))
                    }
                }
                .tint(store.theme.accent.primaryColor)

                HStack(spacing: 8) {
                    TextField("快速新增待办事项（开启上方开关后显示在日历中间）", text: $newTodoTitle)
                        .font(.system(size: 12))
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))
                        .submitLabel(.done)
                        .onSubmit {
                            KIWIKeyboard.dismiss()
                            addManualTodoItem()
                        }

                    Button {
                        KIWIKeyboard.dismiss()
                        addManualTodoItem()
                    } label: {
                        Text("添加")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 10).fill(store.theme.accent.primaryColor))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }

                if store.calendarEvents.isEmpty {
                    Text("点击右上角授权读取系统「日历」与「提醒事项」，或在上方直接添加待办任务。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.5))
                } else {
                    ForEach(store.calendarEvents) { ev in
                        HStack(spacing: 8) {
                            Image(systemName: (ev.isReminder || ev.isManualTodo) ? "circle" : "circle.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color(kiwiHex: ev.colorHex))
                            Text(ev.timeText)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color(kiwiHex: ev.colorHex))
                                .lineLimit(1)
                                .frame(width: 46, alignment: .leading)
                            Text(ev.title)
                                .font(.system(size: 12.5))
                                .lineLimit(1)
                            Spacer()
                            if ev.isManualTodo {
                                Button {
                                    store.calendarEvents.removeAll { $0.id == ev.id }
                                    store.saveAndReloadWidgets()
                                } label: {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 14))
                                        .foregroundStyle(store.theme.accent.primaryColor)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private var batteryAndTelemetrySection: some View {
        VStack(spacing: 12) {
            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
                MinimalBatteryContentView(telemetry: store.telemetry, theme: store.theme, size: .medium)
                    .frame(height: 110)
            }

            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                SystemTelemetryContentView(telemetry: store.telemetry, theme: store.theme, size: .medium)
                    .frame(height: 82)
            }
        }
    }

    // MARK: - Helpers (Calendar & Weather Actions)

    private func addManualTodoItem() {
        let clean = newTodoTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let item = CalendarEventSummary(
            title: clean,
            timeText: newTodoTimeLabel,
            colorHex: "#5CE1F5",
            isAllDay: false,
            isReminder: true,
            isManualTodo: true
        )
        store.calendarEvents.insert(item, at: 0)
        newTodoTitle = ""
        store.saveAndReloadWidgets()
    }

    private func performCitySearch() {
        let q = citySearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        Task { @MainActor in
            isSearchingCity = true
            let list = await WeatherService.searchCities(query: q)
            citySearchResults = list
            weatherStatusMessage = list.isEmpty ? "未找到「\(q)」，请尝试输入所属地级市名" : "找到 \(list.count) 个地区，点选即可切换"
            isSearchingCity = false
        }
    }

    private func switchToCity(_ preset: WeatherCityPreset) {
        Task { @MainActor in
            isRefreshingWeather = true
            if let cached = WeatherService.cachedWeather(cityName: preset.name, latitude: preset.latitude, longitude: preset.longitude) {
                store.weather = cached
            } else {
                store.weather = WeatherSnapshot(
                    cityName: preset.name,
                    latitude: preset.latitude,
                    longitude: preset.longitude,
                    temperature: 0,
                    highTemp: 0,
                    lowTemp: 0,
                    feelsLike: 0,
                    humidity: 0,
                    uvIndex: 0,
                    windSpeedKph: 0,
                    aqi: 0,
                    condition: .cloudy,
                    hourly: [],
                    hasValidReading: false,
                    updatedAt: Date()
                )
            }
            store.saveAndReloadWidgets()

            let updated = await WeatherService.fetchWeather(
                cityName: preset.name,
                latitude: preset.latitude,
                longitude: preset.longitude,
                fallback: store.weather
            )
            store.applyRefreshedRuntimeData(weather: updated, weatherRequestedCity: preset.name)
            if store.weather.cityName == preset.name {
                weatherStatusMessage = updated.hasValidReading
                    ? "已切换至 \(updated.cityName) · \(updated.temperature)°C (\(updated.condition.labelCN))"
                    : "已切换至 \(updated.cityName)（当前离线，暂无实况数据）"
            }
            isRefreshingWeather = false
        }
    }

    private func refreshCurrentCityWeather() {
        let cur = store.weather
        Task { @MainActor in
            isRefreshingWeather = true
            let updated = await WeatherService.fetchWeather(
                cityName: cur.cityName,
                latitude: cur.latitude,
                longitude: cur.longitude,
                fallback: cur
            )
            store.applyRefreshedRuntimeData(weather: updated, weatherRequestedCity: cur.cityName)
            weatherStatusMessage = updated.hasValidReading
                ? "已更新 \(updated.cityName) 实时天气 · \(updated.temperature)°C (\(updated.condition.labelCN))"
                : "刷新失败，请检查网络连接"
            isRefreshingWeather = false
        }
    }

    private func locateCurrentCity() {
        Task { @MainActor in
            isRefreshingWeather = true
            switch await WeatherService.resolveCurrentDeviceCity() {
            case .success(let preset):
                isRefreshingWeather = false
                switchToCity(preset)
            case .failure(let err):
                weatherStatusMessage = err.message
                isRefreshingWeather = false
            }
        }
    }
}
