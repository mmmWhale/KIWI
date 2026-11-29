import SwiftUI
import WidgetKit

// MARK: - iPhone Duo Dual-Screen Posture & Display Geometry (iOS 27)
// Outer Cover Display: 5.4" (1398 x 2034 px @ 460 ppi -> 466 x 678 pt)
// Inner Folding Display: 7.6" (1878 x 2670 px @ 430 ppi -> 626 x 890 pt, book-style dual-pane canvas)

public enum DuoDisplayPosture: String, Codable, CaseIterable, Sendable {
    case coverFolded = "cover"       // 5.4" Outer Super Retina XDR Display
    case innerUnfolded = "inner"     // 7.6" Inner Folding Display (Expanded Grid & Split View)
    case standTent = "tent"          // Half-folded StandBy / Tent Complication Mode

    public var displayName: String {
        switch self {
        case .coverFolded: return "外屏折叠态 (5.4\" Cover)"
        case .innerUnfolded: return "内屏展开态 (7.6\" Inner)"
        case .standTent: return "支架帐篷态 (StandBy)"
        }
    }
}

public struct DuoScreenMetrics: Sendable {
    /// Detects whether the current host window is running on the unfolded 7.6" inner display of iPhone Duo
    public static func posture(for size: CGSize, horizontalSizeClass: UserInterfaceSizeClass?) -> DuoDisplayPosture {
        if size.width >= 580 || horizontalSizeClass == .regular {
            return .innerUnfolded
        }
        if size.height < 420 && size.width > size.height {
            return .standTent
        }
        return .coverFolded
    }

    /// Standard WidgetKit point dimensions on iPhone Duo (iOS 27)
    public static func widgetPointSize(for family: WidgetFamily) -> CGSize {
        switch family {
        case .systemSmall:
            return CGSize(width: 158, height: 158)
        case .systemMedium:
            return CGSize(width: 334, height: 158)
        case .systemLarge:
            return CGSize(width: 334, height: 354)
        case .systemExtraLarge:
            // Inner 7.6" Folding Display exclusive XL / Portrait XL dashboard widget
            return CGSize(width: 550, height: 354)
        case .accessoryCircular:
            return CGSize(width: 60, height: 60)
        case .accessoryRectangular:
            return CGSize(width: 143, height: 60)
        case .accessoryInline:
            return CGSize(width: 220, height: 26)
        @unknown default:
            return CGSize(width: 158, height: 158)
        }
    }

    /// Recommended dot-matrix pixel size for hero numbers across WidgetKit families
    public static func heroDotSize(for family: WidgetFamily) -> CGFloat {
        switch family {
        case .systemSmall: return 3.4
        case .systemMedium: return 3.8
        case .systemLarge: return 4.4
        case .systemExtraLarge: return 4.8
        case .accessoryCircular: return 1.8
        case .accessoryRectangular: return 2.2
        default: return 3.2
        }
    }
}
