import SwiftUI
import QuartzCore

enum FoldPose: Int, CaseIterable, Identifiable {
    case open = 180, book = 120, half = 90, closed = 0
    var id: Self { self }
    var title: String {
        switch self {
        case .open: return "展开"
        case .book: return "书本"
        case .half: return "半折"
        case .closed: return "合拢"
        }
    }
    var angle: Double { Double(rawValue) }
}

// Use a monotonic clock so dragging, pausing or selecting another pose always
// starts from the angle currently on screen, even midway through a transition.
struct FoldMotion: Identifiable {
    struct Stop {
        let angle: Double
        let time: TimeInterval
    }
    let id = UUID()
    let startTime: TimeInterval
    let stops: [Stop]
    let demo: Bool
    var end: Double { stops.last!.angle }
    var duration: TimeInterval { stops.last!.time }

    init(from angle: Double, to destination: FoldPose, demo: Bool, now: TimeInterval) {
        self.startTime = now
        self.demo = demo
        var track = [Stop(angle: angle, time: 0)]
        let poses: [FoldPose] = demo ? [.open, .book, .half, .closed, .open] : [destination]
        for (index, pose) in poses.enumerated() {
            guard let previous = track.last, abs(previous.angle - pose.angle) > 0.01 else { continue }
            let travel = 0.30 + 0.65 * abs(previous.angle - pose.angle) / 180
            let arrival = previous.time + travel
            track.append(Stop(angle: pose.angle, time: arrival))
            if demo && index < poses.count - 1 { track.append(Stop(angle: pose.angle, time: arrival + 0.6)) }
        }
        stops = track
    }

    func angle(at now: TimeInterval) -> Double {
        let elapsed = max(0, now - startTime)
        for (a, b) in zip(stops, stops.dropFirst()) where elapsed <= b.time {
            let t = (elapsed - a.time) / (b.time - a.time)
            return a.angle + (b.angle - a.angle) * t * t * (3 - 2 * t)
        }
        return end
    }
}

// Project both rigid leaves through one camera. Their hinge edges remain
// coincident, including at 90 degrees when the moving leaf changes face.
private struct LeafProjection {
    let width: CGFloat
    let height: CGFloat
    let hinge: CGFloat
    let yaw: Double
    private var cosine: CGFloat { CGFloat(cos(yaw * .pi / 180)) }
    private var slope: CGFloat { CGFloat(sin(yaw * .pi / 180)) / (width * 6) }
    var backVisible: Bool { cosine < 0 }
    func edge(_ x: CGFloat) -> CGFloat {
        let u = x - hinge
        return u * cosine / (1 + u * slope)
    }
    var transform: ProjectionTransform {
        var m = CATransform3DIdentity
        m.m11 = cosine + hinge * slope
        m.m12 = height / 2 * slope
        m.m14 = slope
        m.m41 = hinge * (1 - cosine - hinge * slope)
        m.m42 = -height / 2 * hinge * slope
        m.m44 = 1 - hinge * slope
        return ProjectionTransform(m)
    }
}

struct DuoDevice: View {
    let angle: Double
    let module: Module
    let board: Board
    let date: Date

