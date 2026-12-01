import SwiftUI

// MARK: - Real AI Quota Integration Studio (Keychain Credentials · Live API Test · LAN Bridge · URL Push)

struct QuotaConfigView: View {
    @EnvironmentObject private var store: KIWIStore
    @State private var isSyncingAll = false
    @State private var testingAccountID: UUID? = nil
    @State private var showAddPlatformSheet = false
    @State private var tokenDrafts: [UUID: String] = [:]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                headerSection

                bridgeConfigCard

                multiPlatformPreviewCard

                ForEach($store.quotaAccounts) { $account in
                    platformCredentialCard(account: $account)
                }

                addPlatformButton

                Spacer(minLength: 96)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }
        .onAppear {
            loadExistingTokens()
        }
    }

    private func loadExistingTokens() {
        var map: [UUID: String] = [:]
        for acc in store.quotaAccounts {
            map[acc.id] = KeychainVault.loadToken(for: acc.id)
        }
        tokenDrafts = map
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("AI 真实配额接入")
                    .font(KIWIDesignTokens.pageTitleFont)
                    .foregroundStyle(.white)
                Text("未接入时诚实显示 --%，支持官方 OAuth/API Key 直连、电脑端 Bridge 与快捷指令推送")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.58))
            }
            Spacer()
            Button {
                Task {
                    isSyncingAll = true
                    store.quotaAccounts = await QuotaMonitorService.refreshAccounts(
                        existing: store.quotaAccounts,
                        bridgeURLString: store.quotaBridgeURL
                    )
                    store.saveAndReloadWidgets()
                    isSyncingAll = false
                }
            } label: {
                Text(isSyncingAll ? "拉取中..." : "全部同步")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7.5)
                    .background(Capsule().fill(Color.white))
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Desktop LAN / Tunnel Bridge Card (`Scripts/kiwi_quota_bridge.py`)

    private var bridgeConfigCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                KIWIHeaderBadge(
                    title: "电脑端 CLI 实时桥接 (Antigravity / Codex / Claude)",
                    icon: "link.icloud.fill",
                    theme: store.theme,
                    trailingLabel: store.quotaBridgeURL.isEmpty ? "未填写" : "已配置"
                )

                Text("在 Mac / Windows 运行 `python Scripts/kiwi_quota_bridge.py --port 8765`，自动读取本机 Antigravity 会话、`~/.codex/auth.json` 与 `~/.claude/.credentials.json` 真实配额：")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.58))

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

                Text("快捷指令 / Webhook 推送协议：kiwi://update-quota?platform=antigravity&fiveHourRemaining=78&weeklyRemaining=81")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.42))
            }
        }
    }

    // MARK: - Live Multi-Platform Preview

    private var multiPlatformPreviewCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("多平台同屏单控件实时预览")
                        .font(KIWIDesignTokens.sectionTitleFont)
                        .foregroundStyle(.white)
                    Spacer()
                    Toggle("主页同屏聚合", isOn: Binding(
                        get: { store.theme.combinePlatformsInOneCard },
                        set: { store.theme.combinePlatformsInOneCard = $0; store.saveAndReloadWidgets() }
                    ))
                    .font(.system(size: 11.5))
                    .tint(store.theme.accent.primaryColor)
                }

                MultiPlatformQuotaCardView(
                    accounts: store.quotaAccounts,
                    theme: store.theme,
                    size: .large
                )
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.04)))
            }
        }
    }

    // MARK: - Per-Platform Real Connection & Keychain Credential Card

    private func platformCredentialCard(account: Binding<AIQuotaAccount>) -> some View {
        let acc = account.wrappedValue
        let isTesting = (testingAccountID == acc.id)

        return KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 18) {
            VStack(alignment: .leading, spacing: 13) {
                // Header + Sync Status Pill + Enable Toggle
                HStack(spacing: 8) {
                    Text(acc.platform.displayName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)

                    Text(acc.syncState.labelCN)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(
                                acc.syncState == .live
                                    ? Color.white.opacity(0.18)
                                    : Color.white.opacity(0.07)
                            )
                        )
                        .foregroundStyle(acc.syncState == .live ? .white : .white.opacity(0.55))

                    Spacer()

                    Toggle("", isOn: account.isEnabled)
                        .labelsHidden()
                        .tint(store.theme.accent.primaryColor)
                        .onChange(of: acc.isEnabled) { _, _ in
                            store.saveAndReloadWidgets()
                        }
                }

                // Exact 1:1 Standalone Card Preview (`--%` when unconfigured, real % when live!)
                SinglePlatformQuotaView(account: acc, theme: store.theme, size: .medium)
                    .frame(height: 76)
                    .padding(15)
                    .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.04)))

                // Connection Mode Picker
                HStack {
                    Text("接入方式")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.68))
                    Spacer()
                    Picker("接入方式", selection: account.connectionMode) {
                        ForEach(QuotaConnectionMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(.white)
                    .onChange(of: acc.connectionMode) { _, _ in
                        store.saveAndReloadWidgets()
                    }
                }

                // Mode-Specific Real Credential Inputs
                switch acc.connectionMode {
                case .directAPI:
                    VStack(alignment: .leading, spacing: 6) {
                        Text(acc.platform.credentialGuide)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.52))

                        SecureField(
                            "粘贴 \(acc.platform.displayName) OAuth Token / API Key（存入系统 Keychain）",
                            text: Binding(
                                get: { tokenDrafts[acc.id] ?? "" },
                                set: { newVal in
                                    tokenDrafts[acc.id] = newVal
                                    KeychainVault.saveToken(newVal, for: acc.id)
                                    account.wrappedValue.apiKeyHint = newVal.isEmpty ? "" : "••••\(newVal.suffix(4))"
                                    store.saveAndReloadWidgets()
                                }
                            )
                        )
                        .font(.system(size: 12, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))
                    }

                case .customEndpoint:
                    VStack(alignment: .leading, spacing: 8) {
                        TextField(
                            "自定义配额 JSON URL (返回 fiveHourUsed / weeklyUsed)",
                            text: account.endpointURL
                        )
                        .font(.system(size: 12, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

                        SecureField(
                            "可选 Bearer Token（存入 Keychain）",
                            text: Binding(
                                get: { tokenDrafts[acc.id] ?? "" },
                                set: { newVal in
                                    tokenDrafts[acc.id] = newVal
                                    KeychainVault.saveToken(newVal, for: acc.id)
                                }
                            )
                        )
                        .font(.system(size: 12, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))
                    }

                case .lanBridge:
                    Text("将通过上方配置的电脑端 Bridge URL 自动拉取 \(acc.platform.displayName) 实时窗口配额。")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))

                case .manualOrPush:
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text("手动校准 5H 剩余百分比")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.7))
                                Spacer()
                                Text("\(acc.hasRealData ? acc.remainingPercentInt : 0)%")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            }
                            Slider(
                                value: Binding(
                                    get: { acc.hasRealData ? max(0, acc.totalLimit - acc.usedValue) : 50 },
                                    set: { remain in
                                        account.wrappedValue.totalLimit = 100
                                        account.wrappedValue.usedValue = max(0, 100 - remain)
                                        account.wrappedValue.syncState = .manual
                                        account.wrappedValue.lastSyncMessage = "已手动校准配额"
                                        store.saveAndReloadWidgets()
                                    }
                                ),
                                in: 0...100,
                                step: 1
                            )
                            .tint(.white)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text("手动校准 WK 周剩余百分比")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.7))
                                Spacer()
                                Text("WK \(acc.hasRealData ? acc.weeklyRemainingPercentInt : 0)%")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            }
                            Slider(
                                value: Binding(
                                    get: { acc.hasRealData ? max(0, acc.weeklyTotalLimit - acc.weeklyUsedValue) : 50 },
                                    set: { remain in
                                        account.wrappedValue.weeklyTotalLimit = 100
                                        account.wrappedValue.weeklyUsedValue = max(0, 100 - remain)
                                        account.wrappedValue.syncState = .manual
                                        account.wrappedValue.lastSyncMessage = "已手动校准配额"
                                        store.saveAndReloadWidgets()
                                    }
                                ),
                                in: 0...100,
                                step: 1
                            )
                            .tint(store.theme.accent.primaryColor)
                        }
                    }
                }

                // Live Diagnostic Footer + One-Tap Test Sync Button
                HStack {
                    Text(acc.lastSyncMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.54))
                        .lineLimit(2)

                    Spacer()

                    if acc.connectionMode != .manualOrPush {
                        Button {
                            Task {
                                testingAccountID = acc.id
                                let (synced, _) = await QuotaMonitorService.syncSingleAccount(
                                    acc,
                                    bridgeURLString: store.quotaBridgeURL
                                )
                                account.wrappedValue = synced
                                store.saveAndReloadWidgets()
                                testingAccountID = nil
                            }
                        } label: {
                            Text(isTesting ? "请求中..." : "测试连接并拉取")
                                .font(.system(size: 11.5, weight: .semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6.5)
                                .background(Capsule().fill(Color.white.opacity(0.14)))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var addPlatformButton: some View {
        Button {
            showAddPlatformSheet = true
        } label: {
            HStack {
                Image(systemName: "plus.circle.fill")
                Text("添加更多 AI 平台配额控件")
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
                                    planLabel: "API / OAuth",
                                    connectionMode: platform == .antigravity ? .lanBridge : .directAPI,
                                    syncState: .unconfigured
                                )
                            )
                            store.saveAndReloadWidgets()
                            showAddPlatformSheet = false
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: platform.symbolName)
                                    .foregroundStyle(platform.brandColor)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(platform.displayName)
                                        .foregroundStyle(.white)
                                    Text(platform.credentialGuide)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.white.opacity(0.5))
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
                .navigationTitle("新增 AI 平台接入")
                .preferredColorScheme(.dark)
            }
            .presentationDetents([.medium])
        }
    }
}
