import Foundation

// MARK: - Real Multi-Platform AI Quota Sync Engine
// Supports:
// 1. Direct Cloud APIs & CLI OAuth Endpoints (KeychainVault secured):
//    - Claude Code: GET https://api.anthropic.com/api/oauth/usage (five_hour & seven_day utilization)
//    - OpenAI Codex: GET https://chatgpt.com/backend-api/wham/usage (primary_window 5H & secondary_window 7D)
//                    or GET https://api.openai.com/v1/organization/costs (sk-admin-...)
//    - Cursor Pro: GET https://www.cursor.com/api/usage (WorkosCursorSessionToken)
//    - OpenRouter: GET https://openrouter.ai/api/v1/credits & /api/v1/auth/key
//    - DeepSeek: GET https://api.deepseek.com/user/balance
//    - Google Gemini / Antigravity Custom Endpoint
// 2. Desktop LAN / Tunnel Bridge (`Scripts/kiwi_quota_bridge.py` -> /api/v1/quota)
// 3. Custom JSON Webhook Endpoint (`{"fiveHourUsed": 22, "fiveHourLimit": 100, "weeklyUsed": 19, "weeklyLimit": 100}`)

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

    /// Refreshes all enabled accounts via LAN Bridge and per-platform real APIs.
    public static func refreshAccounts(
        existing: [AIQuotaAccount],
        bridgeURLString: String
    ) async -> [AIQuotaAccount] {
        var updated = rollExpiredWindows(accounts: existing)
        let now = Date()

        // 1. Sync from KIWI Desktop Bridge if URL is configured
        let trimmedBridge = bridgeURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        var bridgeDeliveredPlatforms: Set<AIQuotaPlatform> = []

        if !trimmedBridge.isEmpty,
           let bridgeURL = URL(string: trimmedBridge),
           let scheme = bridgeURL.scheme, (scheme == "http" || scheme == "https") {
            if let bridgeDTO = await fetchBridgePayload(url: bridgeURL) {
                for item in bridgeDTO.accounts {
                    guard let platform = AIQuotaPlatform(rawValue: item.platform) else { continue }
                    bridgeDeliveredPlatforms.insert(platform)
                    if let idx = updated.firstIndex(where: { $0.platform == platform }) {
                        applyBridgeItem(item, to: &updated[idx], now: now)
                    } else {
                        var created = AIQuotaAccount(
                            platform: platform,
                            planLabel: item.planLabel ?? "Bridge Sync",
                            usedValue: item.usedValue,
                            totalLimit: max(0.01, item.totalLimit),
                            unit: item.unit ?? "%",
                            connectionMode: .lanBridge,
                            syncState: .live,
                            lastSyncMessage: "已通过 Bridge 实时同步",
                            secondaryLabel: item.secondaryLabel ?? "Live Bridge",
                            lastSyncedAt: now
                        )
                        applyBridgeItem(item, to: &created, now: now)
                        updated.append(created)
                    }
                }
            }
        }

        // 2. Sync individual accounts via Direct Cloud API / Custom Endpoint
        for index in updated.indices where updated[index].isEnabled {
            if bridgeDeliveredPlatforms.contains(updated[index].platform) && updated[index].connectionMode == .lanBridge {
                continue
            }
            let (synced, _) = await syncSingleAccount(updated[index], bridgeURLString: trimmedBridge)
            updated[index] = synced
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
        let token = KeychainVault.loadToken(for: account.id).trimmingCharacters(in: .whitespacesAndNewlines)
        let customEndpoint = account.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBridge = bridgeURLString.trimmingCharacters(in: .whitespacesAndNewlines)

        // Mode A: LAN Bridge
        if account.connectionMode == .lanBridge {
            guard !trimmedBridge.isEmpty, let bURL = URL(string: trimmedBridge) else {
                if copy.syncState != .manual {
                    copy.syncState = .unconfigured
                    copy.lastSyncMessage = "请先填入电脑端 Bridge 地址 (如 http://192.168.1.x:8765/api/v1/quota)"
                }
                return (copy, elapsedMs(from: start))
            }
            if let dto = await fetchBridgePayload(url: bURL),
               let matched = dto.accounts.first(where: { $0.platform == account.platform.rawValue }) {
                applyBridgeItem(matched, to: &copy, now: Date())
                return (copy, elapsedMs(from: start))
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "无法连接 Bridge 服务或返回中无 \(account.platform.displayName) 数据"
                return (copy, elapsedMs(from: start))
            }
        }

        // Mode B: Custom JSON Endpoint
        if account.connectionMode == .customEndpoint || (!customEndpoint.isEmpty && account.connectionMode != .manualOrPush) {
            guard let url = URL(string: customEndpoint) else {
                copy.syncState = .error
                copy.lastSyncMessage = "自定义接口 URL 格式无效"
                return (copy, elapsedMs(from: start))
            }
            if let custom = await fetchCustomQuotaJSON(url: url, bearer: token) {
                copy.usedValue = custom.fiveHourUsed
                copy.totalLimit = max(0.01, custom.fiveHourLimit)
                copy.weeklyUsedValue = custom.weeklyUsed
                copy.weeklyTotalLimit = max(0.01, custom.weeklyLimit)
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = "自定义接口同步成功 (\(elapsedMs(from: start))ms)"
                return (copy, elapsedMs(from: start))
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "自定义 JSON 接口请求或解析失败"
                return (copy, elapsedMs(from: start))
            }
        }

        // Mode C: Manual / URL Push
        if account.connectionMode == .manualOrPush {
            return (copy, elapsedMs(from: start))
        }

        // Mode D: Direct Official Cloud APIs
        guard !token.isEmpty else {
            if copy.syncState != .manual {
                copy.syncState = .unconfigured
                copy.lastSyncMessage = "未填写 API Key / OAuth Token"
            }
            return (copy, elapsedMs(from: start))
        }

        switch account.platform {
        case .claudeCode:
            if let res = await fetchClaudeOAuthUsage(token: token) {
                copy.usedValue = res.fiveHourPct
                copy.totalLimit = 100
                copy.weeklyUsedValue = res.sevenDayPct
                copy.weeklyTotalLimit = 100
                if let r5 = res.fiveHourReset { copy.resetDate = r5 }
                if let r7 = res.sevenDayReset { copy.weeklyResetDate = r7 }
                copy.unit = "%"
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = "Anthropic OAuth 实时同步成功 (\(elapsedMs(from: start))ms)"
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "Claude OAuth 接口鉴权失败或 Token 已过期"
            }

        case .codex:
            if token.hasPrefix("sk-") {
                if let res = await fetchOpenAIOrgUsage(apiKey: token, fiveHourCap: copy.totalLimit, weeklyCap: copy.weeklyTotalLimit) {
                    copy.usedValue = res.fiveHourUsed
                    copy.weeklyUsedValue = res.weeklyUsed
                    copy.syncState = .live
                    copy.lastSyncedAt = Date()
                    copy.lastSyncMessage = "OpenAI Costs API 实时同步成功 (\(elapsedMs(from: start))ms)"
                } else {
                    copy.syncState = .error
                    copy.lastSyncMessage = "OpenAI Organization API 请求失败（需 Admin Key 或 OAuth Token）"
                }
            } else if let res = await fetchCodexWhamUsage(accessToken: token) {
                copy.usedValue = res.fiveHourPct
                copy.totalLimit = 100
                copy.weeklyUsedValue = res.weeklyPct
                copy.weeklyTotalLimit = 100
                if let r5 = res.fiveHourReset { copy.resetDate = r5 }
                if let r7 = res.weeklyReset { copy.weeklyResetDate = r7 }
                copy.unit = "%"
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = "Codex OAuth 窗口配额同步成功 (\(elapsedMs(from: start))ms)"
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "Codex wham/usage 鉴权失败，请检查 auth.json access_token"
            }

        case .cursor:
            if let res = await fetchCursorUsage(sessionOrBearer: token) {
                copy.usedValue = res.used
                copy.totalLimit = max(1, res.limit)
                copy.weeklyUsedValue = res.used
                copy.weeklyTotalLimit = max(1, res.limit)
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = "Cursor Usage 实时同步 (\(Int(res.used))/\(Int(res.limit)))"
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "Cursor Session Token 无效或已过期"
            }

        case .openRouter:
            if let res = await fetchOpenRouterCredits(apiKey: token) {
                copy.usedValue = res.used5H
                copy.totalLimit = max(0.01, res.limit)
                copy.weeklyUsedValue = res.totalUsed
                copy.weeklyTotalLimit = max(0.01, res.limit)
                copy.unit = "$"
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = String(format: "OpenRouter 已用 $%.2f / 总额 $%.2f", res.totalUsed, res.limit)
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "OpenRouter API Key 校验失败"
            }

        case .deepSeek:
            if let bal = await fetchDeepSeekBalance(apiKey: token) {
                let cap = max(bal.balance, copy.weeklyTotalLimit)
                let used = max(0, cap - bal.balance)
                copy.usedValue = used
                copy.totalLimit = cap
                copy.weeklyUsedValue = used
                copy.weeklyTotalLimit = cap
                copy.unit = bal.currency == "USD" ? "$" : "¥"
                copy.syncState = .live
                copy.lastSyncedAt = Date()
                copy.lastSyncMessage = String(format: "DeepSeek 实时可用余额 %.2f %@", bal.balance, bal.currency)
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "DeepSeek API Key 校验失败"
            }

        case .antigravity:
            if await verifyGeminiAPIKey(apiKey: token) {
                // Gemini key verified live; if user also has bridge URL, prefer bridge metrics
                if !trimmedBridge.isEmpty,
                   let bURL = URL(string: trimmedBridge),
                   let dto = await fetchBridgePayload(url: bURL),
                   let matched = dto.accounts.first(where: { $0.platform == "antigravity" }) {
                    applyBridgeItem(matched, to: &copy, now: Date())
                } else {
                    copy.syncState = .live
                    copy.lastSyncedAt = Date()
                    copy.lastSyncMessage = "Gemini API 连通正常（配额百分比建议开启电脑端 Bridge 同步）"
                }
            } else {
                copy.syncState = .error
                copy.lastSyncMessage = "API Key 校验失败，建议使用电脑端 kiwi_quota_bridge.py 实时同步"
            }
        }

        return (copy, elapsedMs(from: start))
    }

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

    private static func elapsedMs(from start: CFAbsoluteTime) -> Int {
        max(1, Int(((CFAbsoluteTimeGetCurrent() - start) * 1000).rounded()))
    }

    private static func applyBridgeItem(_ item: KIWIBridgeResponseDTO.ItemDTO, to acc: inout AIQuotaAccount, now: Date) {
        acc.usedValue = item.usedValue
        acc.totalLimit = max(0.01, item.totalLimit)
        if let wUsed = item.weeklyUsedValue { acc.weeklyUsedValue = wUsed }
        if let wLim = item.weeklyTotalLimit { acc.weeklyTotalLimit = max(0.01, wLim) }
        if let label = item.planLabel { acc.planLabel = label }
        if let unit = item.unit { acc.unit = unit }
        if let sec = item.resetInSeconds {
            acc.resetDate = now.addingTimeInterval(TimeInterval(max(60, sec)))
        }
        if let wSec = item.weeklyResetInSeconds {
            acc.weeklyResetDate = now.addingTimeInterval(TimeInterval(max(300, wSec)))
        }
        if let sub = item.secondaryLabel { acc.secondaryLabel = sub }
        acc.syncState = .live
        acc.lastSyncedAt = now
        acc.lastSyncMessage = "已通过电脑端 Bridge 实时同步"
    }

    // MARK: - 1. KIWI LAN / Cloud Bridge

    private static func fetchBridgePayload(url: URL) async -> KIWIBridgeResponseDTO? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 5.0
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }
        return try? JSONDecoder().decode(KIWIBridgeResponseDTO.self, from: data)
    }

    // MARK: - 2. Anthropic Claude Code Real OAuth Usage API (`five_hour` & `seven_day`)

    private static func fetchClaudeOAuthUsage(
        token: String
    ) async -> (fiveHourPct: Double, sevenDayPct: Double, fiveHourReset: Date?, sevenDayReset: Date?)? {
        guard let url = URL(string: "https://api.anthropic.com/api/oauth/usage") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7.0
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

        let u5 = parsed.five_hour?.utilization ?? 0
        let u7 = parsed.seven_day?.utilization ?? u5
        // Normalize if API returns 0..1 vs 0..100
        let pct5 = u5 <= 1.0 && u5 > 0 && parsed.five_hour?.resets_at == nil ? u5 * 100.0 : u5
        let pct7 = u7 <= 1.0 && u7 > 0 && parsed.seven_day?.resets_at == nil ? u7 * 100.0 : u7
        return (pct5, pct7, parseDate(parsed.five_hour?.resets_at), parseDate(parsed.seven_day?.resets_at))
    }

    // MARK: - 3A. OpenAI Codex CLI OAuth Window Quota API (`wham/usage`)

    private static func fetchCodexWhamUsage(
        accessToken: String
    ) async -> (fiveHourPct: Double, weeklyPct: Double, fiveHourReset: Date?, weeklyReset: Date?)? {
        guard let url = URL(string: "https://chatgpt.com/backend-api/wham/usage") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7.0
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

        let p5 = rl.primary_window?.used_percent ?? 0
        let p7 = rl.secondary_window?.used_percent ?? p5
        let r5 = rl.primary_window?.reset_at.map { Date(timeIntervalSince1970: $0) }
        let r7 = rl.secondary_window?.reset_at.map { Date(timeIntervalSince1970: $0) }
        return (p5, p7, r5, r7)
    }

    // MARK: - 3B. OpenAI Official Organization Costs API (`sk-admin-...`)

    private static func fetchOpenAIOrgUsage(
        apiKey: String,
        fiveHourCap: Double,
        weeklyCap: Double
    ) async -> (fiveHourUsed: Double, weeklyUsed: Double)? {
        let now = Int(Date().timeIntervalSince1970)
        let sevenDaysAgo = now - 7 * 86400
        guard let url = URL(string: "https://api.openai.com/v1/organization/costs?start_time=\(sevenDaysAgo)&bucket_width=1d") else {
            return nil
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7.0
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
        var todaySpend = 0.0
        for b in buckets {
            let bucketSum = (b.results ?? []).compactMap { $0.amount?.value }.reduce(0, +)
            weekSpend += bucketSum
            if let st = b.start_time, now - st <= 86400 {
                todaySpend = bucketSum
            }
        }
        // Estimate 5H rolling spend proportionally from current day bucket
        let est5H = min(fiveHourCap, todaySpend * 0.45)
        return (est5H, min(weeklyCap, weekSpend))
    }

    // MARK: - 4. Cursor Pro Official Usage API

    private static func fetchCursorUsage(sessionOrBearer: String) async -> (used: Double, limit: Double)? {
        guard let url = URL(string: "https://www.cursor.com/api/usage") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7.0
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

        if let gpt4 = json["gpt-4"] as? [String: Any],
           let num = gpt4["numRequests"] as? Double ?? (gpt4["numRequests"] as? Int).map(Double.init) {
            let maxReq = (gpt4["maxRequestUsage"] as? Double)
                ?? (gpt4["maxRequestUsage"] as? Int).map(Double.init)
                ?? 500.0
            return (num, maxReq)
        }
        return nil
    }

    // MARK: - 5. OpenRouter Credits & Key API

    private static func fetchOpenRouterCredits(apiKey: String) async -> (used5H: Double, totalUsed: Double, limit: Double)? {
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
                return (used, used, totalCredits)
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
              let parsed = try? JSONDecoder().decode(KeyResp.self, from: data) else {
            return nil
        }
        let used = parsed.data.usage ?? 0
        let limit = parsed.data.limit ?? max(used, 20.0)
        return (used, used, limit)
    }

    // MARK: - 6. DeepSeek Balance API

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

    // MARK: - 7. Google Gemini API Connectivity Check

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

    // MARK: - 8. Flexible Custom Quota JSON Endpoint

    private static func fetchCustomQuotaJSON(
        url: URL,
        bearer: String
    ) async -> (fiveHourUsed: Double, fiveHourLimit: Double, weeklyUsed: Double, weeklyLimit: Double)? {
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

        let num: (String, Double) -> Double = { key, fallback in
            if let d = json[key] as? Double { return d }
            if let i = json[key] as? Int { return Double(i) }
            return fallback
        }

        let u5 = num("fiveHourUsed", num("usedValue", num("used", 0)))
        let l5 = num("fiveHourLimit", num("totalLimit", num("limit", 100)))
        let uw = num("weeklyUsed", num("weeklyUsedValue", u5))
        let lw = num("weeklyLimit", num("weeklyTotalLimit", l5))
        return (u5, l5, uw, lw)
    }
}
