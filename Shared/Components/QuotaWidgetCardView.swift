import SwiftUI

/// Adaptive dot-matrix quota card shared across WidgetKit families and the in-app Widget Studio preview.
/// Designed around iPhone Duo's outer 5.4" compact display and inner 7.6" foldable display (even-column crease alignment).
public struct QuotaDotMatrixCardView: View {
    public enum LayoutScale: Sendable {
        case compactSmall          // systemSmall
        case mediumHorizontal      // systemMedium
        case largeDashboard        // systemLarge / systemExtraLargePortrait
        case duoExtraLargeSplit    // systemExtraLarge (splits cleanly across iPhone Duo's center fold!)
    }

    public var preset: WidgetPreset
    public var snapshots: [AIProvider: ProviderQuotaSnapshot]
    public var scale: LayoutScale
    public var now: Date

    public init(
        preset: WidgetPreset,
        snapshots: [AIProvider: ProviderQuotaSnapshot],
        scale: LayoutScale,
        now: Date = .now
    ) {
        self.preset = preset
        self.snapshots = snapshots
        self.scale = scale
        self.now = now
    }

    private var primarySnap: ProviderQuotaSnapshot {
        snapshots[preset.primaryProvider] ?? .sample(for: preset.primaryProvider, now: now)
    }

    private var secondarySnap: ProviderQuotaSnapshot {
        snapshots[preset.secondaryProvider] ?? .sample(for: preset.secondaryProvider, now: now)
    }

    public var body: some View {
        Group {
            switch scale {
            case .compactSmall:
                smallBody
            case .mediumHorizontal:
                mediumBody
            case .largeDashboard:
                largeBody
            case .duoExtraLargeSplit:
                duoExtraLargeBody
            }
        }
        .foregroundStyle(preset.theme.primaryTextColor)
    }

    // MARK: - Small Widget (1x1)

    private var smallBody: some View {
        let win = primarySnap.fiveHour ?? primarySnap.weekly
        let value = displayPercent(for: win)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                DotMatrixTextView(
                    primarySnap.provider.displayName,
                    dotSize: 2.0,
                    dotSpacing: 0.7,
                    charSpacing: 2.2,
                    style: preset.pixelStyle,
                    activeColor: preset.theme.secondaryAccent,
                    inactiveColor: .clear,
                    showGhostDots: false
                )
                Spacer()
                Text(win?.label ?? "5H")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(preset.theme.activeColor.opacity(0.18), in: Capsule())
                    .foregroundStyle(preset.theme.activeColor)
            }

            Spacer(minLength: 2)

            DotMatrixTextView(
                String(format: "%02d%%", Int(value.rounded())),
                dotSize: 4.4,
                dotSpacing: 1.3,
                charSpacing: 4.0,
                style: preset.pixelStyle,
                activeColor: preset.theme.activeColor,
                inactiveColor: preset.theme.inactiveDotColor,
                showGhostDots: preset.showGhostMatrixDots
            )

            DotMatrixQuotaGridView(
                usedPercent: win?.usedPercent ?? 0,
                elapsedFraction: win?.elapsedWindowFraction(at: now),
                columns: 14,
                rows: 2,
                style: preset.pixelStyle,
                activeColor: preset.theme.activeColor,
                paceMarkerColor: preset.theme.secondaryAccent,
                inactiveColor: preset.theme.inactiveDotColor
            )
            .frame(height: 13)

