import SwiftUI

public struct QuotaDashboardView: View {
    @Bindable var model: DuoAppModel
    @State private var focusedProvider: AIProvider = .codex
    @State private var activeAuthProvider: AIProvider?

    public init(model: DuoAppModel) {
        self.model = model
    }

    public var body: some View {
        NavigationStack {
            DuoSplitContainer(primaryRatio: 0.48) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        duoPostureHeader
                        ForEach(AIProvider.allCases) { provider in
                            providerSummaryCard(provider)
                                .onTapGesture {
                                    withAnimation(.snappy) {
                                        focusedProvider = provider
                                    }
                                }
                        }
                    }
                    .padding(16)
                }
            } secondary: {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        deepProviderInspector(focusedProvider)
                        vTimerFusionPanel
                    }
                    .padding(16)
                }
            }
            .background(Color(red: 0.04, green: 0.04, blue: 0.05).ignoresSafeArea())
            .navigationTitle("AI 点阵额度")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Every ToolbarItem uses Label(title, systemImage:) so iPhone Duo places it in the trailing vertical rail!
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await model.refreshAllProviders() }
                    } label: {
                        Label("刷新额度", systemImage: model.isRefreshing ? "hourglass" : "arrow.clockwise")
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button {
                        activeAuthProvider = focusedProvider
                    } label: {
                        Label("账号授权", systemImage: "person.badge.key.fill")
                    }
                }
            }
            .sheet(item: $activeAuthProvider) { provider in
                ProviderAuthSheet(model: model, provider: provider)
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Posture & Sync Status Strip

    private var duoPostureHeader: some View {
        HStack(spacing: 10) {
            DotMatrixTextView(
                "DUO MATRIX",
                dotSize: 2.2,
                dotSpacing: 0.8,
                charSpacing: 2.5,
                style: model.selectedPreset.pixelStyle,
                activeColor: model.selectedPreset.theme.activeColor,
                inactiveColor: .clear,
                showGhostDots: false
            )
            Spacer()
            Text("\(model.posture.rawValue) · \(Int(model.hingeDegrees))°")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Provider Summary Card

    private func providerSummaryCard(_ provider: AIProvider) -> some View {
        let snap = model.snapshots[provider] ?? .sample(for: provider)
        let cred = model.credentials[provider] ?? ProviderCredential(provider: provider)
        let isSelected = (focusedProvider == provider)
        let theme = model.selectedPreset.theme

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(provider.displayName, systemImage: provider.symbolName)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(isSelected ? theme.activeColor : .white)
                Text("· \(snap.planLabel)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    activeAuthProvider = provider
                } label: {
                    Text(cred.mode.title)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("5H 滚动窗口")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                    DotMatrixTextView(
                        String(format: "%02d%%", Int((snap.fiveHour?.usedPercent ?? 0).rounded())),
                        dotSize: 4.0,
                        dotSpacing: 1.2,
                        charSpacing: 3.6,
                        style: model.selectedPreset.pixelStyle,
                        activeColor: theme.activeColor,
                        inactiveColor: Color.white.opacity(0.08),
                        showGhostDots: true
                    )
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("WEEKLY 周额度")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                    DotMatrixTextView(
                        String(format: "%02d%%", Int((snap.weekly?.usedPercent ?? 0).rounded())),
                        dotSize: 3.2,
                        dotSpacing: 1.0,
                        charSpacing: 3.0,
                        style: model.selectedPreset.pixelStyle,
                        activeColor: theme.secondaryAccent,
                        inactiveColor: Color.white.opacity(0.08),
                        showGhostDots: true
                    )
                }
            }

            DotMatrixQuotaGridView(
                usedPercent: snap.fiveHour?.usedPercent ?? 0,
                elapsedFraction: snap.fiveHour?.elapsedWindowFraction(),
                columns: 24,
                rows: 2,
                style: model.selectedPreset.pixelStyle,
                activeColor: theme.activeColor,
                paceMarkerColor: .white,
                inactiveColor: Color.white.opacity(0.09)
            )
            .frame(height: 14)

            HStack {
                Text("5H 重置倒计时: \(snap.fiveHour?.compactResetCountdown() ?? "--:--")")
                Spacer()
                Text("周重置: \(snap.weekly?.compactResetCountdown() ?? "--:--")")
            }
            .font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(isSelected ? 0.08 : 0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(isSelected ? theme.activeColor.opacity(0.75) : Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    // MARK: - Secondary Pane: Deep 5h / Weekly Pacing Inspector

    private func deepProviderInspector(_ provider: AIProvider) -> some View {
        let snap = model.snapshots[provider] ?? .sample(for: provider)
        let theme = model.selectedPreset.theme

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(provider.displayName) · 深度点阵速率分析")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                    Text(provider.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let resets = snap.bankedResets {
                    Text("重置券 ×\(resets)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(theme.activeColor.opacity(0.2), in: Capsule())
                        .foregroundStyle(theme.activeColor)
                }
            }

            // 60-dot 5-Hour Matrix (1 dot = 5 minutes of the 300-minute rolling window)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("5H 窗口 60 点阵 (每格代表 5 分钟 · 亮白点为窗口时间进度)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                DotMatrixQuotaGridView(
                    usedPercent: snap.fiveHour?.usedPercent ?? 0,
                    elapsedFraction: snap.fiveHour?.elapsedWindowFraction(),
                    columns: 20,
                    rows: 3,
                    style: model.selectedPreset.pixelStyle,
                    activeColor: theme.activeColor,
                    paceMarkerColor: .white,
                    inactiveColor: Color.white.opacity(0.09)
                )
                .frame(height: 30)
            }

            // Reset Countdown in Large Dot-Matrix Digits
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("5H RESET COUNTDOWN")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                    DotMatrixTextView(
                        snap.fiveHour?.compactResetCountdown() ?? "00:00",
                        dotSize: 3.8,
                        dotSpacing: 1.1,
                        charSpacing: 3.4,
                        style: model.selectedPreset.pixelStyle,
                        activeColor: .white,
                        inactiveColor: Color.white.opacity(0.08),
                        showGhostDots: true
                    )
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("7D WEEKLY RESET")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                    DotMatrixTextView(
                        snap.weekly?.compactResetCountdown() ?? "0D00H",
                        dotSize: 3.4,
                        dotSpacing: 1.0,
                        charSpacing: 3.0,
                        style: model.selectedPreset.pixelStyle,
                        activeColor: theme.secondaryAccent,
                        inactiveColor: Color.white.opacity(0.08),
                        showGhostDots: true
                    )
                }
            }

            if let err = snap.errorMessage {
                Text(err)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.orange)
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
    }

    // MARK: - vTimer Time-Passage Fusion Card

    private var vTimerFusionPanel: some View {
        let now = Date()
        let cal = Calendar.current
        let weekday = cal.component(.weekday, from: now)
        let normalizedDay = ((weekday + 5) % 7) + 1 // Mon=1...Sun=7
        let weekPct = Double(normalizedDay) / 7.0 * 100.0

        return VStack(alignment: .leading, spacing: 12) {
            Text("vTimer 时间感知 · 今日与本周流逝点阵")
                .font(.system(size: 13, weight: .bold, design: .monospaced))

            VTimerDayPassageMatrixView(
                date: now,
                style: model.selectedPreset.pixelStyle,
                theme: model.selectedPreset.theme
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("WEEK PASSAGE (\(normalizedDay)/7 DAYS)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(weekPct.rounded()))%")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                }
                DotMatrixQuotaGridView(
                    usedPercent: weekPct,
                    columns: 14,
                    rows: 2,
                    style: model.selectedPreset.pixelStyle,
                    activeColor: model.selectedPreset.theme.activeColor.opacity(0.85),
                    paceMarkerColor: .white,
                    inactiveColor: Color.white.opacity(0.09)
                )
                .frame(height: 14)
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 18))
    }
}
