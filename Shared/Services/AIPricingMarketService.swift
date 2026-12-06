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
        public let fxRatesFromUSD: [String: Double]
        public let historicalFxRatesFromUSD: [String: Double]
        public let newsItems: [AIMarketNewsItem]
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

    /// Concurrently fetches live multi-currency FX (`CNY/TRY/JPY/HKD/NGN/GBP`), 30-day prior FX for real ▲/▼ trends,
    /// flagship LLM API token pricing (`$/1M`), and live AI quota-reset & X/status news!
    public static func fetchLiveMarketData(existing: AIPricingMarketSnapshot) async -> MarketRefreshResult {
        async let liveFXTask = fetchMultiCurrencyFXRates()
        async let histFXTask = fetchHistorical30DayFXRates()
        async let quotesTask = fetchOpenRouterFlagshipQuotes()
        async let newsTask = fetchLiveAINews(customFeedURL: existing.customNewsFeedURL)

        let (liveFX, histFX, fetchedQuotes, fetchedNews) = await (liveFXTask, histFXTask, quotesTask, newsTask)

        var mergedLiveFX = existing.fxRatesFromUSD
        if let liveFX {
            for (k, v) in liveFX.rates where v > 0 {
                mergedLiveFX[k] = v
            }
            mergedLiveFX["USD"] = 1.0
        }

        var mergedHistFX = existing.historicalFxRatesFromUSD
        if let histFX {
            for (k, v) in histFX where v > 0 {
                mergedHistFX[k] = v
            }
            mergedHistFX["USD"] = 1.0
        }

        let resolvedQuotes = fetchedQuotes.isEmpty ? existing.marketQuotes : fetchedQuotes
        let resolvedCNY = mergedLiveFX["CNY"] ?? existing.usdToCnyRate
        let resolvedDate = liveFX?.date ?? existing.fxSourceDate
        let resolvedNews = fetchedNews.isEmpty ? (existing.newsItems.isEmpty ? AIPricingMarketSnapshot.defaultCuratedXNews() : existing.newsItems) : fetchedNews

        var err = ""
        if fetchedQuotes.isEmpty && liveFX == nil && fetchedNews.isEmpty {
            err = "实时行情网络暂不可达"
        }

        return MarketRefreshResult(
            quotes: resolvedQuotes,
            usdToCnyRate: resolvedCNY,
            fxRatesFromUSD: mergedLiveFX,
            historicalFxRatesFromUSD: mergedHistFX,
            newsItems: resolvedNews,
            fxDate: resolvedDate,
            errorMessage: err
        )
    }

    private static func fetchMultiCurrencyFXRates() async -> (rates: [String: Double], date: String)? {
        var collected: [String: Double] = ["USD": 1.0]
        var sourceDate = ""

        // Primary: Frankfurter public ECB FX endpoint (CNY, TRY, JPY, HKD, GBP)
        if let url = URL(string: "https://api.frankfurter.dev/v1/latest?base=USD&symbols=CNY,TRY,JPY,HKD,GBP") {
            do {
                let (data, resp) = try await session.data(from: url)
                if let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                   let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let rates = obj["rates"] as? [String: Any] {
                    for code in ["CNY", "TRY", "JPY", "HKD", "GBP"] {
                        if let val = (rates[code] as? NSNumber)?.doubleValue, val > 0 {
                            collected[code] = val
                        }
                    }
                    sourceDate = (obj["date"] as? String) ?? ""
                }
            } catch {}
        }

        // Secondary / NGN supplement: Open Exchange Rates public endpoint (includes NGN + fallback for all currencies)
        if let fallbackURL = URL(string: "https://open.er-api.com/v6/latest/USD") {
            do {
                let (data, resp) = try await session.data(from: fallbackURL)
                if let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                   let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let rates = obj["rates"] as? [String: Any] {
                    for code in ["CNY", "TRY", "JPY", "HKD", "GBP", "NGN"] {
                        if collected[code] == nil, let val = (rates[code] as? NSNumber)?.doubleValue, val > 0 {
                            collected[code] = val
                        }
                    }
                    if sourceDate.isEmpty {
                        sourceDate = "LIVE"
                    }
                }
            } catch {}
        }

        guard collected.count > 1 else { return nil }
        return (collected, sourceDate)
    }

    private static func fetchHistorical30DayFXRates() async -> [String: Double]? {
        let targetDate = Date().addingTimeInterval(-30 * 86400)
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(secondsFromGMT: 0)
        df.dateFormat = "yyyy-MM-dd"
        let dateStr = df.string(from: targetDate)

        guard let url = URL(string: "https://api.frankfurter.dev/v1/\(dateStr)?base=USD&symbols=CNY,TRY,JPY,HKD,GBP") else {
            return nil
        }
        do {
            let (data, resp) = try await session.data(from: url)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rates = obj["rates"] as? [String: Any] else {
                return nil
            }
            var out: [String: Double] = ["USD": 1.0]
            for code in ["CNY", "TRY", "JPY", "HKD", "GBP"] {
                if let val = (rates[code] as? NSNumber)?.doubleValue, val > 0 {
                    out[code] = val
                }
            }
            return out.count > 1 ? out : nil
        } catch {
            return nil
        }
    }

    private static let quotaResetKeywords: [String] = [
        "reset", "quota reset", "global reset", "banked reset", "refill", "rate limit", "usage limit",
        "limits reset", "quota", "2x", "double", "credits", "bonus", "limit", "usage",
        "重置", "额度重置", "配额重置", "回血", "翻倍", "扩容", "额度", "配额"
    ]

    private static let strictResetKeywords: [String] = [
        "reset", "refill", "quota", "rate limit", "usage limit", "banked", "global reset",
        "2x", "double", "refresh", "credits", "allowance", "limit",
        "重置", "额度", "配额", "回血", "翻倍", "扩容"
    ]

    private static func matchesStrictResetFilter(title: String, summary: String) -> Bool {
        let hay = (title + " " + summary).lowercased()
        return strictResetKeywords.contains(where: { hay.contains($0) })
    }

    private static func classifyNewsCategory(
        title: String,
        summary: String,
        publishedAt: Date?,
        sourceKind: AINewsSourceKind
    ) -> (category: AINewsCategory, isReset: Bool) {
        let hay = (title + " " + summary).lowercased()
        if strictResetKeywords.contains(where: { hay.contains($0) }) {
            let probe = AIMarketNewsItem(
                id: "probe",
                title: title,
                summary: summary,
                authorHandle: "",
                category: .quotaReset,
                publishedLabel: "",
                publishedAt: publishedAt,
                sourceKind: sourceKind,
                sourceURL: "",
                isResetHighlight: true
            )
            return (probe.resolvedCategory(), true)
        }
        let priceHits = ["price", "pricing", "subscription", "cost", "tier", "调价", "涨价", "降价", "订阅"]
        if priceHits.contains(where: { hay.contains($0) }) {
            return (.pricingUpdate, false)
        }
        return (.officialX, false)
    }

    private static func parseTwitterDate(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let iso = parseISO8601Date(trimmed) { return iso }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "EEE MMM dd HH:mm:ss Z yyyy"
        return df.date(from: trimmed)
    }

    private static func parseISO8601Date(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = isoFrac.date(from: trimmed) { return d }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: trimmed)
    }

    private static func parseRSSDate(_ raw: String) -> Date? {
        let trimmed = stripHTMLAndCDATA(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let iso = parseISO8601Date(trimmed) { return iso }
        let formats = [
            "EEE, dd MMM yyyy HH:mm:ss Z",
            "EEE, dd MMM yyyy HH:mm:ss zzz",
            "dd MMM yyyy HH:mm:ss Z",
            "EEE, d MMM yyyy HH:mm:ss Z",
            "EEE, d MMM yyyy HH:mm:ss zzz",
            "yyyy-MM-dd HH:mm:ss Z",
            "yyyy-MM-dd HH:mm:ss"
        ]
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        for fmt in formats {
            df.dateFormat = fmt
            if let d = df.date(from: trimmed) {
                return d
            }
        }
        return nil
    }

    private static func fetchLiveAINews(customFeedURL: String) async -> [AIMarketNewsItem] {
        var collected: [AIMarketNewsItem] = []

        // 1. Optional user-configured X / RSSHub / JSON feed (highest priority!)
        let trimmedCustom = customFeedURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedCustom.isEmpty, let url = URL(string: trimmedCustom) {
            let customItems = await fetchRSSOrJSONFeed(
                url: url,
                defaultHandle: "@CustomX",
                labelPrefix: "自定义X源",
                sourceKind: .tweet
            )
            collected.append(contentsOf: customItems)
        }

        // 2. Concurrent zero-key live channels:
        //    - X public syndication + RSSHub fallback for @_mohansolo (Gemini/AGY) & Tibo @thsottiaux (Codex)
        //    - Google News RSS (EN Gemini/Codex + ZH AI quota reset coverage)
        //    - Reddit public JSON search & Hacker News Algolia
        //    - Filtered Anthropic / OpenAI status RSS (reset/limit/quota items only)
        async let mohanXTask = fetchXSyndicationResetPosts(
            screenName: "_mohansolo",
            displayAuthor: "@_mohansolo",
            platformHint: "Gemini / Antigravity"
        )
        async let tiboXTask = fetchXSyndicationResetPosts(
            screenName: "thsottiaux",
            displayAuthor: "@thsottiaux",
            platformHint: "Codex · Tibo"
        )
        async let gnewsGeminiTask = fetchGoogleNewsResetFeed(
            query: "(\"_mohansolo\" OR \"Varun Mohan\" OR Antigravity OR Gemini) (reset OR quota OR \"rate limit\")",
            authorHandle: "@_mohansolo",
            label: "News · Gemini"
        )
        async let gnewsCodexTask = fetchGoogleNewsResetFeed(
            query: "(thsottiaux OR Tibo OR \"OpenAI Codex\" OR Codex) (reset OR quota OR \"rate limit\")",
            authorHandle: "@thsottiaux",
            label: "News · Codex"
        )
        async let gnewsZHTask = fetchGoogleNewsResetFeed(
            query: "(Gemini OR Antigravity OR Codex OR Claude) (额度重置 OR 配额重置 OR 重置 OR reset)",
            authorHandle: "@AIResetWire",
            label: "中文快讯",
            localeHL: "zh-CN",
            localeGL: "CN",
            localeCEID: "CN:zh-Hans"
        )
        async let redditTask = fetchRedditResetNews()
        async let hnTask = fetchHNQuotaNews()
        async let claudeStatusTask = fetchRSSOrJSONFeed(
            url: URL(string: "https://status.anthropic.com/history.rss")!,
            defaultHandle: "@ClaudeAI",
            labelPrefix: "Anthropic",
            requireResetKeyword: true
        )
        async let openaiStatusTask = fetchRSSOrJSONFeed(
            url: URL(string: "https://status.openai.com/history.rss")!,
            defaultHandle: "@thsottiaux",
            labelPrefix: "OpenAI",
            requireResetKeyword: true
        )

        let (mohanX, tiboX, gnGemini, gnCodex, gnZH, redditItems, hnItems, claudeItems, openaiItems) = await (
            mohanXTask,
            tiboXTask,
            gnewsGeminiTask,
            gnewsCodexTask,
            gnewsZHTask,
            redditTask,
            hnTask,
            claudeStatusTask,
            openaiStatusTask
        )

        collected.append(contentsOf: mohanX)
        collected.append(contentsOf: tiboX)
        collected.append(contentsOf: gnGemini.prefix(3))
        collected.append(contentsOf: gnCodex.prefix(3))
        collected.append(contentsOf: gnZH.prefix(3))
        collected.append(contentsOf: redditItems.prefix(4))
        collected.append(contentsOf: hnItems.prefix(4))
        collected.append(contentsOf: claudeItems.prefix(2))
        collected.append(contentsOf: openaiItems.prefix(2))

        // Keep curated trackers as fallback & sort newest real timestamped items first
        let curated = AIPricingMarketSnapshot.defaultCuratedXNews()
        var merged: [AIMarketNewsItem] = []
        var seenTitles = Set<String>()

        let sortedLive = collected.sorted { lhs, rhs in
            if let ld = lhs.publishedAt, let rd = rhs.publishedAt, abs(ld.timeIntervalSince(rd)) > 1 {
                return ld > rd
            }
            if (lhs.publishedAt != nil) != (rhs.publishedAt != nil) {
                return lhs.publishedAt != nil
            }
            return (lhs.isResetHighlight ? 0 : 1) < (rhs.isResetHighlight ? 0 : 1)
        }
        for item in (sortedLive + curated) {
            let norm = item.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !norm.isEmpty, seenTitles.insert(norm).inserted else { continue }
            merged.append(item)
            if merged.count >= 12 { break }
        }
        return merged
    }

    /// Fetches recent public posts from X's syndication timeline (`__NEXT_DATA__`) with RSSHub fallback,
    /// strictly filtering for `reset` / `quota` / `limit` / `refill` / `2x` announcements.
    private static func fetchXSyndicationResetPosts(
        screenName: String,
        displayAuthor: String,
        platformHint: String
    ) async -> [AIMarketNewsItem] {
        var found: [AIMarketNewsItem] = []

        if let syndicationURL = URL(string: "https://syndication.twitter.com/srv/timeline-profile/screen-name/\(screenName)") {
            do {
                var req = URLRequest(url: syndicationURL)
                req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
                let (data, resp) = try await session.data(for: req)
                if let http = resp as? HTTPURLResponse,
                   (200..<300).contains(http.statusCode),
                   let html = String(data: data, encoding: .utf8),
                   let markerRange = html.range(of: "__NEXT_DATA__"),
                   let jsonOpen = html[markerRange.upperBound...].range(of: ">"),
                   let jsonClose = html[jsonOpen.upperBound...].range(of: "</script>") {
                    let jsonText = String(html[jsonOpen.upperBound..<jsonClose.lowerBound])
                    if let jsonData = jsonText.data(using: .utf8),
                       let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
                       let props = root["props"] as? [String: Any],
                       let pageProps = props["pageProps"] as? [String: Any],
                       let timeline = pageProps["timeline"] as? [String: Any],
                       let entries = timeline["entries"] as? [[String: Any]] {
                        for entry in entries {
                            guard let content = entry["content"] as? [String: Any],
                                  let tweet = content["tweet"] as? [String: Any] else {
                                continue
                            }
                            let rawText = (tweet["full_text"] as? String) ?? (tweet["text"] as? String) ?? ""
                            let cleaned = rawText
                                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !cleaned.isEmpty, matchesStrictResetFilter(title: cleaned, summary: "") else {
                                continue
                            }
                            let tweetID = (tweet["id_str"] as? String) ?? (tweet["id"] as? String) ?? ""
                            let createdRaw = (tweet["created_at"] as? String) ?? ""
                            let parsedDate = parseTwitterDate(createdRaw)
                            let tweetURL = tweetID.isEmpty
                                ? "https://x.com/\(screenName)"
                                : "https://x.com/\(screenName)/status/\(tweetID)"
                            let headline = cleaned.count > 86 ? String(cleaned.prefix(86)) + "…" : cleaned
                            let fullSummary = cleaned.count > 420 ? String(cleaned.prefix(420)) + "…" : cleaned
                            let (cat, isReset) = classifyNewsCategory(
                                title: headline,
                                summary: fullSummary,
                                publishedAt: parsedDate,
                                sourceKind: .tweet
                            )
                            found.append(
                                AIMarketNewsItem(
                                    id: "x-\(screenName)-\(tweetID.isEmpty ? String(cleaned.hashValue) : tweetID)",
                                    title: "[\(platformHint)] \(headline)",
                                    summary: fullSummary,
                                    authorHandle: displayAuthor,
                                    category: cat,
                                    publishedLabel: "X 推文",
                                    publishedAt: parsedDate,
                                    sourceKind: .tweet,
                                    sourceURL: tweetURL,
                                    isResetHighlight: isReset
                                )
                            )
                            if found.count >= 3 { break }
                        }
                    }
                }
            } catch {
                // Gracefully fall through to RSSHub fallback
            }
        }

        if found.isEmpty, let rssHubURL = URL(string: "https://rsshub.app/twitter/user/\(screenName)") {
            let rssItems = await fetchRSSOrJSONFeed(
                url: rssHubURL,
                defaultHandle: displayAuthor,
                labelPrefix: "X 推文",
                sourceKind: .tweet,
                requireResetKeyword: true
            )
            found.append(contentsOf: rssItems.prefix(3))
        }

        return found
    }

    private static func fetchGoogleNewsResetFeed(
        query: String,
        authorHandle: String,
        label: String,
        localeHL: String = "en-US",
        localeGL: String = "US",
        localeCEID: String = "US:en"
    ) async -> [AIMarketNewsItem] {
        guard let encodedQ = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://news.google.com/rss/search?q=\(encodedQ)&hl=\(localeHL)&gl=\(localeGL)&ceid=\(localeCEID)") else {
            return []
        }
        return await fetchRSSOrJSONFeed(
            url: url,
            defaultHandle: authorHandle,
            labelPrefix: label,
            requireResetKeyword: true
        )
    }

    private struct RedditSearchDTO: Decodable {
        struct ListingData: Decodable {
            struct Child: Decodable {
                struct Post: Decodable {
                    let id: String
                    let title: String
                    let selftext: String?
                    let permalink: String?
                    let subreddit: String?
                    let created_utc: Double?
                }
                let data: Post
            }
            let children: [Child]
        }
        let data: ListingData
    }

    private static func fetchRedditResetNews() async -> [AIMarketNewsItem] {
        let q = "(_mohansolo OR Antigravity OR Gemini OR Codex OR Tibo OR thsottiaux OR Claude) (reset OR quota OR \"rate limit\")"
        guard let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://www.reddit.com/search.json?q=\(encoded)&sort=new&t=month&limit=8") else {
            return []
        }
        do {
            var req = URLRequest(url: url)
            req.setValue("KIWI/2.0 (iOS AI Quota Reset Tracker)", forHTTPHeaderField: "User-Agent")
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return [] }
            let decoded = try JSONDecoder().decode(RedditSearchDTO.self, from: data)
            return decoded.data.children.compactMap { child in
                let post = child.data
                let cleanTitle = post.title.trimmingCharacters(in: .whitespacesAndNewlines)
                let rawBody = (post.selftext ?? "")
                    .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanBody = rawBody.count > 360 ? String(rawBody.prefix(360)) + "…" : rawBody
                let hay = (cleanTitle + " " + cleanBody).lowercased()
                let hasAI = hay.contains("gemini") || hay.contains("antigravity") || hay.contains("_mohansolo")
                    || hay.contains("codex") || hay.contains("tibo") || hay.contains("thsottiaux")
                    || hay.contains("claude") || hay.contains("openai") || hay.contains("cursor")
                guard !cleanTitle.isEmpty, hasAI, matchesStrictResetFilter(title: cleanTitle, summary: cleanBody) else {
                    return nil
                }
                let author: String = {
                    if hay.contains("codex") || hay.contains("tibo") || hay.contains("thsottiaux") { return "@thsottiaux" }
                    if hay.contains("gemini") || hay.contains("antigravity") || hay.contains("_mohansolo") { return "@_mohansolo" }
                    if hay.contains("claude") { return "@ClaudeAI" }
                    if hay.contains("cursor") { return "@cursor_ai" }
                    return "r/\(post.subreddit ?? "AI")"
                }()
                let link = post.permalink.map { "https://www.reddit.com\($0)" } ?? "https://www.reddit.com"
                let publishedAt = post.created_utc.map { Date(timeIntervalSince1970: $0) }
                let (cat, isReset) = classifyNewsCategory(
                    title: cleanTitle,
                    summary: cleanBody,
                    publishedAt: publishedAt,
                    sourceKind: .news
                )
                return AIMarketNewsItem(
                    id: "reddit-\(post.id)",
                    title: cleanTitle,
                    summary: cleanBody.isEmpty ? "来源：Reddit r/\(post.subreddit ?? "AI") 社区实测反馈（已通过 reset / quota 关键字筛选）。" : cleanBody,
                    authorHandle: author,
                    category: cat,
                    publishedLabel: "Reddit · r/\(post.subreddit ?? "AI")",
                    publishedAt: publishedAt,
                    sourceKind: .news,
                    sourceURL: link,
                    isResetHighlight: isReset
                )
            }
        } catch {
            return []
        }
    }

    private struct HNSearchDTO: Decodable {
        struct Hit: Decodable {
            let objectID: String
            let title: String?
            let story_text: String?
            let url: String?
            let created_at: String?
        }
        let hits: [Hit]
    }

    private static func fetchHNQuotaNews() async -> [AIMarketNewsItem] {
        guard let url = URL(string: "https://hn.algolia.com/api/v1/search_by_date?query=(Gemini+OR+Antigravity+OR+Codex+OR+Claude+OR+Cursor)+(reset+OR+quota+OR+limit)&tags=story&hitsPerPage=8") else {
            return []
        }
        do {
            let (data, resp) = try await session.data(from: url)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return [] }
            let decoded = try JSONDecoder().decode(HNSearchDTO.self, from: data)
            return decoded.hits.compactMap { hit in
                guard let rawTitle = hit.title?.trimmingCharacters(in: .whitespacesAndNewlines), !rawTitle.isEmpty else {
                    return nil
                }
                let lower = rawTitle.lowercased()
                let isRelevant = lower.contains("claude") || lower.contains("openai") || lower.contains("codex")
                    || lower.contains("cursor") || lower.contains("gemini") || lower.contains("antigravity")
                    || lower.contains("mohansolo") || lower.contains("tibo")
                guard isRelevant else { return nil }
                let parsedDate = parseISO8601Date(hit.created_at ?? "")
                let (cat, isReset) = classifyNewsCategory(
                    title: rawTitle,
                    summary: "",
                    publishedAt: parsedDate,
                    sourceKind: .news
                )
                let handle: String = {
                    if lower.contains("codex") || lower.contains("tibo") || lower.contains("openai") { return "@thsottiaux" }
                    if lower.contains("gemini") || lower.contains("antigravity") || lower.contains("google") || lower.contains("mohansolo") { return "@_mohansolo" }
                    if lower.contains("claude") || lower.contains("anthropic") { return "@ClaudeAI" }
                    if lower.contains("cursor") { return "@cursor_ai" }
                    return "@AIWire"
                }()
                let dateLabel = String((hit.created_at ?? "LIVE").prefix(10))
                let link = hit.url ?? "https://news.ycombinator.com/item?id=\(hit.objectID)"
                let rawStory = stripHTMLAndCDATA(hit.story_text ?? "")
                let inlineDetail: String = {
                    if !rawStory.isEmpty {
                        return rawStory.count > 360 ? String(rawStory.prefix(360)) + "…" : rawStory
                    }
                    return isReset
                        ? "来源：Hacker News 社区监测（\(dateLabel)）· 涉及 AI 额度重置或限流变动。"
                        : "来源：Hacker News 社区动态（\(dateLabel)）· 涉及 AI 订阅套餐或模型配额更新。"
                }()
                return AIMarketNewsItem(
                    id: "hn-\(hit.objectID)",
                    title: rawTitle,
                    summary: inlineDetail,
                    authorHandle: handle,
                    category: cat,
                    publishedLabel: "HN",
                    publishedAt: parsedDate,
                    sourceKind: .news,
                    sourceURL: link,
                    isResetHighlight: isReset
                )
            }
        } catch {
            return []
        }
    }

    private static func fetchRSSOrJSONFeed(
        url: URL,
        defaultHandle: String,
        labelPrefix: String,
        sourceKind: AINewsSourceKind = .news,
        requireResetKeyword: Bool = false
    ) async -> [AIMarketNewsItem] {
        do {
            var req = URLRequest(url: url)
            req.setValue("KIWI/2.0", forHTTPHeaderField: "User-Agent")
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let text = String(data: data, encoding: .utf8), !text.isEmpty else {
                return []
            }
            // Lightweight RSS/Atom `<item>` / `<entry>` parser (zero third-party deps)
            let chunks = text.components(separatedBy: "<item>").dropFirst()
            let entries = chunks.isEmpty ? text.components(separatedBy: "<entry>").dropFirst() : chunks
            var results: [AIMarketNewsItem] = []
            for (idx, raw) in entries.prefix(10).enumerated() {
                let rawTitle = extractXMLTag("title", from: raw)
                let cleanTitle = stripHTMLAndCDATA(rawTitle)
                guard !cleanTitle.isEmpty else { continue }
                let rawDesc = extractXMLTag("description", from: raw)
                let strippedDesc = stripHTMLAndCDATA(rawDesc)
                let cleanDesc = strippedDesc.count > 360 ? String(strippedDesc.prefix(360)) + "…" : strippedDesc
                if requireResetKeyword && !matchesStrictResetFilter(title: cleanTitle, summary: cleanDesc) {
                    continue
                }
                let rawPubDate = extractXMLTag("pubDate", from: raw)
                let rawPublished = rawPubDate.isEmpty ? extractXMLTag("published", from: raw) : rawPubDate
                let rawUpdated = rawPublished.isEmpty ? extractXMLTag("updated", from: raw) : rawPublished
                let parsedDate = parseRSSDate(rawUpdated)

                let rawLink = extractXMLTag("link", from: raw)
                let cleanLink = stripHTMLAndCDATA(rawLink)
                let (cat, isReset) = classifyNewsCategory(
                    title: cleanTitle,
                    summary: cleanDesc,
                    publishedAt: parsedDate,
                    sourceKind: sourceKind
                )
                let hay = (cleanTitle + " " + cleanDesc).lowercased()
                let resolvedHandle: String = {
                    if defaultHandle != "@AIResetWire" { return defaultHandle }
                    if hay.contains("codex") || hay.contains("tibo") || hay.contains("thsottiaux") { return "@thsottiaux" }
                    if hay.contains("gemini") || hay.contains("antigravity") || hay.contains("mohansolo") { return "@_mohansolo" }
                    if hay.contains("claude") { return "@ClaudeAI" }
                    return defaultHandle
                }()
                results.append(
                    AIMarketNewsItem(
                        id: "rss-\(labelPrefix)-\(idx)-\(cleanTitle.hashValue)",
                        title: cleanTitle,
                        summary: cleanDesc.isEmpty ? "\(labelPrefix) 实时额度重置快讯" : cleanDesc,
                        authorHandle: resolvedHandle,
                        category: cat,
                        publishedLabel: labelPrefix,
                        publishedAt: parsedDate,
                        sourceKind: sourceKind,
                        sourceURL: cleanLink.isEmpty ? "https://x.com/\(resolvedHandle.dropFirst())" : cleanLink,
                        isResetHighlight: isReset || requireResetKeyword
                    )
                )
                if results.count >= 4 { break }
            }
            return results
        } catch {
            return []
        }
    }

    private static func extractXMLTag(_ tag: String, from xml: String) -> String {
        guard let startRange = xml.range(of: "<\(tag)"),
              let openEnd = xml[startRange.upperBound...].range(of: ">"),
              let closeRange = xml[openEnd.upperBound...].range(of: "</\(tag)>") else {
            return ""
        }
        return String(xml[openEnd.upperBound..<closeRange.lowerBound])
    }

    private static func stripHTMLAndCDATA(_ input: String) -> String {
        var s = input
            .replacingOccurrences(of: "<![CDATA[", with: "")
            .replacingOccurrences(of: "]]>", with: "")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
        s = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        return s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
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
            fxRatesFromUSD: result.fxRatesFromUSD,
            historicalFxRatesFromUSD: result.historicalFxRatesFromUSD,
            newsItems: result.newsItems,
            fxSourceDate: result.fxDate,
            errorMessage: result.errorMessage
        )

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.aiPricing.marketQuotes = merged.aiPricing.marketQuotes
            KIWIStore.shared.aiPricing.usdToCnyRate = merged.aiPricing.usdToCnyRate
            KIWIStore.shared.aiPricing.fxRatesFromUSD = merged.aiPricing.fxRatesFromUSD
            KIWIStore.shared.aiPricing.historicalFxRatesFromUSD = merged.aiPricing.historicalFxRatesFromUSD
            KIWIStore.shared.aiPricing.newsItems = merged.aiPricing.newsItems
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

        if (nextMode == .tokenMarket && snap.aiPricing.marketQuotes.isEmpty)
            || (nextMode == .quotaNews && snap.aiPricing.newsItems.isEmpty) {
            let live = await AIPricingMarketService.fetchLiveMarketData(existing: snap.aiPricing)
            snap = KIWIStore.mergeAIPricingRuntime(
                quotes: live.quotes,
                usdToCnyRate: live.usdToCnyRate,
                fxRatesFromUSD: live.fxRatesFromUSD,
                historicalFxRatesFromUSD: live.historicalFxRatesFromUSD,
                newsItems: live.newsItems,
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
        let all = AIPricingUnifiedCurrency.allCases
        let curIdx = all.firstIndex(of: snap.aiPricing.unifiedCurrency) ?? 0
        let nextCurrency = all[(curIdx + 1) % all.count]
        snap.aiPricing.unifiedCurrency = nextCurrency
        snap.aiPricing.preferCNYDisplay = (nextCurrency == .cny)
        KIWIStore.persistSnapshot(snap)

        if !snap.aiPricing.hasLiveFX {
            let live = await AIPricingMarketService.fetchLiveMarketData(existing: snap.aiPricing)
            snap = KIWIStore.mergeAIPricingRuntime(
                quotes: live.quotes,
                usdToCnyRate: live.usdToCnyRate,
                fxRatesFromUSD: live.fxRatesFromUSD,
                historicalFxRatesFromUSD: live.historicalFxRatesFromUSD,
                newsItems: live.newsItems,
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
