import Foundation
import CryptoKit

// MARK: - Secure Multi-Platform AI Quota Sync Engine (LAN + Non-LAN 5G Encrypted Remote Relay)
// Guarantees:
// 1. Strict `connectionMode` dispatch + isolated Keychain slots for Official Direct API vs Custom Endpoint.
// 2. Honest per-window availability (`hasFiveHourData` / `hasWeeklyData`) — NEVER copies 5H into missing weekly
//    and NEVER fabricates 5H rolling windows from billing spend or cumulative balances!
// 3. Real sampling timestamps (`sampledAt`) and absolute reset timestamps (`resetAt` / `weeklyResetAt`) with
//    automatic staleness detection (> 15 min -> `.stale`) so stopped relays never look "just synced".
// 4. Strict Custom Endpoint payload validation — HTTP 200 `{}` fails cleanly instead of showing fake 100%.

public struct KIWIBridgeResponseDTO: Codable, Sendable {
    public struct ItemDTO: Codable, Sendable {
        public var platform: String
        public var planLabel: String?
        public var usedValue: Double?
        public var totalLimit: Double?
        public var weeklyUsedValue: Double?
        public var weeklyTotalLimit: Double?
        public var unit: String?
        public var resetInSeconds: Int?
        public var weeklyResetInSeconds: Int?
        public var resetAt: Double?
        public var weeklyResetAt: Double?
        public var sampledAt: Double?
        public var metricKind: String?
        public var secondaryLabel: String?
    }
    public var sampledAt: Double?
    public var accounts: [ItemDTO]
}

/// Optional End-to-End Encrypted Envelope (AES-256-GCM + HKDF-SHA256)
private struct KIWIEncryptedEnvelopeDTO: Decodable {
    let encrypted: Bool
    let alg: String
    let salt: String       // Base64 16-byte salt
    let nonce: String      // Base64 12-byte GCM nonce
    let ciphertext: String // Base64 ciphertext
    let tag: String        // Base64 16-byte GCM auth tag
}

public enum QuotaMonitorService {
    /// Relay payloads older than 15 minutes are flagged as `.stale`.
    private static let staleThresholdSeconds: TimeInterval = 15 * 60

    /// Refreshes all enabled accounts via Secure Remote Relay / LAN Bridge and per-platform real APIs.
    public static func refreshAccounts(
        existing: [AIQuotaAccount],
        bridgeURLString: String
    ) async -> [AIQuotaAccount] {
        let knownKeys = existing.flatMap { [$0.id.uuidString, "custom." + $0.id.uuidString] }
        KeychainVault.migrateAllLegacySecrets(knownAccountKeys: knownKeys)

        var updated = rollExpiredWindows(accounts: existing)
        let now = Date()

        let trimmedBridge = bridgeURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        var bridgeDeliveredPlatforms: Set<AIQuotaPlatform> = []

        if !trimmedBridge.isEmpty {
            let relayResult = await fetchSecureBridgeOrRelay(urlString: trimmedBridge)
            if case .success(let bridgeDTO) = relayResult {
                let isRemote = isNonLANAddress(trimmedBridge)
                for item in bridgeDTO.accounts {
                    guard let platform = AIQuotaPlatform(rawValue: item.platform) else { continue }
                    bridgeDeliveredPlatforms.insert(platform)
                    let matchingIndices = updated.indices.filter { updated[$0].platform == platform }
                    if matchingIndices.isEmpty {
                        var created = AIQuotaAccount(
                            platform: platform,
                            planLabel: item.planLabel ?? "Remote Sync",
                            usedValue: item.usedValue ?? 100,
                            totalLimit: max(0.01, item.totalLimit ?? 100),
                            unit: item.unit ?? "%",
                            connectionMode: .lanBridge,
                            syncState: .live,
                            lastSyncMessage: "实时同步成功",
                            secondaryLabel: item.secondaryLabel ?? "Live Relay",
                            lastSyncedAt: now
                        )
                        applyBridgeItem(item, rootSampledAt: bridgeDTO.sampledAt, to: &created, now: now, isRemote: isRemote)
                        updated.append(created)
                    } else {
                        for idx in matchingIndices {
                            let mode = updated[idx].connectionMode
                            let isUnconfiguredDirect = (mode == .directAPI && !KeychainVault.hasToken(for: updated[idx].id))
                            if mode == .lanBridge || isUnconfiguredDirect {
                                applyBridgeItem(item, rootSampledAt: bridgeDTO.sampledAt, to: &updated[idx], now: now, isRemote: isRemote)
                            }
                        }
                    }
                }
            }
        }

        // Sync individual accounts concurrently via Direct Cloud API / Custom Endpoint (prevents WidgetKit timeouts!)
        let indicesToSync = updated.indices.filter { idx in
            guard updated[idx].isEnabled else { return false }
            let mode = updated[idx].connectionMode
            let handledByBridge = bridgeDeliveredPlatforms.contains(updated[idx].platform)
                && (mode == .lanBridge || (mode == .directAPI && !KeychainVault.hasToken(for: updated[idx].id)))
            return !handledByBridge
        }

        if !indicesToSync.isEmpty {
            let snapshotAccounts = updated
            let syncedPairs: [(Int, AIQuotaAccount)] = await withTaskGroup(of: (Int, AIQuotaAccount).self) { group in
                for idx in indicesToSync {
                    let target = snapshotAccounts[idx]
                    group.addTask {
                        let (synced, _) = await syncSingleAccount(target, bridgeURLString: trimmedBridge)
                        return (idx, synced)
                    }
                }
                var results: [(Int, AIQuotaAccount)] = []
                for await pair in group {
                    results.append(pair)
                }
                return results
            }
            for (idx, synced) in syncedPairs {
                updated[idx] = synced
            }
        }

        return updated
    }

