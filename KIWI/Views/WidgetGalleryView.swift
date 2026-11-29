import SwiftUI

// MARK: - Editorial vTimer × iOS 26 Liquid Glass Home Screen Simulator

struct WidgetGalleryView: View {
    @EnvironmentObject private var store: KIWIStore
    @Binding var wallpaperIndex: Int
    @State private var previewSize: KIWICardSize = .medium
    @State private var syncedToast: Bool = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                editorialHeader

                styleControlPills

                sizeAndWallpaperControls

                if previewSize == .small {
                    smallWidgetsGrid
                } else if previewSize == .medium {
                    mediumWidgetsStack
                } else {
                    largeWidgetsStack
                }

                Spacer(minLength: 96)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }

    private var editorialHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    DotMatrixText(
                        "KIWI",
                        dotSize: 3.3,
                        dotSpacing: 1.05,
                        activeColor: .white,
                        inactiveOpacity: 0.0
                    )
                    Circle()
                        .fill(store.theme.accent.primaryColor)
                        .frame(width: 6.5, height: 6.5)
                }
                Text("时间感知 · 液态玻璃与点阵桌面组件")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.white.opacity(0.58))
            }

            Spacer()

            Button {
                store.saveAndReloadWidgets()
                withAnimation { syncedToast = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    withAnimation { syncedToast = false }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: syncedToast ? "checkmark" : "arrow.up.right.square")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(syncedToast ? "已应用" : "应用至桌面")
                        .font(.system(size: 12, weight: .semibold))
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color.white))
                .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
        }
    }

    private var styleControlPills: some View {
        VStack(spacing: 9) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(KIWIVisualStyle.allCases) { style in
                        let active = (store.theme.style == style)
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                store.theme.style = style
                                store.saveAndReloadWidgets()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: style.iconName)
                                    .font(.system(size: 11.5, weight: .medium))
                                Text(style.shortName)
                                    .font(.system(size: 12, weight: active ? .semibold : .medium))
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(active ? Color.white : Color.white.opacity(0.08))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.white.opacity(active ? 0 : 0.16), lineWidth: 0.8)
                            )
                            .foregroundStyle(active ? .black : .white.opacity(0.88))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                ForEach(KIWIMetricChartMode.allCases) { mode in
                    let active = (store.theme.chartMode == mode)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.theme.chartMode = mode
                            store.saveAndReloadWidgets()
                        }
                    } label: {
                        Text(mode.displayName)
                            .font(.system(size: 11, weight: active ? .semibold : .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6.5)
                            .background(
                                Capsule()
                                    .fill(active ? Color.white.opacity(0.20) : Color.white.opacity(0.05))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.white.opacity(active ? 0.35 : 0.10), lineWidth: 0.8)
                            )
                            .foregroundStyle(active ? .white : .white.opacity(0.60))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var sizeAndWallpaperControls: some View {
        HStack {
            HStack(spacing: 3) {
                ForEach(KIWICardSize.allCases) { sz in
                    let selected = (previewSize == sz)
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                            previewSize = sz
                        }
                    } label: {
                        Text(sz == .small ? "小号" : (sz == .medium ? "中号" : "大号"))
                            .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(selected ? Color.white.opacity(0.22) : Color.clear))
                            .foregroundStyle(selected ? .white : .white.opacity(0.52))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(Capsule().fill(Color.white.opacity(0.07)))

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.35)) {
                    wallpaperIndex = (wallpaperIndex + 1) % SimulatedHomeWallpaper.presetNames.count
                }
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(store.theme.accent.primaryColor)
                        .frame(width: 6, height: 6)
                    Text("壁纸 · \(SimulatedHomeWallpaper.presetNames[wallpaperIndex % 4])")
                        .font(.system(size: 11, weight: .medium))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.08)))
                .foregroundStyle(.white.opacity(0.82))
            }
            .buttonStyle(.plain)
        }
    }

    private var smallWidgetsGrid: some View {
        let cols = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
        let cd = store.countdowns.first ?? KIWIStore.defaultSnapshot().countdowns[0]
        let folder = store.folders.first ?? KIWIStore.defaultSnapshot().folders[0]

        return LazyVGrid(columns: cols, spacing: 14) {
            KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
                VTimerCountdownContentView(event: cd, theme: store.theme, size: .small)
                    .frame(height: 138)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
                QuotaWidgetContentView(accounts: store.quotaAccounts, theme: store.theme, size: .small)
                    .frame(height: 138)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
                SystemTelemetryContentView(telemetry: store.telemetry, theme: store.theme, size: .small)
                    .frame(height: 138)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
                WeatherMatrixContentView(weather: store.weather, theme: store.theme, size: .small)
                    .frame(height: 138)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
                CalendarMatrixContentView(events: store.calendarEvents, theme: store.theme, size: .small)
                    .frame(height: 138)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 14) {
                LargeFolderContentView(folder: folder, theme: store.theme, size: .small)
                    .frame(height: 138)
            }
        }
    }

    private var mediumWidgetsStack: some View {
        let cd = store.countdowns.first ?? KIWIStore.defaultSnapshot().countdowns[0]
        let folder = store.folders.first ?? KIWIStore.defaultSnapshot().folders[0]

        return VStack(spacing: 14) {
            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                VTimerCountdownContentView(event: cd, theme: store.theme, size: .medium)
                    .frame(height: 136)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                QuotaWidgetContentView(accounts: store.quotaAccounts, theme: store.theme, size: .medium)
                    .frame(height: 136)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                SystemTelemetryContentView(telemetry: store.telemetry, theme: store.theme, size: .medium)
                    .frame(height: 136)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                LargeFolderContentView(folder: folder, theme: store.theme, size: .medium)
                    .frame(height: 142)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                WeatherMatrixContentView(weather: store.weather, theme: store.theme, size: .medium)
                    .frame(height: 136)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                CalendarMatrixContentView(events: store.calendarEvents, theme: store.theme, size: .medium)
                    .frame(height: 136)
            }
        }
    }

    private var largeWidgetsStack: some View {
        let cd = store.countdowns.first ?? KIWIStore.defaultSnapshot().countdowns[0]
        let folder = store.folders.first ?? KIWIStore.defaultSnapshot().folders[0]

        return VStack(spacing: 16) {
            KIWISurfaceCard(theme: store.theme, cornerRadius: 30, padding: 18) {
                VTimerCountdownContentView(event: cd, theme: store.theme, size: .large)
                    .frame(minHeight: 305)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 30, padding: 18) {
                KIWIBentoDashboardContentView(snapshot: store.currentSnapshot(), theme: store.theme)
                    .frame(minHeight: 305)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 30, padding: 18) {
                LargeFolderContentView(folder: folder, theme: store.theme, size: .large)
                    .frame(minHeight: 295)
            }
            KIWISurfaceCard(theme: store.theme, cornerRadius: 30, padding: 18) {
                QuotaWidgetContentView(accounts: store.quotaAccounts, theme: store.theme, size: .large)
                    .frame(minHeight: 300)
            }
        }
    }
}
