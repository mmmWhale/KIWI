import SwiftUI

struct DuoMark: View {
    var body: some View {
        HStack(spacing: 3) {
            Capsule().frame(width: 9, height: 24)
            Capsule().frame(width: 9, height: 17)
        }.rotationEffect(.degrees(28)).foregroundStyle(Color.studioBlue)
            .accessibilityHidden(true)
    }
}
struct StudioView: View {
    @EnvironmentObject private var studio: StudioModel
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    DuoMark()
                    Text("duo").font(.system(size: 28, weight: .heavy, design: .rounded)).tracking(-1.5)
                    Spacer()
                    Button { studio.guide = true } label: {
                        Label("添加到桌面", systemImage: "plus").font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).frame(minHeight: 40)
                            .foregroundStyle(.white).background(Color.studioInk, in: Capsule())
                    }
                }
                DeviceStudio()
            }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 28)
        }
        .background {
            ZStack {
                Color.studioPaper
                if studio.board.prefs.look != .material {
                    Image("Tide").resizable().scaledToFill()
                        .blur(radius: 24).opacity(0.12).accessibilityHidden(true)
                    LinearGradient(colors: [.studioPaper, .studioPaper.opacity(0.8), .clear],
                                   startPoint: .top, endPoint: .bottom)
                }
            }.ignoresSafeArea()
        }
        .foregroundStyle(Color.studioInk).preferredColorScheme(.light).buttonStyle(.plain)
        .tint(.studioBlue)
        .sheet(item: $studio.route) { module in
            NavigationStack { ModuleDetail(module: module) }.presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $studio.guide) { NavigationStack { AddGuide() }.presentationDragIndicator(.visible) }
        .alert("启动应用", isPresented: Binding(get: { studio.route == nil && studio.launchError != nil }, set: { if !$0 { studio.launchError = nil } })) {
            Button("好") { studio.launchError = nil }
        } message: { Text(studio.launchError ?? "") }
        .onOpenURL { studio.handle($0, open: openURL) }
        .task(id: phase) {
            guard phase == .active else { return }
            async let sampling: Void = studio.monitor()
            async let weather: Void = studio.refreshWeather()
            _ = await (sampling, weather)
        }
        .task(id: phase == .active ? studio.board.prefs.feedURL : nil) {
            guard phase == .active else { return }
            await studio.watchQuota()
        }
        .onChange(of: phase) { _, new in if new == .background { studio.onBackground() } }
    }
}

struct AddGuide: View {
    @Environment(\.dismiss) private var dismiss
    private let steps = [
        ("hand.tap", "编辑主屏幕", "长按 iPhone 主屏幕空白处，点「编辑」并选择「添加小组件」。"),
        ("plus.square.dashed", "选择 Duo 小组件", "搜索 Duo，选中功能与尺寸，点「添加小组件」。"),
        ("slider.horizontal.3", "调整外观", "长按已添加的小组件，点「编辑小组件」。可以单独设置风格，或跟随应用。")
    ]
    var body: some View {
        List {
            ForEach(steps.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: steps[i].0).foregroundStyle(Color.studioBlue).frame(width: 24)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(steps[i].1).font(.headline)
                        Text(steps[i].2).font(.subheadline).foregroundStyle(.secondary)
                    }
                }.padding(.vertical, 7)
            }
            Section("透明外观") {
                Text("在 iOS 26 的主屏幕自定义面板选择「透明」外观，系统会为桌面组件应用 Liquid Glass。应用内可独立切换三种风格。")
            }
        }.navigationTitle("添加到桌面").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
    }
}

