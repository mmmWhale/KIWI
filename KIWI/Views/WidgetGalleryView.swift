import SwiftUI

// MARK: - Minimalist Interactive iPhone Duo Home View
// Tap any widget card directly to edit its data (Weather City, Large Folder Name/Apps, AI Quota, Countdown)!

struct WidgetGalleryView: View {
    @EnvironmentObject private var store: KIWIStore
    @Binding var wallpaperIndex: Int
    @Binding var selectedTab: KIWITab
    var formFactor: ResolvedDuoFormFactor = .foldedOuter

    @State private var syncedToast: Bool = false
    @State private var isSyncingNow: Bool = false
    @State private var showWeatherEditor: Bool = false
    @State private var showFolderQuickEditor: Bool = false
    @State private var folderRenameDraft: String = ""

    private var enabledPlatforms: [AIQuotaAccount] {
        let enabled = store.quotaAccounts.filter(\.isEnabled)
        return enabled.isEmpty ? Array(KIWIStore.defaultSnapshot().quotaAccounts.prefix(3)) : enabled
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                minimalTopBar

                postureAndStyleBar

                switch formFactor {
                case .unfoldedBook:
                    unfoldedBookCanvas
                case .tabletopFlex:
                    tabletopFlexCanvas
                case .foldedOuter:
                    foldedOuterCanvas
                }

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
        }
        .sheet(isPresented: $showWeatherEditor) {
            WeatherQuickEditorSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $showFolderQuickEditor) {
            folderQuickEditorSheet
        }
    }

    // MARK: - 1. Unfolded 7.6" Book Dual-Page Layout

    private var unfoldedBookCanvas: some View {
        HStack(alignment: .top, spacing: 20) {
            quotaSection
                .frame(maxWidth: .infinity)

            VStack(spacing: 14) {
                independentLargeFolderCard
                minimalUtilityPair
                countdownCalendarPair
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - 2. 90° Half-Folded Tabletop Flex Mode

    private var tabletopFlexCanvas: some View {
        VStack(spacing: 16) {
            if store.theme.combinePlatformsInOneCard {
                KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.cardPadding) {
                    MultiPlatformQuotaCardView(accounts: enabledPlatforms, theme: store.theme, size: .extraLarge)
                }
                .onTapGesture { selectedTab = .quota }
            } else {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: min(2, max(1, enabledPlatforms.count)))
                LazyVGrid(columns: cols, spacing: 14) {
                    ForEach(enabledPlatforms.prefix(4)) { account in
                        standalonePlatformCard(account: account)
                    }
                }
            }

            HStack(spacing: 10) {
                Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)
                Text("DUO HINGE · 90° FLEX")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.36))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1)
            }
            .padding(.vertical, 2)

            HStack(alignment: .top, spacing: 14) {
                independentLargeFolderCard
                    .frame(maxWidth: .infinity)
                VStack(spacing: 14) {
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                        WeatherMatrixContentView(weather: store.weather, theme: store.theme, size: .small)
                            .frame(height: 92)
                    }
                    .onTapGesture { showWeatherEditor = true }

                    KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                        SystemTelemetryContentView(telemetry: store.telemetry, theme: store.theme, size: .small)
                            .frame(height: 92)
                    }
                    .onTapGesture { selectedTab = .tools }
                }
                .frame(width: 176)
            }
        }
    }

    // MARK: - 3. Folded 5.4" Compact Outer Screen Layout

    private var foldedOuterCanvas: some View {
        VStack(spacing: 14) {
            quotaSection
            independentLargeFolderCard
            minimalUtilityPair
            countdownCalendarPair
        }
    }

    // MARK: - Reusable Interactive Widget Cards

    @ViewBuilder
    private var quotaSection: some View {
        if store.theme.combinePlatformsInOneCard {
            KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.cardPadding) {
                MultiPlatformQuotaCardView(accounts: enabledPlatforms, theme: store.theme, size: .large)
            }
            .onTapGesture { selectedTab = .quota }
        } else {
            VStack(spacing: 14) {
                ForEach(enabledPlatforms) { account in
                    standalonePlatformCard(account: account)
                }
            }
        }
    }

    private func standalonePlatformCard(account: AIQuotaAccount) -> some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.cardPadding) {
            SinglePlatformQuotaView(account: account, theme: store.theme, size: .medium)
                .frame(height: 76)
        }
        .onTapGesture { selectedTab = .quota }
    }

    private var independentLargeFolderCard: some View {
        let folder = store.folders.first ?? KIWIStore.defaultSnapshot().folders[0]
        let folderTheme = folder.resolvedTheme(fallback: store.theme)

        return KIWISurfaceCard(theme: folderTheme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.cardPadding) {
            VStack(alignment: .leading, spacing: 10) {
                LargeFolderContentView(folder: folder, theme: store.theme, size: .large)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            folderRenameDraft = folder.title
            showFolderQuickEditor = true
        }
    }

    private var minimalUtilityPair: some View {
        HStack(spacing: 14) {
            KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.smallCardPadding) {
                SystemTelemetryContentView(telemetry: store.telemetry, theme: store.theme, size: .small)
                    .frame(height: 84)
            }
            .onTapGesture { selectedTab = .tools }

            KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.smallCardPadding) {
                WeatherMatrixContentView(weather: store.weather, theme: store.theme, size: .small)
                    .frame(height: 84)
            }
            .onTapGesture { showWeatherEditor = true }
        }
    }

    private var countdownCalendarPair: some View {
        let firstCountdown = store.countdowns.first ?? KIWIStore.defaultSnapshot().countdowns[0]
        return HStack(spacing: 14) {
            KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.smallCardPadding) {
                CountdownMatrixContentView(event: firstCountdown, theme: store.theme, size: .small)
                    .frame(height: 84)
            }
            .onTapGesture { selectedTab = .tools }

            KIWISurfaceCard(theme: store.theme, cornerRadius: KIWIDesignTokens.cardCornerRadius, padding: KIWIDesignTokens.smallCardPadding) {
                CalendarMatrixContentView(events: store.calendarEvents, theme: store.theme, size: .small)
                    .frame(height: 84)
            }
            .onTapGesture { selectedTab = .tools }
        }
    }

    // MARK: - Quick Folder Rename Sheet (Directly from Home Card Tap)

    private var folderQuickEditorSheet: some View {
        NavigationStack {
            Form {
                Section("修改文件夹名称") {
                    TextField("输入文件夹名称", text: $folderRenameDraft)
                        .onSubmit { saveQuickFolderName() }
                    Button("保存名称") {
                        saveQuickFolderName()
                    }
                    .disabled(folderRenameDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                Section {
                    Button("前往配置本机应用与独立外观") {
                        showFolderQuickEditor = false
                        selectedTab = .folders
                    }
                }
            }
            .navigationTitle("大文件夹快捷设置")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { showFolderQuickEditor = false }
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.medium])
    }

    private func saveQuickFolderName() {
        let clean = folderRenameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !store.folders.isEmpty else { return }
        store.folders[0].title = clean
        store.saveAndReloadWidgets()
        showFolderQuickEditor = false
    }

    // MARK: - Clean Minimal Top Controls (Strictly Single-Line, Zero Wrapping!)

    private var minimalTopBar: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(spacing: 8) {
                DotMatrixText(
                    "KIWI",
                    dotSize: 3.3,
                    dotSpacing: 1.15,
                    activeColor: .white,
                    glowColor: store.theme.accent.primaryColor,
                    glowIntensity: store.theme.dotGlowIntensity,
                    inactiveOpacity: 0.0
                )
                .fixedSize()

                Text("iPhone Duo")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.48))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: 6)

            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.35)) {
                        wallpaperIndex = (wallpaperIndex + 1) % SimulatedHomeWallpaper.presetNames.count
                    }
                } label: {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .medium))
                        .padding(7.5)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .buttonStyle(.plain)

                Button {
                    guard !isSyncingNow else { return }
                    let initialWeather = store.weather
                    let initialAccounts = store.quotaAccounts
                    let bridgeURL = store.quotaBridgeURL
                    let initialEvents = store.calendarEvents
                    Task { @MainActor in
                        isSyncingNow = true
                        let telemetry = SystemTelemetryService.shared.sampleNow()
                        async let freshQuotas = QuotaMonitorService.refreshAccounts(
                            existing: initialAccounts,
                            bridgeURLString: bridgeURL
                        )
                        async let freshWeather = WeatherService.fetchWeather(
                            cityName: initialWeather.cityName,
                            latitude: initialWeather.latitude,
                            longitude: initialWeather.longitude,
                            fallback: initialWeather
                        )
                        async let freshEvents = CalendarService.fetchUpcomingSystemEvents(fallback: initialEvents)

                        let (quotas, weather, events) = await (freshQuotas, freshWeather, freshEvents)
                        store.applyRefreshedRuntimeData(
                            telemetry: telemetry,
                            refreshedQuotas: quotas,
                            requestedBridgeURL: bridgeURL,
                            weather: weather,
                            weatherRequestedCity: initialWeather.cityName,
                            calendarEvents: events
                        )
                        isSyncingNow = false
                        withAnimation { syncedToast = true }
                        try? await Task.sleep(nanoseconds: 1_400_000_000)
                        withAnimation { syncedToast = false }
                    }
                } label: {
                    Text(isSyncingNow ? "同步中" : (syncedToast ? "已同步" : "同步桌面"))
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 6.5)
                        .background(Capsule().fill(Color.white))
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
                .disabled(isSyncingNow)
            }
        }
    }

    private var postureAndStyleBar: some View {
        VStack(spacing: 9) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(iPhoneDuoPosture.allCases) { pos in
                        let active = (store.theme.duoPosture == pos)
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                store.theme.duoPosture = pos
                                store.saveAndReloadWidgets()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: pos.symbolName)
                                    .font(.system(size: 11))
                                Text(pos.displayName)
                                    .font(active ? KIWIDesignTokens.pillActiveFont : KIWIDesignTokens.pillFont)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6.5)
                            .background(Capsule().fill(active ? store.theme.accent.primaryColor : Color.white.opacity(0.07)))
                            .foregroundStyle(active ? Color.black : Color.white.opacity(0.82))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            store.theme.combinePlatformsInOneCard.toggle()
                            store.saveAndReloadWidgets()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: store.theme.combinePlatformsInOneCard ? "rectangle.stack.fill" : "square.grid.2x2")
                                .font(.system(size: 11))
                            Text(store.theme.combinePlatformsInOneCard ? "多平台同屏" : "独立分卡")
                                .font(KIWIDesignTokens.pillActiveFont)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6.5)
                        .background(Capsule().fill(store.theme.combinePlatformsInOneCard ? Color.white : Color.white.opacity(0.11)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                        .foregroundStyle(store.theme.combinePlatformsInOneCard ? Color.black : Color.white.opacity(0.90))
                    }
                    .buttonStyle(.plain)

                    ForEach(KIWIVisualStyle.allCases) { style in
                        let active = (store.theme.style == style)
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                store.theme.style = style
                                store.saveAndReloadWidgets()
                            }
                        } label: {
                            Text(style.shortName)
                                .font(active ? KIWIDesignTokens.pillActiveFont : KIWIDesignTokens.pillFont)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 6.5)
                                .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.06)))
                                .overlay(Capsule().strokeBorder(Color.white.opacity(active ? 0 : 0.14), lineWidth: 0.8))
                                .foregroundStyle(active ? Color.black : Color.white.opacity(0.78))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