    /// Tests and syncs a single account on demand, returning updated account + round-trip latency in ms.
    public static func syncSingleAccount(
        _ account: AIQuotaAccount,
        bridgeURLString: String
    ) async -> (AIQuotaAccount, Int) {
        let start = CFAbsoluteTimeGetCurrent()
        var copy = account
        let customEndpoint = account.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBridge = bridgeURLString.trimmingCharacters(in: .whitespacesAndNewlines)

        // Dispatch STRICTLY according to user's selected `connectionMode` with isolated Keychain slots!
        switch account.connectionMode {
        case .lanBridge:
            guard !trimmedBridge.isEmpty else {
                if copy.syncState != .manual {
                    copy.syncState = .unconfigured
                    copy.hasFiveHourData = false
                    copy.hasWeeklyData = false
                    copy.lastSyncMessage = "请配置 HTTPS 远程中继 / gist://<ID> 或局域网 Bridge"
                }
                return (copy, elapsedMs(from: start))
            }

            let relayResult = await fetchSecureBridgeOrRelay(urlString: trimmedBridge)
            switch relayResult {
            case .success(let dto):
                if let matched = dto.accounts.first(where: { $0.platform == account.platform.rawValue }) {
                    applyBridgeItem(matched, rootSampledAt: dto.sampledAt, to: &copy, now: Date(), isRemote: isNonLANAddress(trimmedBridge))
                } else {
                    copy.syncState = .error
                    copy.lastSyncMessage = "中继连通正常，但返回中未包含 \(account.platform.displayName)"
                }
            case .failure(let err):
                copy.syncState = .error
                copy.lastSyncMessage = err.localizedDescription
            }
            return (copy, elapsedMs(from: start))

        case .customEndpoint:
            guard !customEndpoint.isEmpty, let url = URL(string: customEndpoint) else {
                copy.syncState = .error
                copy.lastSyncMessage = customEndpoint.isEmpty ? "请填写自定义 HTTPS JSON 接口地址" : "自定义接口 URL 格式无效"
                return (copy, elapsedMs(from: start))
            }
            if url.scheme?.lowercased() == "http" && isNonLANHost(url.host ?? "") {
                copy.syncState = .error
                copy.lastSyncMessage = "安全拦截：公网环境必须使用 HTTPS 加密连接"
                return (copy, elapsedMs(from: start))
            }
            // Uses dedicated custom-endpoint credential slot — NEVER reads the official Direct API token!
            let customBearer = KeychainVault.loadCustomEndpointToken(for: account.id).trimmingCharacters(in: .whitespacesAndNewlines)
            if let custom = await fetchCustomQuotaJSON(url: url, bearer: customBearer) {
                if let u5 = custom.fiveHourUsed, let l5 = custom.fiveHourLimit {
                    copy.usedValue = u5
                    copy.totalLimit = l5
                    copy.hasFiveHourData = true
                } else {
                    copy.hasFiveHourData = false
                }
                if let uw = custom.weeklyUsed, let lw = custom.weeklyLimit {
                    copy.weeklyUsedValue = uw
                    copy.weeklyTotalLimit = lw
                    copy.hasWeeklyData = true
                } else {
                    copy.hasWeeklyData = false
                }
                copy.metricKind = .rollingWindow
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = "自定义 HTTPS 接口同步成功 (\(elapsedMs(from: start))ms)"
                return (copy, elapsedMs(from: start))
            } else {
                copy.syncState = .error
                copy.hasFiveHourData = false
                copy.hasWeeklyData = false
                copy.lastSyncMessage = "自定义接口请求失败或返回缺少有效用量/上限字段"
                return (copy, elapsedMs(from: start))
            }

        case .manualOrPush:
            return (copy, elapsedMs(from: start))

        case .directAPI:
            break
        }

        // Direct Official Cloud HTTPS APIs (Uses dedicated Official API Token slot!)
        let token = KeychainVault.loadToken(for: account.id).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else {
            if copy.syncState != .manual {
                copy.syncState = .unconfigured
                copy.hasFiveHourData = false
                copy.hasWeeklyData = false
                copy.lastSyncMessage = "未填写官方 API Key / OAuth Token"
            }
            return (copy, elapsedMs(from: start))
        }

        switch account.platform {
        case .claudeCode:
            if let res = await fetchClaudeOAuthUsage(token: token) {
                copy.metricKind = .rollingWindow
                if let u5 = res.fiveHourPct {
                    copy.usedValue = u5
                    copy.totalLimit = 100
                    copy.hasFiveHourData = true
                } else {
                    copy.hasFiveHourData = false
                }
                if let u7 = res.sevenDayPct {
                    copy.weeklyUsedValue = u7
                    copy.weeklyTotalLimit = 100
                    copy.hasWeeklyData = true
                } else {
                    copy.hasWeeklyData = false
                }
                if let r5 = res.fiveHourReset { copy.resetDate = r5 }
                if let r7 = res.sevenDayReset { copy.weeklyResetDate = r7 }
                copy.unit = "%"
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = "Anthropic OAuth 直连同步成功 (\(elapsedMs(from: start))ms)"
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "Claude OAuth 鉴权失败或 Token 已过期"
            }

        case .codex:
            if token.hasPrefix("sk-") {
                // OpenAI Organization Costs API reports 7-day billing spend (NOT a 5H rolling window!)
                if let res = await fetchOpenAIOrgUsage(apiKey: token, weeklyCap: copy.weeklyTotalLimit) {
                    copy.metricKind = .billingSpend
                    copy.hasFiveHourData = false
                    copy.hasWeeklyData = true
                    copy.weeklyUsedValue = min(copy.weeklyTotalLimit, res.weeklyUsed)
                    copy.unit = "$"
                    copy.secondaryLabel = String(format: "7D 账单 $%.2f", res.weeklyUsed)
                    copy.syncState = .live
                    copy.lastSyncedAt = Date()
                    copy.lastSyncMessage = String(format: "OpenAI 7日账单同步成功 ($%.2f · 无 5H 滚动窗口)", res.weeklyUsed)
                } else {
                    copy.syncState = .error
                    copy.lastSyncMessage = "OpenAI Organization Costs API 请求失败"
                }
            } else if let res = await fetchCodexWhamUsage(accessToken: token) {
                copy.metricKind = .rollingWindow
                if let p5 = res.fiveHourPct {
                    copy.usedValue = p5
                    copy.totalLimit = 100
                    copy.hasFiveHourData = true
                } else {
                    copy.hasFiveHourData = false
                }
                if let p7 = res.weeklyPct {
                    copy.weeklyUsedValue = p7
                    copy.weeklyTotalLimit = 100
                    copy.hasWeeklyData = true
                } else {
                    copy.hasWeeklyData = false
                }
                if let r5 = res.fiveHourReset { copy.resetDate = r5 }
                if let r7 = res.weeklyReset { copy.weeklyResetDate = r7 }
                copy.unit = "%"
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = "Codex OAuth 直连同步成功 (\(elapsedMs(from: start))ms)"
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "Codex wham/usage 鉴权失败"
            }

        case .cursor:
            // Cursor API reports monthly request pool (NOT a 5H rolling window)
            if let res = await fetchCursorUsage(sessionOrBearer: token) {
                copy.metricKind = .accountBalance
                copy.hasFiveHourData = false
                copy.hasWeeklyData = true
                copy.weeklyUsedValue = res.used
                copy.weeklyTotalLimit = max(1, res.limit)
                copy.unit = "req"
                copy.secondaryLabel = "月度 \(Int(res.used))/\(Int(res.limit))"
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = "Cursor 月度请求同步 (\(Int(res.used))/\(Int(res.limit)))"
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "Cursor Session Token 无效或已过期"
            }

        case .openRouter:
            // OpenRouter API reports cumulative credit usage vs total limit (NOT a 5H rolling window)
            if let res = await fetchOpenRouterCredits(apiKey: token) {
                copy.metricKind = .accountBalance
                copy.hasFiveHourData = false
                copy.hasWeeklyData = true
                copy.weeklyUsedValue = res.totalUsed
                copy.weeklyTotalLimit = max(0.01, res.limit)
                copy.unit = "$"
                copy.secondaryLabel = String(format: "累计 $%.2f/$%.2f", res.totalUsed, res.limit)
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = String(format: "OpenRouter 累计已用 $%.2f / 总额 $%.2f", res.totalUsed, res.limit)
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "OpenRouter API Key 校验失败"
            }

        case .deepSeek:
            // DeepSeek API reports account balance (NOT a 5H rolling window)
            if let bal = await fetchDeepSeekBalance(apiKey: token) {
                let cap = max(bal.balance, copy.weeklyTotalLimit)
                let used = max(0, cap - bal.balance)
                copy.metricKind = .accountBalance
                copy.hasFiveHourData = false
                copy.hasWeeklyData = true
                copy.weeklyUsedValue = used
                copy.weeklyTotalLimit = max(0.01, cap)
                copy.unit = bal.currency == "USD" ? "$" : "¥"
                copy.secondaryLabel = String(format: "余额 %.2f %@", bal.balance, bal.currency)
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = String(format: "DeepSeek 账户可用余额 %.2f %@", bal.balance, bal.currency)
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "DeepSeek API Key 校验失败"
            }

        case .antigravity:
            if await verifyGeminiAPIKey(apiKey: token) {
                if !trimmedBridge.isEmpty {
                    let relayResult = await fetchSecureBridgeOrRelay(urlString: trimmedBridge)
                    if case .success(let dto) = relayResult,
                       let matched = dto.accounts.first(where: { $0.platform == "antigravity" }) {
                        applyBridgeItem(matched, rootSampledAt: dto.sampledAt, to: &copy, now: Date(), isRemote: isNonLANAddress(trimmedBridge))
                    } else {
                        copy.hasFiveHourData = false
                        copy.hasWeeklyData = false
                        copy.syncState = .live
                        copy.lastSyncedAt = Date()
                        copy.lastSyncMessage = "Gemini API 连通正常（配额窗口请绑定加密远程中继）"
                    }
                } else {
                    copy.hasFiveHourData = false
                    copy.hasWeeklyData = false
                    copy.syncState = .live
                    copy.lastSyncedAt = Date()
                    copy.lastSyncMessage = "Gemini API 连通正常（配额窗口请绑定加密远程中继）"
                }
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "API Key 校验失败，建议使用加密远程中继或私有 Gist 同步"
            }
        }

        return (copy, elapsedMs(from: start))
    }

