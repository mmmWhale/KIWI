import SwiftUI

// MARK: - Per-Platform Quota Configuration (Live Preview of Standalone Card + 5H & Weekly Usage Sliders)

struct QuotaConfigView: View {
    @EnvironmentObject private var store: KIWIStore
    @State private var isSyncing = false
    @State private var showAddPlatformSheet = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("独立平台额度控件")
                            .font(KIWIDesignTokens.pageTitleFont)
                            .foregroundStyle(.white)
                        Text("开启的平台将作为独立卡片显示在主页，也可在桌面单独添加对应平台小组件")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.56))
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
                        Text(isSyncing ? "同步中..." : "立即同步")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7.5)
                            .background(Capsule().fill(Color.white))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }

                // Bridge URL Card
                KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        KIWIHeaderBadge(title: "局域网自动同步桥接", icon: "link.icloud.fill", theme: store.theme)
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

                // Individual Platform Cards with Live Standalone Widget Preview
                ForEach($store.quotaAccounts) { $account in
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 18) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text(account.platform.displayName)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("在主页显示")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.5))
                                Toggle("", isOn: $account.isEnabled)
                                    .labelsHidden()
                                    .tint(account.platform.brandColor)
                                    .onChange(of: account.isEnabled) { _, _ in
                                        store.saveAndReloadWidgets()
                                    }
                            }

                            // Exact 1:1 Standalone Card Preview
                            SinglePlatformQuotaView(account: account, theme: store.theme, size: .medium)
                                .frame(height: 82)
                                .padding(16)
                                .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.04)))

                            // 5H Remaining % Slider (Color changes automatically: Green/Cyan -> Amber -> Orange-Red!)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("左侧 5H 剩余额度 (低余量自动变橙红色)")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.white.opacity(0.7))
                                    Spacer()
                                    Text("\(account.remainingPercentInt)%")
                                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(KIWIQuotaColor.color(forRemaining: account.remainingFraction, theme: store.theme))
                                }
                                Slider(
                                    value: Binding(
                                        get: { max(0, account.totalLimit - account.usedValue) },
                                        set: { remain in account.usedValue = max(0, account.totalLimit - remain); store.saveAndReloadWidgets() }
                                    ),
                                    in: 0...max(1, account.totalLimit),
                                    step: 1
                                )
                                .tint(KIWIQuotaColor.color(forRemaining: account.remainingFraction, theme: store.theme))
                            }

                            // Weekly Remaining % Slider
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("右侧周剩余额度 (铺满圆点矩阵)")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.white.opacity(0.7))
                                    Spacer()
                                    Text("\(account.weeklyRemainingPercentInt)%")
                                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(KIWIQuotaColor.color(forRemaining: account.weeklyRemainingFraction, theme: store.theme))
                                }
                                Slider(
                                    value: Binding(
                                        get: { max(0, account.weeklyTotalLimit - account.weeklyUsedValue) },
                                        set: { remain in account.weeklyUsedValue = max(0, account.weeklyTotalLimit - remain); store.saveAndReloadWidgets() }
                                    ),
                                    in: 0...max(1, account.weeklyTotalLimit),
                                    step: 1
                                )
                                .tint(KIWIQuotaColor.color(forRemaining: account.weeklyRemainingFraction, theme: store.theme))
                            }
                        }
                    }
                }

                Button {
                    showAddPlatformSheet = true
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text("添加更多独立平台控件")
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
                                            usedValue: 25,
                                            totalLimit: 100,
                                            resetDate: Date().addingTimeInterval(4 * 3600),
                                            weeklyUsedValue: 34,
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
                        .navigationTitle("新增平台控件")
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
