import Foundation

// MARK: - AI Quota Sync Engine (Antigravity / Codex / Claude / OpenRouter / DeepSeek + Bridge JSON)

public struct KIWIBridgeResponseDTO: Codable, Sendable {
    public struct ItemDTO: Codable, Sendable {
        public var platform: String
        public var planLabel: String?
        public var usedValue: Double
        public var totalLimit: Double
        public var weeklyUsedValue: Double?
        public var weeklyTotalLimit: Double?
        public var unit: String?
        public var resetInSeconds: Int?
        public var weeklyResetInSeconds: Int?
        public var secondaryLabel: String?
    }
    public var accounts: [ItemDTO]
}

public enum QuotaMonitorService {
    /// Refreshes all enabled AI quota accounts via Bridge URL and/or direct provider APIs.
    public static func refreshAccounts(
        existing: [AIQuotaAccount],
        bridgeURLString: String
    ) async -> [AIQuotaAccount] {
        var updated = rollExpiredWindows(accounts: existing)

        // 1. If a KIWI Bridge JSON URL is configured (syncing Mac/PC Antigravity & Codex CLI), pull from it first
        if let bridgeURL = URL(string: bridgeURLString.trimmingCharacters(in: .whitespacesAndNewlines)),
           let scheme = bridgeURL.scheme, (scheme == "http" || scheme == "https") {
            if let bridgeDTO = await fetchBridgePayload(url: bridgeURL) {
                let now = Date()
                for item in bridgeDTO.accounts {
                    guard let platform = AIQuotaPlatform(rawValue: item.platform) else { continue }
                    if let idx = updated.firstIndex(where: { $0.platform == platform }) {
                        updated[idx].usedValue = item.usedValue
                        updated[idx].totalLimit = max(0.01, item.totalLimit)
                        if let wUsed = item.weeklyUsedValue { updated[idx].weeklyUsedValue = wUsed }
                        if let wLim = item.weeklyTotalLimit { updated[idx].weeklyTotalLimit = max(0.01, wLim) }
                        if let label = item.planLabel { updated[idx].planLabel = label }
                        if let unit = item.unit { updated[idx].unit = unit }
                        if let sec = item.resetInSeconds {
                            updated[idx].resetDate = now.addingTimeInterval(TimeInterval(max(60, sec)))
                        }
                        if let wSec = item.weeklyResetInSeconds {
                            updated[idx].weeklyResetDate = now.addingTimeInterval(TimeInterval(max(300, wSec)))
                        }
                        if let sub = item.secondaryLabel { updated[idx].secondaryLabel = sub }
                        updated[idx].lastSyncedAt = now
                    } else {
                        updated.append(
                            AIQuotaAccount(
                                platform: platform,
                                planLabel: item.planLabel ?? "Bridge Sync",
                                usedValue: item.usedValue,
                                totalLimit: item.totalLimit,
                                unit: item.unit ?? "%",
                                resetDate: now.addingTimeInterval(TimeInterval(item.resetInSeconds ?? 10800)),
                                secondaryLabel: item.secondaryLabel ?? "Live Bridge",
                                lastSyncedAt: now
                            )
                        )
                    }
                }
            }
        }

        // 2. Per-account direct API sync (OpenRouter / DeepSeek / Custom JSON endpoint)
        for index in updated.indices where updated[index].isEnabled {
            let account = updated[index]
            let token = account.apiKeyHint.trimmingCharacters(in: .whitespacesAndNewlines)

            if account.platform == .openRouter, !token.isEmpty {
                if let result = await fetchOpenRouterCredits(apiKey: token) {
                    updated[index].usedValue = result.used
                    updated[index].totalLimit = result.limit
                    updated[index].unit = "$"
                    updated[index].lastSyncedAt = Date()
                }
            } else if account.platform == .deepSeek, !token.isEmpty {
                if let balance = await fetchDeepSeekBalance(apiKey: token) {
                    let cap = max(balance, updated[index].totalLimit)
                    updated[index].usedValue = max(0, cap - balance)
                    updated[index].totalLimit = cap
                    updated[index].unit = "¥"
                    updated[index].lastSyncedAt = Date()
                }
            } else if !account.endpointURL.isEmpty,
                      let customURL = URL(string: account.endpointURL),
                      let customResult = await fetchSingleEndpoint(url: customURL, bearer: token) {
                updated[index].usedValue = customResult.used
                updated[index].totalLimit = max(0.01, customResult.limit)
                updated[index].lastSyncedAt = Date()
            }
        }

        return updated
    }

    /// Automatically rolls forward 5-hour and 7-day rolling quota windows when resetDate has passed.
    public static func rollExpiredWindows(accounts: [AIQuotaAccount], now: Date = Date()) -> [AIQuotaAccount] {
        accounts.map { item in
            var copy = item
            while copy.resetDate <= now {
                copy.resetDate = copy.resetDate.addingTimeInterval(5 * 3600)
            }
            while copy.weeklyResetDate <= now {
                copy.weeklyResetDate = copy.weeklyResetDate.addingTimeInterval(7 * 86400)
            }
            return copy
        }
    }

    // MARK: - Network Helpers

    private static func fetchBridgePayload(url: URL) async -> KIWIBridgeResponseDTO? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 5.0
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }
        return try? JSONDecoder().decode(KIWIBridgeResponseDTO.self, from: data)
    }

    private static func fetchOpenRouterCredits(apiKey: String) async -> (used: Double, limit: Double)? {
        guard let url = URL(string: "https://openrouter.ai/api/v1/auth/key") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        struct OpenRouterResp: Decodable {
            struct KeyData: Decodable {
                let usage: Double?
                let limit: Double?
            }
            let data: KeyData
        }

        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let parsed = try? JSONDecoder().decode(OpenRouterResp.self, from: data) else {
            return nil
        }
        let used = parsed.data.usage ?? 0
        let limit = parsed.data.limit ?? max(used * 1.5, 20.0)
        return (used, limit)
    }

    private static func fetchDeepSeekBalance(apiKey: String) async -> Double? {
        guard let url = URL(string: "https://api.deepseek.com/user/balance") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        struct DeepSeekResp: Decodable {
            struct BalanceInfo: Decodable {
                let total_balance: String
            }
            let balance_infos: [BalanceInfo]
        }

        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let parsed = try? JSONDecoder().decode(DeepSeekResp.self, from: data),
              let first = parsed.balance_infos.first,
              let val = Double(first.total_balance) else {
            return nil
        }
        return val
    }

    private static func fetchSingleEndpoint(url: URL, bearer: String) async -> (used: Double, limit: Double)? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 5.0
        if !bearer.isEmpty {
            req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        }
        struct GenericQuotaJSON: Decodable {
            let used: Double
            let limit: Double
        }
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let parsed = try? JSONDecoder().decode(GenericQuotaJSON.self, from: data) else {
            return nil
        }
        return (parsed.used, parsed.limit)
    }
}
