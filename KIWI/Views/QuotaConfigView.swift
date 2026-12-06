import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Real AI Quota Integration Studio (Multi-Account Per-Gist Support + Folded UI Fix + Clean Delete & Keyboard Dismiss)

struct QuotaConfigView: View {
    @EnvironmentObject private var store: KIWIStore
    @Environment(\.kiwiIsWideCanvas) private var isWideCanvas
    @Environment(\.kiwiContentWidth) private var contentWidth
    private enum QuotaSubTab: String, CaseIterable, Identifiable {
        case accounts = "账号配置"
        case relayAndOverview = "中继总览"
        case pricingMarket = "价格行情"

        var id: String { rawValue }
    }

    @State private var activeSubTab: QuotaSubTab = .accounts
    @State private var isRefreshingMarket = false
    @State private var filterResetAlertsOnly = true
    @State private var selectedResetSourceFilter: String = "ALL"
    @State private var showCustomNewsFeedConfig = false
    @State private var editingRegionalItem: AIRegionalSubscriptionItem? = nil
    @State private var regionalPriceDraft: String = ""
    @State private var showAddCustomSubSheet = false
    @State private var customSubName: String = ""
    @State private var customSubPrice: String = "20"
    @State private var customSubCurrency: String = "USD"
    @State private var customSubPlatform: AIQuotaPlatform = .openRouter
    @State private var expandedAdvancedAccountIDs: Set<UUID> = []
    @State private var isSyncingAll = false
    @State private var isTestingRelay = false
    @State private var relayTestMessage: String = ""
    @State private var testingAccountID: UUID? = nil
    @State private var showAddPlatformSheet = false

    @State private var tokenDrafts: [UUID: String] = [:]
    @State private var customTokenDrafts: [UUID: String] = [:]
    @State private var relayE2EDrafts: [UUID: String] = [:]
    @State private var customEndpointHosts: [UUID: String] = [:]
    @State private var autoSyncTasks: [UUID: Task<Void, Never>] = [:]
    @State private var relayTokenDraft: String = ""
    @State private var relayE2EKeyDraft: String = ""
    @State private var loadedSecretAccountIDs: Set<UUID> = []
    @State private var didLoadSecretsOnce = false
    @State private var isLoadingSecrets = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                quotaSegmentedHeader

