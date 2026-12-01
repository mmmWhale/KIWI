import SwiftUI

struct DeviceStudio: View {
    @EnvironmentObject private var studio: StudioModel
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @SceneStorage("studio.preview.module") private var moduleID = Module.clock.rawValue
    @SceneStorage("studio.preview.angle") private var restingAngle = 180.0
    @State private var motion: FoldMotion?

    private var module: Module { Module(rawValue: moduleID) ?? .clock }
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            TimelineView(.animation(minimumInterval: motion == nil ? (module == .countdown ? 1 : 60) : 1.0 / 40,
                                    paused: phase != .active)) { frame in
                let angle = motion?.angle(at: now) ?? restingAngle
                VStack(alignment: .leading, spacing: 12) {
                    ZStack {
                        StageBackdrop()
                        VStack(spacing: 0) {
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("iPhone Duo")
                                        .font(.system(size: 28, weight: .semibold, design: .rounded)).tracking(-1.2)
                                    Text("折叠设备预览").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(Int(angle.rounded()))°")
                                    .font(.system(size: 18, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Color.studioBlue)
                                    .accessibilityLabel("开合角度 \(Int(angle.rounded())) 度")
                            }.padding(.horizontal, 18).padding(.top, 15)
                            DuoDevice(angle: angle, module: module, board: studio.board,
                                      date: Date(timeIntervalSince1970: floor(frame.date.timeIntervalSince1970)))
                                .aspectRatio(1.56, contentMode: .fit)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(Color.studioInk.opacity(0.10))
                    }
                    HStack(spacing: 5) {
                        ForEach(FoldPose.allCases) { pose in
                            let selected = abs(angle - pose.angle) < 0.5
                            Button { move(to: pose) } label: {
                                Text(pose.title).font(.subheadline.weight(.semibold))
                                    .lineLimit(1).minimumScaleFactor(0.75)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .foregroundStyle(selected ? .white : Color.studioInk)
                                    .background(selected ? Color.studioInk : .clear, in: Capsule())
                            }
                            .accessibilityLabel("\(pose.title)，\(pose.rawValue) 度")
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    .padding(3).background(Color.white.opacity(0.8), in: Capsule())
                    HStack(spacing: 12) {
                        Image(systemName: "angle").foregroundStyle(Color.studioBlue).accessibilityHidden(true)
                        Slider(value: Binding(get: { angle }, set: { settle($0) }),
                               in: 0...180, step: 1,
                               onEditingChanged: { editing in if editing { stop() } })
                            .accessibilityLabel("开合角度").accessibilityValue("\(Int(angle.rounded())) 度")
                        if !reduceMotion {
                            Button {
                                if motion?.demo == true { stop() }
                                else { move(to: .open, demo: true) }
                            } label: {
                                Image(systemName: motion?.demo == true ? "pause.fill" : "play.fill")
                                    .font(.system(size: 14, weight: .heavy))
                                    .foregroundStyle(.white).frame(width: 44, height: 44)
                                    .background(Color.studioBlue, in: Circle())
                            }
                            .accessibilityLabel(motion?.demo == true ? "暂停折叠演示" : "播放折叠演示")
                        }
                    }.padding(.horizontal, 4)
                }
            }
            controls
            appearance
        }
        .task(id: motion?.id) {
            guard let move = motion else { return }
            let remaining = max(0, move.duration - (now - move.startTime))
            do { try await Task.sleep(for: .seconds(remaining)) } catch { return }
            if motion?.id == move.id { settle(move.end) }
        }
        .onChange(of: phase) { _, value in if value != .active { stop() } }
        .onChange(of: reduceMotion) { _, enabled in if enabled { stop() } }
        .onDisappear { stop() }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("预览控件").font(.title3.bold())
                Spacer()
                Button { studio.route = module } label: {
                    Label("配置控件", systemImage: "slider.horizontal.3").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.studioBlue).frame(minHeight: 44)
                }.accessibilityLabel("配置\(module.title)")
            }
            let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 2 : 4)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Module.allCases) { option in
                    let selected = option == module
                    Button { moduleID = option.rawValue } label: {
                        VStack(spacing: 6) {
                            Image(systemName: option.symbol).font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(selected ? .white : Color.studioBlue)
                            Text(option.title).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
                                .foregroundStyle(selected ? .white : Color.studioInk)
                        }
                        .padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 63)
                        .background(selected ? Color.studioBlue : .white.opacity(0.88),
                                    in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .accessibilityLabel("预览\(option.title)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("默认风格").font(.headline)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { looks }
                VStack(alignment: .leading, spacing: 4) { looks }
            }
        }
    }

    @ViewBuilder private var looks: some View {
        ForEach(Look.allCases) { look in
            let selected = studio.board.prefs.look == look
            Button { if !selected { studio.change { $0.look = look } } } label: {
                Label(look.title, systemImage: look == .liquid ? "drop" : look == .frost ? "circle.lefthalf.filled" : "square.on.circle")
                    .font(.caption.weight(.semibold)).fixedSize()
                    .padding(.horizontal, 10).frame(minHeight: 44)
                    .foregroundStyle(selected ? Color.studioBlue : Color.studioInk)
                    .background(selected ? Color.studioBlue.opacity(0.10) : .white.opacity(0.72), in: Capsule())
                    .overlay { Capsule().strokeBorder(selected ? Color.studioBlue.opacity(0.55) : .clear) }
            }.accessibilityAddTraits(selected ? .isSelected : [])
        }
    }

    private func move(to pose: FoldPose, demo: Bool = false) {
        let time = now
        let angle = motion?.angle(at: time) ?? restingAngle
        guard !reduceMotion else { settle(pose.angle); return }
        let next = FoldMotion(from: angle, to: pose, demo: demo, now: time)
        if next.duration == 0 { settle(next.end) }
        else { motion = next }
    }
    private func stop() {
        if let motion { settle(motion.angle(at: now)) }
    }
    private func settle(_ angle: Double) {
        restingAngle = min(180, max(0, angle))
        motion = nil
    }
}

private struct StageBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(rgb: 0xF6F8F9), Color(rgb: 0xDDE5F8), Color(rgb: 0xD6DDF0)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [.white.opacity(0.86), .clear], center: .center, startRadius: 10, endRadius: 190)
            Canvas { context, size in
                var dots = Path()
                for x in stride(from: 8.0, to: Double(size.width), by: 13) {
                    for y in stride(from: 8.0, to: Double(size.height), by: 13) {
                        dots.addEllipse(in: CGRect(x: x, y: y, width: 1.2, height: 1.2))
                    }
                }
                context.fill(dots, with: .color(Color.studioBlue.opacity(0.16)))
            }
        }.accessibilityHidden(true)
    }
}