    public static func rollExpiredWindows(accounts: [AIQuotaAccount], now: Date = Date()) -> [AIQuotaAccount] {
        accounts.map { item in
            var copy = item
            // Only advance rolling windows for fresh live/manual accounts (do not disguise stale relay timestamps!)
            guard copy.syncState == .live || copy.syncState == .manual else {
                return copy
            }
            while copy.resetDate <= now {
                copy.resetDate = copy.resetDate.addingTimeInterval(5 * 3600)
            }
            while copy.weeklyResetDate <= now {
                copy.weeklyResetDate = copy.weeklyResetDate.addingTimeInterval(7 * 86400)
            }
            return copy
        }
    }

    // MARK: - Secure Non-LAN Remote Relay Engine (Private Gist + HTTPS Tunnel + CryptoKit AES-256-GCM)

    public enum RelayError: LocalizedError, Sendable {
        case invalidURL
        case insecurePublicHTTP
        case httpStatus(Int)
        case missingE2EPassphrase
        case decryptionFailed
        case invalidPayload

        public var errorDescription: String? {
            switch self {
            case .invalidURL: return "中继地址格式无效（支持 https://... 或 gist://<GIST_ID>）"
            case .insecurePublicHTTP: return "安全拦截：非局域网公网地址必须使用 HTTPS 加密协议"
            case .httpStatus(let code): return "远程中继返回 HTTP \(code)（请检查鉴权 Token）"
            case .missingE2EPassphrase: return "收到端到端加密数据，请在设置中填入 E2E 解密口令"
            case .decryptionFailed: return "AES-256-GCM 解密失败，请确认手机与电脑端 E2E 口令一致"
            case .invalidPayload: return "返回数据解析失败（未找到有效的配额 JSON）"
            }
        }
    }