struct ModuleDetail: View {
    let module: Module
    @EnvironmentObject private var studio: StudioModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Form {
            Section {
                TimelineView(.periodic(from: .now, by: module == .countdown || module == .clock ? 1 : 60)) { ctx in
                    TilePreview(module: module, board: studio.board, date: ctx.date, wide: true)
                        .frame(height: 168)
                }
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            switch module {
            case .clock:
                Section("时钟") { LabeledContent("时区", value: TimeZone.autoupdatingCurrent.identifier); LabeledContent("时间格式", value: "24 小时") }
            case .countdown: CountdownEditor()
            case .calendar: CalendarEditor()
            case .quota: QuotaEditor()
            case .system: SystemDetail()
            case .weather: WeatherEditor()
            case .folder: FolderEditor()
            }
            Section("外观") {
                Picker("默认风格", selection: Binding(get: { studio.board.prefs.look }, set: { v in studio.change { $0.look = v } })) {
                    ForEach(Look.allCases) { look in Text(look.title).tag(look) }
                }
                if [.countdown, .quota, .system].contains(module) {
                    Picker("默认进度样式", selection: Binding(get: { studio.board.prefs.meter }, set: { v in studio.change { $0.meter = v } })) {
                        Text("圆环").tag(Meter.ring); Text("进度条").tag(Meter.bar)
                    }
                }
            }
            NavigationLink { AddGuide() } label: { Label("添加到桌面", systemImage: "plus.square.dashed") }
        }.navigationTitle(module.title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .alert("启动应用", isPresented: Binding(get: { studio.launchError != nil }, set: { if !$0 { studio.launchError = nil } })) {
                Button("好") { studio.launchError = nil }
            } message: { Text(studio.launchError ?? "") }
    }
}

struct CountdownEditor: View {
    @EnvironmentObject private var studio: StudioModel
    @State private var title = ""
    @State private var minutes = 25
    @State private var target = Date().addingTimeInterval(3600)
    @State private var byDate = false
    var body: some View {
        let timer = studio.board.prefs.countdown
        Section("计时控制") {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let remaining = timer.remaining(at: ctx.date)
                let running = timer.end != nil && remaining > 0
                HStack {
                    Button(running ? "暂停" : remaining == 0 ? "重新开始" : remaining < timer.duration ? "继续" : "开始") {
                        studio.change { $0.countdown.toggle(at: Date()) }
                    }.buttonStyle(.borderedProminent)
                    Spacer()
                    Button("复位") { studio.change { $0.countdown.reset() } }.buttonStyle(.bordered)
                }
            }
        }
        Section("设置新倒计时") {
            TextField("名称", text: $title)
            Picker("计时方式", selection: $byDate) {
                Text("指定时长").tag(false); Text("目标时间").tag(true)
            }.pickerStyle(.segmented)
            if byDate {
                DatePicker("结束时间", selection: $target, in: Date()..., displayedComponents: [.date, .hourAndMinute])
            } else {
                Stepper("\(minutes) 分钟", value: $minutes, in: 1...1440)
                HStack {
                    ForEach([5, 15, 25, 50], id: \.self) { preset in
                        Button("\(preset) 分") { minutes = preset }.buttonStyle(.bordered)
                    }
                }
            }
            Button("应用并开始") {
                let now = Date()
                let duration = byDate ? target.timeIntervalSince(now) : Double(minutes * 60)
                guard duration > 0 else { return }
                studio.change { prefs in
                    prefs.countdown = Countdown(title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "倒计时" : title,
                                                duration: duration, held: duration, end: now.addingTimeInterval(duration))
                }
            }.disabled(byDate && target <= Date())
        }
        .onAppear { title = timer.title; minutes = max(1, min(1440, Int(timer.duration / 60))) }
    }
}

struct CalendarEditor: View {
    @State private var month = Date()
    var body: some View {
        Section {
            HStack {
                Button { move(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("上个月")
                Spacer()
                Text(Dates.format(month, "yyyy 年 M 月")).font(.headline)
                Spacer()
                Button { move(1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("下个月")
            }.buttonStyle(.borderless)
            MonthGrid(month: month, today: .now, accent: Module.calendar.accent).padding(.vertical, 6)
            Button("回到本月") { month = Date() }
        }
    }
    private func move(_ delta: Int) {
        let start = Dates.calendar.date(from: Dates.calendar.dateComponents([.year, .month], from: month)) ?? month
        month = Dates.calendar.date(byAdding: .month, value: delta, to: start) ?? month
    }
}

struct SystemDetail: View {
    @EnvironmentObject private var studio: StudioModel
    var body: some View {
        Section {
            LabeledContent("CPU 忙碌比例", value: percent(studio.board.system?.cpu))
            LabeledContent("内存占用估算", value: percent(studio.board.system?.memory))
            if let s = studio.board.system {
                LabeledContent("物理内存", value: ByteCountFormatter.string(fromByteCount: Int64(s.totalBytes), countStyle: .binary))
                LabeledContent("上次采样", value: Dates.format(s.time, "HH:mm:ss"))
            }
        } header: { Text("设备读数") } footer: {
            Text("应用在前台每 2 秒采样。CPU 按两次系统计数之差计算，内存按活跃、有线与压缩页估算。桌面显示 WidgetKit 最近一次采样，系统决定刷新时机。")
        }
    }
    private func percent(_ value: Double?) -> String { value.map { "\(Int(($0 * 100).rounded()))%" } ?? "暂无读数" }
}
