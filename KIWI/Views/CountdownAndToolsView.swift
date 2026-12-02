import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Widget Data Studio (Clock Seconds + Dot-Matrix Text + Minimal Battery + 9H Work Timer + Countdowns + Weather + Calendar)

struct CountdownAndToolsView: View {
    @EnvironmentObject private var store: KIWIStore
    @State private var newEventTitle: String = ""
    @State private var newEventDate: Date = Date().addingTimeInterval(86400 * 30)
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
                Text("组件信息配置")
                    .font(KIWIDesignTokens.pageTitleFont)
                    .foregroundStyle(.white)
                    .lineLimit(1)

                // 0. Live Pure Time & Clock Cards + Seconds Toggle
                clockAndSecondsSection

                // 1. 9-Hour Work Countdown Studio Card (Item 11)
                workTimerStudioCard

                // 2. Custom Dot-Matrix Text Banner Studio Card (Item 4)
                dotTextStudioCard

                // 3. Minimal Battery & Hardware Telemetry Pair (Item 5 & 8)
                batteryAndTelemetrySection

                // 4. Weather City Selector + Arbitrary Region Search
                weatherStudioCard

                // 5. Countdowns Manager (Full Delete Support Even for Last Item! — Item 11)
                countdownManagerCard

                // 6. Calendar & System Reminders / Manual To-Do Sync
                calendarTodoCard

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { KIWIKeyboard.dismiss() }
            )
        }
        .kiwiDismissKeyboardOnTap()
        .toolbar {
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

    // MARK: - 0. Clock & Optional Seconds Display

    private var clockAndSecondsSection: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                Toggle(isOn: Binding(
                    get: { store.theme.showClockSeconds },
                    set: { newVal in
                        store.theme.showClockSeconds = newVal
                        store.saveAndReloadWidgets()
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("时间组件显示秒数 (HH:mm:ss)")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(.white)
                        Text("支持极简纯时间与点阵时钟组件，也可长按桌面单个时钟组件独立开关")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.52))
                    }
                }
                .tint(store.theme.accent.primaryColor)

                TimelineView(.periodic(from: .now, by: store.theme.showClockSeconds ? 1.0 : 15.0)) { context in
                    VStack(spacing: 12) {
                        PureTimeMatrixContentView(theme: store.theme, size: .medium, now: context.date)
                            .frame(height: 84)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))

                        ClockMatrixContentView(theme: store.theme, size: .medium, now: context.date)
                            .frame(height: 82)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))
                    }
                }
            }
        }
    }

    // MARK: - 1. 9-Hour Work Countdown Card (Supports Desktop Widget + Lock Screen Widget + Control Center Toggle)

    private var workTimerStudioCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("工作倒计时组件 · 9 小时", systemImage: "briefcase.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer()
                    if store.workTimer.isActivelyCounting() {
                        Button {
                            resetWorkTimerInApp()
                        } label: {
                            Text("重置")
                                .font(.system(size: 11.5, weight: .semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(Color.white.opacity(0.12)))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            startNineHourWorkTimerInApp()
                        } label: {
                            Label("开始 9H", systemImage: "play.fill")
                                .font(.system(size: 11.5, weight: .bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5.5)
                                .background(Capsule().fill(store.theme.accent.primaryColor))
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.plain)
                    }
                }

                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    WorkTimerContentView(
                        workTimer: store.workTimer,
                        theme: store.theme,
                        size: .medium,
                        now: context.date
                    )
                    .frame(height: 84)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))
                }

                Text("支持桌面交互小组件、锁屏小组件及 iOS 锁屏底部/控制中心快捷控件（添加「工作倒计时 9H」控件后点击即开始倒数 9 小时）。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.52))
            }
        }
    }

    private func startNineHourWorkTimerInApp() {
        let now = Date()
        store.workTimer = WorkTimerState(
            isRunning: true,
            startDate: now,
            targetEndDate: now.addingTimeInterval(WorkTimerState.defaultNineHours),
            durationSeconds: WorkTimerState.defaultNineHours
        )
        store.saveAndReloadWidgets()
        #if canImport(WidgetKit)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
    }

    private func resetWorkTimerInApp() {
        store.workTimer = WorkTimerState(
            isRunning: false,
            startDate: nil,
            targetEndDate: nil,
            durationSeconds: WorkTimerState.defaultNineHours
        )
        store.saveAndReloadWidgets()
        #if canImport(WidgetKit)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
    }

    // MARK: - 2. Custom Dot-Matrix Text Banner Studio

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

    // MARK: - 3. Minimal Battery & Hardware Telemetry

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

    // MARK: - 4. Weather Studio Card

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

    // MARK: - 5. Countdowns Manager (Supports Deleting Any Item Including the Last One!)

    private var countdownManagerCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("倒计时组件管理", systemImage: "hourglass")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer()
                    Text("\(store.countdowns.count) 项")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                }

                if store.countdowns.isEmpty {
                    Text("当前暂无倒计时事项，可在下方输入标题新增。")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.52))
                        .padding(.vertical, 4)
                } else {
                    ForEach(store.countdowns) { item in
                        HStack(spacing: 10) {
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
                            Spacer(minLength: 6)
                            Button(role: .destructive) {
                                KIWIKeyboard.dismiss()
                                withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
                                    store.countdowns.removeAll { $0.id == item.id }
                                }
                                store.saveAndReloadWidgets()
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11.5, weight: .semibold))
                                    Text("删除")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                .foregroundStyle(Color(red: 1.0, green: 0.42, blue: 0.42))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(Color.red.opacity(0.16)))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Divider().overlay(Color.white.opacity(0.12))

                TextField("新增倒计时标题 (例如: 考研 / 发薪日 / 旅行)", text: $newEventTitle)
                    .font(.system(size: 12.5))
                    .submitLabel(.done)
                    .onSubmit { KIWIKeyboard.dismiss() }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))

                DatePicker("目标日期", selection: $newEventDate, displayedComponents: [.date, .hourAndMinute])
                    .font(.system(size: 12.5))

                Button {
                    KIWIKeyboard.dismiss()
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
    }

    // MARK: - 6. Calendar & Reminders / Manual To-Do Card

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
