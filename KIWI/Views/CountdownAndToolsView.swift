import SwiftUI

// MARK: - VTimer Countdowns, Weather City Picker & Live Hardware Telemetry Inspector

struct CountdownAndToolsView: View {
    @EnvironmentObject private var store: KIWIStore
    @State private var newEventTitle: String = ""
    @State private var newEventDate: Date = Date().addingTimeInterval(86400 * 30)
    @State private var isRefreshingWeather: Bool = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text("组件数据工坊 · TOOLS")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)

                // 1. Live Hardware Telemetry Card
                KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                    SystemTelemetryContentView(telemetry: store.telemetry, theme: store.theme, size: .medium)
                }

                // 2. Weather City Selector
                KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("点阵天气城市设置", systemImage: "cloud.sun.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                            Spacer()
                            if isRefreshingWeather {
                                ProgressView().scaleEffect(0.8)
                            } else {
                                Text("\(store.weather.cityName) · \(store.weather.temperature)°C")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(store.theme.accent.primaryColor)
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(WeatherCityPreset.presets) { preset in
                                    let active = (store.weather.cityName == preset.name)
                                    Button {
                                        Task {
                                            isRefreshingWeather = true
                                            store.weather = await WeatherService.fetchWeather(
                                                cityName: preset.name,
                                                latitude: preset.latitude,
                                                longitude: preset.longitude,
                                                fallback: store.weather
                                            )
                                            store.saveAndReloadWidgets()
                                            isRefreshingWeather = false
                                        }
                                    } label: {
                                        Text(preset.name)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 7)
                                            .background(
                                                Capsule().fill(active ? store.theme.accent.primaryColor : Color.white.opacity(0.08))
                                            )
                                            .foregroundStyle(active ? .black : .white)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                // 3. VTimer Countdowns Manager
                KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("VTimer 倒计时事件管理", systemImage: "hourglass")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)

                        ForEach(store.countdowns) { item in
                            HStack {
                                Image(systemName: item.iconName)
                                    .foregroundStyle(Color(kiwiHex: item.accentHex))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.system(size: 13, weight: .bold))
                                    Text("剩余 \(item.daysRemaining()) 天 · 进度 \(Int((item.progressFraction() * 100).rounded()))%")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.6))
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
                            guard !newEventTitle.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                            let ev = CountdownEvent(
                                title: newEventTitle,
                                startDate: Date(),
                                targetDate: newEventDate,
                                iconName: "sparkles",
                                accentHex: "#A3E635"
                            )
                            store.countdowns.insert(ev, at: 0)
                            newEventTitle = ""
                            store.saveAndReloadWidgets()
                        } label: {
                            Text("添加至倒计时小组件")
                                .font(.system(size: 12.5, weight: .bold))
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
                            Spacer()
                            Button("读取系统日历") {
                                Task {
                                    store.calendarEvents = await CalendarService.fetchUpcomingSystemEvents(
                                        fallback: store.calendarEvents
                                    )
                                    store.saveAndReloadWidgets()
                                }
                            }
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(store.theme.accent.primaryColor)
                        }

                        ForEach(store.calendarEvents) { ev in
                            HStack {
                                Text(ev.timeText)
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(store.theme.accent.primaryColor)
                                    .frame(width: 52, alignment: .leading)
                                Text(ev.title)
                                    .font(.system(size: 12.5))
                                Spacer()
                            }
                        }
                    }
                }

                Spacer(minLength: 95)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }
}