            HStack {
                Text(preset.showRemainingInsteadOfUsed ? "LEFT" : "USED")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .opacity(0.6)
                Spacer()
                Text("RST \(win?.compactResetCountdown(at: now) ?? "--:--")")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .opacity(0.75)
            }
        }
    }

    // MARK: - Medium Widget (2x1)

    private var mediumBody: some View {
        VStack(spacing: 10) {
            if preset.mode == .dualQuotaAndReset {
                HStack(spacing: 14) {
                    providerColumn(snapshot: primarySnap)
                    Rectangle()
                        .fill(preset.theme.inactiveDotColor)
                        .frame(width: 1)
                    providerColumn(snapshot: secondarySnap)
                }
            } else {
                singleProviderWideRow(snapshot: primarySnap)
                if preset.mode == .quotaWithTimeProgress {
                    VTimerDayPassageMatrixView(date: now, style: preset.pixelStyle, theme: preset.theme)
                }
            }
        }
    }

    // MARK: - Large / ExtraLargePortrait Widget

    private var largeBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                DotMatrixTextView(
                    "AI QUOTA MATRIX",
                    dotSize: 2.1,
                    dotSpacing: 0.7,
                    charSpacing: 2.4,
                    style: preset.pixelStyle,
                    activeColor: preset.theme.secondaryAccent,
                    inactiveColor: .clear,
                    showGhostDots: false
                )
                Spacer()
                Text(now, style: .time)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .opacity(0.7)
            }

            singleProviderWideRow(snapshot: primarySnap)

            Divider().overlay(preset.theme.inactiveDotColor)

            singleProviderWideRow(snapshot: secondarySnap)

            Spacer(minLength: 0)

            Divider().overlay(preset.theme.inactiveDotColor)

            VTimerDayPassageMatrixView(date: now, style: preset.pixelStyle, theme: preset.theme)
        }
    }

    // MARK: - iPhone Duo Inner Wide Split (Even 2-Pane Crease Safe!)

    private var duoExtraLargeBody: some View {
        HStack(spacing: 28) {
            VStack(alignment: .leading, spacing: 10) {
                singleProviderWideRow(snapshot: primarySnap)
                Spacer(minLength: 2)
                VTimerDayPassageMatrixView(date: now, style: preset.pixelStyle, theme: preset.theme)
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 10) {
                singleProviderWideRow(snapshot: secondarySnap)
                Spacer(minLength: 2)
                weeklyResetStrip(primary: primarySnap, secondary: secondarySnap)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Subcomponents

    private func providerColumn(snapshot: ProviderQuotaSnapshot) -> some View {
        let five = snapshot.fiveHour
        let wk = snapshot.weekly
        let mainPct = displayPercent(for: five ?? wk)

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                DotMatrixTextView(
                    snapshot.provider.displayName,
                    dotSize: 1.9,
                    dotSpacing: 0.7,
                    charSpacing: 2.0,
                    style: preset.pixelStyle,
                    activeColor: preset.theme.secondaryAccent,
                    inactiveColor: .clear,
                    showGhostDots: false
                )
                Spacer()
                Text(snapshot.planLabel)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .opacity(0.65)
            }

            HStack(alignment: .bottom, spacing: 6) {
                DotMatrixTextView(
                    String(format: "%02d%%", Int(mainPct.rounded())),
                    dotSize: 3.6,
                    dotSpacing: 1.1,
                    charSpacing: 3.2,
                    style: preset.pixelStyle,
                    activeColor: preset.theme.activeColor,
                    inactiveColor: preset.theme.inactiveDotColor,
                    showGhostDots: preset.showGhostMatrixDots
                )
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("5H \(five?.compactResetCountdown(at: now) ?? "--:--")")
                    Text("WK \(Int((wk?.usedPercent ?? 0).rounded()))%")
                }
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .opacity(0.75)
            }

            DotMatrixQuotaGridView(
                usedPercent: five?.usedPercent ?? 0,
                elapsedFraction: five?.elapsedWindowFraction(at: now),
                columns: 16,
                rows: 2,
                style: preset.pixelStyle,
                activeColor: preset.theme.activeColor,
                paceMarkerColor: preset.theme.secondaryAccent,
                inactiveColor: preset.theme.inactiveDotColor
            )
            .frame(height: 12)
        }
        .frame(maxWidth: .infinity)
    }

    private func singleProviderWideRow(snapshot: ProviderQuotaSnapshot) -> some View {
        let five = snapshot.fiveHour
        let wk = snapshot.weekly
        let fiveVal = displayPercent(for: five)
        let wkVal = displayPercent(for: wk)

        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Label(snapshot.provider.displayName, systemImage: snapshot.provider.symbolName)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(preset.theme.secondaryAccent)
                Text("· \(snapshot.planLabel)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .opacity(0.65)
                Spacer()
                if let pace = five?.paceDeltaPercent(at: now) {
                    Text(pace > 8 ? "PACE +\(Int(pace))%" : "ON TRACK")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background((pace > 8 ? Color.orange : Color.green).opacity(0.2), in: Capsule())
                        .foregroundStyle(pace > 8 ? Color.orange : preset.theme.secondaryAccent)
                }
            }

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("5H WINDOW · RST \(five?.compactResetCountdown(at: now) ?? "--:--")")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .opacity(0.65)
                    DotMatrixTextView(
                        String(format: "%02d%%", Int(fiveVal.rounded())),
                        dotSize: 3.6,
                        dotSpacing: 1.1,
                        charSpacing: 3.2,
                        style: preset.pixelStyle,
                        activeColor: preset.theme.activeColor,
                        inactiveColor: preset.theme.inactiveDotColor,
                        showGhostDots: preset.showGhostMatrixDots
                    )
                }

                DotMatrixQuotaGridView(
                    usedPercent: five?.usedPercent ?? 0,
                    elapsedFraction: five?.elapsedWindowFraction(at: now),
                    columns: 18,
                    rows: 3,
                    style: preset.pixelStyle,
                    activeColor: preset.theme.activeColor,
                    paceMarkerColor: preset.theme.secondaryAccent,
                    inactiveColor: preset.theme.inactiveDotColor
                )
                .frame(height: 22)

                VStack(alignment: .trailing, spacing: 4) {
                    Text("WEEKLY")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .opacity(0.65)
                    DotMatrixTextView(
                        String(format: "%02d%%", Int(wkVal.rounded())),
                        dotSize: 2.8,
                        dotSpacing: 0.9,
                        charSpacing: 2.6,
                        style: preset.pixelStyle,
                        activeColor: preset.theme.secondaryAccent,
                        inactiveColor: preset.theme.inactiveDotColor,
                        showGhostDots: preset.showGhostMatrixDots
                    )
                }
            }
        }
    }

    private func weeklyResetStrip(primary: ProviderQuotaSnapshot, secondary: ProviderQuotaSnapshot) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(primary.provider.displayName) WK RESET")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .opacity(0.6)
                DotMatrixTextView(
                    primary.weekly?.compactResetCountdown(at: now) ?? "--:--",
                    dotSize: 2.3,
                    dotSpacing: 0.8,
                    charSpacing: 2.4,
                    style: preset.pixelStyle,
                    activeColor: preset.theme.secondaryAccent,
                    inactiveColor: preset.theme.inactiveDotColor,
                    showGhostDots: true
                )
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(secondary.provider.displayName) WK RESET")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .opacity(0.6)
                DotMatrixTextView(
                    secondary.weekly?.compactResetCountdown(at: now) ?? "--:--",
                    dotSize: 2.3,
                    dotSpacing: 0.8,
                    charSpacing: 2.4,
                    style: preset.pixelStyle,
                    activeColor: preset.theme.secondaryAccent,
                    inactiveColor: preset.theme.inactiveDotColor,
                    showGhostDots: true
                )
            }
        }
    }

    private func displayPercent(for window: QuotaWindow?) -> Double {
        guard let window else { return 0 }
        return preset.showRemainingInsteadOfUsed ? window.remainingPercent : window.usedPercent
    }
}
