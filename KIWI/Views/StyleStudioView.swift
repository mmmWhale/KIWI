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
        case appearance = "视觉材质"
        case clockCalendarTodo = "时钟日历待办"
        case otherWidgets = "天气电池文字"

        var id: String { rawValue }
    }

    @State private var activeFilter: StudioFilter = .appearance
    @FocusState private var isTodoInputFocused: Bool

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
            VStack(alignment: .leading, spacing: 14) {
                headerAndFilterBar

                let colWidth = max(240, floor((contentWidth - 32 - 14) * 0.5))

                switch activeFilter {
                case .appearance:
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
                        opticalSlidersCard
                        progressGeometryCard
                        accentPresetsCard
                    }

                case .clockCalendarTodo:
                    if isWideCanvas {
                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 14) {
                                clockAndJumpSection
                                newCalendarShowcaseCard
                            }
                            .frame(width: colWidth, alignment: .top)

                            VStack(spacing: 14) {
                                calendarTodoCard
                            }
                            .frame(width: colWidth, alignment: .top)
                        }
                    } else {
                        clockAndJumpSection
                        newCalendarShowcaseCard
                        calendarTodoCard
                    }

                case .otherWidgets:
                    if isWideCanvas {
                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 14) {
                                weatherStudioCard
                                dotTextStudioCard
                            }
                            .frame(width: colWidth, alignment: .top)

                            VStack(spacing: 14) {
                                batteryAndTelemetrySection
                            }
                            .frame(width: colWidth, alignment: .top)
                        }
                    } else {
                        weatherStudioCard
                        batteryAndTelemetrySection
                        dotTextStudioCard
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
        .onChange(of: store.pendingQuickAction, initial: true) { _, action in
            guard action == "addTodo" else { return }
            activeFilter = .clockCalendarTodo
            store.pendingQuickAction = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                isTodoInputFocused = true
            }
        }
        #if DEBUG
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if let idx = args.firstIndex(of: "-kiwiStudioFilter"), idx + 1 < args.count {
                switch args[idx + 1].lowercased() {
                case "clock", "todo": activeFilter = .clockCalendarTodo
                case "other", "weather": activeFilter = .otherWidgets
                default: activeFilter = .appearance
                }
            }
        }
        #endif
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                KIWIDotMatrixTitle("组件设置", theme: store.theme)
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 4)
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
                        Text("时钟显示秒数 / 秒针 (HH:mm:ss)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("控制数字时钟秒数与圆形表盘秒针；长按桌面时钟组件可独立开关")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.50))
                    }
                }
                .tint(store.theme.accent.primaryColor)

                Toggle(isOn: Binding(
                    get: { store.theme.showClockTicks },
                    set: { newVal in
                        store.theme.showClockTicks = newVal
                        store.saveAndReloadWidgets()
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("圆形时钟显示 1–12 点刻度")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("开启在表盘内圈显示 1–12 点数字刻度，关闭恢复极简 60 点环形表盘；长按小组件可独立设置")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.50))
                    }
                }
                .tint(store.theme.accent.primaryColor)

                TimelineView(.periodic(from: .now, by: store.theme.showClockSeconds ? 1.0 : 15.0)) { context in
                    VStack(spacing: 12) {
                        CircularDotMatrixClockView(theme: store.theme, size: .medium, now: context.date)
                            .frame(height: 92)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))
                            .contentShape(RoundedRectangle(cornerRadius: 20))
                            .onTapGesture { triggerClockAppJump() }

                        PureTimeMatrixContentView(theme: store.theme, size: .medium, now: context.date)
                            .frame(height: 80)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))
                            .contentShape(RoundedRectangle(cornerRadius: 20))
                            .onTapGesture { triggerClockAppJump() }

                        ClockMatrixContentView(theme: store.theme, size: .medium, now: context.date)
                            .frame(height: 80)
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

    private var newCalendarShowcaseCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("月度日历与当日点阵日历", systemImage: "calendar")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        let secs = Int(Date().timeIntervalSinceReferenceDate)
                        if let url = URL(string: "calshow:\(secs)") {
                            openURL(url)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.forward.app.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text("系统日历")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(.black.opacity(0.9))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(store.theme.resolvedAccentColor))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 12) {
                    DayNumberCalendarContentView(theme: store.theme, size: .small, now: Date())
                        .padding(12)
                        .frame(width: 136, height: 136)
                        .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.04)))

                    MonthCalendarMatrixContentView(events: store.calendarEvents, theme: store.theme, size: .small, now: Date())
                        .padding(12)
                        .frame(maxWidth: .infinity)
                        .frame(height: 136)
                        .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.04)))
                }

                Text("可在桌面小组件库添加「当日点阵日历」（如 12月5日显示点阵数字 5）与「月度日历组件」（显示本月全部日期），点击均直接跳转系统日历。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.52))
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

                WeatherMatrixContentView(weather: store.weather, theme: store.theme, size: .medium)
                    .frame(height: 92)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))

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
        let bulletAccent: Color = (store.theme.dotColor == .pureWhite) ? .white : store.theme.resolvedAccentColor
        let completedCount = store.calendarEvents.filter(\.isCompleted).count

        return KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("TODO 待办事项与提醒同步", systemImage: "checklist")
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                    Spacer()
                    if completedCount > 0 {
                        Button("清理已完成") {
                            store.removeCompletedManualTodos()
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.68))
                        .padding(.trailing, 4)
                    }
                    Button {
                        KIWIKeyboard.dismiss()
                        if let url = URL(string: "x-apple-reminderkit://") {
                            openURL(url)
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.up.forward.app.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text("提醒事项")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(.black.opacity(0.9))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(store.theme.resolvedAccentColor))
                    }
                    .buttonStyle(.plain)

                    Button("同步") {
                        KIWIKeyboard.dismiss()
                        let fallbackEvents = store.calendarEvents
                        Task { @MainActor in
                            let events = await CalendarService.fetchUpcomingSystemEvents(
                                fallback: fallbackEvents,
                                requestAuthorizationIfNeeded: true
                            )
                            store.applyRefreshedRuntimeData(calendarEvents: events)
                        }
                    }
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(store.theme.accent.primaryColor)
                }

                // Live Preview of the Interactive Home Screen TODO Widget
                TodoListMatrixContentView(
                    events: store.calendarEvents,
                    theme: store.theme,
                    size: .medium,
                    pageIndex: store.todoWidgetPage
                )
                .frame(height: 124)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))

                HStack(spacing: 8) {
                    TextField("输入新 TODO 待办事项...", text: $newTodoTitle)
                        .focused($isTodoInputFocused)
                        .font(.system(size: 12.5))
                        .padding(9.5)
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
                        Text("新增")
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 9.5)
                            .background(RoundedRectangle(cornerRadius: 10).fill(store.theme.accent.primaryColor))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }

                Toggle(isOn: Binding(
                    get: { store.theme.showCalendarTodos },
                    set: { store.theme.showCalendarTodos = $0; store.saveAndReloadWidgets() }
                )) {
                    Text("在经典点阵日历组件中间同步显示待办")
                        .font(.system(size: 12, weight: .medium))
                }
                .tint(store.theme.accent.primaryColor)

                if store.calendarEvents.isEmpty {
                    Text("在上方新增待办或点右上角同步系统「提醒事项」，桌面「TODO 待办事项」组件可直接点击勾选完成。")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                } else {
                    VStack(spacing: 7) {
                        ForEach(store.calendarEvents) { ev in
                            HStack(spacing: 9) {
                                Button {
                                    store.toggleTodoCompletion(id: ev.id)
                                } label: {
                                    Image(systemName: ev.isCompleted ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(ev.isCompleted ? bulletAccent.opacity(0.65) : bulletAccent)
                                }
                                .buttonStyle(.plain)

                                Text(ev.timeText)
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(ev.isCompleted ? bulletAccent.opacity(0.45) : bulletAccent)
                                    .lineLimit(1)

                                Text(ev.title)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .strikethrough(ev.isCompleted, color: .white.opacity(0.5))
                                    .foregroundStyle(.white.opacity(ev.isCompleted ? 0.45 : 0.92))
                                    .lineLimit(1)

                                Spacer()

                                if ev.isManualTodo || ev.id.hasPrefix("rem-") {
                                    Button(role: .destructive) {
                                        store.removeTodoItem(id: ev.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 12))
                                            .foregroundStyle(.white.opacity(0.42))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 3)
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
        store.addManualTodo(title: clean, tag: newTodoTimeLabel)
        newTodoTitle = ""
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
