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
        /// True when `usedValue` was already converted from an explicit `remaining*` key (prevents double-inversion!)
        public var fiveHourFromRemainingKey: Bool?
        /// True when `weeklyUsedValue` was already converted from an explicit `weeklyRemaining*` key
        public var weeklyFromRemainingKey: Bool?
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

/// Compact single-line credential bundle stored in Keychain for Codex OAuth (`auth.json` / `refresh_token` / `access_token`)
public struct CodexStoredCredentials: Codable, Sendable, Equatable {
    public var accessToken: String
    public var refreshToken: String
    public var accountId: String

    public init(accessToken: String = "", refreshToken: String = "", accountId: String = "") {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.accountId = accountId
    }
}

private struct QuotaReasonError: Error, Sendable {
    let message: String
}

/// Serializes Codex OAuth `refresh_token` exchanges so concurrent app/widget timeline passes
/// never double-spend a single-use refresh token (`refresh_token_reused`).
private actor CodexTokenRefreshCoordinator {
    static let shared = CodexTokenRefreshCoordinator()
    private static let openAICodexClientID = "app_EMoamEEZ73f0CkXaXp7hrann"

    func refreshIfNeeded(
        accountID: UUID,
        current: CodexStoredCredentials,
        force: Bool = false
    ) async -> Result<CodexStoredCredentials, QuotaReasonError> {
        // Re-read Keychain inside the serialized actor first in case a sibling widget/app task just rotated it!
        let latestRaw = KeychainVault.loadToken(for: accountID)
        var latest = QuotaMonitorService.parseCodexCredentials(from: latestRaw) ?? current
        if latest.refreshToken.isEmpty {
            latest.refreshToken = current.refreshToken
        }
        if latest.accountId.isEmpty {
            latest.accountId = current.accountId
        }

        if !force,
           !latest.accessToken.isEmpty,
           !QuotaMonitorService.isJWTExpired(latest.accessToken, leewaySeconds: 90) {
            return .success(latest)
        }

        guard !latest.refreshToken.isEmpty else {
            return .failure(QuotaReasonError(message: "Codex access_token 已过期（有效期1小时），请粘贴完整 ~/.codex/auth.json 或 rt_... 刷新令牌以自动续期"))
        }

        guard let url = URL(string: "https://auth.openai.com/oauth/token") else {
            return .failure(QuotaReasonError(message: "OAuth 续期地址无效"))
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 6.5
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("codex_cli_rs/0.1.0", forHTTPHeaderField: "User-Agent")

        let payload: [String: String] = [
            "client_id": Self.openAICodexClientID,
            "grant_type": "refresh_token",
            "refresh_token": latest.refreshToken
        ]
        req.httpBody = try? JSONEncoder().encode(payload)

        struct TokenRefreshResp: Decodable {
            let access_token: String?
            let refresh_token: String?
            let id_token: String?
        }

        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse else {
            return .failure(QuotaReasonError(message: "Codex OAuth 自动续期网络请求失败"))
        }

        guard (200..<300).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(TokenRefreshResp.self, from: data),
              let newAccess = decoded.access_token, !newAccess.isEmpty else {
            if http.statusCode == 400 || http.statusCode == 401 || http.statusCode == 403 {
                return .failure(QuotaReasonError(message: "Codex refresh_token 已失效，请在电脑端重新执行 codex login 后粘贴 ~/.codex/auth.json"))
            }
            return .failure(QuotaReasonError(message: "Codex OAuth 自动续期返回 HTTP \(http.statusCode)"))
        }

        let newRefresh = (decoded.refresh_token?.isEmpty == false) ? decoded.refresh_token! : latest.refreshToken
        let jwtAccount = QuotaMonitorService.extractCodexJWTInfo(from: newAccess).accountId
            ?? decoded.id_token.flatMap { QuotaMonitorService.extractCodexJWTInfo(from: $0).accountId }
            ?? ""
        let updated = CodexStoredCredentials(
            accessToken: newAccess,
            refreshToken: newRefresh,
            accountId: jwtAccount.isEmpty ? latest.accountId : jwtAccount
        )

        if let encoded = QuotaMonitorService.encodeCodexCredentials(updated) {
            KeychainVault.saveToken(encoded, for: accountID)
        }
        return .success(updated)
    }
}

public enum QuotaMonitorService {
    /// Relay payloads older than 15 minutes are flagged as `.stale`.
    private static let staleThresholdSeconds: TimeInterval = 15 * 60

    /// Dedicated ephemeral `URLSession` with `urlCache = nil` so Gist / Relay / API polling
    /// NEVER returns stale cached HTTP responses after a remote Gist file is updated!
    private static let noCacheSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.urlCache = nil
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.timeoutIntervalForRequest = 10.0
        cfg.timeoutIntervalForResource = 12.0
        return URLSession(configuration: cfg)
    }()

    /// Matches platform identifiers flexibly (`antigravity` / `anti` / `agy`, `codex` / `openai`, `claude`, etc.).
    public static func resolvePlatform(_ raw: String) -> AIQuotaPlatform? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = AIQuotaPlatform(rawValue: trimmed) {
            return exact
        }
        let compact = trimmed.lowercased()
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
        switch compact {
        case "antigravity", "anti", "agy", "googleantigravity":
            return .antigravity
        case "codex", "openai", "openaicodex", "chatgpt":
            return .codex
        case "claudecode", "claude", "anthropic":
            return .claudeCode
        case "cursor", "cursorpro":
            return .cursor
        case "openrouter":
            return .openRouter
        case "deepseek", "deepseekapi":
            return .deepSeek
        default:
            return nil
        }
    }

    /// Normalizes pasted credentials into a single-line Keychain-safe string:
    /// - Parses full `~/.codex/auth.json` (multiline JSON) into a compact single-line `CodexStoredCredentials` JSON
    ///   (or extracts `OPENAI_API_KEY` if OAuth tokens are absent) so SwiftUI `SecureField` never truncates at `\n`.
    /// - Strips accidental terminal line-wraps (`\r`, `\n`, spaces) from JWTs and API keys.
    public static func normalizeCredentialInput(_ raw: String, for platform: AIQuotaPlatform) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        if platform == .codex {
            if trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let existing = try? JSONDecoder().decode(CodexStoredCredentials.self, from: data),
                   (!existing.accessToken.isEmpty || !existing.refreshToken.isEmpty) {
                    return encodeCodexCredentials(existing) ?? trimmed.replacingOccurrences(of: "\n", with: "")
                }

                let tokensDict = json["tokens"] as? [String: Any]
                let rawAccess = ((tokensDict?["access_token"] as? String) ?? (json["access_token"] as? String) ?? "")
                    .components(separatedBy: .whitespacesAndNewlines).joined()
                let rawRefresh = ((tokensDict?["refresh_token"] as? String) ?? (json["refresh_token"] as? String) ?? "")
                    .components(separatedBy: .whitespacesAndNewlines).joined()
                let rawIDToken = ((tokensDict?["id_token"] as? String) ?? (json["id_token"] as? String) ?? "")
                    .components(separatedBy: .whitespacesAndNewlines).joined()
                let explicitAccount = ((tokensDict?["account_id"] as? String) ?? (json["account_id"] as? String) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                if !rawAccess.isEmpty || !rawRefresh.isEmpty {
                    let derivedAccount = !explicitAccount.isEmpty
                        ? explicitAccount
                        : (extractCodexJWTInfo(from: rawAccess).accountId
                            ?? extractCodexJWTInfo(from: rawIDToken).accountId
                            ?? "")
                    let bundle = CodexStoredCredentials(
                        accessToken: rawAccess,
                        refreshToken: rawRefresh,
                        accountId: derivedAccount
                    )
                    if let compact = encodeCodexCredentials(bundle) {
                        return compact
                    }
                }

                if let apiKey = (json["OPENAI_API_KEY"] as? String)?.components(separatedBy: .whitespacesAndNewlines).joined(),
                   !apiKey.isEmpty {
                    return apiKey
                }
            }

            let compactToken = trimmed.components(separatedBy: .whitespacesAndNewlines).joined()
            if compactToken.hasPrefix("rt_") {
                let bundle = CodexStoredCredentials(accessToken: "", refreshToken: compactToken, accountId: "")
                return encodeCodexCredentials(bundle) ?? compactToken
            }
            return compactToken
        }

        // Strip accidental line wraps when copying long OAuth / Session tokens from Terminal
        if !trimmed.contains("WorkosCursorSessionToken=") {
            return trimmed.components(separatedBy: .whitespacesAndNewlines).joined()
        }
        return trimmed.replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
    }

    public static func displayHint(for normalizedSecret: String) -> String {
        guard !normalizedSecret.isEmpty else { return "" }
        if let creds = parseCodexCredentials(from: normalizedSecret) {
            if !creds.refreshToken.isEmpty {
                return "OAuth自动续期 · ••••\(creds.refreshToken.suffix(4))"
            }
            if !creds.accessToken.isEmpty {
                return "OAuth · ••••\(creds.accessToken.suffix(4))"
            }
        }
        return "••••\(normalizedSecret.suffix(4))"
    }

    nonisolated fileprivate static func encodeCodexCredentials(_ creds: CodexStoredCredentials) -> String? {
        guard let data = try? JSONEncoder().encode(creds),
              let str = String(data: data, encoding: .utf8) else {
            return nil
        }
        return str
    }

    nonisolated fileprivate static func parseCodexCredentials(from raw: String) -> CodexStoredCredentials? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("sk-") else { return nil }

        if trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8) {
            if let direct = try? JSONDecoder().decode(CodexStoredCredentials.self, from: data),
               (!direct.accessToken.isEmpty || !direct.refreshToken.isEmpty) {
                var fixed = direct
                if fixed.accountId.isEmpty {
                    fixed.accountId = extractCodexJWTInfo(from: fixed.accessToken).accountId ?? ""
                }
                return fixed
            }
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let tokens = json["tokens"] as? [String: Any]
                let access = ((tokens?["access_token"] as? String) ?? (json["access_token"] as? String) ?? "")
                    .components(separatedBy: .whitespacesAndNewlines).joined()
                let refresh = ((tokens?["refresh_token"] as? String) ?? (json["refresh_token"] as? String) ?? "")
                    .components(separatedBy: .whitespacesAndNewlines).joined()
                let acct = ((tokens?["account_id"] as? String) ?? (json["account_id"] as? String) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !access.isEmpty || !refresh.isEmpty {
                    let resolvedAcct = acct.isEmpty ? (extractCodexJWTInfo(from: access).accountId ?? "") : acct
                    return CodexStoredCredentials(accessToken: access, refreshToken: refresh, accountId: resolvedAcct)
                }
            }
            return nil
        }

        let cleaned = trimmed.components(separatedBy: .whitespacesAndNewlines).joined()
        if cleaned.hasPrefix("rt_") {
            return CodexStoredCredentials(accessToken: "", refreshToken: cleaned, accountId: "")
        }
        let acct = extractCodexJWTInfo(from: cleaned).accountId ?? ""
        return CodexStoredCredentials(accessToken: cleaned, refreshToken: "", accountId: acct)
    }

    nonisolated fileprivate static func extractCodexJWTInfo(from jwt: String) -> (exp: TimeInterval?, accountId: String?) {
        let parts = jwt.split(separator: ".")
        guard parts.count >= 2 else { return (nil, nil) }
        var b64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = b64.count % 4
        if remainder > 0 {
            b64 += String(repeating: "=", count: 4 - remainder)
        }
        guard let payloadData = Data(base64Encoded: b64),
              let obj = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any] else {
            return (nil, nil)
        }
        let exp: TimeInterval? = (obj["exp"] as? Double) ?? (obj["exp"] as? Int).map { Double($0) }
        var accountId: String?
        if let authDict = obj["https://api.openai.com/auth"] as? [String: Any],
           let cid = authDict["chatgpt_account_id"] as? String, !cid.isEmpty {
            accountId = cid
        } else if let cid = (obj["chatgpt_account_id"] as? String) ?? (obj["account_id"] as? String), !cid.isEmpty {
            accountId = cid
        }
        return (exp, accountId)
    }

    nonisolated fileprivate static func isJWTExpired(_ jwt: String, leewaySeconds: TimeInterval = 60) -> Bool {
        guard let exp = extractCodexJWTInfo(from: jwt).exp else {
            return false
        }
        return Date().timeIntervalSince1970 + leewaySeconds >= exp
    }

    private struct RelayFetchKey: Hashable, Sendable {
        let url: String
        let e2eKey: String
    }

    /// Selects relay items strictly matching `targetPlatform`.
    /// Single-item fallback is ONLY allowed when `allowUnrecognizedSingleFallback == true`,
    /// `dto.accounts.count == 1`, AND that single entry's `platform` is NOT a recognized platform
    /// (e.g. third-party custom JSON without a known platform tag).
    /// Entries explicitly belonging to another recognized platform (such as `codex`) are NEVER assigned to `targetPlatform`.
    private static func matchingRelayItems(
        in dto: KIWIBridgeResponseDTO,
        for targetPlatform: AIQuotaPlatform,
        allowUnrecognizedSingleFallback: Bool
    ) -> [KIWIBridgeResponseDTO.ItemDTO] {
        let exact = dto.accounts.filter { resolvePlatform($0.platform) == targetPlatform }
        if !exact.isEmpty {
            return exact
        }
        if allowUnrecognizedSingleFallback,
           dto.accounts.count == 1,
           let single = dto.accounts.first,
           resolvePlatform(single.platform) == nil {
            return [single]
        }
        return []
    }

    /// Formats an honest diagnostic message when `dto` contains no valid quota for `targetPlatform`,
    /// explicitly listing any other recognized platforms detected in the Gist / Relay payload.
    private static func missingPlatformMessage(
        in dto: KIWIBridgeResponseDTO,
        target: AIQuotaPlatform,
        isGist: Bool
    ) -> String {
        var seen = Set<AIQuotaPlatform>()
        var otherNames: [String] = []
        for item in dto.accounts {
            if let detected = resolvePlatform(item.platform),
               detected != target,
               seen.insert(detected).inserted {
                otherNames.append(detected.displayName)
            }
        }
        if !otherNames.isEmpty {
            let joined = otherNames.joined(separator: "、")
            return isGist
                ? "该 Gist 中暂无 \(target.displayName) 有效额度（仅检测到 \(joined)）"
                : "该中继中暂无 \(target.displayName) 有效额度（仅检测到 \(joined)）"
        }
        return isGist
            ? "该 Gist 中暂无 \(target.displayName) 有效额度"
            : "中继连通正常，但返回中未包含 \(target.displayName)"
    }

    private static func markMissingPlatformError(
        on acc: inout AIQuotaAccount,
        in dto: KIWIBridgeResponseDTO,
        now: Date,
        isGist: Bool
    ) {
        acc.hasFiveHourData = false
        acc.hasWeeklyData = false
        acc.hasFiveHourReset = false
        acc.hasWeeklyReset = false
        acc.syncState = .error
        acc.lastSyncedAt = now
        acc.lastSyncMessage = missingPlatformMessage(in: dto, target: acc.platform, isGist: isGist)
    }

    /// Refreshes all enabled accounts (plus optional `forceIncludePlatform` for standalone widgets)
    /// via Secure Remote Relay / LAN Bridge and per-platform real APIs.
    public static func refreshAccounts(
        existing: [AIQuotaAccount],
        bridgeURLString: String,
        forceIncludePlatform: AIQuotaPlatform? = nil,
        prefetchedRelay: Result<KIWIBridgeResponseDTO, RelayError>? = nil
    ) async -> [AIQuotaAccount] {
        let knownKeys = existing.flatMap {
            [$0.id.uuidString, "custom." + $0.id.uuidString, "e2e." + $0.id.uuidString]
        }
        KeychainVault.migrateAllLegacySecrets(knownAccountKeys: knownKeys)

        var updated = rollExpiredWindows(accounts: existing)
        let now = Date()

        let trimmedBridge = bridgeURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        let globalE2EKey = KeychainVault.loadSecret(forKey: KeychainVault.remoteRelayE2EKey)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var handledByRelayIndices: Set<Int> = []

        // Collect all distinct (URL, effective E2E passphrase) pairs across global `quotaBridgeURL`
        // and per-account `customRelayURL` so each independent Gist can use its own E2E key (falling back to global)!
        var distinctFetchKeys: [RelayFetchKey] = []
        let globalFetchKey = RelayFetchKey(url: trimmedBridge, e2eKey: globalE2EKey)
        if !trimmedBridge.isEmpty {
            distinctFetchKeys.append(globalFetchKey)
        }
        for acc in updated where acc.connectionMode == .lanBridge {
            let effURL = acc.effectiveRelayURL(globalBridgeURL: trimmedBridge)
            guard !effURL.isEmpty else { continue }
            let effE2E = KeychainVault.effectiveRelayE2EKey(for: acc.id)
            let key = RelayFetchKey(url: effURL, e2eKey: effE2E)
            if !distinctFetchKeys.contains(key) {
                distinctFetchKeys.append(key)
            }
        }

        var relayResultsByKey: [RelayFetchKey: Result<KIWIBridgeResponseDTO, RelayError>] = [:]
        if !distinctFetchKeys.isEmpty {
            let fetchedPairs: [(RelayFetchKey, Result<KIWIBridgeResponseDTO, RelayError>)] = await withTaskGroup(
                of: (RelayFetchKey, Result<KIWIBridgeResponseDTO, RelayError>).self
            ) { group in
                for fetchKey in distinctFetchKeys {
                    if fetchKey == globalFetchKey, let prefetchedRelay {
                        relayResultsByKey[fetchKey] = prefetchedRelay
                    } else {
                        group.addTask {
                            let res = await fetchSecureBridgeOrRelay(
                                urlString: fetchKey.url,
                                e2ePassphraseOverride: fetchKey.e2eKey
                            )
                            return (fetchKey, res)
                        }
                    }
                }
                var collected: [(RelayFetchKey, Result<KIWIBridgeResponseDTO, RelayError>)] = []
                for await pair in group {
                    collected.append(pair)
                }
                return collected
            }
            for (k, res) in fetchedPairs {
                relayResultsByKey[k] = res
            }
        }

        // First, apply global relay auto-discovery for platforms not yet present in `updated`
        if !trimmedBridge.isEmpty, case .success(let globalDTO) = relayResultsByKey[globalFetchKey] {
            let isRemote = isNonLANAddress(trimmedBridge)
            let isGist = isGistAddress(trimmedBridge)
            for item in globalDTO.accounts {
                guard let platform = resolvePlatform(item.platform) else { continue }
                if !updated.contains(where: { $0.platform == platform }) {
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
                    applyBridgeItem(item, rootSampledAt: globalDTO.sampledAt, to: &created, now: now, isRemote: isRemote, isGist: isGist)
                    updated.append(created)
                    handledByRelayIndices.insert(updated.count - 1)
                }
            }
        }

        // Next, apply each relay's response strictly to matching-platform accounts (forbidding cross-platform mismatch!)
        var sameRelayOrdinalCounter: [String: Int] = [:]
        for idx in updated.indices where !handledByRelayIndices.contains(idx) {
            let acc = updated[idx]
            let mode = acc.connectionMode
            let isUnconfiguredDirect = (mode == .directAPI && !KeychainVault.hasToken(for: acc.id))
            let isAntigravityDirect = (acc.platform == .antigravity && mode == .directAPI && !KeychainVault.hasToken(for: acc.id))
            guard mode == .lanBridge || isUnconfiguredDirect || isAntigravityDirect else { continue }

            let effectiveURL = (mode == .lanBridge)
                ? acc.effectiveRelayURL(globalBridgeURL: trimmedBridge)
                : trimmedBridge
            let effectiveE2E = (mode == .lanBridge)
                ? KeychainVault.effectiveRelayE2EKey(for: acc.id)
                : globalE2EKey
            let fetchKey = RelayFetchKey(url: effectiveURL, e2eKey: effectiveE2E)
            guard !effectiveURL.isEmpty, let relayResult = relayResultsByKey[fetchKey] else { continue }

            let isRemote = isNonLANAddress(effectiveURL)
            let isGist = isGistAddress(effectiveURL)
            let hasDedicatedURL = !acc.customRelayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

            switch relayResult {
            case .success(let bridgeDTO):
                let candidates = matchingRelayItems(
                    in: bridgeDTO,
                    for: acc.platform,
                    allowUnrecognizedSingleFallback: hasDedicatedURL
                )

                if !candidates.isEmpty {
                    let ordKey = "\(effectiveURL)|\(acc.platform.rawValue)"
                    let ord = sameRelayOrdinalCounter[ordKey, default: 0]
                    sameRelayOrdinalCounter[ordKey] = ord + 1
                    let chosen = candidates[min(ord, candidates.count - 1)]
                    applyBridgeItem(chosen, rootSampledAt: bridgeDTO.sampledAt, to: &updated[idx], now: now, isRemote: isRemote, isGist: isGist)
                    handledByRelayIndices.insert(idx)
                } else if mode == .lanBridge {
                    markMissingPlatformError(on: &updated[idx], in: bridgeDTO, now: now, isGist: isGist)
                    handledByRelayIndices.insert(idx)
                }

            case .failure(let err):
                if mode == .lanBridge {
                    updated[idx].syncState = .error
                    updated[idx].lastSyncedAt = now
                    updated[idx].lastSyncMessage = err.localizedDescription
                    handledByRelayIndices.insert(idx)
                }
            }
        }

        // Sync remaining individual accounts concurrently via Direct Cloud API / Custom Endpoint
        let indicesToSync = updated.indices.filter { idx in
            let isTargetPlatform = (forceIncludePlatform != nil && updated[idx].platform == forceIncludePlatform)
            guard updated[idx].isEnabled || isTargetPlatform else { return false }
            return !handledByRelayIndices.contains(idx)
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

    /// Fetches an individual per-widget Gist/Relay override URL so two desktop widgets of the same platform
    /// can point directly to two different Gists via Long-Press -> Edit Widget!
    public static func fetchWidgetGistOverride(
        baseAccount: AIQuotaAccount,
        overrideURLString: String
    ) async -> AIQuotaAccount {
        let trimmed = overrideURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return baseAccount }
        var copy = baseAccount
        copy.connectionMode = .lanBridge
        copy.customRelayURL = trimmed
        let (synced, _) = await syncSingleAccount(copy, bridgeURLString: trimmed)
        return synced
    }

    /// Tests and syncs a single account on demand, returning updated account + round-trip latency in ms.
    public static func syncSingleAccount(
        _ account: AIQuotaAccount,
        bridgeURLString: String
    ) async -> (AIQuotaAccount, Int) {
        let start = CFAbsoluteTimeGetCurrent()
        var copy = account
        let customEndpoint = account.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBridge = account.effectiveRelayURL(globalBridgeURL: bridgeURLString)

        // Dispatch STRICTLY according to user's selected `connectionMode` with isolated Keychain slots!
        switch account.connectionMode {
        case .lanBridge:
            guard !trimmedBridge.isEmpty else {
                if copy.syncState != .manual {
                    copy.syncState = .unconfigured
                    copy.hasFiveHourData = false
                    copy.hasWeeklyData = false
                    copy.lastSyncMessage = "请配置独立 Gist / HTTPS 远程中继或全局 Gist"
                }
                return (copy, elapsedMs(from: start))
            }

            let effectiveE2E = KeychainVault.effectiveRelayE2EKey(for: account.id)
            let hasDedicatedURL = !account.customRelayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let isGist = isGistAddress(trimmedBridge)
            let relayResult = await fetchSecureBridgeOrRelay(
                urlString: trimmedBridge,
                e2ePassphraseOverride: effectiveE2E
            )
            switch relayResult {
            case .success(let dto):
                if let matched = matchingRelayItems(
                    in: dto,
                    for: account.platform,
                    allowUnrecognizedSingleFallback: hasDedicatedURL
                ).first {
                    applyBridgeItem(
                        matched,
                        rootSampledAt: dto.sampledAt,
                        to: &copy,
                        now: Date(),
                        isRemote: isNonLANAddress(trimmedBridge),
                        isGist: isGist
                    )
                } else {
                    markMissingPlatformError(on: &copy, in: dto, now: Date(), isGist: isGist)
                }
            case .failure(let err):
                copy.syncState = .error
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = err.localizedDescription
            }
            return (copy, elapsedMs(from: start))

        case .customEndpoint:
            guard !customEndpoint.isEmpty else {
                copy.syncState = .error
                copy.lastSyncMessage = "请填写自定义 HTTPS JSON 接口或 Gist 地址"
                return (copy, elapsedMs(from: start))
            }
            // If user pasted a GitHub Gist URL directly into Custom Endpoint, route through the live Gist reader!
            if isGistAddress(customEndpoint) {
                let effectiveE2E = KeychainVault.effectiveRelayE2EKey(for: account.id)
                let relayResult = await fetchSecureBridgeOrRelay(
                    urlString: customEndpoint,
                    e2ePassphraseOverride: effectiveE2E
                )
                switch relayResult {
                case .success(let dto):
                    if let matched = matchingRelayItems(
                        in: dto,
                        for: account.platform,
                        allowUnrecognizedSingleFallback: true
                    ).first {
                        applyBridgeItem(
                            matched,
                            rootSampledAt: dto.sampledAt,
                            to: &copy,
                            now: Date(),
                            isRemote: true,
                            isGist: true
                        )
                    } else {
                        markMissingPlatformError(on: &copy, in: dto, now: Date(), isGist: true)
                    }
                case .failure(let err):
                    copy.syncState = .error
                    copy.lastSyncedAt = Date()
                    copy.lastSyncMessage = err.localizedDescription
                }
                return (copy, elapsedMs(from: start))
            }

            guard let url = URL(string: customEndpoint) else {
                copy.syncState = .error
                copy.lastSyncMessage = "自定义接口 URL 格式无效"
                return (copy, elapsedMs(from: start))
            }
            if url.scheme?.lowercased() == "http" && isNonLANHost(url.host ?? "") {
                copy.syncState = .error
                copy.lastSyncMessage = "安全拦截：公网环境必须使用 HTTPS 加密连接"
                return (copy, elapsedMs(from: start))
            }
            // Uses dedicated custom-endpoint credential slot — NEVER reads the official Direct API token!
            let customBearer = KeychainVault.loadCustomEndpointToken(for: account.id).trimmingCharacters(in: .whitespacesAndNewlines)
            let fallbackBudgetCap = copy.weeklyTotalLimit > 0.5 ? copy.weeklyTotalLimit : 50.0
            if let custom = await fetchCustomQuotaJSON(
                url: url,
                bearer: customBearer,
                targetPlatform: account.platform,
                fallbackCap: fallbackBudgetCap
            ) {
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
                copy.metricKind = custom.metricKind
                if let customUnit = custom.unit, !customUnit.isEmpty {
                    copy.unit = customUnit
                    if customUnit == "¥" || customUnit == "$" {
                        copy.currencySymbol = customUnit
                    }
                }
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = "自定义接口同步成功 (\(copy.primaryDisplayString) · \(elapsedMs(from: start))ms)"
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
                if let r5 = res.fiveHourReset {
                    copy.resetDate = r5
                    copy.hasFiveHourReset = true
                } else {
                    copy.hasFiveHourReset = false
                }
                if let r7 = res.sevenDayReset {
                    copy.weeklyResetDate = r7
                    copy.hasWeeklyReset = true
                } else {
                    copy.hasWeeklyReset = false
                }
                copy.unit = "%"
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = "Anthropic OAuth 直连同步成功 (\(elapsedMs(from: start))ms)"
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "Claude OAuth 鉴权失败或 Token 已过期"
            }

        case .codex:
            let normalizedToken = normalizeCredentialInput(token, for: .codex)
            if normalizedToken.hasPrefix("sk-") {
                // OpenAI Organization Costs API (or compatible billing API) reports 7-day billing spend
                let orgResult = await fetchOpenAIOrgUsage(apiKey: normalizedToken, weeklyCap: copy.weeklyTotalLimit)
                switch orgResult {
                case .success(let res):
                    copy.metricKind = .billingSpend
                    copy.hasFiveHourData = false
                    copy.hasWeeklyData = true
                    copy.weeklyTotalLimit = max(0.01, res.cap)
                    copy.weeklyUsedValue = min(copy.weeklyTotalLimit, res.weeklyUsed)
                    copy.unit = "$"
                    copy.secondaryLabel = String(format: "$%.2f", res.weeklyUsed)
                    copy.syncState = .live
                    copy.lastSyncedAt = Date()
                    copy.lastSyncMessage = String(format: "OpenAI 7日账单同步成功 ($%.2f / 上限 $%.0f)", res.weeklyUsed, copy.weeklyTotalLimit)
                case .failure(let orgErr):
                    if let legacy = await fetchOpenAILegacyBillingUsage(apiKey: normalizedToken, fallbackCap: copy.weeklyTotalLimit) {
                        copy.metricKind = .billingSpend
                        copy.hasFiveHourData = false
                        copy.hasWeeklyData = true
                        copy.weeklyTotalLimit = max(0.01, legacy.cap)
                        copy.weeklyUsedValue = min(copy.weeklyTotalLimit, legacy.used)
                        copy.unit = "$"
                        copy.secondaryLabel = String(format: "$%.2f", legacy.used)
                        copy.syncState = .live
                        copy.lastSyncedAt = Date()
                        copy.lastSyncMessage = String(format: "OpenAI 账单额度同步成功 ($%.2f / $%.2f)", legacy.used, legacy.cap)
                    } else {
                        copy.syncState = .error
                        copy.lastSyncMessage = orgErr.message
                    }
                }
            } else if var creds = parseCodexCredentials(from: normalizedToken) {
                var refreshErrorMsg: String?
                if creds.accessToken.isEmpty || isJWTExpired(creds.accessToken, leewaySeconds: 60) {
                    if !creds.refreshToken.isEmpty {
                        switch await CodexTokenRefreshCoordinator.shared.refreshIfNeeded(accountID: account.id, current: creds) {
                        case .success(let refreshed):
                            creds = refreshed
                        case .failure(let err):
                            refreshErrorMsg = err.message
                        }
                    } else if creds.accessToken.isEmpty {
                        refreshErrorMsg = "未检测到有效的 Codex OAuth Token"
                    } else {
                        refreshErrorMsg = "Codex access_token 已过期（有效期1小时），请粘贴完整 ~/.codex/auth.json 或 rt_... 自动续期"
                    }
                }

                if let refreshErrorMsg {
                    copy.syncState = .error
                    copy.lastSyncMessage = refreshErrorMsg
                } else {
                    var whamOutcome = await fetchCodexWhamUsage(accessToken: creds.accessToken, accountId: creds.accountId)
                    // Reactive auto-refresh if upstream rejected token with 401/403 and a refresh_token is available
                    if case .unauthorized = whamOutcome, !creds.refreshToken.isEmpty {
                        if case .success(let refreshed) = await CodexTokenRefreshCoordinator.shared.refreshIfNeeded(
                            accountID: account.id,
                            current: creds,
                            force: true
                        ) {
                            creds = refreshed
                            whamOutcome = await fetchCodexWhamUsage(accessToken: creds.accessToken, accountId: creds.accountId)
                        }
                    }

                    switch whamOutcome {
                    case .success(let res):
                        copy.metricKind = res.metricKind
                        if let plan = res.planLabel, !plan.isEmpty {
                            copy.planLabel = plan
                        }
                        if let p5 = res.fiveHourPct {
                            copy.usedValue = p5
                            copy.totalLimit = 100
                            copy.hasFiveHourData = true
                        } else {
                            copy.hasFiveHourData = false
                        }
                        if let p7 = res.weeklyPct {
                            copy.weeklyUsedValue = p7
                            copy.weeklyTotalLimit = res.weeklyLimit
                            copy.hasWeeklyData = true
                        } else {
                            copy.hasWeeklyData = false
                        }
                        if let r5 = res.fiveHourReset {
                            copy.resetDate = r5
                            copy.hasFiveHourReset = true
                        } else {
                            copy.hasFiveHourReset = false
                        }
                        if let r7 = res.weeklyReset {
                            copy.weeklyResetDate = r7
                            copy.hasWeeklyReset = true
                        } else {
                            copy.hasWeeklyReset = false
                        }
                        copy.unit = res.unit
                        if let secLabel = res.secondaryLabel {
                            copy.secondaryLabel = secLabel
                        }
                        copy.syncState = .live
                        copy.lastSyncedAt = Date()
                        let autoTag = creds.refreshToken.isEmpty ? "" : " · 自动续期已开启"
                        copy.lastSyncMessage = "Codex 实时配额同步成功 (\(elapsedMs(from: start))ms\(autoTag))"

                    case .unauthorized:
                        copy.syncState = .error
                        copy.lastSyncMessage = creds.refreshToken.isEmpty
                            ? "Codex Token 已过期（1小时有效），请粘贴完整 ~/.codex/auth.json 以自动续期"
                            : "Codex 授权已失效，请重新执行 codex login 后粘贴 ~/.codex/auth.json"

                    case .failed(let reason):
                        copy.syncState = .error
                        copy.lastSyncMessage = reason
                    }
                }
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "未能识别的 OpenAI / Codex 凭证格式"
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
            if !trimmedBridge.isEmpty {
                let relayResult = await fetchSecureBridgeOrRelay(
                    urlString: trimmedBridge,
                    e2ePassphraseOverride: KeychainVault.effectiveRelayE2EKey(for: account.id)
                )
                if case .success(let dto) = relayResult,
                   let matched = dto.accounts.first(where: { resolvePlatform($0.platform) == .antigravity }) {
                    applyBridgeItem(
                        matched,
                        rootSampledAt: dto.sampledAt,
                        to: &copy,
                        now: Date(),
                        isRemote: isNonLANAddress(trimmedBridge),
                        isGist: isGistAddress(trimmedBridge)
                    )
                    return (copy, elapsedMs(from: start))
                }
            }
            if await verifyGeminiAPIKey(apiKey: token) {
                copy.hasFiveHourData = false
                copy.hasWeeklyData = false
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = "Gemini API 连通正常（配额窗口请绑定加密远程中继或 Gist）"
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "API Key 校验失败，建议使用加密远程中继或私有 Gist 同步"
            }
        }

        return (copy, elapsedMs(from: start))
    }

    public static func rollExpiredWindows(accounts: [AIQuotaAccount], now: Date = Date()) -> [AIQuotaAccount] {
        // Do NOT fabricate fake +5h / +7d future timestamps on top of stale or default reset dates!
        accounts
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
            case .invalidURL: return "中继地址格式无效（支持 gist://<GIST_ID>、gist.github.com 链接或 https://...）"
            case .insecurePublicHTTP: return "安全拦截：非局域网公网地址必须使用 HTTPS 加密协议"
            case .httpStatus(let code):
                if code == 404 {
                    return "未找到目标地址或 Gist ID 不存在 (HTTP 404)"
                }
                return "远程中继返回 HTTP \(code)（Gist 模式可留空 Token；自建中继请核对 Bearer Token）"
            case .missingE2EPassphrase: return "收到端到端加密数据，请在设置中填入 E2E 解密口令"
            case .decryptionFailed: return "AES-256-GCM 解密失败，请确认手机与电脑端 E2E 口令一致"
            case .invalidPayload: return "返回数据解析失败（未找到有效的配额 JSON）"
            }
        }
    }

    public static func sanitizeRelayToken(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if (s.hasPrefix("\"") && s.hasSuffix("\"")) || (s.hasPrefix("'") && s.hasSuffix("'")) {
            s = String(s.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let lower = s.lowercased()
        if lower.hasPrefix("bearer ") {
            s = String(s.dropFirst("bearer ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if lower.hasPrefix("token ") {
            s = String(s.dropFirst("token ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s.components(separatedBy: .whitespacesAndNewlines).joined()
    }

    public struct GistReference: Sendable {
        public let gistID: String
        public let owner: String?
        public let filename: String?
    }

    public static func isGistAddress(_ raw: String) -> Bool {
        extractGistReference(from: raw) != nil
    }

    public static func extractGistID(from raw: String) -> String? {
        extractGistReference(from: raw)?.gistID
    }

    /// Parses ALL GitHub Gist formats (`gist://<ID>`, `https://gist.github.com/<user>/<ID>[/raw/<SHA>/<file>]`,
    /// `https://gist.githubusercontent.com/<user>/<ID>/raw[/<SHA>]/<file>`, `https://api.github.com/gists/<ID>`,
    /// or bare 20-40 hex Gist ID), stripping any pinned old commit SHA so KIWI ALWAYS fetches live HEAD!
    public static func extractGistReference(from raw: String) -> GistReference? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let stripGit: (String) -> String = { s in
            s.hasSuffix(".git") ? String(s.dropLast(4)) : s
        }

        if trimmed.lowercased().hasPrefix("gist://") {
            let rest = String(trimmed.dropFirst("gist://".count))
                .split(separator: "#").first.map(String.init) ?? ""
            let cleanPath = rest.split(separator: "?").first.map(String.init) ?? rest
            let segments = cleanPath.split(separator: "/").map(String.init).filter { !$0.isEmpty }
            guard !segments.isEmpty else { return nil }
            if segments.count == 1 {
                let id = stripGit(segments[0])
                return id.isEmpty ? nil : GistReference(gistID: id, owner: nil, filename: nil)
            }
            if segments.count == 2 {
                if segments[1].contains(".") {
                    return GistReference(gistID: stripGit(segments[0]), owner: nil, filename: segments[1])
                }
                return GistReference(gistID: stripGit(segments[1]), owner: segments[0], filename: nil)
            }
            return GistReference(gistID: stripGit(segments[1]), owner: segments[0], filename: segments.last)
        }

        if let url = URL(string: trimmed), let host = url.host?.lowercased() {
            if host == "gist.github.com" || host == "gist.githubusercontent.com" {
                let allParts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
                guard !allParts.isEmpty else { return nil }
                let rawIndex = allParts.firstIndex(where: { $0.lowercased() == "raw" })
                let beforeRaw = rawIndex.map { Array(allParts.prefix($0)) } ?? allParts
                let afterRaw = rawIndex.map { Array(allParts.dropFirst($0 + 1)) } ?? []
                let filename: String? = {
                    if let last = afterRaw.last, last.contains(".") {
                        return last
                    }
                    return nil
                }()

                if beforeRaw.count >= 2 {
                    let gid = stripGit(beforeRaw[1])
                    return gid.isEmpty ? nil : GistReference(gistID: gid, owner: beforeRaw[0], filename: filename)
                }
                if beforeRaw.count == 1 {
                    let gid = stripGit(beforeRaw[0])
                    return gid.isEmpty ? nil : GistReference(gistID: gid, owner: nil, filename: filename)
                }
                return nil
            }
            if host == "api.github.com" {
                let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
                if parts.count >= 2, parts[0].lowercased() == "gists" {
                    return GistReference(gistID: stripGit(parts[1]), owner: nil, filename: nil)
                }
            }
        }

        // Bare 20...40 hex Gist ID pasted directly
        if (20...40).contains(trimmed.count),
           trimmed.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) || ("a"..."f").contains($0) || ("A"..."F").contains($0) }) {
            return GistReference(gistID: trimmed, owner: nil, filename: nil)
        }

        return nil
    }

    private static let gistMetaCachePrefix = "kiwi.gist.meta.v1."
    private static let gistMetaMapKey = "kiwi.gist.meta.map.v1"
    private static let gistMetaFileName = "kiwi_gist_meta_v1.json"
    private static let gistMetaLock = NSLock()

    private static var sharedGistMetaURL: URL? {
        KIWIStore.sharedContainerURL?.appendingPathComponent(gistMetaFileName, isDirectory: false)
    }

    private static func loadAllGistMetaMapLocked() -> [String: [String: String]] {
        if let fileURL = sharedGistMetaURL,
           let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([String: [String: String]].self, from: data) {
            return decoded
        }
        if let stdMap = UserDefaults.standard.dictionary(forKey: gistMetaMapKey) as? [String: [String: String]] {
            return stdMap
        }
        return [:]
    }

    private static func saveGistMeta(gistID: String, owner: String?, filename: String?) {
        var dict: [String: String] = [:]
        if let owner, !owner.isEmpty { dict["owner"] = owner }
        if let filename, !filename.isEmpty { dict["filename"] = filename }
        guard !dict.isEmpty else { return }

        gistMetaLock.lock()
        defer { gistMetaLock.unlock() }
        var map = loadAllGistMetaMapLocked()
        map[gistID] = dict
        if map.count > 32, let firstUnused = map.keys.first(where: { $0 != gistID }) {
            map.removeValue(forKey: firstUnused)
        }
        if let fileURL = sharedGistMetaURL,
           let encoded = try? JSONEncoder().encode(map) {
            try? encoded.write(to: fileURL, options: .atomic)
        }
        UserDefaults.standard.set(map, forKey: gistMetaMapKey)
    }

    private static func loadGistMeta(gistID: String) -> (owner: String?, filename: String?) {
        gistMetaLock.lock()
        let map = loadAllGistMetaMapLocked()
        gistMetaLock.unlock()
        if let dict = map[gistID] ?? (UserDefaults.standard.dictionary(forKey: gistMetaCachePrefix + gistID) as? [String: String]) {
            return (dict["owner"], dict["filename"])
        }
        return (nil, nil)
    }

    private static func appendCacheBuster(to urlString: String) -> URL? {
        guard var comps = URLComponents(string: urlString) else { return URL(string: urlString) }
        var items = (comps.queryItems ?? []).filter { $0.name != "_kiwi_ts" }
        items.append(URLQueryItem(name: "_kiwi_ts", value: String(Int(Date().timeIntervalSince1970))))
        comps.queryItems = items
        return comps.url ?? URL(string: urlString)
    }

    private static func looksLikeGitHubPAT(_ token: String) -> Bool {
        guard !token.isEmpty else { return false }
        let prefixes = ["ghp_", "github_pat_", "gho_", "ghu_", "ghs_"]
        if prefixes.contains(where: { token.hasPrefix($0) }) {
            return true
        }
        return token.count == 40 && token.unicodeScalars.allSatisfy {
            ("0"..."9").contains($0) || ("a"..."f").contains($0) || ("A"..."F").contains($0)
        }
    }

    public static func isNonLANAddress(_ raw: String) -> Bool {
        if isGistAddress(raw) { return true }
        guard let host = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines))?.host else { return false }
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

    public static func fetchSecureBridgeOrRelay(
        urlString: String,
        e2ePassphraseOverride: String? = nil
    ) async -> Result<KIWIBridgeResponseDTO, RelayError> {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawRelayToken = KeychainVault.loadSecret(forKey: KeychainVault.remoteRelayTokenKey)
        let relayToken = sanitizeRelayToken(rawRelayToken)
        let trimmedOverrideE2E = e2ePassphraseOverride?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let e2ePassphrase = !trimmedOverrideE2E.isEmpty
            ? trimmedOverrideE2E
            : KeychainVault.loadSecret(forKey: KeychainVault.remoteRelayE2EKey)
                .trimmingCharacters(in: .whitespacesAndNewlines)

        // Path 1: Zero-Port Private/Secret GitHub Gist Cloud Relay (ALL Gist URL formats, ALWAYS live HEAD, zero HTTP cache!)
        if let gistRef = extractGistReference(from: trimmed) {
            let gistID = gistRef.gistID
            guard let gistAPIURL = appendCacheBuster(to: "https://api.github.com/gists/\(gistID)") else {
                return .failure(.invalidURL)
            }

            let makeGistRequest: (String?) -> URLRequest = { pat in
                var r = URLRequest(url: gistAPIURL)
                r.timeoutInterval = 9.5
                r.cachePolicy = .reloadIgnoringLocalCacheData
                r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                r.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
                r.setValue("KIWI-Quota-Sync/2.4", forHTTPHeaderField: "User-Agent")
                r.setValue("no-cache, no-store, max-age=0", forHTTPHeaderField: "Cache-Control")
                r.setValue("no-cache", forHTTPHeaderField: "Pragma")
                if let pat, !pat.isEmpty {
                    r.setValue("Bearer \(pat)", forHTTPHeaderField: "Authorization")
                }
                return r
            }

            struct GistResp: Decodable {
                struct GistOwner: Decodable {
                    let login: String?
                }
                struct GistFile: Decodable {
                    let filename: String?
                    let content: String?
                    let truncated: Bool?
                    let raw_url: String?
                }
                let owner: GistOwner?
                let files: [String: GistFile]
                let updated_at: String?
            }

            let initialPAT: String? = looksLikeGitHubPAT(relayToken) ? relayToken : nil
            var dataAndHTTP: (Data, HTTPURLResponse)? = nil

            if let (d1, r1) = try? await noCacheSession.data(for: makeGistRequest(initialPAT)),
               let h1 = r1 as? HTTPURLResponse {
                if (h1.statusCode == 401 || h1.statusCode == 403), initialPAT != nil {
                    // Retry anonymously — Secret Gists can be read by ID without an active PAT!
                    if let (d2, r2) = try? await noCacheSession.data(for: makeGistRequest(nil)),
                       let h2 = r2 as? HTTPURLResponse {
                        dataAndHTTP = (d2, h2)
                    } else {
                        dataAndHTTP = (d1, h1)
                    }
                } else {
                    dataAndHTTP = (d1, h1)
                }
            }

            // If GitHub REST API succeeded, pick the best JSON file deterministically and decode live HEAD!
            if let (data, http) = dataAndHTTP, (200..<300).contains(http.statusCode),
               let gist = try? JSONDecoder().decode(GistResp.self, from: data) {
                let gistUpdatedEpoch: Double? = {
                    guard let updatedAt = gist.updated_at else { return nil }
                    let iso = ISO8601DateFormatter()
                    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                    let isoFallback = ISO8601DateFormatter()
                    return (iso.date(from: updatedAt) ?? isoFallback.date(from: updatedAt))?.timeIntervalSince1970
                }()

                let orderedKeys = prioritizeGistFilenames(
                    Array(gist.files.keys),
                    preferredFilename: gistRef.filename
                )

                var lastFailure: RelayError = .invalidPayload
                for fileKey in orderedKeys {
                    guard let file = gist.files[fileKey] else { continue }
                    var rawContent = file.content
                    if (rawContent == nil || file.truncated == true),
                       let rawURLStr = file.raw_url,
                       let rawURL = appendCacheBuster(to: rawURLStr) {
                        var rawReq = URLRequest(url: rawURL)
                        rawReq.timeoutInterval = 8.5
                        rawReq.cachePolicy = .reloadIgnoringLocalCacheData
                        rawReq.setValue("no-cache, no-store, max-age=0", forHTTPHeaderField: "Cache-Control")
                        if let (rawBytes, rawResp) = try? await noCacheSession.data(for: rawReq),
                           let rawHTTP = rawResp as? HTTPURLResponse,
                           (200..<300).contains(rawHTTP.statusCode) {
                            rawContent = String(data: rawBytes, encoding: .utf8)
                        }
                    }

                    guard let rawContent, let innerData = rawContent.data(using: .utf8) else { continue }
                    let decoded = decodeOrDecryptBridgeData(innerData, passphrase: e2ePassphrase)
                    switch decoded {
                    case .success(var dto):
                        saveGistMeta(gistID: gistID, owner: gist.owner?.login ?? gistRef.owner, filename: fileKey)
                        // If the Gist revision's `updated_at` is newer than the inner JSON `sampledAt`
                        // (e.g. user manually edited the Gist file on GitHub), reflect the live revision timestamp!
                        if let gistEpoch = gistUpdatedEpoch {
                            if let existingSampled = dto.sampledAt {
                                dto.sampledAt = max(normalizeEpochSeconds(existingSampled), gistEpoch)
                            } else {
                                dto.sampledAt = gistEpoch
                            }
                            for i in dto.accounts.indices {
                                if let itemTs = dto.accounts[i].sampledAt {
                                    dto.accounts[i].sampledAt = max(normalizeEpochSeconds(itemTs), gistEpoch)
                                } else {
                                    dto.accounts[i].sampledAt = gistEpoch
                                }
                            }
                        }
                        return .success(dto)
                    case .failure(let err):
                        lastFailure = err
                    }
                }
                return .failure(lastFailure)
            }

            // Fallback: if api.github.com hit 403 rate limit or timed out, fetch live unpinned HEAD via
            // gist.githubusercontent.com/<owner>/<gistID>/raw/<filename> (bypasses REST API 60/hr rate limit!).
            let cachedMeta = loadGistMeta(gistID: gistID)
            let fallbackOwner = gistRef.owner ?? cachedMeta.owner
            let fallbackFile = gistRef.filename ?? cachedMeta.filename ?? "kiwi_quota.json"
            if let owner = fallbackOwner, !owner.isEmpty,
               let rawHeadURL = appendCacheBuster(to: "https://gist.githubusercontent.com/\(owner)/\(gistID)/raw/\(fallbackFile)") {
                var rawReq = URLRequest(url: rawHeadURL)
                rawReq.timeoutInterval = 9.0
                rawReq.cachePolicy = .reloadIgnoringLocalCacheData
                rawReq.setValue("no-cache, no-store, max-age=0", forHTTPHeaderField: "Cache-Control")
                rawReq.setValue("no-cache", forHTTPHeaderField: "Pragma")
                rawReq.setValue("KIWI-Quota-Sync/2.4", forHTTPHeaderField: "User-Agent")
                if let (rawData, rawResp) = try? await noCacheSession.data(for: rawReq),
                   let rawHTTP = rawResp as? HTTPURLResponse,
                   (200..<300).contains(rawHTTP.statusCode) {
                    return decodeOrDecryptBridgeData(rawData, passphrase: e2ePassphrase)
                }
            }

            if let (_, http) = dataAndHTTP, !(200..<300).contains(http.statusCode) {
                return .failure(.httpStatus(http.statusCode))
            }
            return .failure(.invalidPayload)
        }

        // Path 2: HTTPS Remote Tunnel / Cloudflare Worker / Tailscale / Raw URL / RFC1918 LAN HTTP
        guard let parsedURL = URL(string: trimmed), let scheme = parsedURL.scheme?.lowercased(), (scheme == "http" || scheme == "https") else {
            return .failure(.invalidURL)
        }
        let hostLower = (parsedURL.host ?? "").lowercased()
        if scheme == "http" && isNonLANHost(hostLower) {
            return .failure(.insecurePublicHTTP)
        }

        let isPublicRawHost = (hostLower == "gist.githubusercontent.com" || hostLower == "raw.githubusercontent.com")
        let finalURL = isPublicRawHost ? (appendCacheBuster(to: trimmed) ?? parsedURL) : parsedURL

        var req = URLRequest(url: finalURL)
        req.timeoutInterval = 9.0
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("KIWI-Quota-Sync/2.4", forHTTPHeaderField: "User-Agent")
        req.setValue("no-cache, no-store, max-age=0", forHTTPHeaderField: "Cache-Control")
        req.setValue("no-cache", forHTTPHeaderField: "Pragma")
        if !relayToken.isEmpty && !isPublicRawHost {
            req.setValue("Bearer \(relayToken)", forHTTPHeaderField: "Authorization")
        }

        guard let (data, resp) = try? await noCacheSession.data(for: req),
              let http = resp as? HTTPURLResponse else {
            return .failure(.invalidPayload)
        }
        guard (200..<300).contains(http.statusCode) else {
            return .failure(.httpStatus(http.statusCode))
        }
        return decodeOrDecryptBridgeData(data, passphrase: e2ePassphrase)
    }

    private static func prioritizeGistFilenames(_ names: [String], preferredFilename: String?) -> [String] {
        let sorted = names.sorted()
        let score: (String) -> Int = { name in
            let lower = name.lowercased()
            if let preferredFilename, lower == preferredFilename.lowercased() { return 0 }
            if lower == "kiwi_quota.json" { return 1 }
            if lower.hasSuffix(".json") && (lower.contains("kiwi") || lower.contains("quota") || lower.contains("anti")) { return 2 }
            if lower.hasSuffix(".json") { return 3 }
            return 4
        }
        return sorted.sorted { lhs, rhs in
            let sl = score(lhs), sr = score(rhs)
            return sl == sr ? lhs < rhs : sl < sr
        }
    }

    private static func normalizeEpochSeconds(_ raw: Double) -> Double {
        raw > 10_000_000_000 ? raw / 1000.0 : raw
    }

    private static func decodeOrDecryptBridgeData(_ data: Data, passphrase: String) -> Result<KIWIBridgeResponseDTO, RelayError> {
        var payloadData = data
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
                  let plaintext = try? AES.GCM.open(sealedBox, using: derivedKey) else {
                return .failure(.decryptionFailed)
            }
            payloadData = plaintext
        }

        // Always prefer the flexible parser first so remaining-percentage / remaining-fraction / stringified-number
        // keys inside `accounts` items are NEVER silently dropped by optional fields on strict `KIWIBridgeResponseDTO`!
        if let flexible = parseFlexibleBridgePayload(payloadData), !flexible.accounts.isEmpty {
            return .success(flexible)
        }
        if let dto = try? JSONDecoder().decode(KIWIBridgeResponseDTO.self, from: payloadData),
           dto.accounts.contains(where: { $0.usedValue != nil || $0.weeklyUsedValue != nil }) {
            return .success(dto)
        }
        return .failure(.invalidPayload)
    }

    /// Flexible JSON parser for Gist / Relay payloads so stringified numbers, ISO-8601 timestamps,
    /// `remainingPercent`/`remainingFraction`/`fiveHourRemaining` fields, or single-object Antigravity JSON all work seamlessly!
    private static func parseFlexibleBridgePayload(_ data: Data) -> KIWIBridgeResponseDTO? {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return nil }

        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoStd = ISO8601DateFormatter()

        let optDoubleWithKey: ([String: Any], [String]) -> (key: String, value: Double)? = { dict, keys in
            for k in keys {
                guard let val = dict[k], !(val is NSNull) else { continue }
                if let d = val as? Double { return (k, d) }
                if let i = val as? Int { return (k, Double(i)) }
                if let s = val as? String {
                    let clean = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "%", with: "")
                    if let d = Double(clean) { return (k, d) }
                }
            }
            return nil
        }

        let optDouble: ([String: Any], [String]) -> Double? = { dict, keys in
            optDoubleWithKey(dict, keys)?.value
        }

        let parseFlexibleDate: (String) -> Double? = { raw in
            let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if let d = Double(clean), d > 0 { return normalizeEpochSeconds(d) }
            if let date = isoFrac.date(from: clean) ?? isoStd.date(from: clean) {
                return date.timeIntervalSince1970
            }
            for fmt in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy/MM/dd HH:mm:ss", "yyyy-MM-dd HH:mm"] {
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.dateFormat = fmt
                if let d = df.date(from: clean) {
                    return d.timeIntervalSince1970
                }
            }
            return nil
        }

        let optEpoch: ([String: Any], [String]) -> Double? = { dict, keys in
            for k in keys {
                guard let val = dict[k], !(val is NSNull) else { continue }
                if let d = val as? Double, d > 0 { return normalizeEpochSeconds(d) }
                if let i = val as? Int, i > 0 { return normalizeEpochSeconds(Double(i)) }
                if let s = val as? String, let parsed = parseFlexibleDate(s) {
                    return parsed
                }
            }
            return nil
        }

        /// Parses numeric seconds/minutes OR human-readable duration strings like `"2h 15m"`, `"45m"`, `"1d 3h"`, `"02:15:00"`.
        let optDurationSeconds: ([String: Any], [String], [String]) -> Int? = { dict, secKeys, minKeys in
            if let s = optDouble(dict, secKeys), s > 0 {
                return Int(s.rounded())
            }
            if let m = optDouble(dict, minKeys), m > 0 {
                return Int((m * 60.0).rounded())
            }
            for k in secKeys + minKeys + ["resetIn", "reset_in", "resetCountdown", "reset_countdown", "weeklyResetIn", "weekly_reset_in"] {
                guard let rawStr = dict[k] as? String else { continue }
                let s = rawStr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard !s.isEmpty else { continue }
                // HH:mm:ss or HH:mm
                let colonParts = s.split(separator: ":").compactMap { Int($0) }
                if colonParts.count == 3 {
                    let total = colonParts[0] * 3600 + colonParts[1] * 60 + colonParts[2]
                    if total > 0 { return total }
                }
                // Regex-free scan for `<num>d`, `<num>h`, `<num>m`, `<num>s` (and Chinese 天/小时/时/分/秒)
                var totalSec = 0
                var numBuf = ""
                var idx = s.startIndex
                while idx < s.endIndex {
                    let ch = s[idx]
                    if ch.isNumber {
                        numBuf.append(ch)
                    } else if !numBuf.isEmpty, let v = Int(numBuf) {
                        if ch == "d" || ch == "天" { totalSec += v * 86400 }
                        else if ch == "h" || ch == "小" || ch == "时" { totalSec += v * 3600 }
                        else if ch == "m" || ch == "分" { totalSec += v * 60 }
                        else if ch == "s" || ch == "秒" { totalSec += v }
                        numBuf = ""
                    }
                    idx = s.index(after: idx)
                }
                if totalSec > 0 { return totalSec }
            }
            return nil
        }

        let parseItem: ([String: Any], String?) -> KIWIBridgeResponseDTO.ItemDTO? = { dict, defaultPlatform in
            let rawPlatform = (dict["platform"] as? String)
                ?? (dict["provider"] as? String)
                ?? (dict["name"] as? String)
                ?? defaultPlatform
                ?? ""
            guard !rawPlatform.isEmpty else { return nil }

            let rawUnitStr = ((dict["unit"] as? String) ?? (dict["currency"] as? String) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedCurrencyUnit: String? = {
                let u = rawUnitStr.uppercased()
                if u == "$" || u == "USD" { return "$" }
                if u == "¥" || u == "￥" || u == "CNY" || u == "RMB" { return "¥" }
                return rawUnitStr.isEmpty ? nil : rawUnitStr
            }()

            let explicitMoneyBalance = optDoubleWithKey(dict, [
                "balance", "remainingBalance", "remaining_balance", "availableBalance",
                "available_balance", "total_balance", "creditsRemaining", "credits_remaining",
                "remaining_usd", "balance_usd", "balance_cny"
            ])
            let explicitMoneySpend = optDoubleWithKey(dict, [
                "spend", "cost", "usedCost", "used_cost", "usedUSD", "used_usd",
                "usedAmount", "used_amount", "total_usage_usd", "monthlySpend", "weeklySpend"
            ])
            let explicitMoneyCap = optDouble(dict, [
                "budget", "totalBudget", "total_budget", "limitUSD", "limit_usd",
                "hard_limit_usd", "system_hard_limit_usd", "totalCredits", "total_credits",
                "totalAmount", "total_amount"
            ])

            let explicitRem5 = optDoubleWithKey(dict, [
                "fiveHourRemaining", "five_hour_remaining", "remainingPercent", "remainingPercentage",
                "remaining_percent", "remaining_percentage", "remainingValue", "remaining_value",
                "remainingFraction", "remaining_fraction", "remaining_5h", "remaining",
                "quotaRemaining", "quota_remaining", "leftPercent", "left_percent"
            ])
            var u5 = optDouble(dict, ["usedValue", "fiveHourUsed", "used_5h", "used", "five_hour_used", "usedPercent", "used_percent"])
            var l5 = optDouble(dict, ["totalLimit", "fiveHourLimit", "limit_5h", "limit", "five_hour_limit"])

            if let rem5 = explicitRem5 {
                let lim = (l5 != nil && l5! > 0 && !rem5.key.lowercased().contains("percent") && !rem5.key.lowercased().contains("fraction")) ? l5! : 100.0
                let remScaled: Double = {
                    if rem5.key.lowercased().contains("fraction") && rem5.value >= 0 && rem5.value <= 1.0 {
                        return rem5.value * 100.0
                    }
                    return rem5.value
                }()
                let clamped = max(0, min(lim, remScaled))
                u5 = max(0, lim - clamped)
                l5 = lim
            } else if u5 != nil && l5 == nil {
                l5 = 100.0
            }

            let explicitRemW = optDoubleWithKey(dict, [
                "weeklyRemaining", "weekly_remaining", "weeklyRemainingPercent", "weeklyRemainingPercentage",
                "weekly_remaining_percent", "weekly_remaining_percentage", "weeklyRemainingValue",
                "weeklyRemainingFraction", "weekly_remaining_fraction", "sevenDayRemaining",
                "seven_day_remaining", "remaining_7d"
            ])
            var uw = optDouble(dict, ["weeklyUsedValue", "weeklyUsed", "sevenDayUsed", "used_7d", "weekly_used", "weeklyUsedPercent"])
            var lw = optDouble(dict, ["weeklyTotalLimit", "weeklyLimit", "sevenDayLimit", "limit_7d", "weekly_limit"])

            if let remW = explicitRemW {
                let lim = (lw != nil && lw! > 0 && !remW.key.lowercased().contains("percent") && !remW.key.lowercased().contains("fraction")) ? lw! : 100.0
                let remScaled: Double = {
                    if remW.key.lowercased().contains("fraction") && remW.value >= 0 && remW.value <= 1.0 {
                        return remW.value * 100.0
                    }
                    return remW.value
                }()
                let clamped = max(0, min(lim, remScaled))
                uw = max(0, lim - clamped)
                lw = lim
            } else if uw != nil && lw == nil {
                lw = 100.0
            }

            var inferredMetricKind: String? = dict["metricKind"] as? String
            var inferredUnit: String? = resolvedCurrencyUnit

            // Support API monetary balance / spend payloads in Gist / Relay JSON
            if let balEntry = explicitMoneyBalance, u5 == nil {
                let balVal = max(0, balEntry.value)
                let spendVal = max(0, explicitMoneySpend?.value ?? 0)
                let capVal = max(balVal + spendVal, explicitMoneyCap ?? lw ?? max(balVal, 0.01))
                uw = max(0, capVal - balVal)
                lw = max(0.01, capVal)
                inferredMetricKind = inferredMetricKind ?? QuotaMetricKind.accountBalance.rawValue
                if inferredUnit == nil {
                    inferredUnit = balEntry.key.lowercased().contains("cny") ? "¥" : "$"
                }
            } else if let spendEntry = explicitMoneySpend, u5 == nil {
                let spendVal = max(0, spendEntry.value)
                let capVal = max(spendVal, explicitMoneyCap ?? lw ?? 50.0)
                uw = spendVal
                lw = max(0.01, capVal)
                inferredMetricKind = inferredMetricKind ?? QuotaMetricKind.billingSpend.rawValue
                if inferredUnit == nil {
                    inferredUnit = "$"
                }
            }

            guard (u5 != nil && (l5 ?? 0) > 0) || (uw != nil && (lw ?? 0) > 0) else { return nil }

            let reset5Sec = optDurationSeconds(
                dict,
                ["resetInSeconds", "reset_in_seconds", "resetAfterSeconds", "reset_after_seconds", "resetRemainingSeconds", "reset_remaining_seconds"],
                ["resetInMinutes", "reset_in_minutes", "resetAfterMinutes", "reset_after_minutes"]
            )
            let resetWSec = optDurationSeconds(
                dict,
                ["weeklyResetInSeconds", "weekly_reset_in_seconds", "weeklyResetAfterSeconds", "weekly_reset_after_seconds"],
                ["weeklyResetInMinutes", "weekly_reset_in_minutes"]
            )

            return KIWIBridgeResponseDTO.ItemDTO(
                platform: rawPlatform,
                planLabel: dict["planLabel"] as? String,
                usedValue: u5,
                totalLimit: l5,
                weeklyUsedValue: uw,
                weeklyTotalLimit: lw,
                unit: inferredUnit,
                resetInSeconds: reset5Sec,
                weeklyResetInSeconds: resetWSec,
                resetAt: optEpoch(dict, [
                    "resetAt", "reset_at", "resetsAt", "resets_at",
                    "resetTime", "reset_time", "resetDate", "reset_date",
                    "nextReset", "next_reset", "nextResetAt", "next_reset_at",
                    "fiveHourResetAt", "five_hour_reset_at", "fiveHourReset", "five_hour_reset",
                    "quotaResetTime", "quota_reset_time", "resetTimestamp", "reset_timestamp"
                ]),
                weeklyResetAt: optEpoch(dict, [
                    "weeklyResetAt", "weekly_reset_at", "weeklyResetsAt", "weekly_resets_at",
                    "weeklyResetTime", "weekly_reset_time", "weeklyResetDate", "weekly_reset_date",
                    "sevenDayResetAt", "seven_day_reset_at", "weeklyReset", "weekly_reset"
                ]),
                sampledAt: optEpoch(dict, ["sampledAt", "updatedAt", "updated_at", "timestamp"]),
                metricKind: inferredMetricKind,
                secondaryLabel: dict["secondaryLabel"] as? String,
                fiveHourFromRemainingKey: explicitRem5 != nil,
                weeklyFromRemainingKey: explicitRemW != nil
            )
        }

        if let dict = root as? [String: Any] {
            let rootTs = optEpoch(dict, ["sampledAt", "updatedAt", "updated_at", "timestamp"])
            if let arr = dict["accounts"] as? [[String: Any]] {
                let items = arr.compactMap { parseItem($0, nil) }
                return items.isEmpty ? nil : KIWIBridgeResponseDTO(sampledAt: rootTs, accounts: items)
            }
            if let single = parseItem(dict, "unknown") {
                return KIWIBridgeResponseDTO(sampledAt: rootTs ?? single.sampledAt, accounts: [single])
            }
        } else if let arr = root as? [[String: Any]] {
            let items = arr.compactMap { parseItem($0, nil) }
            let rootTs = items.compactMap(\.sampledAt).max()
            return items.isEmpty ? nil : KIWIBridgeResponseDTO(sampledAt: rootTs, accounts: items)
        }
        return nil
    }

    private static func elapsedMs(from start: CFAbsoluteTime) -> Int {
        max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000).rounded()))
    }

    private static func applyBridgeItem(
        _ item: KIWIBridgeResponseDTO.ItemDTO,
        rootSampledAt: Double?,
        to acc: inout AIQuotaAccount,
        now: Date,
        isRemote: Bool,
        isGist: Bool = false
    ) {
        let validEpoch: (Double?) -> Double? = { raw in
            guard let val = raw, val.isFinite, val > 0 else { return nil }
            return normalizeEpochSeconds(val)
        }
        let sampledEpoch = validEpoch(item.sampledAt) ?? validEpoch(rootSampledAt)
        let sampleDate = sampledEpoch.map { Date(timeIntervalSince1970: $0) } ?? now
        let ageSeconds = max(0, now.timeIntervalSince(sampleDate))
        let missingTimestampOnRemote = (sampledEpoch == nil && isRemote)
        let isStale = missingTimestampOnRemote || (sampledEpoch != nil && ageSeconds > staleThresholdSeconds)

        // Universal semantics: `usedValue` / `weeklyUsedValue` ALWAYS represent USED quota across all platforms
        // (explicit `remaining*` keys are already converted to used values during JSON parsing).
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

        // Prefer absolute epoch reset timestamps; fall back relative to `sampleDate` (NEVER fabricate when absent!)
        if let rAt = validEpoch(item.resetAt) {
            acc.resetDate = Date(timeIntervalSince1970: rAt)
            acc.hasFiveHourReset = true
        } else if let sec = item.resetInSeconds, sec > 0 {
            acc.resetDate = sampleDate.addingTimeInterval(TimeInterval(sec))
            acc.hasFiveHourReset = true
        } else {
            acc.hasFiveHourReset = false
        }

        if let wAt = validEpoch(item.weeklyResetAt) {
            acc.weeklyResetDate = Date(timeIntervalSince1970: wAt)
            acc.hasWeeklyReset = true
        } else if let wSec = item.weeklyResetInSeconds, wSec > 0 {
            acc.weeklyResetDate = sampleDate.addingTimeInterval(TimeInterval(wSec))
            acc.hasWeeklyReset = true
        } else {
            acc.hasWeeklyReset = false
        }

        if let sub = item.secondaryLabel { acc.secondaryLabel = sub }

        let tf = DateFormatter()
        tf.locale = Locale(identifier: "en_US_POSIX")
        tf.dateFormat = "HH:mm:ss"
        let clockStr = tf.string(from: now)

        // Record actual local sync time (`now`) while `ageSeconds` / `.stale` reflects real upstream `sampleDate` age!
        acc.lastSyncedAt = now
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
            let detail: String = {
                if acc.hasFiveHourData {
                    let remExact = max(0, (1.0 - acc.usageFraction) * 100.0)
                    return String(format: " · 剩余 %.1f%%", remExact)
                }
                return ""
            }()
            if isGist {
                acc.lastSyncMessage = "Gist 实时同步 (\(clockStr)\(detail))"
            } else {
                acc.lastSyncMessage = isRemote ? "远程云中继同步 (\(clockStr)\(detail))" : "局域网 Bridge 同步 (\(clockStr)\(detail))"
            }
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

    private struct CodexWhamResult: Sendable {
        let fiveHourPct: Double?
        let weeklyPct: Double?
        let weeklyLimit: Double
        let fiveHourReset: Date?
        let weeklyReset: Date?
        let planLabel: String?
        let unit: String
        let metricKind: QuotaMetricKind
        let secondaryLabel: String?
    }

    private enum CodexWhamOutcome: Sendable {
        case success(CodexWhamResult)
        case unauthorized
        case failed(String)
    }

    private static func fetchCodexWhamUsage(
        accessToken: String,
        accountId: String
    ) async -> CodexWhamOutcome {
        guard let url = URL(string: "https://chatgpt.com/backend-api/wham/usage") else {
            return .failed("Codex wham/usage URL 无效")
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.5
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("codex_cli_rs/0.1.0", forHTTPHeaderField: "User-Agent")
        let resolvedAccountId = accountId.isEmpty ? (extractCodexJWTInfo(from: accessToken).accountId ?? "") : accountId
        if !resolvedAccountId.isEmpty {
            req.setValue(resolvedAccountId, forHTTPHeaderField: "ChatGPT-Account-Id")
        }

        struct FlexibleResetEpoch: Decodable, Sendable {
            let epochSeconds: Double

            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let d = try? c.decode(Double.self), d > 0 {
                    self.epochSeconds = QuotaMonitorService.normalizeEpochSeconds(d)
                } else if let i = try? c.decode(Int.self), i > 0 {
                    self.epochSeconds = QuotaMonitorService.normalizeEpochSeconds(Double(i))
                } else if let s = try? c.decode(String.self) {
                    let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let d = Double(trimmed), d > 0 {
                        self.epochSeconds = QuotaMonitorService.normalizeEpochSeconds(d)
                    } else {
                        let isoFrac = ISO8601DateFormatter()
                        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                        let isoStd = ISO8601DateFormatter()
                        if let date = isoFrac.date(from: trimmed) ?? isoStd.date(from: trimmed) {
                            self.epochSeconds = date.timeIntervalSince1970
                        } else {
                            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unrecognized reset_at string")
                        }
                    }
                } else {
                    throw DecodingError.dataCorruptedError(in: c, debugDescription: "Invalid reset_at value")
                }
            }
        }

        struct WhamUsageResp: Decodable {
            struct WindowInfo: Decodable {
                let used_percent: FlexibleDouble?
                let limit_window_seconds: Int?
                let reset_after_seconds: FlexibleDouble?
                let reset_at: FlexibleResetEpoch?
            }
            struct RateLimit: Decodable {
                let primary_window: WindowInfo?
                let secondary_window: WindowInfo?
            }
            struct AdditionalLimit: Decodable {
                let rate_limit: RateLimit?
            }
            struct CreditsInfo: Decodable {
                let has_credits: Bool?
                let balance: FlexibleDouble?
            }
            let plan_type: String?
            let rate_limit: RateLimit?
            let additional_rate_limits: [AdditionalLimit]?
            let credits: CreditsInfo?
        }

        guard let (data, resp) = try? await noCacheSession.data(for: req),
              let http = resp as? HTTPURLResponse else {
            return .failed("连接 chatgpt.com/backend-api/wham/usage 超时或网络不可达")
        }

        if http.statusCode == 401 || http.statusCode == 403 {
            return .unauthorized
        }
        guard (200..<300).contains(http.statusCode) else {
            return .failed("Codex wham/usage 返回 HTTP \(http.statusCode)")
        }
        guard let parsed = try? JSONDecoder().decode(WhamUsageResp.self, from: data) else {
            return .failed("Codex wham/usage 响应 JSON 解析失败")
        }

        let now = Date()
        let resolveReset: (WhamUsageResp.WindowInfo?) -> Date? = { win in
            guard let win else { return nil }
            if let rAt = win.reset_at?.epochSeconds, rAt > 0 {
                let d = Date(timeIntervalSince1970: rAt)
                // Sanity-check that epoch timestamp is reasonable; otherwise fall back to `reset_after_seconds`
                if d.timeIntervalSince(now) > -600 && d.timeIntervalSince(now) < 60 * 86400 {
                    return d
                }
            }
            if let after = win.reset_after_seconds?.value, after > 0 {
                return now.addingTimeInterval(after)
            }
            return nil
        }

        let activeRL: WhamUsageResp.RateLimit? = {
            if let rl = parsed.rate_limit,
               (rl.primary_window?.used_percent?.value != nil || rl.secondary_window?.used_percent?.value != nil) {
                return rl
            }
            return parsed.additional_rate_limits?.compactMap(\.rate_limit).first(where: {
                $0.primary_window?.used_percent?.value != nil || $0.secondary_window?.used_percent?.value != nil
            })
        }()

        let planFormatted = parsed.plan_type.map { "Codex \($0.capitalized)" }

        if let rl = activeRL {
            let pw = rl.primary_window
            let sw = rl.secondary_window
            if let pUsed = pw?.used_percent?.value, sw?.used_percent?.value == nil, (pw?.limit_window_seconds ?? 0) >= 86_400 {
                // Single 7-day rolling window plan (e.g. Team / Plus single-window config)
                return .success(
                    CodexWhamResult(
                        fiveHourPct: nil,
                        weeklyPct: pUsed,
                        weeklyLimit: 100,
                        fiveHourReset: nil,
                        weeklyReset: resolveReset(pw),
                        planLabel: planFormatted,
                        unit: "%",
                        metricKind: .rollingWindow,
                        secondaryLabel: nil
                    )
                )
            }

            let p5 = pw?.used_percent?.value
            let p7 = sw?.used_percent?.value
            if p5 != nil || p7 != nil {
                return .success(
                    CodexWhamResult(
                        fiveHourPct: p5,
                        weeklyPct: p7,
                        weeklyLimit: 100,
                        fiveHourReset: resolveReset(pw),
                        weeklyReset: resolveReset(sw),
                        planLabel: planFormatted,
                        unit: "%",
                        metricKind: .rollingWindow,
                        secondaryLabel: nil
                    )
                )
            }
        }

        if let bal = parsed.credits?.balance?.value, bal >= 0 {
            let cap = max(bal, 50.0)
            return .success(
                CodexWhamResult(
                    fiveHourPct: nil,
                    weeklyPct: max(0, cap - bal),
                    weeklyLimit: cap,
                    fiveHourReset: nil,
                    weeklyReset: nil,
                    planLabel: planFormatted,
                    unit: "$",
                    metricKind: .accountBalance,
                    secondaryLabel: String(format: "$%.2f", bal)
                )
            )
        }

        return .failed("Codex 账号当前未返回可用限额窗口数据")
    }

    private struct FlexibleDouble: Decodable, Sendable {
        let value: Double

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let d = try? container.decode(Double.self) {
                self.value = d
            } else if let i = try? container.decode(Int.self) {
                self.value = Double(i)
            } else if let s = try? container.decode(String.self),
                      let parsed = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
                self.value = parsed
            } else {
                throw DecodingError.typeMismatch(
                    Double.self,
                    DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected numeric or string decimal")
                )
            }
        }
    }

    private static func fetchOpenAIOrgUsage(
        apiKey: String,
        weeklyCap: Double
    ) async -> Result<(weeklyUsed: Double, cap: Double), QuotaReasonError> {
        let now = Int(Date().timeIntervalSince1970)
        let sevenDaysAgo = now - 7 * 86400

        struct CostsResp: Decodable {
            struct Bucket: Decodable {
                struct CostItem: Decodable {
                    struct Amount: Decodable { let value: FlexibleDouble? }
                    let amount: Amount?
                }
                let start_time: Int?
                let results: [CostItem]?
            }
            let data: [Bucket]?
            let has_more: Bool?
            let next_page: String?
        }

        var weekSpend = 0.0
        var pageCursor: String? = nil

        // Request `limit=14` (instead of default 7, which drops today's 8th UTC day bucket!) and follow pagination if needed
        for pageIdx in 0..<2 {
            var urlStr = "https://api.openai.com/v1/organization/costs?start_time=\(sevenDaysAgo)&bucket_width=1d&limit=14"
            if let cursor = pageCursor, !cursor.isEmpty,
               let encoded = cursor.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                urlStr += "&page=\(encoded)"
            }
            guard let url = URL(string: urlStr) else {
                return .failure(QuotaReasonError(message: "OpenAI Costs API URL 无效"))
            }

            var req = URLRequest(url: url)
            req.timeoutInterval = 6.5
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Accept")

            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  let http = resp as? HTTPURLResponse else {
                return .failure(QuotaReasonError(message: "连接 api.openai.com 超时或网络不可达"))
            }

            if http.statusCode == 401 || http.statusCode == 403 {
                if !apiKey.hasPrefix("sk-admin-") {
                    return .failure(QuotaReasonError(message: "标准项目 Key (sk-proj-...) 无账单权限，请使用 OpenAI Admin Key (sk-admin-...) 或粘贴 ~/.codex/auth.json"))
                }
                return .failure(QuotaReasonError(message: "OpenAI Admin Key 鉴权失败或缺少 api.usage.read 权限 (HTTP \(http.statusCode))"))
            }

            guard (200..<300).contains(http.statusCode),
                  let parsed = try? JSONDecoder().decode(CostsResp.self, from: data),
                  let buckets = parsed.data else {
                return .failure(QuotaReasonError(message: "OpenAI Organization Costs API 返回异常 (HTTP \(http.statusCode))"))
            }

            for b in buckets {
                weekSpend += (b.results ?? []).compactMap { $0.amount?.value?.value }.reduce(0, +)
            }

            if pageIdx == 0, parsed.has_more == true, let next = parsed.next_page, !next.isEmpty {
                pageCursor = next
            } else {
                break
            }
        }

        let effectiveCap = weeklyCap > 0.5 ? weeklyCap : 100.0
        return .success((weekSpend, max(effectiveCap, weekSpend)))
    }

    private static func fetchOpenAILegacyBillingUsage(
        apiKey: String,
        fallbackCap: Double
    ) async -> (used: Double, cap: Double)? {
        guard let subURL = URL(string: "https://api.openai.com/v1/dashboard/billing/subscription") else { return nil }
        var subReq = URLRequest(url: subURL)
        subReq.timeoutInterval = 5.5
        subReq.cachePolicy = .reloadIgnoringLocalCacheData
        subReq.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        struct SubResp: Decodable {
            let hard_limit_usd: FlexibleDouble?
            let system_hard_limit_usd: FlexibleDouble?
        }

        guard let (subData, subResp) = try? await URLSession.shared.data(for: subReq),
              let subHTTP = subResp as? HTTPURLResponse, (200..<300).contains(subHTTP.statusCode),
              let parsedSub = try? JSONDecoder().decode(SubResp.self, from: subData) else {
            return nil
        }

        let cap = parsedSub.hard_limit_usd?.value ?? parsedSub.system_hard_limit_usd?.value ?? fallbackCap
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd"
        let now = Date()
        let startStr = fmt.string(from: now.addingTimeInterval(-7 * 86400))
        let endStr = fmt.string(from: now.addingTimeInterval(86400))

        guard let usageURL = URL(string: "https://api.openai.com/v1/dashboard/billing/usage?start_date=\(startStr)&end_date=\(endStr)") else {
            return nil
        }
        var usageReq = URLRequest(url: usageURL)
        usageReq.timeoutInterval = 5.5
        usageReq.cachePolicy = .reloadIgnoringLocalCacheData
        usageReq.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        struct UsageResp: Decodable {
            let total_usage: FlexibleDouble? // cents in OpenAI dashboard billing schema
        }

        guard let (uData, uResp) = try? await URLSession.shared.data(for: usageReq),
              let uHTTP = uResp as? HTTPURLResponse, (200..<300).contains(uHTTP.statusCode),
              let parsedUsage = try? JSONDecoder().decode(UsageResp.self, from: uData),
              let cents = parsedUsage.total_usage?.value else {
            return nil
        }

        let usedUSD = max(0, cents / 100.0)
        return (usedUSD, max(0.01, max(cap, usedUSD)))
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

    private struct CustomQuotaResult {
        let fiveHourUsed: Double?
        let fiveHourLimit: Double?
        let weeklyUsed: Double?
        let weeklyLimit: Double?
        let unit: String?
        let metricKind: QuotaMetricKind
    }

    private static func fetchOpenAICompatibleRelayBilling(
        baseOrigin: String,
        bearer: String,
        fallbackCap: Double
    ) async -> CustomQuotaResult? {
        guard !bearer.isEmpty,
              let subURL = URL(string: "\(baseOrigin)/v1/dashboard/billing/subscription") else {
            return nil
        }
        var subReq = URLRequest(url: subURL)
        subReq.timeoutInterval = 6.0
        subReq.cachePolicy = .reloadIgnoringLocalCacheData
        subReq.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")

        struct SubDTO: Decodable {
            let hard_limit_usd: FlexibleDouble?
            let system_hard_limit_usd: FlexibleDouble?
        }

        if let (subData, subResp) = try? await noCacheSession.data(for: subReq),
           let subHTTP = subResp as? HTTPURLResponse, (200..<300).contains(subHTTP.statusCode),
           let parsedSub = try? JSONDecoder().decode(SubDTO.self, from: subData) {
            let cap = parsedSub.hard_limit_usd?.value ?? parsedSub.system_hard_limit_usd?.value ?? fallbackCap
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.timeZone = TimeZone(secondsFromGMT: 0)
            fmt.dateFormat = "yyyy-MM-dd"
            let now = Date()
            let startStr = fmt.string(from: now.addingTimeInterval(-30 * 86400))
            let endStr = fmt.string(from: now.addingTimeInterval(86400))

            var usedUSD: Double = 0
            if let usageURL = URL(string: "\(baseOrigin)/v1/dashboard/billing/usage?start_date=\(startStr)&end_date=\(endStr)") {
                var uReq = URLRequest(url: usageURL)
                uReq.timeoutInterval = 6.0
                uReq.cachePolicy = .reloadIgnoringLocalCacheData
                uReq.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
                struct UsageDTO: Decodable {
                    let total_usage: FlexibleDouble?
                }
                if let (uData, uResp) = try? await noCacheSession.data(for: uReq),
                   let uHTTP = uResp as? HTTPURLResponse, (200..<300).contains(uHTTP.statusCode),
                   let parsedU = try? JSONDecoder().decode(UsageDTO.self, from: uData),
                   let cents = parsedU.total_usage?.value {
                    usedUSD = max(0, cents / 100.0)
                }
            }
            let effectiveLimit = max(0.01, max(cap, usedUSD))
            return CustomQuotaResult(
                fiveHourUsed: nil,
                fiveHourLimit: nil,
                weeklyUsed: usedUSD,
                weeklyLimit: effectiveLimit,
                unit: "$",
                metricKind: .accountBalance
            )
        }

        // SiliconFlow / compatible `/v1/user/info` (`data.totalBalance`)
        if let infoURL = URL(string: "\(baseOrigin)/v1/user/info") {
            var infoReq = URLRequest(url: infoURL)
            infoReq.timeoutInterval = 6.0
            infoReq.cachePolicy = .reloadIgnoringLocalCacheData
            infoReq.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
            if let (iData, iResp) = try? await noCacheSession.data(for: infoReq),
               let iHTTP = iResp as? HTTPURLResponse, (200..<300).contains(iHTTP.statusCode),
               let obj = try? JSONSerialization.jsonObject(with: iData) as? [String: Any],
               let dataDict = obj["data"] as? [String: Any],
               let rawBal = dataDict["totalBalance"] ?? dataDict["balance"] {
                let balVal: Double? = (rawBal as? Double)
                    ?? (rawBal as? Int).map(Double.init)
                    ?? (rawBal as? String).flatMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
                if let balVal {
                    let cap = max(balVal, fallbackCap)
                    let isCNY = baseOrigin.lowercased().contains(".cn")
                    return CustomQuotaResult(
                        fiveHourUsed: nil,
                        fiveHourLimit: nil,
                        weeklyUsed: max(0, cap - balVal),
                        weeklyLimit: max(0.01, cap),
                        unit: isCNY ? "¥" : "$",
                        metricKind: .accountBalance
                    )
                }
            }
        }
        return nil
    }

    private static func fetchCustomQuotaJSON(
        url: URL,
        bearer: String,
        targetPlatform: AIQuotaPlatform,
        fallbackCap: Double = 50.0
    ) async -> CustomQuotaResult? {
        let baseOrigin: String? = {
            guard let scheme = url.scheme, let host = url.host else { return nil }
            let portSuffix = url.port.map { ":\($0)" } ?? ""
            return "\(scheme)://\(host)\(portSuffix)"
        }()

        // If user entered a bare base host or `/v1` of an OpenAI-compatible API relay (OneAPI / NewAPI / SiliconFlow),
        // probe standard `/v1/dashboard/billing/subscription` + `usage` automatically when direct JSON is absent!
        let cleanPath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        if (cleanPath.isEmpty || cleanPath == "v1" || cleanPath.hasSuffix("dashboard/billing/subscription")),
           let baseOrigin,
           let relayBilling = await fetchOpenAICompatibleRelayBilling(
               baseOrigin: baseOrigin,
               bearer: bearer,
               fallbackCap: fallbackCap
           ) {
            return relayBilling
        }

        let finalURL = appendCacheBuster(to: url.absoluteString) ?? url
        var req = URLRequest(url: finalURL)
        req.timeoutInterval = 8.5
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("no-cache, no-store, max-age=0", forHTTPHeaderField: "Cache-Control")
        req.setValue("no-cache", forHTTPHeaderField: "Pragma")
        if !bearer.isEmpty {
            req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        }
        guard let (data, resp) = try? await noCacheSession.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            if let baseOrigin {
                return await fetchOpenAICompatibleRelayBilling(baseOrigin: baseOrigin, bearer: bearer, fallbackCap: fallbackCap)
            }
            return nil
        }

        // Also support bridge/Gist `{"accounts": [...]}` or E2E encrypted payloads on custom endpoints!
        let e2ePassphrase = KeychainVault.loadSecret(forKey: KeychainVault.remoteRelayE2EKey)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if case .success(let dto) = decodeOrDecryptBridgeData(data, passphrase: e2ePassphrase),
           let matched = dto.accounts.first(where: { resolvePlatform($0.platform) == targetPlatform }) ?? dto.accounts.first {
            let valid5H = (matched.usedValue != nil && (matched.totalLimit ?? 0) > 0 && (matched.usedValue ?? -1) >= 0)
            let validWK = (matched.weeklyUsedValue != nil && (matched.weeklyTotalLimit ?? 0) > 0 && (matched.weeklyUsedValue ?? -1) >= 0)
            if valid5H || validWK {
                let kind = matched.metricKind.flatMap(QuotaMetricKind.init(rawValue:)) ?? .rollingWindow
                return CustomQuotaResult(
                    fiveHourUsed: valid5H ? matched.usedValue : nil,
                    fiveHourLimit: valid5H ? matched.totalLimit : nil,
                    weeklyUsed: validWK ? matched.weeklyUsedValue : nil,
                    weeklyLimit: validWK ? matched.weeklyTotalLimit : nil,
                    unit: matched.unit,
                    metricKind: kind
                )
            }
        }

        guard let rawJSON = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        // Unwrap nested `data` object if returned by OneAPI / NewAPI / SiliconFlow endpoints
        let json: [String: Any] = (rawJSON["data"] as? [String: Any]) ?? rawJSON

        let optNum: ([String]) -> Double? = { keys in
            for key in keys {
                if let val = json[key] {
                    if let d = val as? Double { return d }
                    if let i = val as? Int { return Double(i) }
                    if let s = val as? String, let parsed = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
                        return parsed
                    }
                }
            }
            return nil
        }

        let rawCurr = ((json["currency"] as? String) ?? (json["unit"] as? String) ?? (rawJSON["currency"] as? String) ?? "").uppercased()
        let detectedSym: String? = (rawCurr == "CNY" || rawCurr == "RMB" || rawCurr == "¥")
            ? "¥"
            : ((rawCurr == "USD" || rawCurr == "$") ? "$" : nil)

        // OneAPI / NewAPI `/api/user/self` (`quota` & `used_quota` where 500,000 units = $1.00)
        if let rawQuotaUnits = optNum(["quota"]), let rawUsedUnits = optNum(["used_quota"]), rawQuotaUnits > 1000 || rawUsedUnits > 1000 {
            let balUSD = max(0, rawQuotaUnits / 500_000.0)
            let usedUSD = max(0, rawUsedUnits / 500_000.0)
            let totalUSD = max(0.01, balUSD + usedUSD)
            return CustomQuotaResult(
                fiveHourUsed: nil,
                fiveHourLimit: nil,
                weeklyUsed: usedUSD,
                weeklyLimit: totalUSD,
                unit: detectedSym ?? "$",
                metricKind: .accountBalance
            )
        }

        // Direct API monetary balance / spend JSON (`balance`, `totalBalance`, `spend`, `cost`, `used_usd`, `budget`)
        if let bal = optNum(["balance", "remainingBalance", "remaining_balance", "available_balance", "total_balance", "totalBalance", "credits"]) {
            let spend = max(0, optNum(["spend", "cost", "used_usd", "usedAmount", "total_usage"]) ?? 0)
            let cap = max(bal + spend, optNum(["budget", "limit_usd", "hard_limit_usd", "total_credits", "limit"]) ?? fallbackCap)
            return CustomQuotaResult(
                fiveHourUsed: nil,
                fiveHourLimit: nil,
                weeklyUsed: max(0, cap - bal),
                weeklyLimit: max(0.01, cap),
                unit: detectedSym ?? "$",
                metricKind: .accountBalance
            )
        }

        if let spend = optNum(["spend", "cost", "used_usd", "usedCost", "usedAmount"]) {
            let cap = max(spend, optNum(["budget", "limit_usd", "hard_limit_usd", "system_hard_limit_usd", "limit"]) ?? fallbackCap)
            return CustomQuotaResult(
                fiveHourUsed: nil,
                fiveHourLimit: nil,
                weeklyUsed: max(0, spend),
                weeklyLimit: max(0.01, cap),
                unit: detectedSym ?? "$",
                metricKind: .billingSpend
            )
        }

        var u5 = optNum(["fiveHourUsed", "usedValue", "used"])
        var l5 = optNum(["fiveHourLimit", "totalLimit", "limit"])
        var uw = optNum(["weeklyUsed", "weeklyUsedValue", "total_usage"])
        var lw = optNum(["weeklyLimit", "weeklyTotalLimit", "hard_limit_usd", "system_hard_limit_usd"])

        if u5 == nil, let rem5 = optNum(["fiveHourRemaining", "remainingPercent"]) {
            u5 = max(0, min(100, 100 - rem5))
            l5 = 100
        }
        if uw == nil, let remW = optNum(["weeklyRemaining", "weeklyRemainingPercent"]) {
            uw = max(0, min(100, 100 - remW))
            lw = 100
        }

        let valid5H = (u5 != nil && l5 != nil && l5! > 0 && u5! >= 0)
        let validWK = (uw != nil && lw != nil && lw! > 0 && uw! >= 0)

        guard valid5H || validWK else {
            if let baseOrigin {
                return await fetchOpenAICompatibleRelayBilling(baseOrigin: baseOrigin, bearer: bearer, fallbackCap: fallbackCap)
            }
            return nil
        }

        let isMoney = (detectedSym != nil || json["hard_limit_usd"] != nil)
        return CustomQuotaResult(
            fiveHourUsed: valid5H ? u5 : nil,
            fiveHourLimit: valid5H ? l5 : nil,
            weeklyUsed: validWK ? uw : nil,
            weeklyLimit: validWK ? lw : nil,
            unit: detectedSym ?? (isMoney ? "$" : "%"),
            metricKind: isMoney ? .billingSpend : .rollingWindow
        )
    }
}