    public static func isNonLANAddress(_ raw: String) -> Bool {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lower.hasPrefix("gist://") { return true }
        guard let host = URL(string: raw)?.host else { return false }
        return isNonLANHost(host)
    }

    private static func isNonLANHost(_ host: String) -> Bool {
        let h = host.lowercased()
        if h == "localhost" || h == "127.0.0.1" || h == "::1" || h.hasSuffix(".local") {
            return false
        }
        if h.hasPrefix("192.168.") || h.hasPrefix("10.") {
            return false
        }
        if h.hasPrefix("172.") {
            let parts = h.split(separator: ".")
            if parts.count >= 2, let second = Int(parts[1]), (16...31).contains(second) {
                return false
            }
        }
        return true
    }

    public static func fetchSecureBridgeOrRelay(urlString: String) async -> Result<KIWIBridgeResponseDTO, RelayError> {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        let relayToken = KeychainVault.loadSecret(forKey: KeychainVault.remoteRelayTokenKey)
        let e2ePassphrase = KeychainVault.loadSecret(forKey: KeychainVault.remoteRelayE2EKey)

        // Path 1: Zero-Port Private GitHub Gist Cloud Relay (`gist://<GIST_ID>`)
        if trimmed.lowercased().hasPrefix("gist://") {
            let gistID = String(trimmed.dropFirst("gist://".count)).trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            guard !gistID.isEmpty, let gistURL = URL(string: "https://api.github.com/gists/\(gistID)") else {
                return .failure(.invalidURL)
            }
            var req = URLRequest(url: gistURL)
            req.timeoutInterval = 6.0
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
            if !relayToken.isEmpty {
                req.setValue("Bearer \(relayToken)", forHTTPHeaderField: "Authorization")
            }

            struct GistResp: Decodable {
                struct GistFile: Decodable { let content: String? }
                let files: [String: GistFile]
                let updated_at: String?
            }

            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  let http = resp as? HTTPURLResponse else {
                return .failure(.invalidPayload)
            }
            guard (200..<300).contains(http.statusCode) else {
                return .failure(.httpStatus(http.statusCode))
            }
            guard let gist = try? JSONDecoder().decode(GistResp.self, from: data),
                  let rawContent = gist.files["kiwi_quota.json"]?.content ?? gist.files.values.first?.content,
                  let innerData = rawContent.data(using: .utf8) else {
                return .failure(.invalidPayload)
            }
            let decoded = decodeOrDecryptBridgeData(innerData, passphrase: e2ePassphrase)
            if case .success(var dto) = decoded, dto.sampledAt == nil, let updatedAt = gist.updated_at {
                let iso = ISO8601DateFormatter()
                iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                let isoFallback = ISO8601DateFormatter()
                if let gistDate = iso.date(from: updatedAt) ?? isoFallback.date(from: updatedAt) {
                    dto.sampledAt = gistDate.timeIntervalSince1970
                }
                return .success(dto)
            }
            return decoded
        }

        // Path 2: HTTPS Remote Tunnel / Cloudflare Worker / Tailscale / RFC1918 LAN HTTP
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), (scheme == "http" || scheme == "https") else {
            return .failure(.invalidURL)
        }
        if scheme == "http" && isNonLANHost(url.host ?? "") {
            return .failure(.insecurePublicHTTP)
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if !relayToken.isEmpty {
            req.setValue("Bearer \(relayToken)", forHTTPHeaderField: "Authorization")
        }

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse else {
            return .failure(.invalidPayload)
        }
        guard (200..<300).contains(http.statusCode) else {
            return .failure(.httpStatus(http.statusCode))
        }
        return decodeOrDecryptBridgeData(data, passphrase: e2ePassphrase)
    }

