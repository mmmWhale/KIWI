import SwiftUI

// MARK: - Real AI Quota Integration Studio (Direct Cloud HTTPS APIs + Secure Non-LAN Encrypted Relay)

struct QuotaConfigView: View {
    @EnvironmentObject private var store: KIWIStore
    @State private var isSyncingAll = false
    @State private var isTestingRelay = false
    @State private var relayTestMessage: String = ""
    @State private var testingAccountID: UUID? = nil
    @State private var showAddPlatformSheet = false

    @State private var tokenDrafts: [UUID: String] = [:]
    @State private var customTokenDrafts: [UUID: String] = [:]
    @State private var customEndpointHosts: [UUID: String] = [:]
    @State private var relayTokenDraft: String = ""
    @State private var relayE2EKeyDraft: String = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                headerSection

                if !KIWIStore.isAppGroupContainerAvailable {
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 20, padding: 13) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .font(.system(size: 13))
                            Text("未检测到共享 App Group（\(KIWIStore.appGroupID)）。若使用免费个人 Apple ID 签名，主应用修改的天气与额度将无法同步到桌面小组件，请在 Xcode Signing & Capabilities 为主应用与 KIWIWidgets 开启同一 App Group。")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.82))
                        }
                    }
                }

                secureRemoteRelayCard

                multiPlatformPreviewCard

                ForEach($store.quotaAccounts) { $account in
                    platformCredentialCard(account: $account)
                }

                addPlatformButton

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
        }
        .onAppear {
            loadExistingSecrets()
        }
    }

    private func loadExistingSecrets() {
        var map: [UUID: String] = [:]
        var customMap: [UUID: String] = [:]
        var hostMap: [UUID: String] = [:]
        for acc in store.quotaAccounts {
            map[acc.id] = KeychainVault.loadToken(for: acc.id)
            customMap[acc.id] = KeychainVault.loadCustomEndpointToken(for: acc.id)
            hostMap[acc.id] = URL(string: acc.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() ?? ""
        }
        tokenDrafts = map
        customTokenDrafts = customMap
        customEndpointHosts = hostMap
        relayTokenDraft = KeychainVault.loadSecret(forKey: KeychainVault.remoteRelayTokenKey)
        relayE2EKeyDraft = KeychainVault.loadSecret(forKey: KeychainVault.remoteRelayE2EKey)
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("AI 真实配额接入")
                    .font(KIWIDesignTokens.pageTitleFont)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("支持 5G 非局域网加密云中继（私有 Gist / HTTPS 隧道）与官方 API 直连")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Button {
                let requestedAccounts = store.quotaAccounts
                let requestedBridgeURL = store.quotaBridgeURL
                Task { @MainActor in
                    isSyncingAll = true
                    let refreshed = await QuotaMonitorService.refreshAccounts(
                        existing: requestedAccounts,
                        bridgeURLString: requestedBridgeURL
                    )
                    store.applyRefreshedRuntimeData(
                        refreshedQuotas: refreshed,
                        requestedBridgeURL: requestedBridgeURL
                    )
                    isSyncingAll = false
                }
            } label: {
                Text(isSyncingAll ? "同步中" : "全部同步")
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7.5)
                    .background(Capsule().fill(Color.white))
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Secure Non-LAN Encrypted Cloud Relay & LAN Bridge Card

    private var secureRemoteRelayCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                KIWIHeaderBadge(
                    title: "安全远程中继（非局域网 5G 可用）",
                    icon: "lock.shield.fill",
                    theme: store.theme,
                    trailingLabel: store.quotaBridgeURL.isEmpty ? "未配置" : (QuotaMonitorService.isNonLANAddress(store.quotaBridgeURL) ? "远程加密" : "局域网")
                )

                Text("支持三种安全模式：① 零端口私有 GitHub Gist（填 `gist://<GIST_ID>`）；② Cloudflare Worker / Tailscale HTTPS 中继（公网强制 HTTPS，自动拦截明文 HTTP）；③ 局域网 Bridge。可开启 AES-256-GCM 端到端加密。")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.58))

                TextField(
                    "gist://<私有GistID> 或 https://your-relay.workers.dev/api/v1/quota",
                    text: Binding(
                        get: { store.quotaBridgeURL },
                        set: { store.quotaBridgeURL = $0; store.saveAndReloadWidgets() }
                    )
                )
                .font(.system(size: 12, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

                SecureField(
                    "远程鉴权 Bearer Token / Gist 仅读 Token（存入系统 Keychain）",
                    text: Binding(
                        get: { relayTokenDraft },
                        set: { newVal in
                            relayTokenDraft = newVal
                            KeychainVault.saveSecret(newVal, forKey: KeychainVault.remoteRelayTokenKey)
                        }
                    )
                )
                .font(.system(size: 12, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

                SecureField(
                    "可选：AES-256-GCM 端到端解密口令（与电脑端 --e2e-key 一致）",
                    text: Binding(
                        get: { relayE2EKeyDraft },
                        set: { newVal in
                            relayE2EKeyDraft = newVal
                            KeychainVault.saveSecret(newVal, forKey: KeychainVault.remoteRelayE2EKey)
                        }
                    )
                )
                .font(.system(size: 12, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

                HStack {
                    Text(relayTestMessage.isEmpty ? "电脑端运行 `kiwi_quota_bridge.py --gist-id ... --e2e-key ...` 即可零端口远程同步" : relayTestMessage)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.56))
                        .lineLimit(2)

                    Spacer(minLength: 6)

                    Button {
                        let requestedBridgeURL = store.quotaBridgeURL
                        Task { @MainActor in
                            isTestingRelay = true
                            let relayResult = await QuotaMonitorService.fetchSecureBridgeOrRelay(urlString: requestedBridgeURL)
                            switch relayResult {
                            case .success(let dto):
                                // Auto-bind unconfigured (token-less) matching platforms to `.lanBridge` so Bridge/Relay
                                // works out-of-the-box for Antigravity, Codex, and Claude without manual switching!
                                let returnedPlatforms = Set(dto.accounts.compactMap { AIQuotaPlatform(rawValue: $0.platform) })
                                var autoBoundNames: [String] = []
                                for idx in store.quotaAccounts.indices {
                                    let acc = store.quotaAccounts[idx]
                                    if returnedPlatforms.contains(acc.platform),
                                       acc.connectionMode == .directAPI,
                                       !KeychainVault.hasToken(for: acc.id) {
                                        store.quotaAccounts[idx].connectionMode = .lanBridge
                                        autoBoundNames.append(acc.platform.displayName)
                                    }
                                }
                                if !autoBoundNames.isEmpty {
                                    store.saveAndReloadWidgets()
                                }
                                let suffix = autoBoundNames.isEmpty ? "" : "（已自动绑定 \(autoBoundNames.joined(separator: "、"))）"
                                relayTestMessage = "✓ 加密中继连通成功，已拉取 \(dto.accounts.count) 个平台配额\(suffix)"
                                let requestedAccounts = store.quotaAccounts
                                let refreshed = await QuotaMonitorService.refreshAccounts(
                                    existing: requestedAccounts,
                                    bridgeURLString: requestedBridgeURL
                                )
                                store.applyRefreshedRuntimeData(
                                    refreshedQuotas: refreshed,
                                    requestedBridgeURL: requestedBridgeURL
                                )
                            case .failure(let err):
                                relayTestMessage = "⚠ \(err.localizedDescription)"
                            }
                            isTestingRelay = false
                        }
                    } label: {
                        Text(isTestingRelay ? "校验中" : "测试中继")
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6.5)
                            .background(Capsule().fill(Color.white.opacity(0.16)))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(isTestingRelay)
                }
            }
        }
    }

    // MARK: - Live Multi-Platform Preview

    private var multiPlatformPreviewCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("多平台同屏单控件预览")
                        .font(KIWIDesignTokens.sectionTitleFont)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer()
                    Toggle("主页同屏", isOn: Binding(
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
                HStack(spacing: 8) {
                    Text(acc.platform.displayName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(acc.syncState.labelCN)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(
                                acc.syncState == .live
                                    ? Color.white.opacity(0.18)
                                    : Color.white.opacity(0.07)
                            )
                        )
                        .foregroundStyle(acc.syncState == .live ? Color.white : Color.white.opacity(0.55))

                    Spacer()

                    Toggle("", isOn: account.isEnabled)
                        .labelsHidden()
                        .tint(store.theme.accent.primaryColor)
                        .onChange(of: acc.isEnabled) { _, _ in
                            store.saveAndReloadWidgets()
                        }
                }

                SinglePlatformQuotaView(account: acc, theme: store.theme, size: .medium)
                    .frame(height: 76)
                    .padding(15)
                    .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.04)))

                HStack {
                    Text("接入方式")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                    Spacer()
                    Picker("接入方式", selection: account.connectionMode) {
                        ForEach(QuotaConnectionMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(.white)
                    .onChange(of: acc.connectionMode) { _, newMode in
                        if newMode == .manualOrPush && !account.wrappedValue.hasRealData {
                            account.wrappedValue.totalLimit = 100
                            account.wrappedValue.usedValue = 50
                            account.wrappedValue.weeklyTotalLimit = 100
                            account.wrappedValue.weeklyUsedValue = 50
                            account.wrappedValue.hasFiveHourData = true
                            account.wrappedValue.hasWeeklyData = true
                            account.wrappedValue.metricKind = .rollingWindow
                            account.wrappedValue.syncState = .manual
                            account.wrappedValue.lastSyncedAt = Date()
                            account.wrappedValue.lastSyncMessage = "已开启手动校准（拖动滑块即时同步小组件）"
                        }
                        store.saveAndReloadWidgets()
                    }
                }

                switch acc.connectionMode {
                case .directAPI:
                    VStack(alignment: .leading, spacing: 6) {
                        Text(acc.platform.credentialGuide)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.52))

                        SecureField(
                            "粘贴 \(acc.platform.displayName) OAuth Token / API Key（存入 Keychain）",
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
                            "自定义 HTTPS 接口 URL（返回 fiveHourUsed / fiveHourLimit / weeklyUsed / weeklyLimit）",
                            text: account.endpointURL
                        )
                        .font(.system(size: 12, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))
                        .onChange(of: acc.endpointURL) { _, newURL in
                            let newHost = URL(string: newURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() ?? ""
                            let prevHost = customEndpointHosts[acc.id] ?? ""
                            if !prevHost.isEmpty && !newHost.isEmpty && newHost != prevHost {
                                // Clear custom endpoint token when host changes so an old token is never sent to a new server!
                                customTokenDrafts[acc.id] = ""
                                KeychainVault.saveCustomEndpointToken("", for: acc.id)
                            }
                            if !newHost.isEmpty {
                                customEndpointHosts[acc.id] = newHost
                            }
                            store.saveAndReloadWidgets()
                        }

                        SecureField(
                            "独立自定义接口 Bearer Token（与官方 API Key 隔离存储）",
                            text: Binding(
                                get: { customTokenDrafts[acc.id] ?? "" },
                                set: { newVal in
                                    customTokenDrafts[acc.id] = newVal
                                    KeychainVault.saveCustomEndpointToken(newVal, for: acc.id)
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
                    Text("通过上方「安全远程中继 / Bridge」自动同步 \(acc.platform.displayName)，5G 环境下也可安全刷新。")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))

                case .manualOrPush:
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text("手动校准 5H 剩余")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.7))
                                    .lineLimit(1)
                                Spacer()
                                Text("\(acc.hasValidFiveHour ? acc.remainingPercentInt : 50)%")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            }
                            Slider(
                                value: Binding(
                                    get: { acc.hasValidFiveHour ? max(0, acc.totalLimit - acc.usedValue) : 50 },
                                    set: { remain in
                                        account.wrappedValue.totalLimit = 100
                                        account.wrappedValue.usedValue = max(0, 100 - remain)
                                        account.wrappedValue.hasFiveHourData = true
                                        account.wrappedValue.metricKind = .rollingWindow
                                        account.wrappedValue.syncState = .manual
                                        account.wrappedValue.lastSyncedAt = Date()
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
                                Text("手动校准 WK 周剩余")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.7))
                                    .lineLimit(1)
                                Spacer()
                                Text("WK \(acc.hasValidWeekly ? acc.weeklyRemainingPercentInt : 50)%")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            }
                            Slider(
                                value: Binding(
                                    get: { acc.hasValidWeekly ? max(0, acc.weeklyTotalLimit - acc.weeklyUsedValue) : 50 },
                                    set: { remain in
                                        account.wrappedValue.weeklyTotalLimit = 100
                                        account.wrappedValue.weeklyUsedValue = max(0, 100 - remain)
                                        account.wrappedValue.hasWeeklyData = true
                                        account.wrappedValue.metricKind = .rollingWindow
                                        account.wrappedValue.syncState = .manual
                                        account.wrappedValue.lastSyncedAt = Date()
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

                HStack {
                    Text(acc.lastSyncMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.54))
                        .lineLimit(2)

                    Spacer(minLength: 6)

                    if acc.connectionMode != .manualOrPush {
                        Button {
                            let targetAccount = acc
                            let requestedBridgeURL = store.quotaBridgeURL
                            Task { @MainActor in
                                testingAccountID = targetAccount.id
                                let (synced, _) = await QuotaMonitorService.syncSingleAccount(
                                    targetAccount,
                                    bridgeURLString: requestedBridgeURL
                                )
                                store.applyRefreshedRuntimeData(
                                    refreshedQuotas: [synced],
                                    requestedBridgeURL: requestedBridgeURL
                                )
                                testingAccountID = nil
                            }
                        } label: {
                            Text(isTesting ? "请求中" : "测试连接")
                                .font(.system(size: 11.5, weight: .semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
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
                    .lineLimit(1)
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