                if !KIWIStore.isAppGroupContainerAvailable {
                    KIWISurfaceCard(theme: store.theme, cornerRadius: 20, padding: 13) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .font(.system(size: 13))
                            Text("未检测到共享 App Group（\(KIWIStore.appGroupID)）。若使用免费个人 Apple ID 签名，请在 Xcode Signing & Capabilities 为主应用与 KIWIWidgets 开启同一 App Group。")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.82))
                        }
                    }
                }

                if activeSubTab == .pricingMarket {
                    if isWideCanvas {
                        let colWidth = max(240, floor((contentWidth - 32 - 14) * 0.5))
                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 14) {
                                aiPricingPreviewAndControlsCard
                                regionalSubscriptionComparisonCard
                                liveTokenMarketCard
                            }
                            .frame(width: colWidth, alignment: .top)

                            VStack(spacing: 14) {
                                aiQuotaResetNewsCard
                                subscriptionTiersLedgerCard
                            }
                            .frame(width: colWidth, alignment: .top)
                        }
                    } else {
                        aiPricingPreviewAndControlsCard
                        if store.aiPricing.displayMode == .quotaNews {
                            aiQuotaResetNewsCard
                            regionalSubscriptionComparisonCard
                        } else {
                            regionalSubscriptionComparisonCard
                            aiQuotaResetNewsCard
                        }
                        subscriptionTiersLedgerCard
                        liveTokenMarketCard
                    }
                } else if activeSubTab == .relayAndOverview {
                    if isWideCanvas {
                        let colWidth = max(240, floor((contentWidth - 32 - 14) * 0.5))
                        HStack(alignment: .top, spacing: 14) {
                            secureRemoteRelayCard
                                .frame(width: colWidth, alignment: .top)
                            multiPlatformPreviewCard
                                .frame(width: colWidth, alignment: .top)
                        }
                    } else {
                        multiPlatformPreviewCard
                        secureRemoteRelayCard
                    }
                } else {
                    if isWideCanvas {
                        let colWidth = max(240, floor((contentWidth - 32 - 14) * 0.5))
                        let indexedAccounts = Array(store.quotaAccounts.enumerated())
                        let leftAccounts = indexedAccounts.filter { $0.offset % 2 == 0 }.map(\.element)
                        let rightAccounts = indexedAccounts.filter { $0.offset % 2 == 1 }.map(\.element)

                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 14) {
                                ForEach(leftAccounts) { acc in
                                    if let binding = bindingForAccount(id: acc.id) {
                                        platformCredentialCard(
                                            account: binding,
                                            samePlatformSlot: ordinalIndexForPlatform(accountID: acc.id, platform: acc.platform),
                                            samePlatformTotal: store.quotaAccounts.filter { $0.platform == acc.platform }.count
                                        )
                                    }
                                }
                            }
                            .frame(width: colWidth, alignment: .top)

                            VStack(spacing: 14) {
                                ForEach(rightAccounts) { acc in
                                    if let binding = bindingForAccount(id: acc.id) {
                                        platformCredentialCard(
                                            account: binding,
                                            samePlatformSlot: ordinalIndexForPlatform(accountID: acc.id, platform: acc.platform),
                                            samePlatformTotal: store.quotaAccounts.filter { $0.platform == acc.platform }.count
                                        )
                                    }
                                }
                            }
                            .frame(width: colWidth, alignment: .top)
                        }
                    } else {
                        ForEach(store.quotaAccounts) { acc in
                            if let binding = bindingForAccount(id: acc.id) {
                                platformCredentialCard(
                                    account: binding,
                                    samePlatformSlot: ordinalIndexForPlatform(accountID: acc.id, platform: acc.platform),
                                    samePlatformTotal: store.quotaAccounts.filter { $0.platform == acc.platform }.count
                                )
                            }
                        }
                    }
                }

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .frame(width: contentWidth > 0 ? contentWidth : nil, alignment: .topLeading)
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        KIWIKeyboard.dismiss()
                    }
            )
        }
        .kiwiDismissKeyboardOnTap()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                KIWIDotMatrixTitle("AI 额度", theme: store.theme)
            }
            .kiwiNoGlassPill()

            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    KIWIKeyboard.dismiss()
                    showAddPlatformSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("添加 AI 平台或账号")

                Button {
                    KIWIKeyboard.dismiss()
                    Task { @MainActor in
                        await syncAllQuotasNow()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .symbolEffect(.rotate, options: .repeating, isActive: isSyncingAll)
                }
                .disabled(isSyncingAll)
                .accessibilityLabel("同步全部额度")
            }

            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("收起键盘") {
                    KIWIKeyboard.dismiss()
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(store.theme.accent.primaryColor)
            }
        }
        .sheet(isPresented: $showAddPlatformSheet) {
            addPlatformSheetContent
        }
        .sheet(isPresented: $showAddCustomSubSheet) {
            addCustomSubscriptionSheet
        }
        .sheet(item: $editingRegionalItem) { item in
            regionalPriceEditorSheet(for: item)
        }
        .onChange(of: store.pendingQuickAction, initial: true) { _, action in
            if action == "pricingMarket" {
                activeSubTab = .pricingMarket
                store.pendingQuickAction = nil
                Task { @MainActor in
                    await refreshMarketDataNow()
                }
            }
        }
        .refreshable {
            await syncAllQuotasNow()
        }
        .onAppear {
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let idx = args.firstIndex(of: "-kiwiQuotaSubTab"), idx + 1 < args.count {
                switch args[idx + 1].lowercased() {
                case "reset":
                    activeSubTab = .pricingMarket
                    store.aiPricing.displayMode = .quotaNews
                case "pricing", "market":
                    activeSubTab = .pricingMarket
                case "relay", "overview":
                    activeSubTab = .relayAndOverview
                default:
                    activeSubTab = .accounts
                }
            }
            #endif
            preloadExistingSecretsIfNeeded()
            let hasBridge = !store.quotaBridgeURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || store.quotaAccounts.contains(where: { !$0.customRelayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            let latestSync = store.quotaAccounts.map(\.lastSyncedAt).max() ?? .distantPast
            if hasBridge && Date().timeIntervalSince(latestSync) > 20 {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    guard !Task.isCancelled else { return }
                    await syncAllQuotasNow()
                }
            }
        }
    }

    private func bindingForAccount(id: UUID) -> Binding<AIQuotaAccount>? {
        guard store.quotaAccounts.contains(where: { $0.id == id }) else { return nil }
        return Binding(
            get: {
                store.quotaAccounts.first(where: { $0.id == id })
                    ?? AIQuotaAccount(platform: .antigravity, planLabel: "Pro")
            },
            set: { updated in
                if let idx = store.quotaAccounts.firstIndex(where: { $0.id == id }) {
                    store.quotaAccounts[idx] = updated
                }
            }
        )
    }

    private func ordinalIndexForPlatform(accountID: UUID, platform: AIQuotaPlatform) -> Int {
        let matches = store.quotaAccounts.filter { $0.platform == platform }
        if let pos = matches.firstIndex(where: { $0.id == accountID }) {
            return pos + 1
        }
        return 1
    }

    private func deleteAccount(id removedID: UUID) {
        KIWIKeyboard.dismiss()
        guard store.quotaAccounts.count > 1 else { return }
        autoSyncTasks[removedID]?.cancel()
        autoSyncTasks.removeValue(forKey: removedID)
        tokenDrafts.removeValue(forKey: removedID)
        customTokenDrafts.removeValue(forKey: removedID)
        relayE2EDrafts.removeValue(forKey: removedID)
        customEndpointHosts.removeValue(forKey: removedID)
        loadedSecretAccountIDs.remove(removedID)
        KeychainVault.saveToken("", for: removedID)
        KeychainVault.saveCustomEndpointToken("", for: removedID)
        KeychainVault.saveRelayE2EKey("", for: removedID)
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            store.quotaAccounts.removeAll { $0.id == removedID }
        }
        store.saveAndReloadWidgets()
    }

    @MainActor
    private func syncAllQuotasNow() async {
        guard !isSyncingAll else { return }
        let requestedAccounts = store.quotaAccounts
        let requestedBridgeURL = store.quotaBridgeURL
        isSyncingAll = true
        defer { isSyncingAll = false }
        let refreshed = await QuotaMonitorService.refreshAccounts(
            existing: requestedAccounts,
            bridgeURLString: requestedBridgeURL
        )
        store.applyRefreshedRuntimeData(
            refreshedQuotas: refreshed,
            requestedBridgeURL: requestedBridgeURL
        )
    }

    private struct PreloadedSecretsSnapshot: Sendable {
        let accountIDs: Set<UUID>
        let tokens: [UUID: String]
        let customTokens: [UUID: String]
        let e2eKeys: [UUID: String]
        let endpointHosts: [UUID: String]
        let relayToken: String
        let relayE2EKey: String
    }

    private func preloadExistingSecretsIfNeeded() {
        let currentAccounts = store.quotaAccounts
        let currentIDs = Set(currentAccounts.map(\.id))
        guard !didLoadSecretsOnce || currentIDs != loadedSecretAccountIDs else { return }
        guard !isLoadingSecrets else { return }
        isLoadingSecrets = true

        // Populate pure in-memory URL host hints immediately without touching Keychain IPC
        for acc in currentAccounts where customEndpointHosts[acc.id] == nil {
            customEndpointHosts[acc.id] = URL(string: acc.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() ?? ""
        }

        let accountDescriptors: [(id: UUID, platform: AIQuotaPlatform, endpointURL: String)] = currentAccounts.map {
            (id: $0.id, platform: $0.platform, endpointURL: $0.endpointURL)
        }

        Task.detached(priority: .userInitiated) {
            var map: [UUID: String] = [:]
            var customMap: [UUID: String] = [:]
            var e2eMap: [UUID: String] = [:]
            var hostMap: [UUID: String] = [:]
            for desc in accountDescriptors {
                let rawToken = KeychainVault.loadToken(for: desc.id)
                map[desc.id] = QuotaMonitorService.normalizeCredentialInput(rawToken, for: desc.platform)
                customMap[desc.id] = KeychainVault.loadCustomEndpointToken(for: desc.id)
                e2eMap[desc.id] = KeychainVault.loadRelayE2EKey(for: desc.id)
                hostMap[desc.id] = URL(string: desc.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() ?? ""
            }
            let relayToken = KeychainVault.loadSecret(forKey: KeychainVault.remoteRelayTokenKey)
            let relayE2E = KeychainVault.loadSecret(forKey: KeychainVault.remoteRelayE2EKey)
            let snapshot = PreloadedSecretsSnapshot(
                accountIDs: Set(accountDescriptors.map(\.id)),
                tokens: map,
                customTokens: customMap,
                e2eKeys: e2eMap,
                endpointHosts: hostMap,
                relayToken: relayToken,
                relayE2EKey: relayE2E
            )

            await MainActor.run {
                for (id, val) in snapshot.tokens where (tokenDrafts[id]?.isEmpty ?? true) {
                    tokenDrafts[id] = val
                }
                for (id, val) in snapshot.customTokens where (customTokenDrafts[id]?.isEmpty ?? true) {
                    customTokenDrafts[id] = val
                }
                for (id, val) in snapshot.e2eKeys where (relayE2EDrafts[id]?.isEmpty ?? true) {
                    relayE2EDrafts[id] = val
                }
                for (id, val) in snapshot.endpointHosts where (customEndpointHosts[id]?.isEmpty ?? true) {
                    customEndpointHosts[id] = val
                }
                if relayTokenDraft.isEmpty {
                    relayTokenDraft = snapshot.relayToken
                }
                if relayE2EKeyDraft.isEmpty {
                    relayE2EKeyDraft = snapshot.relayE2EKey
                }
                loadedSecretAccountIDs = snapshot.accountIDs
                didLoadSecretsOnce = true
                isLoadingSecrets = false
            }
        }
    }

    private var quotaSegmentedHeader: some View {
        HStack(spacing: 7) {
            ForEach(QuotaSubTab.allCases) { tab in
                let active = (activeSubTab == tab)
                let badge: String = {
                    switch tab {
                    case .accounts:
                        return "\(store.quotaAccounts.count)"
                    case .relayAndOverview:
                        return store.quotaBridgeURL.isEmpty ? "未配" : "已连"
                    case .pricingMarket:
                        let subCount = store.aiPricing.subscribedItems.count
                        return subCount > 0 ? "\(subCount)订" : (store.aiPricing.hasLiveFX ? "LIVE" : "行情")
                    }
                }()
                let iconName: String = {
                    switch tab {
                    case .accounts: return "person.crop.rectangle.stack.fill"
                    case .relayAndOverview: return "lock.shield.fill"
                    case .pricingMarket: return "chart.bar.xaxis"
                    }
                }()
                Button {
                    KIWIKeyboard.dismiss()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.86)) {
                        activeSubTab = tab
                    }
                    if tab == .pricingMarket && (!store.aiPricing.hasLiveFX || store.aiPricing.marketQuotes.isEmpty) {
                        Task { @MainActor in
                            await refreshMarketDataNow()
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: iconName)
                            .font(.system(size: 11, weight: .semibold))
                        Text(tab.rawValue)
                            .font(.system(size: 12, weight: active ? .bold : .medium, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(badge)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(active ? Color.black.opacity(0.14) : Color.white.opacity(0.10)))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8.5)
                    .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.08)))
                    .foregroundStyle(active ? Color.black : Color.white.opacity(0.84))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Global Default Secure Remote Relay & LAN Bridge Card

    private var secureRemoteRelayCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                KIWIHeaderBadge(
                    title: "全局默认中继 / Gist（5G 可用）",
                    icon: "lock.shield.fill",
                    theme: store.theme,
                    trailingLabel: store.quotaBridgeURL.isEmpty ? "未配置" : (QuotaMonitorService.isNonLANAddress(store.quotaBridgeURL) ? "远程加密" : "局域网")
                )

                Text("支持私有 GitHub Gist（填 `gist://<GIST_ID>`）、HTTPS 隧道中继或局域网 Bridge。下方每个同平台账号也可单独填写不同的独立 Gist 地址。")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.58))

                TextField(
                    "全局默认 gist://<私有GistID> 或 https://your-relay.workers.dev/api/v1/quota",
                    text: Binding(
                        get: { store.quotaBridgeURL },
                        set: { store.quotaBridgeURL = $0; store.saveAndReloadWidgets() }
                    )
                )
                .font(.system(size: 12, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { KIWIKeyboard.dismiss() }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

                HStack(spacing: 8) {
                    SecureField(
                        QuotaMonitorService.isGistAddress(store.quotaBridgeURL)
                            ? "Gist 模式手机端可留空（无需 Token 即可读取私有 Secret Gist）"
                            : "远程鉴权 Bearer Token（自建 Worker / 局域网 Bridge 必填）",
                        text: Binding(
                            get: { relayTokenDraft },
                            set: { newVal in
                                let clean = QuotaMonitorService.sanitizeRelayToken(newVal)
                                relayTokenDraft = clean
                                KeychainVault.saveSecret(clean, forKey: KeychainVault.remoteRelayTokenKey)
                                store.saveAndReloadWidgets()
                            }
                        )
                    )
                    .font(.system(size: 12, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { KIWIKeyboard.dismiss() }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

                    if !relayTokenDraft.isEmpty {
                        Button {
                            KIWIKeyboard.dismiss()
                            relayTokenDraft = ""
                            KeychainVault.saveSecret("", forKey: KeychainVault.remoteRelayTokenKey)
                            store.saveAndReloadWidgets()
                        } label: {
                            Text("清空")
                                .font(.system(size: 11.5, weight: .semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.12)))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }
                }

                SecureField(
                    "可选：AES-256-GCM 端到端解密口令（与电脑端 --e2e-key 一致）",
                    text: Binding(
                        get: { relayE2EKeyDraft },
                        set: { newVal in
                            let clean = newVal.trimmingCharacters(in: .whitespacesAndNewlines)
                            relayE2EKeyDraft = clean
                            KeychainVault.saveSecret(clean, forKey: KeychainVault.remoteRelayE2EKey)
                            store.saveAndReloadWidgets()
                        }
                    )
                )
                .font(.system(size: 12, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { KIWIKeyboard.dismiss() }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

                HStack {
                    Text(relayTestMessage.isEmpty ? "支持添加多个同平台账号分别配置不同 Gist，长按桌面小组件选对应序号即可" : relayTestMessage)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.56))
                        .lineLimit(2)

                    Spacer(minLength: 6)

                    Button {
                        KIWIKeyboard.dismiss()
                        let requestedBridgeURL = store.quotaBridgeURL
                        Task { @MainActor in
                            isTestingRelay = true
                            let relayResult = await QuotaMonitorService.fetchSecureBridgeOrRelay(urlString: requestedBridgeURL)
                            switch relayResult {
                            case .success(let dto):
                                let returnedPlatforms = Set(dto.accounts.compactMap { QuotaMonitorService.resolvePlatform($0.platform) })
                                var autoBoundNames: [String] = []
                                for idx in store.quotaAccounts.indices {
                                    let acc = store.quotaAccounts[idx]
                                    if returnedPlatforms.contains(acc.platform),
                                       acc.connectionMode == .directAPI,
                                       (!KeychainVault.hasToken(for: acc.id) || acc.platform == .antigravity) {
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
                                    bridgeURLString: requestedBridgeURL,
                                    prefetchedRelay: .success(dto)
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
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { KIWIKeyboard.dismiss() }
            )
        }
    }

    // MARK: - Live Multi-Platform Preview

    private var multiPlatformPreviewCard: some View {
        KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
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

                Toggle(isOn: Binding(
                    get: { store.theme.showQuotaResetTime },
                    set: { store.theme.showQuotaResetTime = $0; store.saveAndReloadWidgets() }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("小组件显示额度重置时间")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.white)
                        Text("开启后在小组件上显示 5H / 周限额重置时刻与剩余时长（也可长按桌面组件单独开关）")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.54))
                    }
                }
                .tint(store.theme.accent.primaryColor)

                TimelineView(.periodic(from: .now, by: 30)) { context in
                    MultiPlatformQuotaCardView(
                        accounts: store.quotaAccounts,
                        theme: store.theme,
                        size: .large,
                        now: context.date
                    )
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.04)))
            }
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { KIWIKeyboard.dismiss() }
            )
        }
    }

    // MARK: - Per-Platform Real Connection & Keychain Credential Card

    private func platformCredentialCard(
        account: Binding<AIQuotaAccount>,
        samePlatformSlot: Int,
        samePlatformTotal: Int
    ) -> some View {
        let acc = account.wrappedValue
        let isTesting = (testingAccountID == acc.id)

        return KIWISurfaceCard(theme: store.theme, cornerRadius: 28, padding: 18) {
            VStack(alignment: .leading, spacing: 13) {
                // Header Row: Platform Title + Slot Badge + Sync Status + Delete Button + Enable Toggle
                HStack(spacing: 7) {
                    Text(acc.displayTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    if samePlatformTotal > 1 {
                        Text("#\(samePlatformSlot)")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(store.theme.accent.primaryColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(store.theme.accent.primaryColor.opacity(0.16)))
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Text(acc.syncState.labelCN)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(
                                acc.syncState == .live
                                    ? Color.white.opacity(0.18)
                                    : Color.white.opacity(0.07)
                            )
                        )
                        .foregroundStyle(acc.syncState == .live ? Color.white : Color.white.opacity(0.55))

                    Spacer(minLength: 4)

                    if store.quotaAccounts.count > 1 {
                        Button(role: .destructive) {
                            deleteAccount(id: acc.id)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "trash")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text("删除")
                                    .font(.system(size: 11, weight: .semibold))
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .foregroundStyle(Color(red: 1.0, green: 0.42, blue: 0.42))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5.5)
                            .background(Capsule().fill(Color.red.opacity(0.16)))
                        }
                        .buttonStyle(.plain)
                    }

                    Toggle("", isOn: Binding(
                        get: { acc.isEnabled },
                        set: { newVal in
                            account.wrappedValue.isEnabled = newVal
                            store.saveAndReloadWidgets()
                        }
                    ))
                    .labelsHidden()
                    .tint(store.theme.accent.primaryColor)
                }

                TimelineView(.periodic(from: .now, by: 30)) { context in
                    SinglePlatformQuotaView(account: acc, theme: store.theme, size: .medium, now: context.date)
                        .frame(height: store.theme.showQuotaResetTime ? 92 : 76)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 22).fill(Color.white.opacity(0.04)))
                .onTapGesture { KIWIKeyboard.dismiss() }

                // Fold-Safe Single-Line Connection Mode Selector
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("接入方式")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Button {
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                                if expandedAdvancedAccountIDs.contains(acc.id) {
                                    expandedAdvancedAccountIDs.remove(acc.id)
                                } else {
                                    expandedAdvancedAccountIDs.insert(acc.id)
                                }
                            }
                        } label: {
                            let isExpanded = expandedAdvancedAccountIDs.contains(acc.id)
                            HStack(spacing: 3.5) {
                                Text(isExpanded ? "收起备注与数值格式" : "备注 / 金额格式 (\(acc.valueDisplayMode.shortName))")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 9, weight: .bold))
                            }
                            .foregroundStyle(store.theme.accent.primaryColor)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 6) {
                        ForEach(QuotaConnectionMode.allCases) { mode in
                            let isSelected = (acc.connectionMode == mode)
                            Button {
                                KIWIKeyboard.dismiss()
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                    account.wrappedValue.connectionMode = mode
                                    if mode == .manualOrPush && !account.wrappedValue.hasRealData {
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
                            } label: {
                                Text(mode.shortName)
                                    .font(.system(size: 11.5, weight: isSelected ? .bold : .medium, design: .rounded))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.76)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(isSelected ? Color.white : Color.white.opacity(0.07))
                                    )
                                    .foregroundStyle(isSelected ? Color.black : Color.white.opacity(0.84))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if expandedAdvancedAccountIDs.contains(acc.id) {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 8) {
                            Image(systemName: "tag")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.45))
                            TextField(
                                samePlatformTotal > 1
                                    ? "账号备注名称（如：主号 / 工作号，对应序号 #\(samePlatformSlot)）"
                                    : "可选备注名称（添加多个同平台组件时便于区分）",
                                text: Binding(
                                    get: { acc.accountAlias },
                                    set: { newAlias in
                                        account.wrappedValue.accountAlias = newAlias
                                        store.saveAndReloadWidgets()
                                    }
                                )
                            )
                            .font(.system(size: 12))
                            .submitLabel(.done)
                            .onSubmit { KIWIKeyboard.dismiss() }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))

                        HStack {
                            Text("数值显示格式")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.72))
                            Spacer()
                            if acc.isMonetaryAPIMode {
                                HStack(spacing: 5) {
                                    ForEach(["$", "¥"], id: \.self) { sym in
                                        let symActive = (acc.resolvedCurrencySymbol == sym)
                                        Button {
                                            KIWIKeyboard.dismiss()
                                            account.wrappedValue.currencySymbol = sym
                                            account.wrappedValue.unit = sym
                                            store.saveAndReloadWidgets()
                                        } label: {
                                            Text(sym == "$" ? "$ USD" : "¥ CNY")
                                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 3)
                                                .background(Capsule().fill(symActive ? store.theme.accent.primaryColor : Color.white.opacity(0.08)))
                                                .foregroundStyle(symActive ? Color.black : Color.white.opacity(0.75))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        HStack(spacing: 6) {
                            ForEach(QuotaValueDisplayMode.allCases) { vMode in
                                let active = (acc.valueDisplayMode == vMode)
                                Button {
                                    KIWIKeyboard.dismiss()
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                        account.wrappedValue.valueDisplayMode = vMode
                                        if vMode == .apiRemainingAmount || vMode == .apiUsedAmount {
                                            if account.wrappedValue.unit == "%" {
                                                account.wrappedValue.unit = account.wrappedValue.currencySymbol.isEmpty ? "$" : account.wrappedValue.currencySymbol
                                            }
                                            if account.wrappedValue.connectionMode == .manualOrPush && !account.wrappedValue.hasRealData {
                                                account.wrappedValue.hasFiveHourData = false
                                                account.wrappedValue.hasWeeklyData = true
                                                account.wrappedValue.weeklyTotalLimit = 50
                                                account.wrappedValue.weeklyUsedValue = 12.5
                                                account.wrappedValue.syncState = .manual
                                            }
                                        } else if vMode == .percentage && account.wrappedValue.connectionMode == .manualOrPush {
                                            account.wrappedValue.unit = "%"
                                        }
                                        store.saveAndReloadWidgets()
                                    }
                                } label: {
                                    Text(vMode.shortName)
                                        .font(.system(size: 11, weight: active ? .bold : .medium, design: .rounded))
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(active ? store.theme.accent.primaryColor : Color.white.opacity(0.07))
                                        )
                                        .foregroundStyle(active ? Color.black : Color.white.opacity(0.84))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if acc.isMonetaryAPIMode {
                            HStack(spacing: 6) {
                                Text("总额度上限")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.62))
                                Spacer(minLength: 4)
                                ForEach([10, 20, 50, 100, 200, 500], id: \.self) { presetCap in
                                    let currentCap = Int((acc.hasValidFiveHour ? acc.totalLimit : acc.weeklyTotalLimit).rounded())
                                    let capSelected = (currentCap == presetCap)
                                    Button {
                                        KIWIKeyboard.dismiss()
                                        if acc.hasValidFiveHour {
                                            account.wrappedValue.totalLimit = Double(presetCap)
                                        } else {
                                            account.wrappedValue.weeklyTotalLimit = Double(presetCap)
                                        }
                                        store.saveAndReloadWidgets()
                                    } label: {
                                        Text("\(acc.resolvedCurrencySymbol)\(presetCap)")
                                            .font(.system(size: 10, weight: capSelected ? .bold : .medium, design: .monospaced))
                                            .padding(.horizontal, 6.5)
                                            .padding(.vertical, 4)
                                            .background(Capsule().fill(capSelected ? Color.white : Color.white.opacity(0.07)))
                                            .foregroundStyle(capSelected ? Color.black : Color.white.opacity(0.78))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.04)))
                }

                switch acc.connectionMode {
                case .directAPI:
                    VStack(alignment: .leading, spacing: 8) {
                        Text(acc.platform.credentialGuide)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.52))

                        HStack(spacing: 8) {
                            SecureField(
                                acc.platform == .codex
                                    ? "粘贴 auth.json / rt_... / OAuth Token / sk-admin-..."
                                    : "粘贴 \(acc.platform.displayName) OAuth Token / API Key（存入 Keychain）",
                                text: Binding(
                                    get: { tokenDrafts[acc.id] ?? "" },
                                    set: { newVal in
                                        applyCredentialUpdate(rawInput: newVal, account: account, immediateSync: false)
                                    }
                                )
                            )
                            .font(.system(size: 12, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit {
                                KIWIKeyboard.dismiss()
                                triggerSingleAccountSync(accountID: acc.id)
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

                            #if canImport(UIKit)
                            Button {
                                KIWIKeyboard.dismiss()
                                if let pasted = UIPasteboard.general.string, !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    applyCredentialUpdate(rawInput: pasted, account: account, immediateSync: true)
                                }
                            } label: {
                                Label("粘贴", systemImage: "doc.on.clipboard")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 10)
                                    .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.14)))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                            #endif
                        }

                        if acc.platform == .codex && (acc.metricKind == .billingSpend || (tokenDrafts[acc.id] ?? "").hasPrefix("sk-")) {
                            HStack {
                                Text("7日账单预算上限")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.65))
                                Spacer()
                                Picker("预算上限", selection: Binding(
                                    get: { Int(acc.weeklyTotalLimit.rounded()) },
                                    set: { newCap in
                                        account.wrappedValue.weeklyTotalLimit = Double(newCap)
                                        store.saveAndReloadWidgets()
                                    }
                                )) {
                                    ForEach([10, 25, 50, 100, 200, 500], id: \.self) { cap in
                                        Text("$\(cap)").tag(cap)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(store.theme.accent.primaryColor)
                            }
                        }
                    }

                case .customEndpoint:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("支持自定义 JSON（含 balance / spend / budget / fiveHourRemaining）、GitHub Gist，或直接填 OneAPI / NewAPI / SiliconFlow 接口根地址自动读取 API 金额余额。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.52))

                        TextField(
                            "https://api.your-relay.com 或自定义 JSON / gist://<ID>",
                            text: Binding(
                                get: { acc.endpointURL },
                                set: { newURL in
                                    account.wrappedValue.endpointURL = newURL
                                    let newHost = URL(string: newURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() ?? ""
                                    let prevHost = customEndpointHosts[acc.id] ?? ""
                                    if !prevHost.isEmpty && !newHost.isEmpty && newHost != prevHost {
                                        customTokenDrafts[acc.id] = ""
                                        KeychainVault.saveCustomEndpointToken("", for: acc.id)
                                    }
                                    if !newHost.isEmpty {
                                        customEndpointHosts[acc.id] = newHost
                                    }
                                    store.saveAndReloadWidgets()
                                }
                            )
                        )
                        .font(.system(size: 12, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit { KIWIKeyboard.dismiss() }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

                        if QuotaMonitorService.isGistAddress(acc.endpointURL) {
                            perAccountE2EField(accountID: acc.id)
                        } else {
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
                            .submitLabel(.done)
                            .onSubmit { KIWIKeyboard.dismiss() }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))
                        }
                    }

                case .lanBridge:
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            TextField(
                                "独立 Gist 地址（如 gist://<ID>，留空则共享顶部全局 Gist）",
                                text: Binding(
                                    get: { acc.customRelayURL },
                                    set: { newVal in
                                        account.wrappedValue.customRelayURL = newVal
                                        store.saveAndReloadWidgets()
                                    }
                                )
                            )
                            .font(.system(size: 12, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit {
                                KIWIKeyboard.dismiss()
                                triggerSingleAccountSync(accountID: acc.id)
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

                            #if canImport(UIKit)
                            Button {
                                KIWIKeyboard.dismiss()
                                if let pasted = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                                   !pasted.isEmpty {
                                    account.wrappedValue.customRelayURL = pasted
                                    store.saveAndReloadWidgets()
                                    triggerSingleAccountSync(accountID: acc.id)
                                }
                            } label: {
                                Text("粘贴")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 10)
                                    .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.14)))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                            #endif

                            if !acc.customRelayURL.isEmpty {
                                Button {
                                    KIWIKeyboard.dismiss()
                                    account.wrappedValue.customRelayURL = ""
                                    store.saveAndReloadWidgets()
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 14))
                                        .foregroundStyle(.white.opacity(0.5))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        perAccountE2EField(accountID: acc.id)

                        Text(
                            acc.customRelayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? "当前使用顶部全局 Gist/中继（E2E 口令留空亦自动回退顶部全局 E2E 口令）。若添加多个 \(acc.platform.displayName) 组件，可在此填入第 #\(samePlatformSlot) 个专属 Gist 与专属口令。"
                            : "已绑定独立 Gist（专属 E2E 口令留空则自动回退全局口令）：桌面长按小组件将「同平台账号序号」设为 \(samePlatformSlot) 即可显示此 Gist！"
                        )
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.55))
                    }

                case .manualOrPush:
                    if acc.isMonetaryAPIMode {
                        let sym = acc.resolvedCurrencySymbol
                        let capVal = max(1.0, acc.weeklyTotalLimit)
                        let currentUsed = min(capVal, max(0.0, acc.weeklyUsedValue))
                        let currentRemain = max(0.0, capVal - currentUsed)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(acc.showsUsedMonetaryPrimary ? "手动校准 API 已用金额" : "手动校准 API 剩余金额")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.white.opacity(0.72))
                                    .lineLimit(1)
                                Spacer()
                                Text(
                                    acc.showsUsedMonetaryPrimary
                                        ? "已用 \(AIQuotaAccount.formatMonetaryValue(currentUsed, symbol: sym)) / \(AIQuotaAccount.formatMonetaryValue(capVal, symbol: sym, compactCap: true))"
                                        : "剩余 \(AIQuotaAccount.formatMonetaryValue(currentRemain, symbol: sym)) / \(AIQuotaAccount.formatMonetaryValue(capVal, symbol: sym, compactCap: true))"
                                )
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(store.theme.accent.primaryColor)
                            }

                            Slider(
                                value: Binding(
                                    get: { acc.showsUsedMonetaryPrimary ? currentUsed : currentRemain },
                                    set: { val in
                                        account.wrappedValue.hasFiveHourData = false
                                        account.wrappedValue.hasWeeklyData = true
                                        account.wrappedValue.weeklyTotalLimit = capVal
                                        if acc.showsUsedMonetaryPrimary {
                                            account.wrappedValue.weeklyUsedValue = min(capVal, max(0, val))
                                            account.wrappedValue.metricKind = .billingSpend
                                        } else {
                                            account.wrappedValue.weeklyUsedValue = max(0, capVal - val)
                                            account.wrappedValue.metricKind = .accountBalance
                                        }
                                        account.wrappedValue.unit = sym
                                        account.wrappedValue.syncState = .manual
                                        account.wrappedValue.lastSyncedAt = Date()
                                        account.wrappedValue.lastSyncMessage = "已校准 API 金额（支持 URL Scheme: kiwi://update-quota?platform=\(acc.platform.rawValue)&balance=...&limit=...）"
                                        store.saveAndReloadWidgets()
                                    }
                                ),
                                in: 0...capVal,
                                step: capVal <= 20 ? 0.1 : 0.5
                            )
                            .tint(store.theme.accent.primaryColor)
                        }
                    } else {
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
                }

                HStack {
                    Text(acc.lastSyncMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.54))
                        .lineLimit(2)

                    Spacer(minLength: 6)

                    if acc.connectionMode != .manualOrPush {
                        Button {
                            KIWIKeyboard.dismiss()
                            triggerSingleAccountSync(accountID: acc.id)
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
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { KIWIKeyboard.dismiss() }
            )
        }
    }

    private func perAccountE2EField(accountID: UUID) -> some View {
        let currentVal = relayE2EDrafts[accountID] ?? ""
        return HStack(spacing: 8) {
            SecureField(
                "专属 E2E 解密口令（留空自动回退顶部全局 E2E Key）",
                text: Binding(
                    get: { relayE2EDrafts[accountID] ?? "" },
                    set: { newVal in
                        let clean = newVal.trimmingCharacters(in: .whitespacesAndNewlines)
                        relayE2EDrafts[accountID] = clean
                        KeychainVault.saveRelayE2EKey(clean, for: accountID)
                        store.saveAndReloadWidgets()
                    }
                )
            )
            .font(.system(size: 12, design: .monospaced))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .onSubmit {
                KIWIKeyboard.dismiss()
                triggerSingleAccountSync(accountID: accountID)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.07)))

            #if canImport(UIKit)
            Button {
                KIWIKeyboard.dismiss()
                if let pasted = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !pasted.isEmpty {
                    relayE2EDrafts[accountID] = pasted
                    KeychainVault.saveRelayE2EKey(pasted, for: accountID)
                    store.saveAndReloadWidgets()
                    triggerSingleAccountSync(accountID: accountID)
                }
            } label: {
                Text("粘贴")
                    .font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.14)))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            #endif

            if !currentVal.isEmpty {
                Button {
                    KIWIKeyboard.dismiss()
                    relayE2EDrafts[accountID] = ""
                    KeychainVault.saveRelayE2EKey("", for: accountID)
                    store.saveAndReloadWidgets()
                    triggerSingleAccountSync(accountID: accountID)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func applyCredentialUpdate(
        rawInput: String,
        account: Binding<AIQuotaAccount>,
        immediateSync: Bool
    ) {
        let id = account.wrappedValue.id
        let platform = account.wrappedValue.platform
        let normalized = QuotaMonitorService.normalizeCredentialInput(rawInput, for: platform)
        tokenDrafts[id] = normalized
        KeychainVault.saveToken(normalized, for: id)
        account.wrappedValue.apiKeyHint = QuotaMonitorService.displayHint(for: normalized)
        if normalized.isEmpty {
            autoSyncTasks[id]?.cancel()
            account.wrappedValue.syncState = .unconfigured
            account.wrappedValue.hasFiveHourData = false
            account.wrappedValue.hasWeeklyData = false
            account.wrappedValue.lastSyncMessage = "已清空 API 凭证"
            store.saveAndReloadWidgets()
            return
        }
        store.saveAndReloadWidgets()

        autoSyncTasks[id]?.cancel()
        if immediateSync {
            triggerSingleAccountSync(accountID: id)
        } else {
            autoSyncTasks[id] = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 650_000_000)
                guard !Task.isCancelled else { return }
                triggerSingleAccountSync(accountID: id)
            }
        }
    }

    private func triggerSingleAccountSync(accountID: UUID) {
        guard let idx = store.quotaAccounts.firstIndex(where: { $0.id == accountID }) else { return }
        let targetAccount = store.quotaAccounts[idx]
        let requestedBridgeURL = store.quotaBridgeURL
        autoSyncTasks[accountID]?.cancel()
        Task { @MainActor in
            testingAccountID = accountID
            let (synced, _) = await QuotaMonitorService.syncSingleAccount(
                targetAccount,
                bridgeURLString: requestedBridgeURL
            )
            store.applyRefreshedRuntimeData(
                refreshedQuotas: [synced],
                requestedBridgeURL: requestedBridgeURL
            )
            if testingAccountID == accountID {
                testingAccountID = nil
            }
        }
    }

    private var addPlatformSheetContent: some View {
        NavigationStack {
            List {
                ForEach(AIQuotaPlatform.allCases) { platform in
                    let existingCount = store.quotaAccounts.filter { $0.platform == platform }.count
                    Button {
                        let nextNum = existingCount + 1
                        let newAccount = AIQuotaAccount(
                            platform: platform,
                            planLabel: "Gist / API",
                            connectionMode: (platform == .antigravity || existingCount >= 1) ? .lanBridge : .directAPI,
                            syncState: .unconfigured,
                            lastSyncMessage: existingCount >= 1 ? "请填写该卡片专属的独立 Gist 地址或 API 凭证" : "待配置凭证或中继",
                            accountAlias: existingCount >= 1 ? "账号 \(nextNum)" : ""
                        )
                        loadedSecretAccountIDs.insert(newAccount.id)
                        store.quotaAccounts.append(newAccount)
                        store.saveAndReloadWidgets()
                        showAddPlatformSheet = false
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: platform.symbolName)
                                .foregroundStyle(platform.brandColor)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(platform.displayName)
                                        .foregroundStyle(.white)
                                    if existingCount > 0 {
                                        Text("已添加 \(existingCount) 个 · 点击新增第 \(existingCount + 1) 个")
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundStyle(store.theme.accent.primaryColor)
                                    }
                                }
                                Text("支持配置独立 Gist 地址，桌面添加多个 \(platform.displayName) 组件选对应序号即可")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.5))
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
            .navigationTitle("新增 AI 平台 / 多 Gist 账号")
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.medium])
    }

    // MARK: - Regional AI Subscription Pricing, Unified Currency Conversion & X Quota Reset News Studio

    @MainActor
    private func refreshMarketDataNow() async {
        guard !isRefreshingMarket else { return }
        isRefreshingMarket = true
        defer { isRefreshingMarket = false }
        let live = await AIPricingMarketService.fetchLiveMarketData(existing: store.aiPricing)
        let merged = KIWIStore.mergeAIPricingRuntime(
            quotes: live.quotes,
            usdToCnyRate: live.usdToCnyRate,
            fxRatesFromUSD: live.fxRatesFromUSD,
            historicalFxRatesFromUSD: live.historicalFxRatesFromUSD,
            newsItems: live.newsItems,
            fxSourceDate: live.fxDate,
            errorMessage: live.errorMessage
        )
        store.aiPricing.marketQuotes = merged.aiPricing.marketQuotes
        store.aiPricing.usdToCnyRate = merged.aiPricing.usdToCnyRate
        store.aiPricing.fxRatesFromUSD = merged.aiPricing.fxRatesFromUSD
        store.aiPricing.historicalFxRatesFromUSD = merged.aiPricing.historicalFxRatesFromUSD
        store.aiPricing.newsItems = merged.aiPricing.newsItems
        store.aiPricing.fxSourceDate = merged.aiPricing.fxSourceDate
        store.aiPricing.lastSyncedAt = merged.aiPricing.lastSyncedAt
        store.aiPricing.lastSyncError = merged.aiPricing.lastSyncError
        store.saveAndReloadWidgets()
    }

    private var aiPricingPreviewAndControlsCard: some View {
        let accent = store.theme.resolvedAccentColor
        return KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 8) {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(accent)
                    Text("AI 全球各区订阅行情 · 桌面小组件预览")
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                    Spacer()
                    Button {
                        Task { @MainActor in
                            await refreshMarketDataNow()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10, weight: .bold))
                                .symbolEffect(.rotate, options: .repeating, isActive: isRefreshingMarket)
                            Text("刷新行情")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(accent.opacity(0.16)))
                    }
                    .buttonStyle(.plain)
                    .disabled(isRefreshingMarket)
                }

                AIPricingMatrixContentView(
                    pricing: store.aiPricing,
                    theme: store.theme,
                    size: .medium
                )
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.11), lineWidth: 0.8)
                        )
                )

                // 4-Mode Switcher
                HStack(spacing: 6) {
                    ForEach(AIPricingDisplayMode.allCases) { mode in
                        let selected = (store.aiPricing.displayMode == mode)
                        Button {
                            store.aiPricing.displayMode = mode
                            store.saveAndReloadWidgets()
                        } label: {
                            Text(mode.shortLabel)
                                .font(.system(size: 11, weight: selected ? .bold : .medium, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(selected ? accent : Color.white.opacity(0.08)))
                                .foregroundStyle(selected ? Color.black.opacity(0.92) : .white.opacity(0.84))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Unified Target Currency Bar
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("统一换算货币")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.76))
                        Spacer()
                        Text(store.aiPricing.hasLiveFX ? "实时汇率 (\(store.aiPricing.fxSourceDate.isEmpty ? "LIVE" : store.aiPricing.fxSourceDate))" : "参考汇率 · 点右上角更新实时")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.50))
                    }

                    HStack(spacing: 6) {
                        ForEach(AIPricingUnifiedCurrency.allCases) { cur in
                            let selected = (store.aiPricing.unifiedCurrency == cur)
                            Button {
                                store.aiPricing.unifiedCurrency = cur
                                store.aiPricing.preferCNYDisplay = (cur == .cny)
                                store.saveAndReloadWidgets()
                                if !store.aiPricing.hasLiveFX {
                                    Task { @MainActor in await refreshMarketDataNow() }
                                }
                            } label: {
                                Text(cur.displayName)
                                    .font(.system(size: 10.5, weight: selected ? .bold : .medium, design: .monospaced))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.78)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6.5)
                                    .background(Capsule().fill(selected ? Color.white : Color.white.opacity(0.08)))
                                    .foregroundStyle(selected ? Color.black : .white.opacity(0.86))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Compact Multi-Currency FX Ticker Strip
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            fxPill("USD/CNY", value: String(format: "%.2f", store.aiPricing.effectiveRate(for: "CNY")))
                            fxPill("USD/TRY", value: String(format: "%.2f", store.aiPricing.effectiveRate(for: "TRY")))
                            fxPill("USD/JPY", value: String(format: "%.1f", store.aiPricing.effectiveRate(for: "JPY")))
                            fxPill("USD/HKD", value: String(format: "%.2f", store.aiPricing.effectiveRate(for: "HKD")))
                            fxPill("USD/GBP", value: String(format: "%.2f", store.aiPricing.effectiveRate(for: "GBP")))
                        }
                    }
                }
            }
        }
    }

    private func fxPill(_ pair: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text(pair)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.52))
            Text(value)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.88))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }

    // MARK: - Regional Subscription Comparison Card (US / TR / JP / HK / NG / UK + Up/Down Trend)

    private var regionalSubscriptionComparisonCard: some View {
        let accent = store.theme.resolvedAccentColor
        let services = store.aiPricing.availableRegionalServiceNames
        let filteredItems = store.aiPricing.filteredRegionalItems()
        let cheapestID = filteredItems.first?.id
        let usBaselinePrice = filteredItems.first(where: { $0.region == .us }).map { store.aiPricing.unifiedPrice(for: $0) }
        let upColor = Color(red: 1.0, green: 0.42, blue: 0.38)
        let downColor = Color(red: 0.24, green: 0.88, blue: 0.62)

        return KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("全球各地区订阅价格比价（美/土/日/港/尼/英）")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.94))
                        Text("按实时多币种汇率换算为 \(store.aiPricing.unifiedCurrency.displayName)，显示 30 日折算成本涨跌（▲ 上涨 · ▼ 下降）")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.54))
                    }
                    Spacer(minLength: 4)
                }

                // Service Filter Strip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(services, id: \.self) { service in
                            let active = (store.aiPricing.selectedRegionalService == service)
                            Button {
                                store.aiPricing.selectedRegionalService = service
                                store.saveAndReloadWidgets()
                            } label: {
                                Text(service)
                                    .font(.system(size: 11, weight: active ? .bold : .medium, design: .rounded))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(active ? accent : Color.white.opacity(0.08)))
                                    .foregroundStyle(active ? Color.black.opacity(0.92) : .white.opacity(0.86))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(spacing: 8) {
                    ForEach(filteredItems) { item in
                        let trend = store.aiPricing.trendDisplay(for: item)
                        let unifiedVal = store.aiPricing.unifiedPrice(for: item)
                        let isCheapest = (item.id == cheapestID)
                        let savePct: Int? = {
                            guard let usVal = usBaselinePrice, usVal > 0, item.region != .us else { return nil }
                            let diff = Int((((usVal - unifiedVal) / usVal) * 100.0).rounded())
                            return abs(diff) >= 1 ? diff : nil
                        }()

                        Button {
                            regionalPriceDraft = String(format: "%.2f", item.localPrice)
                            editingRegionalItem = item
                        } label: {
                            HStack(spacing: 9) {
                                Text(item.region.flag)
                                    .font(.system(size: 18))
                                    .frame(width: 24)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 5) {
                                        Text(item.region.displayName)
                                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white)
                                        if isCheapest {
                                            Text("最低")
                                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                                .foregroundStyle(.black)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1.5)
                                                .background(Capsule().fill(downColor))
                                        }
                                        if let savePct {
                                            Text(savePct > 0 ? "较美区省\(savePct)%" : "较美区高\(-savePct)%")
                                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                                .foregroundStyle(savePct > 0 ? downColor.opacity(0.92) : upColor.opacity(0.88))
                                        }
                                    }
                                    Text("\(item.channelNote) · 原价 \(item.formattedLocalPrice)/月")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.52))
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 4)

                                VStack(alignment: .trailing, spacing: 2.5) {
                                    Text("\(store.aiPricing.formattedUnifiedPrice(for: item))/月")
                                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                                        .foregroundStyle(isCheapest ? downColor : .white)
                                        .monospacedDigit()

                                    Text(trend.badge)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(trend.isUp ? upColor : (trend.isDown ? downColor : .white.opacity(0.50)))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(
                                            Capsule().fill(
                                                trend.isUp ? upColor.opacity(0.16)
                                                : (trend.isDown ? downColor.opacity(0.16) : Color.white.opacity(0.08))
                                            )
                                        )
                                }
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.white.opacity(isCheapest ? 0.09 : 0.05))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(isCheapest ? downColor.opacity(0.32) : Color.white.opacity(0.08), lineWidth: 0.8)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("点击任意地区行可自定义更新该区最新 App Store / 官网当地月费，自动重算折合价格与涨跌幅。")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
    }

    // MARK: - AI Quota Reset Info Card (Inline Full-Text View · Zero External Jumps)

    private func resetAuthorDisplayName(for handle: String) -> String {
        switch handle.lowercased() {
        case "@_mohansolo": return "Gemini · @_mohansolo"
        case "@thsottiaux": return "Codex · Tibo (@thsottiaux)"
        case "@claudeai": return "Claude · @ClaudeAI"
        case "@cursor_ai": return "Cursor · @cursor_ai"
        default: return handle
        }
    }

    private func matchesResetSourceFilter(_ item: AIMarketNewsItem, filter: String) -> Bool {
        switch filter {
        case "ALL":
            return true
        case "@_mohansolo":
            let h = item.authorHandle.lowercased()
            let t = (item.title + " " + item.summary).lowercased()
            return h == "@_mohansolo" || t.contains("mohansolo") || t.contains("gemini") || t.contains("antigravity")
        case "@thsottiaux":
            let h = item.authorHandle.lowercased()
            let t = (item.title + " " + item.summary).lowercased()
            return h == "@thsottiaux" || t.contains("tibo") || t.contains("thsottiaux") || t.contains("codex")
        case "@ClaudeAI":
            let h = item.authorHandle.lowercased()
            let t = (item.title + " " + item.summary).lowercased()
            return h == "@claudeai" || t.contains("claude") || t.contains("anthropic")
        default:
            let h = item.authorHandle.lowercased()
            return h != "@_mohansolo" && h != "@thsottiaux" && h != "@claudeai"
        }
    }

    private var aiQuotaResetNewsCard: some View {
        let accent = store.theme.resolvedAccentColor
        let sourceFilters: [(id: String, label: String)] = [
            ("ALL", "全部频道"),
            ("@_mohansolo", "Gemini · @_mohansolo"),
            ("@thsottiaux", "Codex · Tibo"),
            ("@ClaudeAI", "Claude"),
            ("OTHER", "Cursor & 多源")
        ]
        let baseNews = filterResetAlertsOnly
            ? store.aiPricing.newsItems.filter(\.isResetHighlight)
            : store.aiPricing.newsItems
        let filteredNews = baseNews.filter { matchesResetSourceFilter($0, filter: selectedResetSourceFilter) }
        let displayedNews = AIPricingMarketSnapshot.curateQuotaFeed(
            filteredNews,
            maxTotal: 5,
            maxTweets: 2,
            maxNews: 3
        )
        let nowDate = Date()
        let tweetCount = displayedNews.filter { $0.sourceKind == .tweet }.count
        let newsCount = displayedNews.filter { $0.sourceKind == .news }.count

        return KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "bolt.badge.clock.fill")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(Color(kiwiHex: "#34D399"))
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("AI 额度重置信息 · 精选 \(displayedNews.count) 条")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.94))
                        Text("展示 5 条以内（当前推文 \(tweetCount) 条 · 新闻 \(newsCount) 条），标注时间并区分预告与已重置")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.56))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 5) {
                        Button {
                            Task { @MainActor in await refreshMarketDataNow() }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .symbolEffect(.rotate, options: .repeating, isActive: isRefreshingMarket)
                                Text("刷新")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                            }
                            .foregroundStyle(accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(accent.opacity(0.16)))
                        }
                        .buttonStyle(.plain)
                        .disabled(isRefreshingMarket)

                        Button {
                            filterResetAlertsOnly.toggle()
                        } label: {
                            Text(filterResetAlertsOnly ? "仅 Reset" : "全部")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(filterResetAlertsOnly ? .black : .white.opacity(0.86))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4.5)
                                .background(Capsule().fill(filterResetAlertsOnly ? Color(kiwiHex: "#34D399") : Color.white.opacity(0.10)))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // In-App Source Filter Chips (Zero External Redirects!)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(sourceFilters, id: \.id) { chip in
                            let selected = (selectedResetSourceFilter == chip.id)
                            Button {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                    selectedResetSourceFilter = chip.id
                                }
                            } label: {
                                Text(chip.label)
                                    .font(.system(size: 10.5, weight: selected ? .bold : .semibold, design: .rounded))
                                    .foregroundStyle(selected ? Color.black.opacity(0.92) : .white.opacity(0.86))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background(Capsule().fill(selected ? accent : Color.white.opacity(0.08)))
                                    .overlay(Capsule().strokeBorder(selected ? Color.clear : Color.white.opacity(0.14), lineWidth: 0.7))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Direct Inline Full-Text Reset Info Cards (<= 5 items: 1-2 tweets + 1-3 news, with explicit timestamps!)
                VStack(spacing: 9) {
                    if displayedNews.isEmpty {
                        Text("当前筛选条件下暂无匹配重置信息，可切换「全部频道」或点击右上角「刷新」重新拉取。")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.58))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.05)))
                    } else {
                        ForEach(displayedNews) { news in
                            let resolvedCat = news.resolvedCategory(relativeTo: nowDate)
                            let catColor = Color(kiwiHex: resolvedCat.tintHex)
                            let isUpcomingReset = (resolvedCat == .quotaReset)
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 5) {
                                    Text(resolvedCat.badgeText)
                                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                        .foregroundStyle(.black.opacity(0.92))
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 6.5)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(catColor))

                                    Text(news.sourceKind.labelCN)
                                        .font(.system(size: 9, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.84))
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 5.5)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color.white.opacity(0.12)))

                                    Text(resetAuthorDisplayName(for: news.authorHandle))
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(accent)
                                        .lineLimit(1)

                                    Spacer(minLength: 4)

                                    HStack(spacing: 3) {
                                        Image(systemName: "clock")
                                            .font(.system(size: 8.5, weight: .semibold))
                                        Text(news.formattedTimestampText(relativeTo: nowDate))
                                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                    }
                                    .foregroundStyle(.white.opacity(0.68))
                                    .fixedSize(horizontal: true, vertical: false)
                                }

                                Text(news.title)
                                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)

                                Text(news.summary)
                                    .font(.system(size: 11.5))
                                    .lineSpacing(3)
                                    .foregroundStyle(.white.opacity(0.76))
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(Color.white.opacity(isUpcomingReset ? 0.09 : 0.05))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                                            .strokeBorder(isUpcomingReset ? catColor.opacity(0.36) : Color.white.opacity(0.09), lineWidth: 0.8)
                                    )
                            )
                        }
                    }
                }

                // Optional Custom X / RSSHub Feed URL
                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        showCustomNewsFeedConfig.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(showCustomNewsFeedConfig ? "收起自定义 X / RSSHub 订阅源" : "配置自定义 X / RSSHub 实时推文源（可选）")
                                .font(.system(size: 11, weight: .medium))
                            Spacer()
                            Image(systemName: showCustomNewsFeedConfig ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9.5, weight: .bold))
                        }
                        .foregroundStyle(.white.opacity(0.62))
                    }
                    .buttonStyle(.plain)

                    if showCustomNewsFeedConfig {
                        HStack(spacing: 8) {
                            TextField(
                                "例如：https://rsshub.app/twitter/user/ClaudeAI",
                                text: Binding(
                                    get: { store.aiPricing.customNewsFeedURL },
                                    set: { newVal in
                                        store.aiPricing.customNewsFeedURL = newVal
                                        store.saveHostPreferencesAsync()
                                    }
                                )
                            )
                            .font(.system(size: 11.5, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(9)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))

                            Button {
                                KIWIKeyboard.dismiss()
                                Task { @MainActor in await refreshMarketDataNow() }
                            } label: {
                                Text("拉取")
                                    .font(.system(size: 11, weight: .bold))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 9)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(accent))
                                    .foregroundStyle(.black)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func regionalPriceEditorSheet(for item: AIRegionalSubscriptionItem) -> some View {
        NavigationStack {
            Form {
                Section("\(item.region.flag) \(item.region.displayName) · \(item.serviceName)") {
                    HStack {
                        Text("当地币种")
                        Spacer()
                        Text("\(item.region.currencyCode) (\(item.region.currencySymbol))")
                            .foregroundStyle(.secondary)
                    }
                    TextField("当地月费金额", text: $regionalPriceDraft)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle("更新地区订阅价")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { editingRegionalItem = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if let val = Double(regionalPriceDraft.trimmingCharacters(in: .whitespacesAndNewlines)),
                           val > 0,
                           let idx = store.aiPricing.regionalSubscriptions.firstIndex(where: { $0.id == item.id }) {
                            store.aiPricing.regionalSubscriptions[idx].previousLocalPrice = store.aiPricing.regionalSubscriptions[idx].localPrice
                            store.aiPricing.regionalSubscriptions[idx].localPrice = val
                            store.saveAndReloadWidgets()
                        }
                        editingRegionalItem = nil
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.medium])
    }

    private var liveTokenMarketCard: some View {
        let accent = store.theme.resolvedAccentColor
        return KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Label("全球旗舰模型实时 API 单价 ($ / 1M Tokens)", systemImage: "globe.americas.fill")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                    Spacer()
                    Text("OpenRouter Live")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(accent)
                }

                if store.aiPricing.marketQuotes.isEmpty {
                    Text("尚未拉取实时模型单价。点击上方「刷新行情」即可免 Key 直连公开目录获取最新输入/输出百万 Token 价格。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.58))
                        .padding(.vertical, 6)
                } else {
                    ForEach(store.aiPricing.marketQuotes) { quote in
                        HStack(spacing: 8) {
                            Text(quote.providerCode)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.black.opacity(0.9))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(accent))

                            VStack(alignment: .leading, spacing: 1.5) {
                                Text(quote.shortName)
                                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white)
                                Text(quote.contextLengthK > 0 ? "上下文 \(quote.contextLengthK)K · \(quote.id)" : quote.id)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.48))
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            VStack(alignment: .trailing, spacing: 1.5) {
                                Text(quote.formattedPairUSD)
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(accent)
                                Text("输入 / 输出")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.white.opacity(0.46))
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    private var subscriptionTiersLedgerCard: some View {
        let accent = store.theme.resolvedAccentColor
        return KIWISurfaceCard(theme: store.theme, cornerRadius: 26, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("主流 AI 编程订阅行情 & 我的月度账本")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.94))
                        Text("勾选你正在付费的套餐，自动精算月供与日均摊销：\(store.aiPricing.formattedMonthlyBurnHeadline)/月（\(store.aiPricing.formattedDailyAmortizedText)）")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.58))
                    }
                    Spacer(minLength: 6)
                    Button {
                        showAddCustomSubSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)
                }

                ForEach(store.aiPricing.subscriptionTiers) { item in
                    HStack(spacing: 10) {
                        Button {
                            if let idx = store.aiPricing.subscriptionTiers.firstIndex(where: { $0.id == item.id }) {
                                store.aiPricing.subscriptionTiers[idx].isSubscribed.toggle()
                                if store.aiPricing.subscribedItems.count == 1 && store.aiPricing.subscriptionTiers[idx].isSubscribed {
                                    store.aiPricing.displayMode = .mySubscriptions
                                }
                                store.saveAndReloadWidgets()
                            }
                        } label: {
                            Image(systemName: item.isSubscribed ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(item.isSubscribed ? accent : .white.opacity(0.35))
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.tierName)
                                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white)
                                Text(item.platform.shortCode)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(item.platform.brandColor)
                            }
                            Text(item.quotaSummary)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.50))
                        }

                        Spacer(minLength: 4)

                        Text("\(item.formattedPrice(preferCNY: store.aiPricing.preferCNYDisplay, usdToCny: store.aiPricing.usdToCnyRate))/月")
                            .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(item.isSubscribed ? accent : .white.opacity(0.86))
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private var addCustomSubscriptionSheet: some View {
        NavigationStack {
            Form {
                Section("自定义 AI 订阅或 API 月预算") {
                    Picker("所属平台", selection: $customSubPlatform) {
                        ForEach(AIQuotaPlatform.allCases) { p in
                            Text(p.displayName).tag(p)
                        }
                    }
                    TextField("套餐名称（如 DeepSeek API 月预算）", text: $customSubName)
                    TextField("月费金额", text: $customSubPrice)
                        .keyboardType(.decimalPad)
                    Picker("计价币种", selection: $customSubCurrency) {
                        Text("美元 ($ USD)").tag("USD")
                        Text("人民币 (¥ CNY)").tag("CNY")
                    }
                }
            }
            .navigationTitle("添加自定义订阅项")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showAddCustomSubSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加") {
                        let name = customSubName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let val = Double(customSubPrice.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                        guard !name.isEmpty, val > 0 else { return }
                        let created = AISubscriptionTierItem(
                            platform: customSubPlatform,
                            tierName: name,
                            monthlyPrice: val,
                            currency: customSubCurrency,
                            quotaSummary: "自定义订阅/预算项",
                            isSubscribed: true
                        )
                        store.aiPricing.subscriptionTiers.insert(created, at: 0)
                        store.aiPricing.displayMode = .mySubscriptions
                        store.saveAndReloadWidgets()
                        customSubName = ""
                        showAddCustomSubSheet = false
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
        .presentationDetents([.medium])
    }
}