    private static func decodeOrDecryptBridgeData(_ data: Data, passphrase: String) -> Result<KIWIBridgeResponseDTO, RelayError> {
        if let envelope = try? JSONDecoder().decode(KIWIEncryptedEnvelopeDTO.self, from: data), envelope.encrypted {
            guard !passphrase.isEmpty else {
                return .failure(.missingE2EPassphrase)
            }
            guard let salt = Data(base64Encoded: envelope.salt),
                  let nonceBytes = Data(base64Encoded: envelope.nonce),
                  let cipherBytes = Data(base64Encoded: envelope.ciphertext),
                  let tagBytes = Data(base64Encoded: envelope.tag),
                  let nonce = try? AES.GCM.Nonce(data: nonceBytes) else {
                return .failure(.decryptionFailed)
            }

            let inputKey = SymmetricKey(data: Data(passphrase.utf8))
            let derivedKey = HKDF<SHA256>.deriveKey(
                inputKeyMaterial: inputKey,
                salt: salt,
                info: Data("KIWI-QUOTA-E2E-V1".utf8),
                outputByteCount: 32
            )

            guard let sealedBox = try? AES.GCM.SealedBox(nonce: nonce, ciphertext: cipherBytes, tag: tagBytes),
                  let plaintext = try? AES.GCM.open(sealedBox, using: derivedKey),
                  let dto = try? JSONDecoder().decode(KIWIBridgeResponseDTO.self, from: plaintext) else {
                return .failure(.decryptionFailed)
            }
            return .success(dto)
        }

        if let dto = try? JSONDecoder().decode(KIWIBridgeResponseDTO.self, from: data) {
            return .success(dto)
        }
        return .failure(.invalidPayload)
    }

