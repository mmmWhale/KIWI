import SwiftUI
#if canImport(AVFoundation)
import AVFoundation
#endif
#if canImport(MediaPlayer)
import MediaPlayer
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Dedicated Apple Clock-Inspired Countdown Card Manager (Adaptive Multi-Column on Unfolded iPhone Duo)

struct CountdownAndToolsView: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.kiwiIsWideCanvas) private var isWideCanvas
    @Environment(\.kiwiContentWidth) private var contentWidth

    private enum ToolsModeTab: String, CaseIterable, Identifiable {
        case workTimer = "工作计时器"
        case countdowns = "日程倒计时"

        var id: String { rawValue }
    }

    @State private var activeModeTab: ToolsModeTab = .workTimer
    @State private var showCreateSheet: Bool = false
    @State private var editingEvent: CountdownEvent? = nil
    @State private var showWorkDurationSheet: Bool = false
    @State private var showWorkWidgetPreview: Bool = false

    private static let targetDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy.MM.dd HH:mm"
        return df
    }()

    private static let startTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "HH:mm"
        return df
    }()

    private static let quickWorkDurations: [(label: String, seconds: TimeInterval)] = [
        ("25m", 1500),
        ("1H", 3600),
        ("4H", 14400),
        ("8H", 28800),
        ("8.5H", 30600),
        ("9H", 32400)
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                modeSwitcherBar

                if isWideCanvas {
                    if activeModeTab == .workTimer {
                        let colWidth = max(240, floor((contentWidth - 32 - 14) * 0.5))
                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 14) {
                                workTimerClockHeroCard(showInlinePreviewToggle: false)
                                workTimerSidePreviewCard
                            }
                            .frame(width: colWidth, alignment: .top)

                            focusSoundscapeTapeDeckCard
                                .frame(width: colWidth, alignment: .top)
                        }
                    } else {
                        countdownCardsSection
                    }
                } else {
                    if activeModeTab == .workTimer {
                        workTimerClockHeroCard(showInlinePreviewToggle: true)
                        focusSoundscapeTapeDeckCard
                    } else {
                        countdownCardsSection
                    }
                }

                Spacer(minLength: 28)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                KIWIDotMatrixTitle("倒计时", theme: store.theme)
            }
            .kiwiNoGlassPill()

            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    store.isPresentingDeskHUD = true
                } label: {
                    Image(systemName: "laptopcomputer")
                }
                .accessibilityLabel("进入 Duo 全屏副屏舱")

                Button {
                    showCreateSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新建倒计时")
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            CountdownEditorSheet(existing: nil) { created in
                withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                    store.countdowns.insert(created, at: 0)
                }
                store.saveAndReloadWidgets()
            }
            .environmentObject(store)
        }
        .sheet(item: $editingEvent) { target in
            CountdownEditorSheet(existing: target) { updated in
                if let idx = store.countdowns.firstIndex(where: { $0.id == updated.id }) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        store.countdowns[idx] = updated
                    }
                    store.saveAndReloadWidgets()
                }
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showWorkDurationSheet) {
            WorkTimerDurationSheet(currentDuration: store.workTimer.durationSeconds) { newDuration in
                applyCustomWorkDuration(newDuration)
            }
        }
    }

    // MARK: - Top Segmented Mode Bar

    private var modeSwitcherBar: some View {
        HStack(spacing: 8) {
            ForEach(ToolsModeTab.allCases) { tab in
                let active = (activeModeTab == tab)
                let badge: String = tab == .workTimer
                    ? store.workTimer.durationLabelShort
                    : "\(store.countdowns.count)"
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                        activeModeTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab == .workTimer ? "briefcase.fill" : "calendar.badge.clock")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(tab.rawValue)
                            .font(.system(size: 12.5, weight: active ? .bold : .medium, design: .rounded))
                        Text(badge)
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(active ? Color.black.opacity(0.14) : Color.white.opacity(0.10)))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8.5)
                    .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.08)))
                    .foregroundStyle(active ? Color.black : Color.white.opacity(0.84))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 1. Apple Clock-Style Custom-Duration Work Timer Hero Card

    private func workTimerClockHeroCard(showInlinePreviewToggle: Bool) -> some View {
        let accent = store.theme.resolvedAccentColor
        let tickInterval: TimeInterval = store.workTimer.isActivelyCounting() ? 1.0 : 30.0

        return TimelineView(.periodic(from: .now, by: tickInterval)) { context in
            let now = context.date
            let isCounting = store.workTimer.isActivelyCounting(at: now)
            let isDone = store.workTimer.isFinished(at: now)
            let progFraction = store.workTimer.progressFraction(at: now)
            let elapsedPct = store.workTimer.completionPercentInt(at: now)
            let durationShort = store.workTimer.durationLabelShort
            let durationCN = store.workTimer.durationLabelCN
            let readout = isCounting
                ? store.workTimer.formattedHMS(at: now)
                : (isDone ? "00:00:00" : store.workTimer.initialFormattedHMS)

            KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 18) {
                VStack(alignment: .leading, spacing: 15) {
                    // Card Header + Editable Duration Button
                    HStack(alignment: .center, spacing: 8) {
                        Circle()
                            .fill(isCounting ? accent : (isDone ? Color.green : Color.white.opacity(0.32)))
                            .frame(width: 7, height: 7)
                            .shadow(color: isCounting ? accent.opacity(0.75) : .clear, radius: 4)

                        Text("工作计时器 · \(durationCN)")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Spacer(minLength: 4)

                        Button {
                            showWorkDurationSheet = true
                        } label: {
                            HStack(spacing: 3.5) {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("改时长")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(.white.opacity(0.86))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(Color.white.opacity(0.11)))
                        }
                        .buttonStyle(.plain)

                        if isCounting, let endClock = store.workTimer.endClockText {
                            HStack(spacing: 3.5) {
                                Image(systemName: "bell.fill")
                                    .font(.system(size: 9, weight: .semibold))
                                Text("下班 \(endClock)")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            }
                            .foregroundStyle(accent)
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(accent.opacity(0.14)))
                        }
                    }

                    // Main Apple Clock-Style Timer Readout + Circular Dial
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(readout)
                                .font(.system(size: 38, weight: .light, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(isCounting ? .white : .white.opacity(0.84))
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    showWorkDurationSheet = true
                                }

                            if isCounting, let started = store.workTimer.startDate {
                                Text("始于 \(Self.startTimeFormatter.string(from: started)) · 已过 \(elapsedPct)%")
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.56))
                            } else if isDone {
                                Text("本次 \(durationCN) 工作计时已完成")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Color(red: 0.28, green: 0.90, blue: 0.62))
                            } else {
                                Text("点击时间或右上角可自定义时长 · 同步桌面与锁屏")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.50))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }

                        Spacer(minLength: 6)

                        // Circular Completion Progress Dial (0% -> 100%, consistent with Home & Lock Screen!)
                        ZStack {
                            Circle()
                                .stroke(Color.white.opacity(0.11), lineWidth: 5.5)
                            Circle()
                                .trim(from: 0, to: CGFloat(progFraction))
                                .stroke(
                                    isCounting ? accent : (isDone ? Color.green : Color.white.opacity(0.28)),
                                    style: StrokeStyle(lineWidth: 5.5, lineCap: .round)
                                )
                                .rotationEffect(.degrees(-90))

                            VStack(spacing: 1) {
                                Image(systemName: isDone ? "checkmark" : "briefcase.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(isCounting ? accent : .white.opacity(0.76))
                                Text("\(elapsedPct)%")
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.90))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                        }
                        .frame(width: 68, height: 68)
                    }

                    // Inline Quick Duration Presets (Effortless 1-Tap Duration Switch on Outer & Inner Screens!)
                    if !isWideCanvas {
                        quickDurationPresetsStrip(accent: accent)
                    }

                    // Apple Clock-Style Twin Action Pills
                    HStack(spacing: 10) {
                        Button {
                            resetWorkTimerInApp()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("重置")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10.5)
                            .background(Capsule().fill(Color.white.opacity(isCounting || isDone ? 0.13 : 0.06)))
                            .foregroundStyle(.white.opacity(isCounting || isDone ? 0.90 : 0.35))
                        }
                        .buttonStyle(.plain)
                        .disabled(!isCounting && !isDone)

                        Button {
                            startWorkTimerInApp()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: isCounting ? "arrow.clockwise" : "play.fill")
                                    .font(.system(size: 11.5, weight: .bold))
                                Text(isCounting ? "重新开始 \(durationShort)" : (isDone ? "再来 \(durationCN)" : "开始 \(durationCN)"))
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10.5)
                            .background(
                                Capsule().fill(isCounting ? accent.opacity(0.24) : accent)
                            )
                            .overlay(
                                Capsule().strokeBorder(isCounting ? accent.opacity(0.75) : Color.clear, lineWidth: 1.0)
                            )
                            .foregroundStyle(isCounting ? accent : .black.opacity(0.92))
                        }
                        .buttonStyle(.plain)
                    }

                    if showInlinePreviewToggle {
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                showWorkWidgetPreview.toggle()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(showWorkWidgetPreview ? "收起桌面小组件样式预览" : "展开桌面小组件样式预览")
                                    .font(.system(size: 11, weight: .medium))
                                Image(systemName: showWorkWidgetPreview ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 9.5, weight: .bold))
                            }
                            .foregroundStyle(.white.opacity(0.46))
                            .frame(maxWidth: .infinity, alignment: .center)
                        }
                        .buttonStyle(.plain)

                        if showWorkWidgetPreview {
                            WorkTimerContentView(
                                workTimer: store.workTimer,
                                theme: store.theme,
                                size: .medium,
                                now: now
                            )
                            .frame(height: 82)
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.05)))
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                }
            }
        }
    }

    /// Companion card shown beside the Work Timer Hero Card when unfolded on iPhone Duo (prevents single-card stretching!)
    private func quickDurationPresetsStrip(accent: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Self.quickWorkDurations, id: \.label) { item in
                    let active = abs(store.workTimer.durationSeconds - item.seconds) < 30
                    Button {
                        applyCustomWorkDuration(item.seconds)
                    } label: {
                        Text(item.label)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(active ? accent : Color.white.opacity(0.08)))
                            .foregroundStyle(active ? Color.black : Color.white.opacity(0.86))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var workTimerSidePreviewCard: some View {
        let tickInterval: TimeInterval = store.workTimer.isActivelyCounting() ? 1.0 : 30.0
        let quickPresets: [(String, TimeInterval)] = [
            ("25m", 25 * 60),
            ("1H", 3600),
            ("4H", 4 * 3600),
            ("8H", 8 * 3600),
            ("8.5H", 8.5 * 3600),
            ("9H", 9 * 3600),
            ("10H", 10 * 3600)
        ]

        return TimelineView(.periodic(from: .now, by: tickInterval)) { context in
            let now = context.date
            KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 18) {
                VStack(alignment: .leading, spacing: 13) {
                    HStack {
                        Label("桌面小组件预览 & 快捷时长", systemImage: "rectangle.grid.2x2")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.92))
                        Spacer()
                        Button("自定义") {
                            showWorkDurationSheet = true
                        }
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(store.theme.resolvedAccentColor)
                    }

                    WorkTimerContentView(
                        workTimer: store.workTimer,
                        theme: store.theme,
                        size: .medium,
                        now: now
                    )
                    .frame(height: 82)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.05)))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(quickPresets, id: \.0) { label, secs in
                                let active = abs(store.workTimer.durationSeconds - secs) < 30
                                Button {
                                    applyCustomWorkDuration(secs)
                                } label: {
                                    Text(label)
                                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6.5)
                                        .background(Capsule().fill(active ? store.theme.resolvedAccentColor : Color.white.opacity(0.09)))
                                        .foregroundStyle(active ? .black : .white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Text("锁屏添加「工作倒计时」小组件后仅展示下班时间，不占空间。")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.48))
                }
            }
        }
    }

    // MARK: - 2. Apple Clock-Style Stacked / Multi-Column Countdown Event Cards

    private var countdownCardsSection: some View {
        let gridColumns: [GridItem] = isWideCanvas
            ? [GridItem(.adaptive(minimum: 295, maximum: 480), spacing: 14, alignment: .top)]
            : [GridItem(.flexible(), spacing: 12)]

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("日程倒计时卡片")
                    .font(KIWIDesignTokens.sectionTitleFont)
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Text("槽位 #1–#6 对应桌面小组件序号")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.46))
            }
            .padding(.horizontal, 2)

            if store.countdowns.isEmpty {
                emptyCountdownStateCard
            } else {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    LazyVGrid(columns: gridColumns, spacing: isWideCanvas ? 14 : 12) {
                        ForEach(Array(store.countdowns.enumerated()), id: \.element.id) { index, item in
                            clockStyleCountdownCard(item: item, slotIndex: index + 1, now: context.date)
                        }
                    }
                }
            }
        }
    }

    private var emptyCountdownStateCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 24) {
            VStack(spacing: 12) {
                Image(systemName: "hourglass.badge.plus")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(store.theme.resolvedAccentColor.opacity(0.88))

                Text("暂无日程倒计时")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)

                Text("像系统时钟一样集中管理重要日程卡片，支持置顶槽位 #1–#6 并在桌面点阵小组件实时显示。")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.54))
                    .multilineTextAlignment(.center)

                Button {
                    showCreateSheet = true
                } label: {
                    Label("新建第一张倒计时卡片", systemImage: "plus")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.black.opacity(0.92))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(store.theme.resolvedAccentColor))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func clockStyleCountdownCard(item: CountdownEvent, slotIndex: Int, now: Date) -> some View {
        let cardAccent = Color(kiwiHex: item.accentHex)
        let delta = item.targetDate.timeIntervalSince(now)
        let isExpired = delta <= 0
        let totalSecs = max(0, Int(delta))
        let days = totalSecs / 86400
        let hours = (totalSecs % 86400) / 3600
        let minutes = (totalSecs % 3600) / 60
        let seconds = totalSecs % 60
        let elapsedDays = isExpired ? max(0, Int((-delta) / 86400)) : 0
        let progress = item.progressFraction(at: now)
        let progressPct = Int((progress * 100).rounded())

        return KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                // Top Row: Slot Badge + Icon + Title | Target Date
                HStack(alignment: .center, spacing: 8) {
                    Text(slotIndex == 1 ? "#1 主组件" : "#\(slotIndex)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(slotIndex == 1 ? .black.opacity(0.9) : .white.opacity(0.75))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(slotIndex == 1 ? store.theme.resolvedAccentColor : Color.white.opacity(0.11))
                        )

                    Image(systemName: item.iconName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(cardAccent)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(cardAccent.opacity(0.15)))

                    Text(item.title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    Text(Self.targetDateFormatter.string(from: item.targetDate))
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.48))
                        .lineLimit(1)
                }

                // Middle Row: Apple Clock Large Countdown Digits + Circular Progress Dial
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        if isExpired {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("已到达")
                                    .font(.system(size: 28, weight: .light, design: .rounded))
                                    .foregroundStyle(cardAccent)
                                if elapsedDays > 0 {
                                    Text("已过 \(elapsedDays) 天")
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.55))
                                }
                            }
                        } else {
                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                Text("\(days)")
                                    .font(.system(size: 36, weight: .light, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                Text("天")
                                    .font(.system(size: 14, weight: .medium, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.62))

                                Text(String(format: "%02d:%02d:%02d", hours, minutes, seconds))
                                    .font(.system(size: 17, weight: .medium, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(cardAccent.opacity(0.95))
                                    .padding(.leading, 6)
                            }
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                        }

                        // Slim progress bar
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.10))
                                Capsule()
                                    .fill(cardAccent)
                                    .frame(width: max(4, geo.size.width * CGFloat(progress)))
                            }
                        }
                        .frame(height: 4)
                        .padding(.top, 2)
                    }

                    Spacer(minLength: 4)

                    // Circular Ring Badge
                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.10), lineWidth: 4.5)
                        Circle()
                            .trim(from: 0, to: CGFloat(max(0.03, 1.0 - progress)))
                            .stroke(cardAccent, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(isExpired ? 0 : max(0, 100 - progressPct))%")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.88))
                    }
                    .frame(width: 52, height: 52)
                }

                // Bottom Action Strip: Pin / Edit / Delete
                HStack(spacing: 8) {
                    Text(isExpired ? "日程已完成" : "已推进 \(progressPct)%")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))

                    Spacer()

                    if slotIndex > 1 {
                        Button {
                            pinCountdownToFirst(item)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.up.to.line")
                                    .font(.system(size: 10, weight: .bold))
                                Text("置顶 #1")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(store.theme.resolvedAccentColor)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(store.theme.resolvedAccentColor.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        editingEvent = item
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("编辑")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(.white.opacity(0.84))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)

                    Button(role: .destructive) {
                        deleteCountdown(item)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("删除")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(Color(red: 1.0, green: 0.44, blue: 0.44))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.red.opacity(0.15)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture {
            editingEvent = item
        }
    }

    // MARK: - Actions

    private func pinCountdownToFirst(_ item: CountdownEvent) {
        guard let idx = store.countdowns.firstIndex(where: { $0.id == item.id }), idx > 0 else { return }
        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
            let moved = store.countdowns.remove(at: idx)
            store.countdowns.insert(moved, at: 0)
        }
        store.saveAndReloadWidgets()
    }

    private func deleteCountdown(_ item: CountdownEvent) {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.85)) {
            store.countdowns.removeAll { $0.id == item.id }
        }
        store.saveAndReloadWidgets()
    }

    private func applyCustomWorkDuration(_ seconds: TimeInterval) {
        let clamped = max(60, seconds)
        if store.workTimer.isRunning, let start = store.workTimer.startDate {
            store.workTimer = WorkTimerState(
                isRunning: true,
                startDate: start,
                targetEndDate: start.addingTimeInterval(clamped),
                durationSeconds: clamped
            )
        } else {
            store.workTimer = WorkTimerState(
                isRunning: false,
                startDate: nil,
                targetEndDate: nil,
                durationSeconds: clamped
            )
        }
        store.saveAndReloadWidgets()
        #if canImport(WidgetKit)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
    }

    private func startWorkTimerInApp() {
        let now = Date()
        let duration = max(60, store.workTimer.durationSeconds)
        store.workTimer = WorkTimerState(
            isRunning: true,
            startDate: now,
            targetEndDate: now.addingTimeInterval(duration),
            durationSeconds: duration
        )
        if store.nowPlaying.syncSoundscapeWithWorkTimer {
            store.nowPlaying.sourceMode = .focusSoundscape
            store.nowPlaying.isSoundscapePlaying = true
            #if canImport(AVFoundation)
            KIWIFocusSoundEngine.shared.syncWithSnapshot(store.nowPlaying)
            #endif
        }
        store.saveAndReloadWidgets()
        #if canImport(WidgetKit)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
    }

    private func resetWorkTimerInApp() {
        let duration = max(60, store.workTimer.durationSeconds)
        store.workTimer = WorkTimerState(
            isRunning: false,
            startDate: nil,
            targetEndDate: nil,
            durationSeconds: duration
        )
        if store.nowPlaying.syncSoundscapeWithWorkTimer {
            store.nowPlaying.isSoundscapePlaying = false
            #if canImport(AVFoundation)
            KIWIFocusSoundEngine.shared.syncWithSnapshot(store.nowPlaying)
            #endif
        }
        store.saveAndReloadWidgets()
        #if canImport(WidgetKit)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
        #endif
    }

    // MARK: - 3. Teenage Engineering / Braun Focus Soundscape & Now Playing Tape Deck Studio

    private var focusSoundscapeTapeDeckCard: some View {
        let accent = store.theme.resolvedAccentColor
        let isPlaying = store.nowPlaying.effectiveIsPlaying
        let tick: TimeInterval = isPlaying ? 0.12 : 30.0

        return TimelineView(.periodic(from: .now, by: tick)) { context in
            let liveRadians = isPlaying
                ? (context.date.timeIntervalSinceReferenceDate * 1.65).truncatingRemainder(dividingBy: .pi * 2.0)
                : Double(store.nowPlaying.reelPhaseStep) * (.pi / 4.0)

            KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center, spacing: 8) {
                        Circle()
                            .fill(isPlaying ? accent : Color.white.opacity(0.32))
                            .frame(width: 7, height: 7)
                            .shadow(color: isPlaying ? accent.opacity(0.75) : .clear, radius: 4)

                        Text("点阵磁带机 · 专注声景与音乐")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        Button {
                            let nextStyle: NowPlayingDeckStyle = store.nowPlaying.deckStyle == .dualReelCassette
                                ? .spectrumColumns
                                : .dualReelCassette
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                store.nowPlaying.deckStyle = nextStyle
                            }
                            store.saveAndReloadWidgets()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: store.nowPlaying.deckStyle.symbolName)
                                    .font(.system(size: 10, weight: .semibold))
                                Text(store.nowPlaying.deckStyle == .dualReelCassette ? "双转轮磁带" : "7行频谱柱")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            }
                            .foregroundStyle(.white.opacity(0.86))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                        }
                        .buttonStyle(.plain)
                    }

                    // Live Interactive Braun / Teenage Engineering Tape Deck Widget Preview
                    NowPlayingMatrixContentView(
                        nowPlaying: store.nowPlaying,
                        theme: store.theme,
                        size: .medium,
                        liveReelRadiansOverride: liveRadians
                    )
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                            .overlay(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8)
                            )
                    )

                    // Audio Source Segmented Switcher (Apple Music vs Built-In Focus Soundscape)
                    HStack(spacing: 8) {
                        ForEach(NowPlayingAudioSourceMode.allCases) { mode in
                            let selected = (store.nowPlaying.sourceMode == mode)
                            Button {
                                switchAudioSourceInApp(to: mode)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: mode == .systemMusic ? "music.note" : "waveform")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(mode.displayName)
                                        .font(.system(size: 11.5, weight: selected ? .bold : .medium, design: .rounded))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7.5)
                                .background(Capsule().fill(selected ? accent : Color.white.opacity(0.08)))
                                .foregroundStyle(selected ? Color.black.opacity(0.92) : .white.opacity(0.84))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // 5 Teenage Engineering Soundscape Tape Cartridges
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("内置专注声景磁带")
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.76))
                            Spacer()
                            Button {
                                toggleFocusSoundscapeInApp()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: store.nowPlaying.isSoundscapePlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 9.5, weight: .bold))
                                    Text(store.nowPlaying.isSoundscapePlaying ? "停止试听" : "播放声景")
                                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                }
                                .foregroundStyle(store.nowPlaying.isSoundscapePlaying ? Color.black : accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4.5)
                                .background(Capsule().fill(store.nowPlaying.isSoundscapePlaying ? accent : accent.opacity(0.16)))
                            }
                            .buttonStyle(.plain)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 7) {
                                ForEach(FocusSoundscapePreset.allCases) { preset in
                                    let active = (store.nowPlaying.selectedSoundscape == preset)
                                    Button {
                                        selectSoundscapePresetInApp(preset)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: preset.symbolName)
                                                .font(.system(size: 10.5, weight: .semibold))
                                            Text(preset.displayName)
                                                .font(.system(size: 11, weight: active ? .bold : .medium, design: .rounded))
                                        }
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 7)
                                        .background(
                                            Capsule().fill(active ? Color.white : Color.white.opacity(0.08))
                                        )
                                        .foregroundStyle(active ? Color.black : .white.opacity(0.86))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // Volume & Work-Timer Auto-Sync Controls
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.62))
                            Slider(
                                value: Binding(
                                    get: { store.nowPlaying.soundscapeVolume },
                                    set: { newVol in
                                        store.nowPlaying.soundscapeVolume = newVol
                                        #if canImport(AVFoundation)
                                        KIWIFocusSoundEngine.shared.setVolume(newVol)
                                        #endif
                                        store.saveHostPreferencesAsync()
                                    }
                                ),
                                in: 0.08...1.0
                            )
                            .tint(accent)
                            Text("\(Int((store.nowPlaying.soundscapeVolume * 100).rounded()))%")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(width: 36, alignment: .trailing)
                        }

                        Toggle(
                            isOn: Binding(
                                get: { store.nowPlaying.syncSoundscapeWithWorkTimer },
                                set: { enabled in
                                    store.nowPlaying.syncSoundscapeWithWorkTimer = enabled
                                    store.saveAndReloadWidgets()
                                }
                            )
                        ) {
                            Text("开启/重置工作计时器时自动启停专注声景")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.84))
                        }
                        .tint(accent)
                    }
                }
            }
        }
    }

    private func switchAudioSourceInApp(to mode: NowPlayingAudioSourceMode) {
        Task { @MainActor in
            if mode == .systemMusic {
                #if canImport(MediaPlayer)
                _ = await NowPlayingAndSoundService.shared.requestMediaLibraryPermissionIfNeeded()
                #endif
                store.nowPlaying.isSoundscapePlaying = false
                #if canImport(AVFoundation)
                KIWIFocusSoundEngine.shared.stop()
                #endif
                var copy = store.nowPlaying
                copy.sourceMode = .systemMusic
                store.nowPlaying = NowPlayingAndSoundService.shared.sampleSystemMusic(existing: copy)
            } else {
                store.nowPlaying.sourceMode = .focusSoundscape
            }
            store.saveAndReloadWidgets()
        }
    }

    private func toggleFocusSoundscapeInApp() {
        store.nowPlaying.sourceMode = .focusSoundscape
        store.nowPlaying.isSoundscapePlaying.toggle()
        store.nowPlaying.reelPhaseStep = (store.nowPlaying.reelPhaseStep + 1) % 8
        #if canImport(AVFoundation)
        KIWIFocusSoundEngine.shared.syncWithSnapshot(store.nowPlaying)
        #endif
        store.saveAndReloadWidgets()
    }

    private func selectSoundscapePresetInApp(_ preset: FocusSoundscapePreset) {
        store.nowPlaying.sourceMode = .focusSoundscape
        store.nowPlaying.selectedSoundscape = preset
        store.nowPlaying.isSoundscapePlaying = true
        store.nowPlaying.reelPhaseStep = (store.nowPlaying.reelPhaseStep + 1) % 8
        #if canImport(AVFoundation)
        KIWIFocusSoundEngine.shared.syncWithSnapshot(store.nowPlaying)
        #endif
        store.saveAndReloadWidgets()
    }
}

