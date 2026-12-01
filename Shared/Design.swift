import SwiftUI
import WidgetKit

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
    static let studioInk = Color(rgb: 0x171B29)
    static let studioBlue = Color(rgb: 0x3D4BE5)
    static let studioPaper = Color(rgb: 0xF4F4EF)
}

extension Module {
    var hasDarkMatrixSurface: Bool { self == .clock || self == .countdown }

    var wash: Color {
        switch self {
        case .clock: return Color(rgb: 0x192156)
        case .countdown: return Color(rgb: 0xFFE1B7)
        case .calendar: return Color(rgb: 0xDCD7FA)
        case .quota: return Color(rgb: 0xD5E4FF)
        case .system: return Color(rgb: 0xCCEBDE)
        case .weather: return Color(rgb: 0xCFECF5)
        case .folder: return Color(rgb: 0xF3D9DF)
        }
    }
    var accent: Color {
        switch self {
        case .clock: return Color(rgb: 0x9DEBDD)
        case .countdown: return Color(rgb: 0xA14215)
        case .calendar: return Color(rgb: 0x5238A1)
        case .quota: return Color(rgb: 0x2948AB)
        case .system: return Color(rgb: 0x116951)
        case .weather: return Color(rgb: 0x176279)
        case .folder: return Color(rgb: 0x983759)
        }
    }
}

// The surface and its content are separate so WidgetKit can remove the
// whole background in the Home Screen's clear or tinted appearance.
struct TileSurface: View {
    let module: Module
    let look: Look
    var inWidget = false
    @Environment(\.accessibilityReduceTransparency) private var reduce

    var body: some View {
        ZStack {
            if module.hasDarkMatrixSurface {
                if look == .material {
                    Color(rgb: 0x25262C)
                } else {
                    LinearGradient(colors: [Color(rgb: 0x343435), Color(rgb: 0x1E1E20)],
                                   startPoint: .top, endPoint: .bottom)
                        .opacity(inWidget || reduce ? 1 : (look == .liquid ? 0.92 : 0.84))
                }
            } else {
                module.wash.opacity(!inWidget && look != .material && !reduce ? (look == .liquid ? 0.35 : 0.5) : 1)
                if look != .material {
                    RadialGradient(colors: [.white.opacity(0.40), .clear],
                                   center: .topLeading, startRadius: 0, endRadius: 175)
                }
            }
            if !reduce {
                switch look {
                case .liquid:
                    if #available(iOS 26.0, *), !inWidget {
                        Color.clear.glassEffect(.clear, in: .rect(cornerRadius: 24))
                    } else {
                        LinearGradient(colors: [.white.opacity(module.hasDarkMatrixSurface ? 0.035 : 0.15), .clear, .white.opacity(module.hasDarkMatrixSurface ? 0.01 : 0.09)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                case .frost:
                    Rectangle().fill(.ultraThinMaterial)
                        .environment(\.colorScheme, module.hasDarkMatrixSurface ? .dark : .light)
                case .material:
                    EmptyView()
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct DotNumber: View {
    private let value: Text
    let size: CGFloat
    let glow: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ value: Text, size: CGFloat, glow: Bool = false) {
        self.value = value
        self.size = size
        self.glow = glow
    }

    init(text: String, size: CGFloat, glow: Bool = false) {
        self.init(Text(verbatim: text), size: size, glow: glow)
    }

    private func layer(_ name: String) -> some View {
        value.font(.custom(name, fixedSize: size))
            .lineLimit(1).minimumScaleFactor(0.45)
    }

    var body: some View {
        ZStack {
            layer("DuoMatrixGrid-Regular")
                .opacity(contrast == .increased ? 0.055 : 0.105)
                .accessibilityHidden(true)
            layer("DuoMatrix-Regular")
                .shadow(color: .white.opacity(glow && contrast != .increased ? 0.72 : 0),
                        radius: size * 0.085)
        }
    }
}

struct GaugeFace: View {
    let value: Double?
    let meter: Meter
    let color: Color
    var body: some View {
        let fraction = min(1, max(0, value ?? 0))
        if meter == .ring {
            ZStack {
                Circle().stroke(color.opacity(0.16), lineWidth: 7)
                Circle().trim(from: 0, to: fraction)
                    .stroke(color, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }.padding(4).aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
        } else {
            GeometryReader { area in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.16))
                    Capsule().fill(color).frame(width: area.size.width * fraction)
                }
            }.frame(height: 7).accessibilityHidden(true)
        }
    }
}

struct MonthGrid: View {
    let month: Date
    let today: Date
    let accent: Color
    var compact = false
    var outlineSelection = false
    var body: some View {
        let calendar = Dates.calendar
        let first = calendar.date(from: calendar.dateComponents([.year, .month], from: month)) ?? month
        let offset = (calendar.component(.weekday, from: first) + 5) % 7
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 31
        let current = calendar.isDate(today, equalTo: month, toGranularity: .month)
        let selected = current ? calendar.component(.day, from: today) : -1
        let side: CGFloat = compact ? 12 : 24
        Grid(horizontalSpacing: compact ? 2 : 5, verticalSpacing: compact ? 1 : 3) {
            GridRow {
                ForEach(Array("一二三四五六日"), id: \.self) { day in
                    Text(String(day)).font(.system(size: compact ? 8 : 11)).opacity(0.7).frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<((offset + count + 6) / 7), id: \.self) { week in
                GridRow {
                    ForEach(0..<7, id: \.self) { weekday in
                        let day = week * 7 + weekday - offset + 1
                        if (1...count).contains(day) {
                            Text(verbatim: String(day))
                                .font(.system(size: compact ? 9 : 14, weight: day == selected ? .bold : .medium, design: .rounded))
                                .frame(maxWidth: .infinity).frame(height: side)
                                .foregroundStyle(day == selected && !outlineSelection ? Color.white : .primary)
                                .background {
                                    if day == selected {
                                        if outlineSelection { Circle().strokeBorder(accent, lineWidth: 1).frame(width: side, height: side) }
                                        else { Circle().fill(accent).frame(width: side, height: side) }
                                    }
                                }
                                .accessibilityLabel("\(day)日\(day == selected ? "，今天" : "")")
                        } else { Color.clear.frame(height: side).accessibilityHidden(true) }
                    }
                }
            }
        }
    }
}

struct AppBadge: View {
    let item: LaunchItem
    private let colors: [Color] = [Color(rgb: 0x18796A), Color(rgb: 0xB84368), Color(rgb: 0x6556B5), .studioBlue]
    var body: some View {
        Image(systemName: item.symbol)
            .font(.system(size: 16, weight: .semibold))
            .frame(width: 33, height: 33)
            .foregroundStyle(.white)
            .background(colors.indices.contains(item.tint) ? colors[item.tint] : .studioBlue,
                        in: RoundedRectangle(cornerRadius: 10))
    }
}
