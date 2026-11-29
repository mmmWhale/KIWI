import SwiftUI

// MARK: - AI Quota Hub (Codex / Antigravity / Claude Code / Cursor / OpenRouter / DeepSeek)

struct QuotaConfigView: View {
    @EnvironmentObject private var store: KIWIStore
    @State private var isSyncing = false
    @State private var showAddPlatformSheet = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("AI 额度监控中心")
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text("管理 Antigravity、OpenAI Codex、Claude 等额度状态")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.65))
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
                                Image(systemName: "bolt.horizontal.fill")
                            }
                            Text("立即同步")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(store.theme.accent.primaryColor))
                        .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }

                // Bridge URL Card (Syncs Desktop Antigravity & Codex CLI)
                KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 15) {
                    VStack(alignment: .leading, spacing: 8) {
                        KIWIHeaderBadge(
                            title: "DESKTOP QUOTA BRIDGE (LAN / JSON)",
                            icon: "link.icloud.fill",
                            theme: store.theme,
                            trailingText: "OPTIONAL"
                        )
                        Text("在电脑运行仓库内的 `Scripts/kiwi_quota_bridge.py`，即可自动拉取本地 Antigravity 与 Codex CLI 实时窗口额度：")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.72))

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

                // Individual Quota Accounts
                ForEach($store.quotaAccounts) { $account in
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 24, padding: 15) {
                        VStack(alignment: .leading, spacing: 11) {
                            HStack {
                                Image(systemName: account.platform.symbolName)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(account.platform.brandColor)
                                Text(account.platform.displayName)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.white)
                                Text(account.planLabel)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.white.opacity(0.09)))
                                    .foregroundStyle(.white.opacity(0.75))
                                Spacer()
                                Toggle("", isOn: $account.isEnabled)
                                    .labelsHidden()
                                    .tint(account.platform.brandColor)
                                    .onChange(of: account.isEnabled) { _, _ in
                                        store.saveAndReloadWidgets()
                                    }
                            }

                            KIWIProgressBar(
                                progress: account.remainingFraction,
                                theme: store.theme,
                                tint: account.platform.brandColor,
                                height: 8,
                                segments: 22
                            )

                            HStack {
                                Text("已用: \(Int(account.usedValue))\(account.unit) / 总额: \(Int(account.totalLimit))\(account.unit)")
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.75))
                                Spacer()
                                Text("剩余 \(account.remainingPercentInt)% · 重置 \(account.formattedResetCountdown())")
                                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(account.platform.brandColor)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("手动快捷校准已用额度")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.white.opacity(0.52))
                                Slider(
                                    value: Binding(
                                        get: { account.usedValue },
                                        set: { newVal in
                                            account.usedValue = newVal
                                            store.saveAndReloadWidgets()
                                        }
                                    ),
                                    in: 0...max(1, account.totalLimit),
                                    step: 1
                                )
                                .tint(account.platform.brandColor)
                            }

                            if account.platform == .openRouter || account.platform == .deepSeek {
                                SecureField("API Key (自动拉取实时余额)", text: $account.apiKeyHint)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .padding(8)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
                                    .onSubmit { store.saveAndReloadWidgets() }
                            }
                        }
                    }
                }

                // Add More Platforms Button
                Button {
                    showAddPlatformSheet = true
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                        Text("添加更多 AI 平台监控 (OpenRouter / DeepSeek 等)")
                            .font(.system(size: 13, weight: .bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.08)))
                    .foregroundStyle(store.theme.accent.primaryColor)
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $showAddPlatformSheet) {
                    addPlatformSheetView
                        .presentationDetents([.medium])
                }

                Spacer(minLength: 95)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
    }

    private var addPlatformSheetView: some View {
        NavigationStack {
            List {
                ForEach(AIQuotaPlatform.allCases) { platform in
                    Button {
                        let newAcc = AIQuotaAccount(
                            platform: platform,
                            planLabel: "API / Pro",
                            usedValue: 25,
                            totalLimit: 100,
                            unit: "%",
                            resetDate: Date().addingTimeInterval(4 * 3600),
                            secondaryLabel: platform.displayName
                        )
                        store.quotaAccounts.append(newAcc)
                        store.saveAndReloadWidgets()
                        showAddPlatformSheet = false
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: platform.symbolName)
                                .foregroundStyle(platform.brandColor)
                                .frame(width: 26)
                            Text(platform.displayName)
                                .foregroundStyle(.white)
                            Spacer()
                            Image(systemName: "plus")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("新增 AI 平台额度")
            .preferredColorScheme(.dark)
        }
    }
}
