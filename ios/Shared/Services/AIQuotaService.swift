import Foundation

// MARK: - AI Platform Quota Live Network & Window Reset Service
public actor AIQuotaService {
    public static let shared = AIQuotaService()

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Refreshes all configured AI platform quotas:
    /// 1. Auto-resets expired sliding windows (e.g. Claude 5-hour window, Cursor monthly cycle).
    /// 2. Queries real live API endpoints when an API key is configured in Keychain.
    public func refreshAllQuotas(_ quotas: [AIPlatformQuota], apiKeys: [UUID: String]) async -> [AIPlatformQuota] {
        var updated: [AIPlatformQuota] = []
        let now = Date()

        for var item in quotas {
            // Auto-rollover sliding window if reset time passed
            if let resetDate = item.windowResetDate, now >= resetDate {
                switch item.billingMode {
                case .slidingWindow:
                    item.remainingQuota = item.totalQuota
                    item.windowResetDate = now.addingTimeInterval(5 * 3600) // Next 5h window
                case .monthlyCycle:
                    item.remainingQuota = item.totalQuota
                    item.windowResetDate = Calendar.current.date(byAdding: .month, value: 1, to: resetDate)
                case .apiBalance:
                    break
                }
            }

            // Live API fetch when key is available
            if let key = apiKeys[item.id], !key.isEmpty {
                do {
                    switch item.provider {
                    case .deepSeek:
                        if let balance = try await fetchDeepSeekBalance(apiKey: key) {
                            item.remainingQuota = balance
                            item.totalQuota = max(item.totalQuota, balance)
                        }
                    case .openRouter:
                        if let (remaining, total) = try await fetchOpenRouterCredits(apiKey: key) {
                            item.remainingQuota = remaining
                            item.totalQuota = max(total, 1.0)
                        }
                    case .openAI:
                        if let remaining = try await fetchOpenAICreditBalance(apiKey: key) {
                            item.remainingQuota = remaining
                        }
                    case .custom:
                        if let endpoint = item.apiEndpoint,
                           let (remaining, total) = try await fetchCustomJSONQuota(endpoint: endpoint, apiKey: key) {
                            item.remainingQuota = remaining
                            if total > 0 { item.totalQuota = total }
                        }
                    default:
                        break
                    }
                } catch {
                    // Preserve cached reading gracefully inside WidgetKit timelines
                }
            }

            item.lastSyncedAt = now
            updated.append(item)
        }
        return updated
    }

    // MARK: - Provider Specific Parsers

    /// DeepSeek official balance API: GET https://api.deepseek.com/user/balance
    private func fetchDeepSeekBalance(apiKey: String) async throws -> Double? {
        guard let url = URL(string: "https://api.deepseek.com/user/balance") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: req)

        struct DeepSeekResponse: Decodable {
            struct BalanceInfo: Decodable {
                let currency: String
                let total_balance: String
            }
            let balance_infos: [BalanceInfo]
        }
        let decoded = try JSONDecoder().decode(DeepSeekResponse.self, from: data)
        guard let first = decoded.balance_infos.first else { return nil }
        return Double(first.total_balance)
    }

    /// OpenRouter official credits API: GET https://openrouter.ai/api/v1/credits
    private func fetchOpenRouterCredits(apiKey: String) async throws -> (remaining: Double, total: Double)? {
        guard let url = URL(string: "https://openrouter.ai/api/v1/credits") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: req)

        struct OpenRouterResponse: Decodable {
            struct CreditsData: Decodable {
                let total_credits: Double
                let total_usage: Double
            }
            let data: CreditsData
        }
        let decoded = try JSONDecoder().decode(OpenRouterResponse.self, from: data)
        let total = decoded.data.total_credits
        let remaining = max(0, total - decoded.data.total_usage)
        return (remaining, total)
    }

    /// OpenAI credit grants / organization billing endpoint
    private func fetchOpenAICreditBalance(apiKey: String) async throws -> Double? {
        guard let url = URL(string: "https://api.openai.com/dashboard/billing/credit_grants") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await session.data(for: req)

        struct CreditGrants: Decodable {
            let total_available: Double?
        }
        let decoded = try JSONDecoder().decode(CreditGrants.self, from: data)
        return decoded.total_available
    }

    /// Custom endpoint expecting `{ "remaining": 42.5, "total": 100.0 }`
    private func fetchCustomJSONQuota(endpoint: String, apiKey: String) async throws -> (Double, Double)? {
        guard let url = URL(string: endpoint) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 10)
        if !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        let (data, _) = try await session.data(for: req)
        struct GenericQuota: Decodable {
            let remaining: Double
            let total: Double?
        }
        let decoded = try JSONDecoder().decode(GenericQuota.self, from: data)
        return (decoded.remaining, decoded.total ?? 0)
    }
}
