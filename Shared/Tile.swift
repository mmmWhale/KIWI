import SwiftUI
import WidgetKit

struct ModuleTile: View {
    let module: Module
    let board: Board
    let date: Date
    var wide = false
    var large = false
    var inWidget = false
    var plainInk = false
    @Environment(\.widgetRenderingMode) private var rendering
    private var systemTint: Bool { inWidget && rendering != .fullColor }
    private var accent: Color { systemTint ? .primary : (module == .countdown ? Color(rgb: 0xFFD3A1) : module.accent) }
    private var ink: Color { systemTint ? .primary : (module.hasDarkMatrixSurface ? .white : .studioInk) }

    var body: some View {
        VStack(alignment: .leading, spacing: large ? 12 : 6) {
            HStack(spacing: 6) {
                if module == .clock { Spacer(minLength: 0) }
                else { Image(systemName: module.symbol).widgetAccentable().foregroundStyle(accent) }
                Text(module.title).fontWeight(.semibold)
                if module == .clock { Text("24H").font(.system(size: 10, weight: .semibold, design: .monospaced)).opacity(0.8) }
                Spacer(minLength: 0)
            }
            .font(.system(size: 13, weight: .medium))
            Spacer(minLength: 0)
            switch module {
            case .clock: clock
            case .countdown: countdown
            case .calendar: calendar
            case .quota: quota
            case .system: system
            case .weather: weather
            case .folder: folder
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(ink)
        .environment(\.colorScheme, systemTint ? (plainInk ? .light : .dark) : (module.hasDarkMatrixSurface ? .dark : .light))
        .padding(inWidget ? (wide ? 16 : 12) : (wide ? 21 : 14))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var clock: some View {
        VStack(spacing: large ? 16 : 8) {
            if inWidget {
                DotNumber(Text(.currentDate, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute().locale(Locale(identifier: "en_GB"))),
                          size: large ? 112 : (wide ? 86 : 53), glow: !systemTint)
            } else {
                DotNumber(text: Dates.format(date, "HH:mm"), size: large ? 112 : (wide ? 86 : 53), glow: true)
                    .accessibilityLabel(Dates.format(date, "H点mm分"))
            }
            Text(Dates.format(date, "M月d日  EEEE"))
                .font(.system(size: wide ? 13 : 11, weight: .medium))
                .opacity(0.76)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var countdown: some View {
        let timer = board.prefs.countdown
        let remaining = timer.remaining(at: date)
        let running = timer.end != nil && remaining > 0
        let ring = board.prefs.meter == .ring
        HStack(spacing: 8) {
            if ring && wide {
                timerGauge(timer, running: running, ring: true).frame(width: large ? 88 : 64, height: large ? 88 : 64)
            }
            VStack(alignment: .leading, spacing: 6) {
                if ring && !wide {
                    HStack {
                        timerGauge(timer, running: running, ring: true).frame(width: 32, height: 32)
                        Text(timer.title).font(.caption2).lineLimit(1)
                    }
                } else { Text(timer.title).font(.caption).lineLimit(1) }
                if inWidget && running, let end = timer.end {
                    DotNumber(Text(timerInterval: end.addingTimeInterval(-timer.duration)...end, pauseTime: end, countsDown: true),
                              size: wide ? 51 : 38, glow: !systemTint)
                        .multilineTextAlignment(.leading)
                } else { DotNumber(text: Dates.duration(remaining), size: wide ? 52 : 37, glow: !systemTint) }
                if !ring { timerGauge(timer, running: running, ring: false) }
                Text(running ? "计时中" : remaining == 0 ? "已结束" : remaining < timer.duration ? "已暂停" : "待开始")
                    .font(.caption2)
            }
        }
    }
    @ViewBuilder private func timerGauge(_ timer: Countdown, running: Bool, ring: Bool) -> some View {
        if inWidget && running, let end = timer.end {
            let interval = end.addingTimeInterval(-timer.duration)...end
            if ring {
                ProgressView(timerInterval: interval, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .progressViewStyle(.circular).tint(accent)
            } else {
                ProgressView(timerInterval: interval, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .progressViewStyle(.linear).tint(accent)
            }
        } else { GaugeFace(value: timer.fraction(at: date), meter: ring ? .ring : .bar, color: accent) }
    }

    private var calendar: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(Dates.format(date, "yyyy 年 M 月")).font(.system(size: large ? 24 : 13, weight: .bold, design: .rounded))
            MonthGrid(month: date, today: date, accent: accent, compact: !large, outlineSelection: systemTint)
        }
    }

    @ViewBuilder private var quota: some View {
        if let row = board.selectedQuota {
            HStack(spacing: 6) {
                if board.prefs.meter == .ring, let percent = row.usedPercent {
                    GaugeFace(value: percent / 100, meter: .ring, color: accent).frame(width: wide ? 52 : 30)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.platform).font(.caption.bold()).lineLimit(1)
                    DotNumber(text: row.valueText, size: wide ? 46 : 30).accessibilityLabel("\(row.label) \(row.valueText)")
                }
            }
            if board.prefs.meter == .bar, let percent = row.usedPercent {
                GaugeFace(value: percent / 100, meter: .bar, color: accent)
            }
            Text("\(row.window) · \(row.label)").font(.caption2).lineLimit(1)
            if let t = row.measuredAt ?? board.feed?.updatedAt {
                let state = board.prefs.usesPairedQuota ? row.sampleStatus(at: date, fallback: t) : "离线快照"
                Text("\(state) · \(Dates.format(t, "M/d HH:mm"))").font(.system(size: 9))
            }
        } else {
            Image(systemName: "circle.dashed").font(.system(size: 30)).foregroundStyle(accent)
            Text(board.widgetQuotaID == nil ? "连接额度数据" : "额度窗口暂无数据").font(.subheadline.bold())
            Text(board.widgetQuotaID == nil ? "配对电脑查看用量" : "长按组件可重新选择").font(.caption2)
        }
    }
    private var system: some View {
        VStack(alignment: .leading, spacing: 6) {
            systemMetric("CPU", board.system?.cpu)
            systemMetric("内存", board.system?.memory)
            Text(board.system.map { "采样 \(Dates.format($0.time, "M/d HH:mm"))" } ?? "等待读数")
                .font(.system(size: 9))
        }
    }
    private func systemMetric(_ name: String, _ value: Double?) -> some View {
        HStack {
            if board.prefs.meter == .ring {
                GaugeFace(value: value, meter: .ring, color: accent).frame(width: 24, height: 24)
            }
            Text(name).font(.caption.bold())
            if board.prefs.meter == .bar { GaugeFace(value: value, meter: .bar, color: accent) }
            Spacer(minLength: 0)
            Text(value.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                .font(.system(size: 15, weight: .bold, design: .monospaced))
        }
    }
    private var weather: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: board.weather?.symbol ?? "cloud")
                    .font(.system(size: wide ? 35 : 22)).foregroundStyle(accent).widgetAccentable()
                DotNumber(text: board.weather.map { "\(Int($0.temperature.rounded()))°" } ?? "—", size: wide ? 52 : 40)
            }
            Text("\(board.prefs.city.name.components(separatedBy: " · ").first ?? board.prefs.city.name) · \(board.weather?.description ?? "等待更新")")
                .font(.caption.bold()).lineLimit(1)
            if let t = board.weather?.time { Text("Open-Meteo · \(Dates.format(t, "M/d HH:mm"))").font(.system(size: 9)) }
        }
    }
    private var folder: some View {
        let items = Array(board.prefs.apps.prefix(large ? 12 : wide ? 4 : 3))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: wide ? 4 : 3)
        return VStack(alignment: .leading, spacing: 6) {
            if items.isEmpty { Text("添加应用").font(.headline) }
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(items) { item in
                    if inWidget && wide { Link(destination: item.link) { folderItem(item) } }
                    else { folderItem(item) }
                }
            }
            Text("\(board.prefs.folderName) · \(board.prefs.apps.count) 个应用")
                .font(.caption2).lineLimit(1)
        }
    }
    private func folderItem(_ item: LaunchItem) -> some View {
        VStack(spacing: 2) {
            if systemTint {
                Image(systemName: item.symbol).frame(width: 33, height: 33)
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder() }
            } else { AppBadge(item: item).widgetAccentable() }
            if wide { Text(item.name).font(.caption2).lineLimit(1) }
        }
    }
}

struct TilePreview: View {
    let module: Module
    let board: Board
    let date: Date
    var wide = false
    var large = false
    var body: some View {
        ModuleTile(module: module, board: board, date: date, wide: wide, large: large)
            .background { GeometryReader { geo in
                TileSurface(module: module, look: board.prefs.look)
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
            } }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(board.prefs.look == .material ? .clear : .white.opacity(0.46), lineWidth: 1)
            }
    }
}
