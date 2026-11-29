import SwiftUI

// MARK: - Hinge Posture Snapshot (Observable for Interactive Effects)

public enum DuoPostureState: String, Sendable {
    case compactOuter = "外屏闭合 · 5.4\""
    case bookFolded = "书本半折 · Book Pose"
    case innerFlat = "内屏展开 · 7.6\""
}

// MARK: - 1. iOS 27.1 `ArrangementView` Split Wrapper (with SDK 27.0 Fallback)

/// Uses SwiftUI's iOS 27.1 `ArrangementView` so primary and secondary panes automatically
/// stack on iPhone Duo's 5.4" outer screen, sit side-by-side on the 7.6" inner screen,
/// and snap cleanly onto either side of the 40pt center fold in Book / Tabletop poses.
public struct DuoSplitContainer<Primary: View, Secondary: View>: View {
    public var primaryRatio: CGFloat
    @ViewBuilder public var primary: () -> Primary
    @ViewBuilder public var secondary: () -> Secondary

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    public init(
        primaryRatio: CGFloat = 0.46,
        @ViewBuilder primary: @escaping () -> Primary,
        @ViewBuilder secondary: @escaping () -> Secondary
    ) {
        self.primaryRatio = primaryRatio
        self.primary = primary
        self.secondary = secondary
    }

    public var body: some View {
        #if canImport(SwiftUI, _version: 8.0.85)
        if #available(iOS 27.1, *) {
            ArrangementView {
                primary()
                    .splitArrangementLayoutRatio(primaryRatio)
            } secondary: {
                secondary()
            }
            .arrangementViewStyle(.split.axes([.horizontal, .vertical]))
        } else {
            fallbackAdaptiveStack
        }
        #else
        fallbackAdaptiveStack
        #endif
    }

    @ViewBuilder
    private var fallbackAdaptiveStack: some View {
        if horizontalSizeClass == .regular && verticalSizeClass == .regular {
            HStack(alignment: .top, spacing: 20) {
                primary()
                    .frame(maxWidth: .infinity)
                secondary()
                    .frame(maxWidth: .infinity)
            }
        } else {
            VStack(spacing: 16) {
                primary()
                secondary()
            }
        }
    }
}

// MARK: - 2. Fold-Aware Two-Column Grid (`ReservedRegion` `.division`)

/// Queries `GeometryProxy.reservedRegions(kind: .division, options: [.includeInactive])` on every layout pass
/// (never cached, because iPhone Duo delivers reserved regions after the first pass!) so cards never straddle
/// the 40pt center crease (`x: 455...495` on the 951pt inner screen, beside the 84pt trailing vertical rail).
public struct DuoFoldAwareTwoColumnGrid<Item: Identifiable, ItemView: View>: View {
    public var items: [Item]
    public var spacing: CGFloat
    @ViewBuilder public var content: (Item) -> ItemView

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init(
        items: [Item],
        spacing: CGFloat = 14,
        @ViewBuilder content: @escaping (Item) -> ItemView
    ) {
        self.items = items
        self.spacing = spacing
        self.content = content
    }

    private var leftItems: [Item] {
        items.enumerated().compactMap { $0.offset.isMultiple(of: 2) ? $0.element : nil }
    }

    private var rightItems: [Item] {
        items.enumerated().compactMap { !$0.offset.isMultiple(of: 2) ? $0.element : nil }
    }

    public var body: some View {
        #if canImport(SwiftUI, _version: 8.0.85)
        if #available(iOS 27.1, *) {
            GeometryReader { proxy in
                let divisions = proxy.reservedRegions(kind: .division, options: [.includeInactive])
                if let fold = divisions.first, fold.frame.width < fold.frame.height {
                    let leftWidth = max(0, fold.frame.minX)
                    let rightOrigin = fold.frame.maxX
                    let rightWidth = max(0, proxy.size.width - rightOrigin)

                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: spacing) {
                            ForEach(leftItems, content: content)
                        }
                        .frame(width: leftWidth)

                        Spacer()
                            .frame(width: fold.frame.width)

                        VStack(spacing: spacing) {
                            ForEach(rightItems, content: content)
                        }
                        .frame(width: rightWidth)
                    }
                } else {
                    standardGrid
                }
            }
        } else {
            standardGrid
        }
        #else
        standardGrid
        #endif
    }

    @ViewBuilder
    private var standardGrid: some View {
        if horizontalSizeClass == .regular {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: spacing), GridItem(.flexible(), spacing: spacing)], spacing: spacing) {
                ForEach(items, content: content)
            }
        } else {
            LazyVStack(spacing: spacing) {
                ForEach(items, content: content)
            }
        }
    }
}

// MARK: - 3. Hinge Effect & Vertical Bar Helpers (`onHingeChange`)

public extension View {
    /// Observes live `DeviceHinge` updates on iPhone Duo to drive visual dot-matrix shimmer effects
    /// (per Apple HIG: use hinge for effects/interactions, and `ArrangementView`/`ReservedRegion` for layout).
    @ViewBuilder
    func onDuoHingePostureChange(_ handler: @escaping (DuoPostureState, Double) -> Void) -> some View {
        #if canImport(SwiftUI, _version: 8.0.85)
        if #available(iOS 27.1, *) {
            self.onHingeChange { _, newContext in
                guard let hinge = newContext.hinge else { return }
                let deg = hinge.angle.degrees
                switch hinge.status {
                case .closed:
                    handler(.compactOuter, deg)
                case .partiallyOpen:
                    handler(.bookFolded, deg)
                case .fullyOpen:
                    handler(.innerFlat, deg)
                @unknown default:
                    handler(.innerFlat, deg)
                }
            }
        } else {
            self
        }
        #else
        self
        #endif
    }

    /// Configures iPhone Duo's trailing vertical bar compression priority when space is constrained.
    @ViewBuilder
    func duoPreferTabBarInVerticalRail() -> some View {
        #if canImport(SwiftUI, _version: 8.0.85)
        if #available(iOS 27.1, *) {
            self.toolbarVerticalCompressionBehavior(.prefersTabBar)
        } else {
            self
        }
        #else
        self
        #endif
    }
}
