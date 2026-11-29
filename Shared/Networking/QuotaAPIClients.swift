import Foundation

public enum QuotaNetworkError: LocalizedError {
    case missingCredentials(AIProvider)
    case httpStatus(Int, String)
    case malformedPayload(String)

    public var errorDescription: String? {
        switch self {
        case .missingCredentials(let p):
            return "\(p.displayName) 尚未配置登录态或 Token"
        case .httpStatus(let code, let detail):
            return "HTTP \(code): \(detail)"
        case .malformedPayload(let msg):
            return "用量响应解析失败: \(msg)"
        }
    }
}

/// Direct in-app fetcher for OpenAI Codex, Google Gemini, and Anthropic Claude 5h & Weekly usage endpoints.
public actor QuotaNetworkService {
    public static let shared = QuotaNetworkService()

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchSnapshot(for provider: AIProvider, credential: ProviderCredential) async throws -> ProviderQuotaSnapshot {
        if credential.mode == .demo {
            return ProviderQuotaSnapshot.sample(for: provider)
        }
        switch provider {
        case .codex:
            return try await fetchCodexUsage(credential: credential)
        case .gemini:
            return try await fetchGeminiUsage(credential: credential)
        case .claude:
            return try await fetchClaudeUsage(credential: credential)
        }
    }

    // MARK: - 1. OpenAI Codex (`GET https://chatgpt.com/backend-api/wham/usage`)

    private func fetchCodexUsage(credential: ProviderCredential) async throws -> ProviderQuotaSnapshot {
        var bearer = credential.accessToken?.trimmingCharacters(in: .whitespacesAndNewlines)

        // If signed in via built-in WKWebView cookies, exchange session cookie for accessToken first
        if (bearer == nil || bearer?.isEmpty == true), let cookie = credential.cookieHeader, !cookie.isEmpty {
            bearer = try await bootstrapChatGPTSessionToken(cookieHeader: cookie)
        }

        guard let token = bearer, !token.isEmpty else {
            throw QuotaNetworkError.missingCredentials(.codex)
        }

        var request = URLRequest(url: URL(string: "https://chatgpt.com/backend-api/wham/usage")!)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let accountId = credential.accountId, !accountId.isEmpty {
            request.setValue(accountId, forHTTPHeaderField: "ChatGPT-Account-Id")
        }

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode == 401,
           let refresh = credential.refreshToken, !refresh.isEmpty {
            let refreshed = try await refreshOpenAIToken(refreshToken: refresh, base: credential)
            try? SharedKeychainStore.saveCredential(refreshed)
            return try await fetchCodexUsage(credential: refreshed)
        }
        try validateHTTP(response, data: data)

        let decoded = try JSONDecoder().decode(CodexWhamUsageResponse.self, from: data)
        var fiveHour: QuotaWindow?
        var weekly: QuotaWindow?

        let candidateWindows = [decoded.rate_limit?.primary_window, decoded.rate_limit?.secondary_window].compactMap { $0 }
        for win in candidateWindows {
            guard let pct = win.used_percent else { continue }
            let resetDate = win.reset_at.map { Date(timeIntervalSince1970: TimeInterval($0)) }
                ?? win.reset_after_seconds.map { Date().addingTimeInterval(TimeInterval($0)) }
            let secs = win.limit_window_seconds ?? 18_000
            if secs <= 21_600 {
                fiveHour = QuotaWindow(id: "codex-5h", kind: .fiveHour, label: "5H", usedPercent: pct, windowDurationSeconds: secs, resetAt: resetDate)
            } else {
                weekly = QuotaWindow(id: "codex-wk", kind: .weekly, label: "WK", usedPercent: pct, windowDurationSeconds: secs, resetAt: resetDate)
            }
        }

        var extra: QuotaWindow?
        if let firstExtra = decoded.additional_rate_limits?.first,
           let win = firstExtra.primary_window,
           let pct = win.used_percent {
            let resetDate = win.reset_at.map { Date(timeIntervalSince1970: TimeInterval($0)) }
            extra = QuotaWindow(
                id: firstExtra.id ?? "codex-extra",
                kind: .modelScoped,
                label: String((firstExtra.title ?? "EXTRA").prefix(6)).uppercased(),
                usedPercent: pct,
                windowDurationSeconds: win.limit_window_seconds ?? 18_000,
                resetAt: resetDate
            )
        }

        return ProviderQuotaSnapshot(
            provider: .codex,
            planLabel: (decoded.plan_type ?? "PLUS").uppercased(),
            fiveHour: fiveHour,
            weekly: weekly,
            extraWindow: extra,
            bankedResets: decoded.rate_limit_reset_credits?.available_count,
            isAllowed: decoded.rate_limit?.allowed ?? true,
            fetchedAt: .now
        )
    }

    private func bootstrapChatGPTSessionToken(cookieHeader: String) async throws -> String {
        var req = URLRequest(url: URL(string: "https://chatgpt.com/api/auth/session")!)
        req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await session.data(for: req)
        try validateHTTP(resp, data: data)
        struct SessionBootstrap: Decodable { let accessToken: String? }
        guard let token = try JSONDecoder().decode(SessionBootstrap.self, from: data).accessToken else {
            throw QuotaNetworkError.malformedPayload("未在登录会话中找到 accessToken")
        }
        return token
    }

    private func refreshOpenAIToken(refreshToken: String, base: ProviderCredential) async throws -> ProviderCredential {
        var req = URLRequest(url: URL(string: "https://auth.openai.com/oauth/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = "grant_type=refresh_token&client_id=app_EMoamEEZ73f0CkXaXp7hrann&refresh_token=\(urlEncode(refreshToken))"
        req.httpBody = body.data(using: .utf8)
        let (data, resp) = try await session.data(for: req)
        try validateHTTP(resp, data: data)
        struct TokenResp: Decodable { let access_token: String; let refresh_token: String? }
        let tok = try JSONDecoder().decode(TokenResp.self, from: data)
        var updated = base
        updated.accessToken = tok.access_token
        if let rt = tok.refresh_token { updated.refreshToken = rt }
        updated.updatedAt = .now
        return updated
    }

    // MARK: - 2. Google Gemini (Web `gemini.google.com/usage` GraphQL & Code Assist OAuth)

    private func fetchGeminiUsage(credential: ProviderCredential) async throws -> ProviderQuotaSnapshot {
        if credential.mode == .oauthToken, let token = credential.accessToken, !token.isEmpty {
            return try await fetchGeminiCodeAssistQuota(accessToken: token, projectId: credential.accountId)
        }
        guard let cookie = credential.cookieHeader, !cookie.isEmpty else {
            throw QuotaNetworkError.missingCredentials(.gemini)
        }
        return try await fetchGeminiWebGraphQLUsage(cookieHeader: cookie)
    }

    private func fetchGeminiWebGraphQLUsage(cookieHeader: String) async throws -> ProviderQuotaSnapshot {
        var comps = URLComponents(string: "https://gemini.google.com/_/BardChatUi/graphql/schemas/GEMINI_WEB_GRAPHQL/executeQuery")!
        let variables = #"{"g1Request":{"entrypoints":["GEMINI_USAGE_SETTINGS_UPGRADE_BANNER"]},"workspaceRequest":{"recommendationsForSurfaceRequests":[]}}"#
        comps.queryItems = [
            URLQueryItem(name: "id", value: "2/dWbCvkVB0X16r9NPnxifeOAAqdCqMf0xeWvau9yPy7g="),
            URLQueryItem(name: "variables", value: variables)
        ]

        var req = URLRequest(url: comps.url!)
        req.httpMethod = "GET"
        req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, resp) = try await session.data(for: req)
        try validateHTTP(resp, data: data)

        // Strip optional XSSI prefix `)]}'` if present
        let cleanData: Data
        if let raw = String(data: data, encoding: .utf8), raw.hasPrefix(")]}'") {
            let trimmed = raw.drop { $0 != "{" && $0 != "[" }
            cleanData = Data(trimmed.utf8)
        } else {
            cleanData = data
        }

        let decoded = try JSONDecoder().decode(GeminiWebGraphQLResponse.self, from: cleanData)
        let pools = decoded.data?.viewer?.rpcs?.getUsageInfo?.pools ?? []
        let iso = ISO8601DateFormatter()

        var fiveHour: QuotaWindow?
        var weekly: QuotaWindow?

        for pool in pools {
            let fraction = pool.percentageUsed ?? 0
            let pct = fraction <= 1.0 ? fraction * 100.0 : fraction
            let resetDate = pool.windowRefreshesAt.flatMap { iso.date(from: $0) }
            switch pool.poolType ?? "" {
            case "GXU_FIVE_HOURLY":
                fiveHour = QuotaWindow(id: "gemini-5h", kind: .fiveHour, label: "5H", usedPercent: pct, windowDurationSeconds: 18_000, resetAt: resetDate)
            case "GXU_WEEKLY":
                weekly = QuotaWindow(id: "gemini-wk", kind: .weekly, label: "WK", usedPercent: pct, windowDurationSeconds: 604_800, resetAt: resetDate)
            default:
                break
            }
        }

        let tier = decoded.data?.viewer?.rpcs?.getUsageInfo?.tierName?.uppercased() ?? "GEMINI"
        return ProviderQuotaSnapshot(
            provider: .gemini,
            planLabel: tier,
            fiveHour: fiveHour,
            weekly: weekly,
            fetchedAt: .now
        )
    }

    private func fetchGeminiCodeAssistQuota(accessToken: String, projectId: String?) async throws -> ProviderQuotaSnapshot {
        var req = URLRequest(url: URL(string: "https://cloudcode-pa.googleapis.com/v1internal:retrieveUserQuota")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let bodyObj: [String: String] = projectId.map { ["project": $0] } ?? [:]
        req.httpBody = try JSONSerialization.data(withJSONObject: bodyObj)

        let (data, resp) = try await session.data(for: req)
        try validateHTTP(resp, data: data)

        let decoded = try JSONDecoder().decode(GeminiCodeAssistQuotaResponse.self, from: data)
        let iso = ISO8601DateFormatter()
        let buckets = decoded.buckets ?? []

        // Pick Pro bucket as primary 5h indicator and Flash/aggregate as secondary
        let sorted = buckets.sorted { ($0.remainingFraction ?? 1) < ($1.remainingFraction ?? 1) }
        let primary = sorted.first
        let secondary = sorted.dropFirst().first

        let fiveHour = primary.map { b in
            QuotaWindow(
                id: "gemini-ca-primary",
                kind: .fiveHour,
                label: "5H",
                usedPercent: (1.0 - (b.remainingFraction ?? 1.0)) * 100.0,
                windowDurationSeconds: 18_000,
                resetAt: b.resetTime.flatMap { iso.date(from: $0) }
            )
        }
        let weekly = secondary.map { b in
            QuotaWindow(
                id: "gemini-ca-secondary",
                kind: .weekly,
                label: "WK",
                usedPercent: (1.0 - (b.remainingFraction ?? 1.0)) * 100.0,
                windowDurationSeconds: 604_800,
                resetAt: b.resetTime.flatMap { iso.date(from: $0) }
            )
        }

        return ProviderQuotaSnapshot(
            provider: .gemini,
            planLabel: "CODE ASSIST",
            fiveHour: fiveHour,
            weekly: weekly,
            fetchedAt: .now
        )
    }

    // MARK: - 3. Anthropic Claude (`api/oauth/usage` & `claude.ai/api/organizations/{org}/usage`)

    private func fetchClaudeUsage(credential: ProviderCredential) async throws -> ProviderQuotaSnapshot {
        if credential.mode == .oauthToken, let token = credential.accessToken, !token.isEmpty {
            var req = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage?cedar_ember=1")!)
            req.httpMethod = "GET"
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, resp) = try await session.data(for: req)
            try validateHTTP(resp, data: data)
            return try parseClaudeUsageData(data, planFallback: "CLAUDE OAUTH")
        }

        guard let cookie = credential.cookieHeader, !cookie.isEmpty else {
            throw QuotaNetworkError.missingCredentials(.claude)
        }

        let orgId: String
        if let savedOrg = credential.accountId, !savedOrg.isEmpty {
            orgId = savedOrg
        } else {
            orgId = try await resolveClaudeOrganizationId(cookieHeader: cookie)
        }

        var req = URLRequest(url: URL(string: "https://claude.ai/api/organizations/\(orgId)/usage")!)
        req.httpMethod = "GET"
        req.setValue(cookie, forHTTPHeaderField: "Cookie")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, resp) = try await session.data(for: req)
        try validateHTTP(resp, data: data)
        return try parseClaudeUsageData(data, planFallback: "CLAUDE PRO")
    }

    private func resolveClaudeOrganizationId(cookieHeader: String) async throws -> String {
        var req = URLRequest(url: URL(string: "https://claude.ai/api/organizations")!)
        req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await session.data(for: req)
        try validateHTTP(resp, data: data)
        struct OrgItem: Decodable { let uuid: String }
        let orgs = try JSONDecoder().decode([OrgItem].self, from: data)
        guard let first = orgs.first?.uuid else {
            throw QuotaNetworkError.malformedPayload("未找到 Claude Organization UUID")
        }
        return first
    }

    private func parseClaudeUsageData(_ data: Data, planFallback: String) throws -> ProviderQuotaSnapshot {
        let decoded = try JSONDecoder().decode(ClaudeUsageResponse.self, from: data)
        let iso = ISO8601DateFormatter()

        let fiveHour = decoded.five_hour?.utilization.map { util in
            QuotaWindow(
                id: "claude-5h",
                kind: .fiveHour,
                label: "5H",
                usedPercent: util,
                windowDurationSeconds: 18_000,
                resetAt: decoded.five_hour?.resets_at.flatMap { iso.date(from: $0) }
            )
        }

        let sevenSource = decoded.seven_day ?? decoded.seven_day_sonnet
        let weekly = sevenSource?.utilization.map { util in
            QuotaWindow(
                id: "claude-wk",
                kind: .weekly,
                label: "WK",
                usedPercent: util,
                windowDurationSeconds: 604_800,
                resetAt: sevenSource?.resets_at.flatMap { iso.date(from: $0) }
            )
        }

        return ProviderQuotaSnapshot(
            provider: .claude,
            planLabel: planFallback,
            fiveHour: fiveHour,
            weekly: weekly,
            fetchedAt: .now
        )
    }

    // MARK: - Helpers

    private func validateHTTP(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            let snippet = String(data: data.prefix(180), encoding: .utf8) ?? ""
            throw QuotaNetworkError.httpStatus(http.statusCode, snippet)
        }
    }

    private func urlEncode(_ raw: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=")
        return raw.addingPercentEncoding(withAllowedCharacters: allowed) ?? raw
    }
}

