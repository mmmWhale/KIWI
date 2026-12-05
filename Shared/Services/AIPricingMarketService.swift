import Foundation
import AppIntents
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Live AI Subscription FX & Global Token Market Pricing Service (Zero API Key Required)

public enum AIPricingMarketService {
    public struct MarketRefreshResult: Sendable {
        public let quotes: [AITokenMarketQuote]
        public let usdToCnyRate: Double?
        public let fxDate: String
        public let errorMessage: String
    }

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8.5
        cfg.timeoutIntervalForResource = 12.0
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    /// Concurrently fetches live USD/CNY exchange rate + live flagship LLM API token pricing (`$/1M`) from OpenRouter's public catalog.
    public static func fetchLiveMarketData(existing: AIPricingMarketSnapshot) async -> MarketRefreshResult {
        async let fxTask = fetchUSDToCNYRate()
        async let quotesTask = fetchOpenRouterFlagshipQuotes()

        let (fxResult, fetchedQuotes) = await (fxTask, quotesTask)

        let resolvedQuotes = fetchedQuotes.isEmpty ? existing.marketQuotes : fetchedQuotes
        let resolvedFX = fxResult?.rate ?? existing.usdToCnyRate
        let resolvedDate = fxResult?.date ?? existing.fxSourceDate

        var err = ""
        if fetchedQuotes.isEmpty && fxResult == nil {
            err = "实时行情网络暂不可达"
        }

        return MarketRefreshResult(
            quotes: resolvedQuotes,
            usdToCnyRate: resolvedFX,
            fxDate: resolvedDate,
            errorMessage: err
        )
    }

    private static func fetchUSDToCNYRate() async -> (rate: Double, date: String)? {
        // Primary: Frankfurter public ECB/global FX endpoint
        if let url = URL(string: "https://api.frankfurter.dev/v1/latest?base=USD&symbols=CNY") {
            do {
                let (data, resp) = try await session.data(from: url)
                if let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                   let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let rates = obj["rates"] as? [String: Any],
                   let cny = (rates["CNY"] as? NSNumber)?.doubleValue,
                   cny > 1.0 {
                    let dateStr = (obj["date"] as? String) ?? ""
                    return (cny, dateStr)
                }
            } catch {}
        }

        // Fallback: Open Exchange Rates public endpoint
        if let fallbackURL = URL(string: "https://open.er-api.com/v6/latest/USD") {
            do {
                let (data, resp) = try await session.data(from: fallbackURL)
                if let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                   let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let rates = obj["rates"] as? [String: Any],
                   let cny = (rates["CNY"] as? NSNumber)?.doubleValue,
                   cny > 1.0 {
                    return (cny, "LIVE")
                }
            } catch {}
        }
        return nil
    }

    private struct OpenRouterModelDTO: Decodable {
        struct PricingDTO: Decodable {
            let prompt: String?
            let completion: String?
        }
        let id: String
        let name: String?
        let context_length: Int?
        let pricing: PricingDTO?
    }

    private struct OpenRouterCatalogDTO: Decodable {
        let data: [OpenRouterModelDTO]
    }

    private static func fetchOpenRouterFlagshipQuotes() async -> [AITokenMarketQuote] {
        guard let url = URL(string: "https://openrouter.ai/api/v1/models") else { return [] }
        do {
            var req = URLRequest(url: url)
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return []
            }
            let catalog = try JSONDecoder().decode(OpenRouterCatalogDTO.self, from: data)
            return selectFlagshipCodingModels(from: catalog.data)
        } catch {
            return []
        }
    }

    private static func selectFlagshipCodingModels(from rawModels: [OpenRouterModelDTO]) -> [AITokenMarketQuote] {
        struct ProviderSlot {
            let providerCode: String
            let labelPrefix: String
            let candidatePatterns: [String]
        }

        let slots: [ProviderSlot] = [
            ProviderSlot(
                providerCode: "CLD",
                labelPrefix: "Claude Sonnet",
                candidatePatterns: ["anthropic/claude-sonnet-4", "anthropic/claude-3.7-sonnet", "anthropic/claude-3.5-sonnet"]
            ),
            ProviderSlot(
                providerCode: "CLD",
                labelPrefix: "Claude Opus",
                candidatePatterns: ["anthropic/claude-opus-4", "anthropic/claude-3-opus"]
            ),
            ProviderSlot(
                providerCode: "CDX",
                labelPrefix: "OpenAI Flagship",
                candidatePatterns: ["openai/gpt-5", "openai/gpt-4.1", "openai/o3", "openai/gpt-4o"]
            ),
            ProviderSlot(
                providerCode: "AGY",
                labelPrefix: "Gemini Pro",
                candidatePatterns: ["google/gemini-2.5-pro", "google/gemini-3", "google/gemini-pro-1.5"]
            ),
            ProviderSlot(
                providerCode: "DSK",
                labelPrefix: "DeepSeek V3/R1",
                candidatePatterns: ["deepseek/deepseek-chat", "deepseek/deepseek-r1"]
            )
        ]

        var results: [AITokenMarketQuote] = []
        var usedIDs = Set<String>()

        for slot in slots {
            var matched: OpenRouterModelDTO? = nil
            for pat in slot.candidatePatterns {
                if let exactOrPrefix = rawModels.first(where: { m in
                    !usedIDs.contains(m.id)
                    && !m.id.contains(":free")
                    && m.id.lowercased().hasPrefix(pat)
                    && parsePerMillion(m.pricing?.prompt) > 0
                }) {
                    matched = exactOrPrefix
                    break
                }
            }
            guard let chosen = matched else { continue }
            usedIDs.insert(chosen.id)
            let inPrice = parsePerMillion(chosen.pricing?.prompt)
            let outPrice = parsePerMillion(chosen.pricing?.completion)
            guard inPrice > 0 || outPrice > 0 else { continue }

            let cleanShort = makeCleanShortModelTitle(modelID: chosen.id, fallback: slot.labelPrefix)
            results.append(
                AITokenMarketQuote(
                    id: chosen.id,
                    shortName: cleanShort,
                    providerCode: slot.providerCode,
                    inputPerMillionUSD: inPrice,
                    outputPerMillionUSD: outPrice,
                    contextLengthK: max(0, (chosen.context_length ?? 0) / 1000)
                )
            )
        }

        return results
    }

    private static func parsePerMillion(_ tokenPriceStr: String?) -> Double {
        guard let s = tokenPriceStr?.trimmingCharacters(in: .whitespacesAndNewlines),
              let perToken = Double(s), perToken > 0 else {
            return 0
        }
        return perToken * 1_000_000.0
    }

    private static func makeCleanShortModelTitle(modelID: String, fallback: String) -> String {
        let slug = modelID.split(separator: "/").last.map(String.init) ?? fallback
        let cleaned = slug
            .replacingOccurrences(of: "-preview", with: "")
            .replacingOccurrences(of: "-latest", with: "")
        if cleaned.count <= 18 {
            return cleaned
                .split(separator: "-")
                .prefix(3)
                .map { part in
                    let low = part.lowercased()
                    if low == "gpt" { return "GPT" }
                    if low == "r1" || low == "v3" || low == "o3" { return low.uppercased() }
                    return part.prefix(1).uppercased() + part.dropFirst()
                }
                .joined(separator: " ")
        }
        return fallback
    }
}