// MARK: - Reusable Weather City Editor Sheet (Accessible Directly from Home Weather Card!)

struct WeatherQuickEditorSheet: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.dismiss) private var dismiss

    @State private var cityQuery: String = ""
    @State private var searchResults: [WeatherCityPreset] = []
    @State private var isSearching: Bool = false
    @State private var isFetchingWeather: Bool = false
    @State private var statusText: String = ""

    var body: some View {
        NavigationStack {
            List {
                Section("当前天气组件") {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.weather.cityName)
                                .font(.headline)
                            Text(store.weather.hasValidReading
                                 ? "\(store.weather.condition.labelCN) · \(store.weather.temperature)°C (最高 \(store.weather.highTemp)° / 最低 \(store.weather.lowTemp)°)"
                                 : "离线 · 暂无该地区实况天气")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if isFetchingWeather {
                            ProgressView()
                        }
                    }
                    if !statusText.isEmpty {
                        Text(statusText)
                            .font(.caption)
                            .foregroundStyle(store.theme.accent.primaryColor)
                    }
                }

                Section("搜索全球/全国任意城市或区县") {
                    HStack {
                        TextField("输入城市名 (如: 南京 / 青岛 / 三亚 / Osaka)", text: $cityQuery)
                            .onSubmit { runCitySearch() }
                        Button(isSearching ? "搜索中" : "搜索") {
                            runCitySearch()
                        }
                        .disabled(cityQuery.trimmingCharacters(in: .whitespaces).isEmpty || isSearching)
                    }

                    ForEach(searchResults) { city in
                        Button {
                            selectCity(city)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(city.name).foregroundStyle(.white)
                                    if !city.subtitle.isEmpty {
                                        Text(city.subtitle).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text(String(format: "%.2f, %.2f", city.latitude, city.longitude))
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("热门城市快速切换") {
                    ForEach(WeatherCityPreset.presets) { preset in
                        Button {
                            selectCity(preset)
                        } label: {
                            HStack {
                                Text(preset.name).foregroundStyle(.white)
                                Text(preset.subtitle).font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                if store.weather.cityName == preset.name {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(store.theme.accent.primaryColor)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("修改天气地区")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.medium, .large])
    }

    private func runCitySearch() {
        let q = cityQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        Task { @MainActor in
            isSearching = true
            searchResults = await WeatherService.searchCities(query: q)
            statusText = searchResults.isEmpty ? "未找到匹配城市，请尝试输入地级市名称" : "找到 \(searchResults.count) 个地区，点击即可切换"
            isSearching = false
        }
    }

    private func selectCity(_ preset: WeatherCityPreset) {
        Task { @MainActor in
            isFetchingWeather = true
            // Show this city's own cached weather if available, otherwise honest offline placeholder (NEVER another city's temp!)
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

            let fresh = await WeatherService.fetchWeather(
                cityName: preset.name,
                latitude: preset.latitude,
                longitude: preset.longitude,
                fallback: store.weather
            )
            store.applyRefreshedRuntimeData(weather: fresh, weatherRequestedCity: preset.name)
            if store.weather.cityName == preset.name {
                statusText = fresh.hasValidReading
                    ? "已切换至 \(fresh.cityName) · \(fresh.temperature)°C (\(fresh.condition.labelCN))"
                    : "已切换至 \(fresh.cityName)（网络离线，暂无该地区实况）"
            }
            isFetchingWeather = false
        }
    }
}
