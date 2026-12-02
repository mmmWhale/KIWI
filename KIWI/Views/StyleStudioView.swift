import SwiftUI

// MARK: - KIWI Optical Transparency & Phosphor Glow Studio

struct StyleStudioView: View {
    @EnvironmentObject private var store: KIWIStore

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text("透明折射与点阵辉光调校")
                    .font(KIWIDesignTokens.pageTitleFont)
                    .foregroundStyle(.white)

                // Live Specimen Card Showcasing Phosphor Glow + 2D Dot Matrix + Live Seconds Toggle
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
                                    glowIntensity: store.theme.dotGlowIntensity,
                                    inactiveOpacity: store.theme.style == .dotMatrixPure ? 0.12 : 0.075,
                                    enabled: store.theme.useDotMatrixDigits
                                )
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
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }
                }

                // 1. 4 Visual Materials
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

                // 2. Global & Per-Widget Dot-Matrix LED Color Picker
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

                        Text("提示：桌面长按任意单个小组件 → 编辑小组件，也可为该组件独立修改点阵颜色与视觉风格。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.48))
                    }
                }

                // 3. 2D Matrix / Capsule / Slash Selector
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

                // 4. Glow, Calendar To-Do & Optical Sliders
                KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                    VStack(alignment: .leading, spacing: 15) {
                        Toggle(isOn: Binding(
                            get: { store.theme.showClockSeconds },
                            set: { store.theme.showClockSeconds = $0; store.saveAndReloadWidgets() }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("时间组件显示秒数 (HH:mm:ss)")
                                    .font(.system(size: 12.5, weight: .medium))
                                Text("开启后时钟与极简纯时间显示实时秒数，桌面小组件也可单独开关")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.white.opacity(0.46))
                            }
                        }
                        .tint(store.theme.accent.primaryColor)

                        Toggle(isOn: Binding(
                            get: { store.theme.showCalendarTodos },
                            set: { store.theme.showCalendarTodos = $0; store.saveAndReloadWidgets() }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("日历组件中间显示待办提醒")
                                    .font(.system(size: 12.5, weight: .medium))
                                Text("关闭时恢复极简日历，开启后在顶部日期与底部矩阵之间展示待办")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.white.opacity(0.46))
                            }
                        }
                        .tint(store.theme.accent.primaryColor)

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

                // 4. Accent Glow Presets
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

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }
}