// MARK: - Apple Clock-Style Custom Work Duration Editor Sheet

private struct WorkTimerDurationSheet: View {
    @Environment(\.dismiss) private var dismiss

    let onSave: (TimeInterval) -> Void
    @State private var selectedHours: Int
    @State private var selectedMinutes: Int

    private static let clockFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "HH:mm"
        return df
    }()

    private let presets: [(label: String, hours: Int, minutes: Int)] = [
        ("25 分钟", 0, 25),
        ("1 小时", 1, 0),
        ("4 小时", 4, 0),
        ("8 小时", 8, 0),
        ("8.5 小时", 8, 30),
        ("9 小时", 9, 0),
        ("9.5 小时", 9, 30),
        ("10 小时", 10, 0),
        ("12 小时", 12, 0)
    ]

    init(currentDuration: TimeInterval, onSave: @escaping (TimeInterval) -> Void) {
        self.onSave = onSave
        let totalMinutes = max(1, Int((currentDuration / 60.0).rounded()))
        _selectedHours = State(initialValue: min(23, totalMinutes / 60))
        _selectedMinutes = State(initialValue: totalMinutes % 60)
    }

    private var totalSeconds: TimeInterval {
        TimeInterval(max(1, selectedHours * 60 + selectedMinutes) * 60)
    }

    private var expectedEndText: String {
        Self.clockFormatter.string(from: Date().addingTimeInterval(totalSeconds))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("自定义计时时长") {
                    HStack(spacing: 0) {
                        Picker("小时", selection: $selectedHours) {
                            ForEach(0..<24, id: \.self) { h in
                                Text("\(h) 小时").tag(h)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)

                        Picker("分钟", selection: $selectedMinutes) {
                            ForEach(0..<60, id: \.self) { m in
                                Text("\(m) 分钟").tag(m)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)
                    }
                    .frame(height: 150)

                    HStack {
                        Text("若现在开始")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("预计下班 \(expectedEndText)")
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .foregroundStyle(.cyan)
                    }
                }

                Section("常用工作时长预设") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                        ForEach(presets, id: \.label) { preset in
                            let active = (selectedHours == preset.hours && selectedMinutes == preset.minutes)
                            Button {
                                selectedHours = preset.hours
                                selectedMinutes = preset.minutes
                            } label: {
                                Text(preset.label)
                                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(active ? Color.cyan : Color.white.opacity(0.09)))
                                    .foregroundStyle(active ? .black : .white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("编辑工作计时时长")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(totalSeconds)
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Apple Clock-Style Add / Edit Countdown Modal Sheet

private struct CountdownEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: KIWIStore

    let existing: CountdownEvent?
    let onSave: (CountdownEvent) -> Void

    @State private var title: String
    @State private var targetDate: Date
    @State private var iconName: String
    @State private var accentHex: String

    private let iconOptions = [
        "sparkles", "timer", "airplane", "calendar",
        "gift.fill", "graduationcap.fill", "heart.fill", "star.fill",
        "flag.fill", "flame.fill", "briefcase.fill", "moon.stars.fill"
    ]

    private let colorHexOptions = [
        "#5CE1F5", "#FF4D40", "#FFB340", "#38DC9E",
        "#D0BCFF", "#FF7AB8", "#C7FF52", "#FFFFFF"
    ]

    init(existing: CountdownEvent?, onSave: @escaping (CountdownEvent) -> Void) {
        self.existing = existing
        self.onSave = onSave
        _title = State(initialValue: existing?.title ?? "")
        _targetDate = State(initialValue: existing?.targetDate ?? Date().addingTimeInterval(86400 * 30))
        _iconName = State(initialValue: existing?.iconName ?? "sparkles")
        _accentHex = State(initialValue: existing?.accentHex ?? "#5CE1F5")
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("倒计时名称") {
                    TextField("例如：考研 / 发薪日 / 年假旅行 / 发布日", text: $title)
                        .submitLabel(.done)
                }

                Section("目标时间") {
                    DatePicker(
                        "目标日期与时间",
                        selection: $targetDate,
                        displayedComponents: [.date, .hourAndMinute]
                    )

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            quickDateChip("+7 天") {
                                targetDate = Date().addingTimeInterval(86400 * 7)
                            }
                            quickDateChip("+30 天") {
                                targetDate = Date().addingTimeInterval(86400 * 30)
                            }
                            quickDateChip("+100 天") {
                                targetDate = Date().addingTimeInterval(86400 * 100)
                            }
                            quickDateChip("本月底") {
                                targetDate = endOfCurrentMonth()
                            }
                            quickDateChip("下个元旦") {
                                targetDate = nextNewYearDay()
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("卡片图标") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
                        ForEach(iconOptions, id: \.self) { sym in
                            let selected = (iconName == sym)
                            let tint = Color(kiwiHex: accentHex)
                            Button {
                                iconName = sym
                            } label: {
                                Image(systemName: sym)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(selected ? .black : .white.opacity(0.82))
                                    .frame(width: 40, height: 40)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(selected ? tint : Color.white.opacity(0.08))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("卡片主题色") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 10) {
                        ForEach(colorHexOptions, id: \.self) { hex in
                            let selected = (accentHex.uppercased() == hex.uppercased())
                            let col = Color(kiwiHex: hex)
                            Button {
                                accentHex = hex
                            } label: {
                                Circle()
                                    .fill(col)
                                    .frame(width: 26, height: 26)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.white, lineWidth: selected ? 2.5 : 0)
                                            .padding(-3)
                                    )
                                    .shadow(color: col.opacity(selected ? 0.65 : 0.25), radius: 4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .navigationTitle(existing == nil ? "新建倒计时" : "编辑倒计时")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saveAndDismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(!canSave)
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.large])
    }

    private func quickDateChip(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.11)))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }

    private func endOfCurrentMonth() -> Date {
        let cal = Calendar.current
        let now = Date()
        guard let range = cal.range(of: .day, in: .month, for: now) else {
            return now.addingTimeInterval(86400 * 15)
        }
        var comps = cal.dateComponents([.year, .month], from: now)
        comps.day = range.count
        comps.hour = 23
        comps.minute = 59
        return cal.date(from: comps) ?? now.addingTimeInterval(86400 * 15)
    }

    private func nextNewYearDay() -> Date {
        let cal = Calendar.current
        let now = Date()
        let year = cal.component(.year, from: now)
        var comps = DateComponents()
        comps.year = year + 1
        comps.month = 1
        comps.day = 1
        comps.hour = 0
        comps.minute = 0
        return cal.date(from: comps) ?? now.addingTimeInterval(86400 * 180)
    }

    private func saveAndDismiss() {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        let now = Date()
        let result = CountdownEvent(
            id: existing?.id ?? UUID(),
            title: cleanTitle,
            startDate: existing?.startDate ?? now,
            targetDate: targetDate,
            iconName: iconName,
            accentHex: accentHex,
            isPinned: existing?.isPinned ?? false,
            showHoursMinutes: existing?.showHoursMinutes ?? true
        )
        onSave(result)
        dismiss()
    }
}
