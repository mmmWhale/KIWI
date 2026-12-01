import SwiftUI

// MARK: - Widget Data Studio (Live Multi-City Weather Search + Countdowns + Calendar + Hardware Telemetry)

struct CountdownAndToolsView: View {
    @EnvironmentObject private var store: KIWIStore
    @State private var newEventTitle: String = ""
    @State private var newEventDate: Date = Date().addingTimeInterval(86400 * 30)

    // Weather City Search & Switching
    @State private var citySearchQuery: String = ""
    @State private var citySearchResults: [WeatherCityPreset] = []
    @State private var isSearchingCity: Bool = false
    @State private var isRefreshingWeather: Bool = false
    @State private var weatherStatusMessage: String = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text("组件信息配置")
                    .font(KIWIDesignTokens.pageTitleFont)
                    .foregroundStyle(.white)
                    .lineLimit(1)

                // 1. Live Hardware Telemetry Card
                KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                    SystemTelemetryContentView(telemetry: store.telemetry, theme: store.theme, size: .medium)
                        .frame(height: 82)
                }

                // 2. Weather City Selector + Arbitrary Region Search (Optimistic Instant Switch + Dual Weather Providers!)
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

                        // Custom Region Search Bar (Works for ANY city/district in China & Worldwide!)
                        HStack(spacing: 8) {
                            TextField("搜索任意城市/区县 (如: 南京 / 青岛 / 东京)", text: $citySearchQuery)
                                .font(.system(size: 12))
                                .padding(9)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))
                                .submitLabel(.search)
                                .onSubmit { performCitySearch() }

                            Button {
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

                // 3. Countdowns Manager
                KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("倒计时组件管理", systemImage: "hourglass")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        ForEach(store.countdowns) { item in
                            HStack {
                                Image(systemName: item.iconName)
                                    .foregroundStyle(Color(kiwiHex: item.accentHex))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.system(size: 13, weight: .bold))
                                        .lineLimit(1)
                                    Text("剩余 \(item.daysRemaining()) 天 · 进度 \(Int((item.progressFraction() * 100).rounded()))%")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.6))
                                        .lineLimit(1)
                                }
                                Spacer()
                                if store.countdowns.count > 1 {
                                    Button(role: .destructive) {
                                        store.countdowns.removeAll { $0.id == item.id }
                                        store.saveAndReloadWidgets()
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 13))
                                            .foregroundStyle(.red.opacity(0.8))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }

                        Divider().overlay(Color.white.opacity(0.12))

                        TextField("新增倒计时标题 (例如: 考研 / 发薪日 / 旅行)", text: $newEventTitle)
                            .font(.system(size: 12.5))
                            .padding(9)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))

                        DatePicker("目标日期", selection: $newEventDate, displayedComponents: [.date, .hourAndMinute])
                            .font(.system(size: 12.5))

                        Button {
                            let clean = newEventTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            let ev = CountdownEvent(
                                title: clean,
                                startDate: Date(),
                                targetDate: newEventDate,
                                iconName: "sparkles",
                                accentHex: "#5CE1F5"
                            )
                            store.countdowns.insert(ev, at: 0)
                            newEventTitle = ""
                            store.saveAndReloadWidgets()
                        } label: {
                            Text("添加至倒计时小组件")
                                .font(.system(size: 12.5, weight: .bold))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(RoundedRectangle(cornerRadius: 12).fill(store.theme.accent.primaryColor))
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // 4. Calendar Events Sync
                KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("日历日程同步", systemImage: "calendar")
                                .font(.system(size: 14, weight: .bold))
                                .lineLimit(1)
                            Spacer()
                            Button("读取系统日历") {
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

                        if store.calendarEvents.isEmpty {
                            Text("点击右上角授权读取系统日历，或使用点阵月历进度视图。")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.white.opacity(0.5))
                        } else {
                            ForEach(store.calendarEvents) { ev in
                                HStack {
                                    Text(ev.timeText)
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundStyle(store.theme.accent.primaryColor)
                                        .lineLimit(1)
                                        .frame(width: 54, alignment: .leading)
                                    Text(ev.title)
                                        .font(.system(size: 12.5))
                                        .lineLimit(1)
                                    Spacer()
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
        }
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
}
