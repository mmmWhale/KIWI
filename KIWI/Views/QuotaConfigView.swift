import SwiftUI

// MARK: - Dual-Window Quota Configuration Hub (5H Window + 7D Weekly Quota)

struct QuotaConfigView: View {
    @EnvironmentObject private var store: KIWIStore
    @State private var isSyncing = false
    @State private var showAddPlatformSheet = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("5H & 周额度配置")
                            .font(.system(size: 21, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("同步或校准 Antigravity、OpenAI Codex 等双窗口额度")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.60))
                    }
                    Spacer()
                    Button {
                        Task {
                            isSyncing = true
                            store.quotaAccounts = await QuotaMonitorService.refreshAccounts(
                                existing: store.quotaAccounts,
                                bridgeURLString: store.quotaBridgeURL
                            )
                            store.saveAndReloadWidgets()
                            isSyncing = false
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if isSyncing {
                                ProgressView().tint(.black).scaleEffect(0.75)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                            }
                            Text("立即同步")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white))
                        .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }

                // Bridge URL Card
                KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        KIWIHeaderBadge(
                            title: "局域网双额度桥接 (5H + WEEKLY)",
                            icon: "link.icloud.fill",
                            theme: store.theme
                        )
                        Text("运行 `Scripts/kiwi_quota_bridge.py` 可自动推送桌面 Antigravity 与 Codex 的 5H 及周额度：")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.68))

                        TextField(
                            "http://192.168.1.100:8765/api/v1/quota",
                            text: Binding(
                                get: { store.quotaBridgeURL },
                                set: { store.quotaBridgeURL = $0; store.saveAndReloadWidgets() }
                            )
                        )
                        .font(.system(size: 12, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))
                    }
                }

                // Per-Account 5H + Weekly Controls
                ForEach($store.quotaAccounts) { $account in
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 18) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Image(systemName: account.platform.symbolName)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(account.platform.brandColor)
                                Text(account.platform.displayName)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(account.planLabel)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Capsule().fill(Color.white.opacity(0.08)))
                                    .foregroundStyle(.white.opacity(0.70))
                                Spacer()
                                Toggle("", isOn: $account.isEnabled)
                                    .labelsHidden()
                                    .tint(store.theme.accent.primaryColor)
                                    .onChange(of: account.isEnabled) { _, _ in
                                        store.saveAndReloadWidgets()
                                    }
                            }

                            // 5H Window Calibration
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("5H 窗口余量: \(account.remainingPercentInt)%")
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(store.theme.accent.primaryColor)
                                    Spacer()
                                    Text("重置倒计时 \(account.formattedResetCountdown())")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.5))
                                }
                                KIWIProgressBar(progress: account.remainingFraction, theme: store.theme, height: 11, segments: 20, matrixRows: 3)
                                Slider(
                                    value: Binding(
                                        get: { account.usedValue },
                                        set: { account.usedValue = $0; store.saveAndReloadWidgets() }
                                    ),
                                    in: 0...max(1, account.totalLimit),
                                    step: 1
                                )
                                .tint(store.theme.accent.primaryColor)
                            }

                            Divider().overlay(Color.white.opacity(0.08))

                            // 7D Weekly Quota Calibration
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("7D 周额度余量: \(account.weeklyRemainingPercentInt)%")
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.9))
                                    Spacer()
                                    Text("周重置 \(account.formattedWeeklyResetCountdown())")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.5))
                                }
                                KIWIProgressBar(
                                    progress: account.weeklyRemainingFraction,
                                    theme: store.theme,
                                    tint: store.theme.accent.secondaryColor,
                                    height: 10,
                                    segments: 20,
                                    matrixRows: 2
                                )
                                Slider(
                                    value: Binding(
                                        get: { account.weeklyUsedValue },
                                        set: { account.weeklyUsedValue = $0; store.saveAndReloadWidgets() }
                                    ),
                                    in: 0...max(1, account.weeklyTotalLimit),
                                    step: 1
                                )
                                .tint(.white)
                            }
                        }
                    }
                }

                Button {
                    showAddPlatformSheet = true
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text("添加更多 AI 平台监控")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.08)))
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $showAddPlatformSheet) {
                    NavigationStack {
                        List {
                            ForEach(AIQuotaPlatform.allCases) { platform in
                                Button {
                                    store.quotaAccounts.append(
                                        AIQuotaAccount(
                                            platform: platform,
                                            planLabel: "Pro",
                                            usedValue: 24,
                                            totalLimit: 100,
                                            resetDate: Date().addingTimeInterval(4 * 3600),
                                            weeklyUsedValue: 30,
                                            weeklyTotalLimit: 100,
                                            secondaryLabel: platform.displayName
                                        )
                                    )
                                    store.saveAndReloadWidgets()
                                    showAddPlatformSheet = false
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: platform.symbolName)
                                            .foregroundStyle(platform.brandColor)
                                        Text(platform.displayName)
                                            .foregroundStyle(.white)
                                    }
                                }
                            }
                        }
                        .navigationTitle("新增 AI 平台")
                        .preferredColorScheme(.dark)
                    }
                    .presentationDetents([.medium])
                }

                Spacer(minLength: 96)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }
}