    private static func elapsedMs(from start: CFAbsoluteTime) -> Int {
        max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000).rounded()))
    }

    private static func applyBridgeItem(
        _ item: KIWIBridgeResponseDTO.ItemDTO,
        rootSampledAt: Double?,
        to acc: inout AIQuotaAccount,
        now: Date,
        isRemote: Bool
    ) {
        let validEpoch: (Double?) -> Double? = { raw in
            guard let val = raw, val.isFinite, val > 0 else { return nil }
            return val
        }
        let sampledEpoch = validEpoch(item.sampledAt) ?? validEpoch(rootSampledAt)
        let sampleDate = sampledEpoch.map { Date(timeIntervalSince1970: $0) } ?? now
        let ageSeconds = max(0, now.timeIntervalSince(sampleDate))
        let missingTimestampOnRemote = (sampledEpoch == nil && isRemote)
        let isStale = missingTimestampOnRemote || (sampledEpoch != nil && ageSeconds > staleThresholdSeconds)

        if let u5 = item.usedValue, let l5 = item.totalLimit, l5 > 0, u5 >= 0 {
            acc.usedValue = u5
            acc.totalLimit = l5
            acc.hasFiveHourData = true
        } else {
            acc.hasFiveHourData = false
        }

        if let wUsed = item.weeklyUsedValue, let wLim = item.weeklyTotalLimit, wLim > 0, wUsed >= 0 {
            acc.weeklyUsedValue = wUsed
            acc.weeklyTotalLimit = wLim
            acc.hasWeeklyData = true
        } else {
            acc.hasWeeklyData = false
        }

        if let rawKind = item.metricKind, let parsedKind = QuotaMetricKind(rawValue: rawKind) {
            acc.metricKind = parsedKind
        } else {
            acc.metricKind = .rollingWindow
        }

        if let label = item.planLabel { acc.planLabel = label }
        if let unit = item.unit { acc.unit = unit }

        // Prefer absolute epoch reset timestamps; fall back relative to `sampleDate` (NEVER `now`!)
        if let rAt = item.resetAt {
            acc.resetDate = Date(timeIntervalSince1970: rAt)
        } else if let sec = item.resetInSeconds {
            acc.resetDate = sampleDate.addingTimeInterval(TimeInterval(max(60, sec)))
        }
        if let wAt = item.weeklyResetAt {
            acc.weeklyResetDate = Date(timeIntervalSince1970: wAt)
        } else if let wSec = item.weeklyResetInSeconds {
            acc.weeklyResetDate = sampleDate.addingTimeInterval(TimeInterval(max(300, wSec)))
        }

        if let sub = item.secondaryLabel { acc.secondaryLabel = sub }

        acc.lastSyncedAt = sampleDate
        if !acc.hasFiveHourData && !acc.hasWeeklyData {
            acc.syncState = .error
            acc.lastSyncMessage = "中继返回缺少有效的用量与上限数据"
        } else if isStale {
            acc.syncState = .stale
            if missingTimestampOnRemote {
                acc.lastSyncMessage = "远程中继缺少采样时间戳，无法确认数据时效"
            } else {
                let mins = max(1, Int((ageSeconds / 60.0).rounded()))
                acc.lastSyncMessage = "中继数据已过期（上次采样于 \(mins) 分钟前）"
            }
        } else {
            acc.syncState = .live
            acc.lastSyncMessage = isRemote ? "已通过加密远程云中继实时同步 (5G 可用)" : "已通过局域网 Bridge 实时同步"
        }
    }

    // MARK: - Direct Cloud Provider APIs

    private static func fetchClaudeOAuthUsage(
        token: String
    ) async -> (fiveHourPct: Double?, sevenDayPct: Double?, fiveHourReset: Date?, sevenDayReset: Date?)? {
        guard let url = URL(string: "https://api.anthropic.com/api/oauth/usage") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        struct ClaudeUsageResp: Decodable {
            struct Window: Decodable {
                let utilization: Double?
                let resets_at: String?
            }
            let five_hour: Window?
            let seven_day: Window?
        }

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let parsed = try? JSONDecoder().decode(ClaudeUsageResp.self, from: data) else {
            return nil
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoFallback = ISO8601DateFormatter()
        let parseDate: (String?) -> Date? = { raw in
            guard let raw else { return nil }
            return iso.date(from: raw) ?? isoFallback.date(from: raw)
        }

        let normalize: (ClaudeUsageResp.Window?) -> Double? = { win in
            guard let raw = win?.utilization else { return nil }
            return (raw <= 1.0 && raw > 0 && win?.resets_at == nil) ? raw * 100.0 : raw
        }

        let pct5 = normalize(parsed.five_hour)
        let pct7 = normalize(parsed.seven_day)
        guard pct5 != nil || pct7 != nil else { return nil }
        return (pct5, pct7, parseDate(parsed.five_hour?.resets_at), parseDate(parsed.seven_day?.resets_at))
    }

    private static func fetchCodexWhamUsage(
        accessToken: String
    ) async -> (fiveHourPct: Double?, weeklyPct: Double?, fiveHourReset: Date?, weeklyReset: Date?)? {
        guard let url = URL(string: "https://chatgpt.com/backend-api/wham/usage") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        struct WhamUsageResp: Decodable {
            struct WindowInfo: Decodable {
                let used_percent: Double?
                let reset_at: Double?
            }
            struct RateLimit: Decodable {
                let primary_window: WindowInfo?
                let secondary_window: WindowInfo?
            }
            let rate_limit: RateLimit?
        }

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let parsed = try? JSONDecoder().decode(WhamUsageResp.self, from: data),
              let rl = parsed.rate_limit else {
            return nil
        }

        let p5 = rl.primary_window?.used_percent
        let p7 = rl.secondary_window?.used_percent
        guard p5 != nil || p7 != nil else { return nil }
        let r5 = rl.primary_window?.reset_at.map { Date(timeIntervalSince1970: $0) }
        let r7 = rl.secondary_window?.reset_at.map { Date(timeIntervalSince1970: $0) }
        return (p5, p7, r5, r7)
    }

    private static func fetchOpenAIOrgUsage(
        apiKey: String,
        weeklyCap: Double
    ) async -> (weeklyUsed: Double, cap: Double)? {
        let now = Int(Date().timeIntervalSince1970)
        let sevenDaysAgo = now - 7 * 86400
        guard let url = URL(string: "https://api.openai.com/v1/organization/costs?start_time=\(sevenDaysAgo)&bucket_width=1d") else {
            return nil
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        struct CostsResp: Decodable {
            struct Bucket: Decodable {
                struct Result: Decodable {
                    struct Amount: Decodable { let value: Double? }
                    let amount: Amount?
                }
                let start_time: Int?
                let results: [Result]?
            }
            let data: [Bucket]?
        }

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let parsed = try? JSONDecoder().decode(CostsResp.self, from: data),
              let buckets = parsed.data else {
            return nil
        }

        var weekSpend = 0.0
        for b in buckets {
            weekSpend += (b.results ?? []).compactMap { $0.amount?.value }.reduce(0, +)
        }
        return (weekSpend, max(0.01, weeklyCap))
    }

    private static func fetchCursorUsage(sessionOrBearer: String) async -> (used: Double, limit: Double)? {
        guard let url = URL(string: "https://www.cursor.com/api/usage") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        req.cachePolicy = .reloadIgnoringLocalCacheData
        if sessionOrBearer.contains("WorkosCursorSessionToken=") {
            req.setValue(sessionOrBearer, forHTTPHeaderField: "Cookie")
        } else {
            req.setValue("WorkosCursorSessionToken=\(sessionOrBearer)", forHTTPHeaderField: "Cookie")
            req.setValue("Bearer \(sessionOrBearer)", forHTTPHeaderField: "Authorization")
        }

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        if let gpt4 = json["gpt-4"] as? [String: Any] {
            let num = (gpt4["numRequests"] as? Double)
                ?? (gpt4["numRequests"] as? Int).map { Double($0) }
            if let num {
                let maxReq = (gpt4["maxRequestUsage"] as? Double)
                    ?? (gpt4["maxRequestUsage"] as? Int).map { Double($0) }
                    ?? 500.0
                return (num, maxReq)
            }
        }
        return nil
    }

    private static func fetchOpenRouterCredits(apiKey: String) async -> (totalUsed: Double, limit: Double)? {
        if let creditsURL = URL(string: "https://openrouter.ai/api/v1/credits") {
            var req = URLRequest(url: creditsURL)
            req.timeoutInterval = 6.0
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

            struct CreditsResp: Decodable {
                struct DataObj: Decodable {
                    let total_credits: Double?
                    let total_usage: Double?
                }
                let data: DataObj
            }
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
               let parsed = try? JSONDecoder().decode(CreditsResp.self, from: data),
               let totalCredits = parsed.data.total_credits, totalCredits > 0 {
                let used = parsed.data.total_usage ?? 0
                return (used, totalCredits)
            }
        }

        guard let keyURL = URL(string: "https://openrouter.ai/api/v1/auth/key") else { return nil }
        var req = URLRequest(url: keyURL)
        req.timeoutInterval = 6.0
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        struct KeyResp: Decodable {
            struct KeyData: Decodable {
                let usage: Double?
                let limit: Double?
            }
            let data: KeyData
        }
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let parsed = try? JSONDecoder().decode(KeyResp.self, from: data),
              let used = parsed.data.usage else {
            return nil
        }
        let limit = parsed.data.limit ?? max(used, 20.0)
        return (used, limit)
    }

    private static func fetchDeepSeekBalance(apiKey: String) async -> (balance: Double, currency: String)? {
        guard let url = URL(string: "https://api.deepseek.com/user/balance") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        struct DeepSeekResp: Decodable {
            struct BalanceInfo: Decodable {
                let currency: String?
                let total_balance: String
            }
            let balance_infos: [BalanceInfo]
        }

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let parsed = try? JSONDecoder().decode(DeepSeekResp.self, from: data),
              let first = parsed.balance_infos.first,
              let val = Double(first.total_balance) else {
            return nil
        }
        return (val, first.currency ?? "CNY")
    }

    private static func verifyGeminiAPIKey(apiKey: String) async -> Bool {
        guard var comps = URLComponents(string: "https://generativelanguage.googleapis.com/v1beta/models") else {
            return false
        }
        comps.queryItems = [URLQueryItem(name: "key", value: apiKey), URLQueryItem(name: "pageSize", value: "1")]
        guard let url = comps.url else { return false }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        guard let (_, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse else {
            return false
        }
        return (200..<300).contains(http.statusCode)
    }

    private static func fetchCustomQuotaJSON(
        url: URL,
        bearer: String
    ) async -> (fiveHourUsed: Double?, fiveHourLimit: Double?, weeklyUsed: Double?, weeklyLimit: Double?)? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        if !bearer.isEmpty {
            req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        }
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let optNum: ([String]) -> Double? = { keys in
            for key in keys {
                if let val = json[key] {
                    if let d = val as? Double { return d }
                    if let i = val as? Int { return Double(i) }
                }
            }
            return nil
        }

        let u5 = optNum(["fiveHourUsed", "usedValue", "used"])
        let l5 = optNum(["fiveHourLimit", "totalLimit", "limit"])
        let uw = optNum(["weeklyUsed", "weeklyUsedValue"])
        let lw = optNum(["weeklyLimit", "weeklyTotalLimit"])

        let valid5H = (u5 != nil && l5 != nil && l5! > 0 && u5! >= 0)
        let validWK = (uw != nil && lw != nil && lw! > 0 && uw! >= 0)

        // Strictly reject empty `{}` or incomplete payloads — never fabricate 0/100 full quota!
        guard valid5H || validWK else {
            return nil
        }

        return (
            valid5H ? u5 : nil,
            valid5H ? l5 : nil,
            validWK ? uw : nil,
            validWK ? lw : nil
        )
    }
}