    var body: some View {
        GeometryReader { area in
            let width = min(area.size.width * 0.425, area.size.height / 1.74)
            let height = width * 1.39
            let right = LeafProjection(width: width, height: height, hinge: 0, yaw: -15)
            let left = LeafProjection(width: width, height: height, hinge: width, yaw: 165 - angle)
            let minX = min(0, left.edge(0))
            let maxX = max(right.edge(width), left.edge(0))
            let spine = (area.size.width - minX - maxX) / 2
            let midY = area.size.height * 0.49
            ZStack(alignment: .topLeading) {
                Ellipse().fill(Color(rgb: 0x29365B).opacity(0.23))
                    .frame(width: maxX - minX, height: height * 0.12)
                    .blur(radius: 8)
                    .position(x: area.size.width / 2, y: midY + height * 0.54)

                panel(.widget, width: width, height: height)
                    .projectionEffect(right.transform)
                    .offset(x: spine, y: midY - height / 2)

                Capsule().fill(LinearGradient(colors: [.black, .gray, .black], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 5, height: height * 0.96)
                    .position(x: spine, y: midY)

                panel(left.backVisible ? .cover : .wallpaper, width: width, height: height)
                    .scaleEffect(x: left.backVisible ? -1 : 1, y: 1)
                    .projectionEffect(left.transform)
                    .offset(x: spine - width, y: midY - height / 2)
            }
            .frame(width: area.size.width, height: area.size.height, alignment: .topLeading)
            .allowsHitTesting(false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("iPhone Duo 模拟设备，\(module.title)")
        .accessibilityValue("开合角度 \(Int(angle.rounded())) 度")
    }

    private enum Face { case wallpaper, widget, cover }

    private func panel(_ face: Face, width: CGFloat, height: CGFloat) -> some View {
        // Lay the screen out in device points before scaling it into the studio.
        let screenWidth: CGFloat = 240
        let screenHeight = screenWidth * 1.39
        let rim = RoundedRectangle(cornerRadius: 23, style: .continuous)
        return ZStack {
            rim.fill(LinearGradient(colors: [Color(white: 0.74), Color(white: 0.22), Color(white: 0.09), Color(white: 0.52)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing))
            ZStack {
                if face == .cover {
                    LinearGradient(colors: [Color(rgb: 0xB9BFCD), Color(rgb: 0xE0E3E9), Color(rgb: 0x9EA8BA)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 7) {
                            lens; lens
                            Circle().fill(Color(rgb: 0xF8EACD)).frame(width: 7, height: 7)
                        }.padding(.leading, 4)
                        selectedTile(cover: true)
                        Spacer(minLength: 0)
                    }.padding(13).padding(.top, 7)
                } else {
                    Image("Tide").resizable().scaledToFill()
                        .frame(width: screenWidth - 10, height: screenHeight - 10)
                        .clipped()
                        .scaleEffect(x: face == .wallpaper ? -1 : 1, y: 1)
                    LinearGradient(colors: [.black.opacity(0.13), .clear, .black.opacity(0.22)],
                                   startPoint: .top, endPoint: .bottom)
                    VStack(spacing: 0) {
                        Capsule().fill(.black).frame(width: 35, height: 9).padding(.top, 9)
                        Spacer(minLength: 0)
                        if face == .wallpaper {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(Dates.format(date, "M 月")).font(.system(size: 17, weight: .medium))
                                Text(Dates.format(date, "dd"))
                                    .font(.system(size: 78, weight: .light, design: .rounded)).tracking(-5)
                                Text(Dates.format(date, "EEEE")).font(.system(size: 15, weight: .medium))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
                        } else {
                            selectedTile(cover: false).padding(.horizontal, 8)
                        }
                        Spacer(minLength: 0)
                        Capsule().fill(.white.opacity(0.9)).frame(width: 54, height: 3).padding(.bottom, 7)
                    }
                }
            }
            .frame(width: screenWidth - 10, height: screenHeight - 10)
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(.black.opacity(0.85), lineWidth: 2) }
        }
        .frame(width: screenWidth, height: screenHeight)
        .overlay { rim.strokeBorder(.white.opacity(0.65), lineWidth: 1) }
        .environment(\.dynamicTypeSize, .medium)
        .scaleEffect(width / screenWidth)
        .frame(width: width, height: height)
    }

    private var lens: some View {
        Circle().fill(RadialGradient(colors: [Color(rgb: 0x596FA9), Color(rgb: 0x141C31), .black],
                                     center: .topLeading, startRadius: 1, endRadius: 18))
            .frame(width: 24, height: 24)
            .overlay { Circle().strokeBorder(Color(white: 0.25), lineWidth: 2) }
    }

    private func selectedTile(cover: Bool) -> some View {
        TilePreview(module: module, board: board, date: date, wide: false)
            .frame(height: cover ? 166 : 176)
            .background {
                if !module.hasDarkMatrixSurface {
                    RoundedRectangle(cornerRadius: 24).fill(.white.opacity(cover ? 0.58 : 0.75))
                }
            }
    }
}