// MARK: - Wire DTOs

private struct CodexWhamUsageResponse: Decodable {
    struct WindowDTO: Decodable {
        let used_percent: Double?
        let limit_window_seconds: Int?
        let reset_after_seconds: Int?
        let reset_at: Int?
    }
    struct RateLimitDTO: Decodable {
        let allowed: Bool?
        let limit_reached: Bool?
        let primary_window: WindowDTO?
        let secondary_window: WindowDTO?
    }
    struct AdditionalLimitDTO: Decodable {
        let id: String?
        let title: String?
        let primary_window: WindowDTO?
    }
    struct ResetCreditsDTO: Decodable {
        let available_count: Int?
    }

    let plan_type: String?
    let rate_limit: RateLimitDTO?
    let additional_rate_limits: [AdditionalLimitDTO]?
    let rate_limit_reset_credits: ResetCreditsDTO?
}

private struct GeminiWebGraphQLResponse: Decodable {
    struct DataNode: Decodable { let viewer: ViewerNode? }
    struct ViewerNode: Decodable { let rpcs: RPCNode? }
    struct RPCNode: Decodable { let getUsageInfo: UsageInfoNode? }
    struct UsageInfoNode: Decodable {
        let tierName: String?
        let pools: [PoolNode]?
    }
    struct PoolNode: Decodable {
        let poolType: String?
        let percentageUsed: Double?
        let windowRefreshesAt: String?
    }
    let data: DataNode?
}

private struct GeminiCodeAssistQuotaResponse: Decodable {
    struct Bucket: Decodable {
        let modelId: String?
        let remainingFraction: Double?
        let resetTime: String?
    }
    let buckets: [Bucket]?
}

private struct ClaudeUsageResponse: Decodable {
    struct Bucket: Decodable {
        let utilization: Double?
        let resets_at: String?
    }
    let five_hour: Bucket?
    let seven_day: Bucket?
    let seven_day_sonnet: Bucket?
}