// MARK: - Interactive Home Screen AI Pricing & Subscription Market Intents

public struct RefreshAIPricingWidgetIntent: AppIntent {
    public static let title: LocalizedStringResource = "刷新 AI 订阅汇率与 API 单价行情"
    public static let description = IntentDescription("实时拉取最新 USD/CNY 汇率与全球旗舰模型 $/1M Token 官方单价")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let initial = KIWIStore.loadSnapshot().aiPricing
        let result = await AIPricingMarketService.fetchLiveMarketData(existing: initial)
        let merged = KIWIStore.mergeAIPricingRuntime(
            quotes: result.quotes,
            usdToCnyRate: result.usdToCnyRate,
            fxSourceDate: result.fxDate,
            errorMessage: result.errorMessage
        )

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.aiPricing.marketQuotes = merged.aiPricing.marketQuotes
            KIWIStore.shared.aiPricing.usdToCnyRate = merged.aiPricing.usdToCnyRate
            KIWIStore.shared.aiPricing.fxSourceDate = merged.aiPricing.fxSourceDate
            KIWIStore.shared.aiPricing.lastSyncedAt = merged.aiPricing.lastSyncedAt
            KIWIStore.shared.aiPricing.lastSyncError = merged.aiPricing.lastSyncError
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWIAIPricingMatrixWidget")
        #endif
        return .result()
    }
}

public struct CycleAIPricingModeIntent: AppIntent {
    public static let title: LocalizedStringResource = "切换 AI 价格行情视图模式"
    public static let description = IntentDescription("在主流订阅行情、全球模型 API 单价与我的月度账本之间循环切换")

    public init() {}

    public func perform() async throws -> some IntentResult {
        var snap = KIWIStore.loadSnapshot()
        let all = AIPricingDisplayMode.allCases
        let idx = all.firstIndex(of: snap.aiPricing.displayMode) ?? 0
        let nextMode = all[(idx + 1) % all.count]
        snap.aiPricing.displayMode = nextMode
        KIWIStore.persistSnapshot(snap)

        if nextMode == .tokenMarket && snap.aiPricing.marketQuotes.isEmpty {
            let live = await AIPricingMarketService.fetchLiveMarketData(existing: snap.aiPricing)
            snap = KIWIStore.mergeAIPricingRuntime(
                quotes: live.quotes,
                usdToCnyRate: live.usdToCnyRate,
                fxSourceDate: live.fxDate,
                errorMessage: live.errorMessage
            )
        }

        #if !KIWI_WIDGET_EXTENSION
        let finalPricing = snap.aiPricing
        await MainActor.run {
            KIWIStore.shared.aiPricing = finalPricing
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWIAIPricingMatrixWidget")
        #endif
        return .result()
    }
}

public struct ToggleAIPricingCurrencyIntent: AppIntent {
    public static let title: LocalizedStringResource = "切换 AI 订阅美元/人民币计价"
    public static let description = IntentDescription("按实时 USD/CNY 汇率在美元 ($) 与人民币 (¥) 之间切换展示")

    public init() {}

    public func perform() async throws -> some IntentResult {
        var snap = KIWIStore.loadSnapshot()
        snap.aiPricing.preferCNYDisplay.toggle()
        KIWIStore.persistSnapshot(snap)

        if snap.aiPricing.preferCNYDisplay && !snap.aiPricing.hasLiveFX {
            let live = await AIPricingMarketService.fetchLiveMarketData(existing: snap.aiPricing)
            snap = KIWIStore.mergeAIPricingRuntime(
                quotes: live.quotes,
                usdToCnyRate: live.usdToCnyRate,
                fxSourceDate: live.fxDate,
                errorMessage: live.errorMessage
            )
        }

        #if !KIWI_WIDGET_EXTENSION
        let finalPricing = snap.aiPricing
        await MainActor.run {
            KIWIStore.shared.aiPricing = finalPricing
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWIAIPricingMatrixWidget")
        #endif
        return .result()
    }
}
