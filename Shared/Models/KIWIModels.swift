import Foundation
import SwiftUI

// MARK: - 1. AI Platform Real Quota Connection & Models (5H Rolling Window + 7D Weekly Quota)

public enum AIQuotaPlatform: String, Codable, CaseIterable, Identifiable, Sendable {
    case antigravity = "antigravity"
    case codex = "codex"
    case claudeCode = "claudeCode"
    case cursor = "cursor"
    case openRouter = "openRouter"
    case deepSeek = "deepSeek"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .antigravity: return "Antigravity"
        case .codex: return "Codex"
        case .claudeCode: return "Claude Code"
        case .cursor: return "Cursor Pro"
        case .openRouter: return "OpenRouter"
        case .deepSeek: return "DeepSeek API"
        }
    }

    public var shortCode: String {
        switch self {
        case .antigravity: return "AGY"
        case .codex: return "CDX"
        case .claudeCode: return "CLD"
        case .cursor: return "CSR"
        case .openRouter: return "OPR"
        case .deepSeek: return "DSK"
        }
    }

    public var symbolName: String {
        switch self {
        case .antigravity: return "sparkles"
        case .codex: return "terminal.fill"
        case .claudeCode: return "brain.head.profile"
        case .cursor: return "cursorarrow.rays"
        case .openRouter: return "point.3.connected.trianglepath.dotted"
        case .deepSeek: return "waveform.path.ecg"
        }
    }

    public var brandColor: Color {
        switch self {
        case .antigravity: return Color(red: 0.38, green: 0.82, blue: 1.00)
        case .codex: return Color(red: 0.22, green: 0.88, blue: 0.66)
        case .claudeCode: return Color(red: 1.00, green: 0.62, blue: 0.38)
        case .cursor: return Color(red: 0.68, green: 0.78, blue: 1.00)
        case .openRouter: return Color(red: 0.78, green: 0.62, blue: 1.00)
        case .deepSeek: return Color(red: 0.36, green: 0.68, blue: 1.00)
        }
    }

    /// Guide hint shown in credential setup sheet for real integration
    public var credentialGuide: String {
        switch self {
        case .antigravity:
            return "推荐开启电脑端 kiwi_quota_bridge.py 实时读取本地 Antigravity 会话与配额，或填入自建配额 JSON 接口 / Gemini API Key。"
        case .codex:
            return "支持粘贴完整 ~/.codex/auth.json、rt_... 刷新令牌（1小时过期后自动续期！）或 OAuth access_token，也支持 OpenAI Admin Key (sk-admin-...) 查询 7 日账单。"
        case .claudeCode:
            return "支持填入 Claude Code OAuth Token (sk-ant-oat01-...，直连 api.anthropic.com/api/oauth/usage 获取真实 five_hour 与 seven_day 利用率) 或 Admin API Key。"
        case .cursor:
            return "填入 Cursor Session Token (WorkosCursorSessionToken) 直连 cursor.com/api/usage 获取真实快速请求已用/总额。"
        case .openRouter:
            return "填入 OpenRouter API Key (sk-or-v1-...) 直连 openrouter.ai/api/v1/credits 获取实时账户余额与消耗。"
        case .deepSeek:
            return "填入 DeepSeek API Key (sk-...) 直连 api.deepseek.com/user/balance 获取真实人民币/美元余额。"
        }
    }
}

public enum QuotaConnectionMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case directAPI = "directAPI"
    case lanBridge = "lanBridge"
    case customEndpoint = "customEndpoint"
    case manualOrPush = "manualOrPush"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .directAPI: return "官方 API / OAuth 直连 (5G 可用)"
        case .lanBridge: return "安全远程中继 / Bridge (5G & 局域网)"
        case .customEndpoint: return "自定义 HTTPS JSON 接口"
        case .manualOrPush: return "URL 推送 / 手动校准"
        }
    }

    public var shortName: String {
        switch self {
        case .directAPI: return "API直连"
        case .lanBridge: return "Gist/中继"
        case .customEndpoint: return "自定义接口"
        case .manualOrPush: return "手动校准"
        }
    }
}

public enum QuotaSyncState: String, Codable, Equatable, Sendable {
    case unconfigured = "unconfigured"
    case live = "live"
    case stale = "stale"
    case error = "error"
    case manual = "manual"

    public var labelCN: String {
        switch self {
        case .unconfigured: return "未接入"
        case .live: return "实时已接入"
        case .stale: return "数据已过期"
        case .error: return "同步异常"
        case .manual: return "已校准"
        }
    }
}

public enum QuotaMetricKind: String, Codable, Equatable, Hashable, Sendable {
    case rollingWindow = "rollingWindow"
    case billingSpend = "billingSpend"
    case accountBalance = "accountBalance"

    public var secondaryHeaderCode: String {
        switch self {
        case .rollingWindow: return "WK"
        case .billingSpend: return "7D"
        case .accountBalance: return "BAL"
        }
    }
}

public enum QuotaValueDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto = "auto"
    case percentage = "percentage"
    case apiRemainingAmount = "apiRemain"
    case apiUsedAmount = "apiUsed"

    public var id: String { rawValue }

    public var shortName: String {
        switch self {
        case .auto: return "自动识别"
        case .percentage: return "百分比 %"
        case .apiRemainingAmount: return "API剩余$"
        case .apiUsedAmount: return "API已用$"
        }
    }

    public var displayName: String {
        switch self {
        case .auto: return "自动（订阅窗口显示 % / API 账单余额显示金额）"
        case .percentage: return "始终按百分比显示 (%)"
        case .apiRemainingAmount: return "按 API 剩余金额显示 ($ / ¥)"
        case .apiUsedAmount: return "按 API 已用金额显示 ($ / ¥)"
        }
    }
}

public struct AIQuotaAccount: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var platform: AIQuotaPlatform
    public var planLabel: String

    // Primary 5-Hour Rolling Window Quota
    public var usedValue: Double
    public var totalLimit: Double
    public var unit: String
    public var resetDate: Date

    // 7-Day Weekly Pool / Budget Quota
    public var weeklyUsedValue: Double
    public var weeklyTotalLimit: Double
    public var weeklyResetDate: Date

    // Explicit per-window availability & semantic metric type (prevents fabricating missing/billing windows!)
    public var hasFiveHourData: Bool
    public var hasWeeklyData: Bool
    public var hasFiveHourReset: Bool
    public var hasWeeklyReset: Bool
    public var metricKind: QuotaMetricKind

    // Real Connection Configuration & Status
    public var connectionMode: QuotaConnectionMode
    public var syncState: QuotaSyncState
    public var lastSyncMessage: String
    public var secondaryLabel: String
    public var endpointURL: String
    /// Non-sensitive masked hint; actual secret token is stored in KeychainVault!
    public var apiKeyHint: String
    public var isEnabled: Bool
    public var lastSyncedAt: Date
    /// Optional per-account override for non-Antigravity relays whose numeric `usedValue` represents remaining quota.
    public var relayValueIsRemaining: Bool
    /// Optional user-defined alias (e.g. "主账号", "工作号") to distinguish multiple same-platform accounts
    public var accountAlias: String
    /// Optional per-account Gist / Relay URL (`gist://...` or HTTPS) when `connectionMode == .lanBridge`; falls back to global `quotaBridgeURL` when empty
    public var customRelayURL: String
    /// Controls whether quota is displayed as percentage (`%`) or API monetary amount (`$xx.xx` / `¥xx.xx`)
    public var valueDisplayMode: QuotaValueDisplayMode
    /// Preferred currency symbol (`"$"` or `"¥"`) when displaying API monetary amounts
    public var currencySymbol: String

    public init(
        id: UUID = UUID(),
        platform: AIQuotaPlatform,
        planLabel: String,
        usedValue: Double = 100,
        totalLimit: Double = 100,
        unit: String = "%",
        resetDate: Date = Date().addingTimeInterval(5 * 3600),
        weeklyUsedValue: Double = 100,
        weeklyTotalLimit: Double = 100,
        weeklyResetDate: Date = Date().addingTimeInterval(7 * 86400),
        hasFiveHourData: Bool? = nil,
        hasWeeklyData: Bool? = nil,
        hasFiveHourReset: Bool = false,
        hasWeeklyReset: Bool = false,
        metricKind: QuotaMetricKind = .rollingWindow,
        connectionMode: QuotaConnectionMode = .directAPI,
        syncState: QuotaSyncState = .unconfigured,
        lastSyncMessage: String = "尚未配置 API 凭证或局域网桥接",
        secondaryLabel: String = "",
        endpointURL: String = "",
        apiKeyHint: String = "",
        isEnabled: Bool = true,
        lastSyncedAt: Date? = nil,
        relayValueIsRemaining: Bool = false,
        accountAlias: String = "",
        customRelayURL: String = "",
        valueDisplayMode: QuotaValueDisplayMode = .auto,
        currencySymbol: String = "$"
    ) {
        let defaultHasData = (syncState == .live || syncState == .manual || syncState == .stale)
        self.id = id
        self.platform = platform
        self.planLabel = planLabel
        self.usedValue = usedValue
        self.totalLimit = max(totalLimit, 0.01)
        self.unit = unit
        self.resetDate = resetDate
        self.weeklyUsedValue = weeklyUsedValue
        self.weeklyTotalLimit = max(weeklyTotalLimit, 0.01)
        self.weeklyResetDate = weeklyResetDate
        self.hasFiveHourData = hasFiveHourData ?? defaultHasData
        self.hasWeeklyData = hasWeeklyData ?? defaultHasData
        self.hasFiveHourReset = hasFiveHourReset
        self.hasWeeklyReset = hasWeeklyReset
        self.metricKind = metricKind
        self.connectionMode = connectionMode
        self.syncState = syncState
        self.lastSyncMessage = lastSyncMessage
        self.secondaryLabel = secondaryLabel
        self.endpointURL = endpointURL
        self.apiKeyHint = apiKeyHint
        self.isEnabled = isEnabled
        self.lastSyncedAt = lastSyncedAt ?? (defaultHasData ? Date() : .distantPast)
        self.relayValueIsRemaining = relayValueIsRemaining
        self.accountAlias = accountAlias
        self.customRelayURL = customRelayURL
        self.valueDisplayMode = valueDisplayMode
        self.currencySymbol = currencySymbol
    }

    private enum CodingKeys: String, CodingKey {
        case id, platform, planLabel
        case usedValue, totalLimit, unit, resetDate
        case weeklyUsedValue, weeklyTotalLimit, weeklyResetDate
        case hasFiveHourData, hasWeeklyData, hasFiveHourReset, hasWeeklyReset, metricKind
        case connectionMode, syncState, lastSyncMessage, secondaryLabel
        case endpointURL, apiKeyHint, isEnabled, lastSyncedAt, relayValueIsRemaining
        case accountAlias, customRelayURL, valueDisplayMode, currencySymbol
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        platform = try c.decode(AIQuotaPlatform.self, forKey: .platform)
        planLabel = try c.decodeIfPresent(String.self, forKey: .planLabel) ?? "Pro"
        usedValue = try c.decodeIfPresent(Double.self, forKey: .usedValue) ?? 100
        totalLimit = max(0.01, try c.decodeIfPresent(Double.self, forKey: .totalLimit) ?? 100)
        unit = try c.decodeIfPresent(String.self, forKey: .unit) ?? "%"
        resetDate = try c.decodeIfPresent(Date.self, forKey: .resetDate) ?? Date().addingTimeInterval(5 * 3600)
        weeklyUsedValue = try c.decodeIfPresent(Double.self, forKey: .weeklyUsedValue) ?? 100
        weeklyTotalLimit = max(0.01, try c.decodeIfPresent(Double.self, forKey: .weeklyTotalLimit) ?? 100)
        weeklyResetDate = try c.decodeIfPresent(Date.self, forKey: .weeklyResetDate) ?? Date().addingTimeInterval(7 * 86400)
        connectionMode = try c.decodeIfPresent(QuotaConnectionMode.self, forKey: .connectionMode) ?? .directAPI
        syncState = try c.decodeIfPresent(QuotaSyncState.self, forKey: .syncState) ?? .unconfigured
        let defaultHasData = (syncState == .live || syncState == .manual || syncState == .stale)
        hasFiveHourData = try c.decodeIfPresent(Bool.self, forKey: .hasFiveHourData) ?? defaultHasData
        hasWeeklyData = try c.decodeIfPresent(Bool.self, forKey: .hasWeeklyData) ?? defaultHasData
        hasFiveHourReset = try c.decodeIfPresent(Bool.self, forKey: .hasFiveHourReset) ?? false
        hasWeeklyReset = try c.decodeIfPresent(Bool.self, forKey: .hasWeeklyReset) ?? false
        metricKind = try c.decodeIfPresent(QuotaMetricKind.self, forKey: .metricKind) ?? .rollingWindow
        lastSyncMessage = try c.decodeIfPresent(String.self, forKey: .lastSyncMessage) ?? ""
        secondaryLabel = try c.decodeIfPresent(String.self, forKey: .secondaryLabel) ?? ""
        endpointURL = try c.decodeIfPresent(String.self, forKey: .endpointURL) ?? ""
        apiKeyHint = try c.decodeIfPresent(String.self, forKey: .apiKeyHint) ?? ""
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        lastSyncedAt = try c.decodeIfPresent(Date.self, forKey: .lastSyncedAt) ?? (defaultHasData ? Date() : .distantPast)
        relayValueIsRemaining = try c.decodeIfPresent(Bool.self, forKey: .relayValueIsRemaining) ?? false
        accountAlias = try c.decodeIfPresent(String.self, forKey: .accountAlias) ?? ""
        customRelayURL = try c.decodeIfPresent(String.self, forKey: .customRelayURL) ?? ""
        valueDisplayMode = try c.decodeIfPresent(QuotaValueDisplayMode.self, forKey: .valueDisplayMode) ?? .auto
        currencySymbol = try c.decodeIfPresent(String.self, forKey: .currencySymbol) ?? "$"
    }

    public var displayTitle: String {
        let trimmed = accountAlias.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? platform.displayName : "\(platform.displayName) · \(trimmed)"
    }

    public func effectiveRelayURL(globalBridgeURL: String) -> String {
        let own = customRelayURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return own.isEmpty ? globalBridgeURL.trimmingCharacters(in: .whitespacesAndNewlines) : own
    }

    /// True only when backed by real synced API/Bridge data (live or stale) or explicit user calibration
    public var hasRealData: Bool {
        syncState == .live || syncState == .manual || syncState == .stale
    }

    public var hasValidFiveHour: Bool {
        hasRealData && hasFiveHourData
    }

    public var hasValidWeekly: Bool {
        hasRealData && hasWeeklyData
    }

    public var hasAnyDisplayData: Bool {
        hasValidFiveHour || hasValidWeekly
    }

    // 5H Computed Properties
    public var usageFraction: Double {
        guard hasValidFiveHour else { return 1.0 }
        return min(max(usedValue / max(totalLimit, 0.001), 0.0), 1.0)
    }
    public var remainingFraction: Double {
        guard hasValidFiveHour else { return 0.0 }
        return max(0.0, 1.0 - usageFraction)
    }
    public var usagePercentInt: Int {
        Int((usageFraction * 100.0).rounded())
    }
    public var remainingPercentInt: Int {
        guard hasValidFiveHour else { return 0 }
        return max(0, 100 - usagePercentInt)
    }
    public var fiveHourDisplayString: String {
        hasValidFiveHour ? "\(remainingPercentInt)%" : "--%"
    }

    // Weekly / Budget Computed Properties
    public var weeklyUsageFraction: Double {
        guard hasValidWeekly else { return 1.0 }
        return min(max(weeklyUsedValue / max(weeklyTotalLimit, 0.001), 0.0), 1.0)
    }
    public var weeklyRemainingFraction: Double {
        guard hasValidWeekly else { return 0.0 }
        return max(0.0, 1.0 - weeklyUsageFraction)
    }
    public var weeklyRemainingPercentInt: Int {
        guard hasValidWeekly else { return 0 }
        return max(0, 100 - Int((weeklyUsageFraction * 100.0).rounded()))
    }
    public var weeklyDisplayString: String {
        hasValidWeekly ? "\(weeklyRemainingPercentInt)%" : "--%"
    }

    public var resolvedCurrencySymbol: String {
        let u = unit.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if u == "¥" || u == "￥" || u == "CNY" || u == "RMB" {
            return "¥"
        }
        if u == "$" || u == "USD" {
            return "$"
        }
        let pref = currencySymbol.trimmingCharacters(in: .whitespacesAndNewlines)
        return (pref == "¥" || pref == "￥") ? "¥" : "$"
    }

    public var isMonetaryAPIMode: Bool {
        switch valueDisplayMode {
        case .percentage:
            return false
        case .apiRemainingAmount, .apiUsedAmount:
            return true
        case .auto:
            let u = unit.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if u == "$" || u == "¥" || u == "￥" || u == "USD" || u == "CNY" || u == "RMB" {
                return true
            }
            if metricKind == .billingSpend {
                return true
            }
            if metricKind == .accountBalance && u != "REQ" && u != "%" {
                return true
            }
            return false
        }
    }

    public var showsUsedMonetaryPrimary: Bool {
        switch valueDisplayMode {
        case .apiUsedAmount:
            return true
        case .apiRemainingAmount, .percentage:
            return false
        case .auto:
            return metricKind == .billingSpend
        }
    }

    public static func formatMonetaryValue(_ rawAmount: Double, symbol: String, compactCap: Bool = false) -> String {
        let v = max(0.0, rawAmount)
        if compactCap && abs(v.rounded() - v) < 0.005 {
            return String(format: "%@%.0f", symbol, v.rounded())
        }
        if v < 100.0 {
            return String(format: "%@%.2f", symbol, v)
        }
        if v < 1000.0 {
            return String(format: "%@%.1f", symbol, v)
        }
        return String(format: "%@%.0f", symbol, v)
    }

    /// Primary headline string: supports BOTH percentage (`82%`) AND API monetary amount (`$12.48` / `¥48.50`)!
    public var primaryDisplayString: String {
        if isMonetaryAPIMode {
            let sym = resolvedCurrencySymbol
            guard hasAnyDisplayData else { return "\(sym)--" }
            let (used, limit) = hasValidFiveHour
                ? (usedValue, totalLimit)
                : (weeklyUsedValue, weeklyTotalLimit)
            if showsUsedMonetaryPrimary {
                return Self.formatMonetaryValue(used, symbol: sym)
            } else {
                return Self.formatMonetaryValue(max(0.0, limit - used), symbol: sym)
            }
        }
        if hasValidFiveHour {
            return fiveHourDisplayString
        }
        if hasValidWeekly {
            return weeklyDisplayString
        }
        return "--%"
    }

    /// Paired top-right header badge (`code` + `value`) matching `primaryDisplayString`.
    public var trailingHeaderDisplay: (code: String, value: String) {
        let stalePrefix = (syncState == .stale)
        if isMonetaryAPIMode {
            let sym = resolvedCurrencySymbol
            guard hasAnyDisplayData else {
                return (stalePrefix ? "OLD" : "API", "\(sym)--")
            }
            let (used, limit) = hasValidFiveHour
                ? (usedValue, totalLimit)
                : (weeklyUsedValue, weeklyTotalLimit)
            if showsUsedMonetaryPrimary {
                return (
                    stalePrefix ? "OLD" : "CAP",
                    Self.formatMonetaryValue(limit, symbol: sym, compactCap: true)
                )
            } else {
                if used > 0.004 {
                    return (
                        stalePrefix ? "OLD" : "USED",
                        Self.formatMonetaryValue(used, symbol: sym)
                    )
                }
                return (
                    stalePrefix ? "OLD" : "CAP",
                    Self.formatMonetaryValue(limit, symbol: sym, compactCap: true)
                )
            }
        }
        return (
            stalePrefix ? "OLD" : metricKind.secondaryHeaderCode,
            weeklyDisplayString
        )
    }

    public var primaryRemainingFraction: Double {
        if hasValidFiveHour {
            return remainingFraction
        }
        if hasValidWeekly {
            return weeklyRemainingFraction
        }
        return 0.0
    }

    // MARK: - Quota Reset Time Formatting Helpers (Honest Upstream Timestamps · Zero Fake Loops!)

    private static func formatShortRelative(_ seconds: TimeInterval) -> String {
        if seconds <= 0 { return "0m" }
        if seconds < 60 { return "<1m" }
        let totalMin = Int(ceil(seconds / 60.0))
        let days = totalMin / (24 * 60)
        let hours = (totalMin % (24 * 60)) / 60
        let mins = totalMin % 60
        if days > 0 {
            return hours > 0 ? "\(days)d\(hours)h" : "\(days)d"
        }
        if hours > 0 {
            return mins > 0 ? "\(hours)h\(mins)m" : "\(hours)h"
        }
        return "\(mins)m"
    }

    /// Returns the real upstream reset timestamp only when explicitly provided and not long-expired
    /// (never fabricates fake `+5h` / `+7d` rollover loops from default dates!).
    private func resolvedRealReset(_ rawTarget: Date, hasRealReset: Bool, now: Date) -> Date? {
        guard hasRealReset, (syncState == .live || syncState == .manual || syncState == .stale) else {
            return nil
        }
        let delta = rawTarget.timeIntervalSince(now)
        // Ignore obviously bogus timestamps (> 60 days in future or expired > 10 minutes ago)
        guard delta > -600, delta < 60 * 86400 else { return nil }
        return rawTarget
    }

    public func fiveHourResetText(now: Date = Date(), compact: Bool = false) -> String? {
        guard hasValidFiveHour, metricKind == .rollingWindow,
              let target = resolvedRealReset(resetDate, hasRealReset: hasFiveHourReset, now: now) else {
            return nil
        }
        let remaining = target.timeIntervalSince(now)
        if remaining <= 0 {
            return compact ? "5H↻已重置" : "5H ↻ 即将重置"
        }
        let rel = Self.formatShortRelative(remaining)
        if compact {
            return "5H↻\(rel)"
        }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = remaining >= 24 * 3600 ? "MM/dd HH:mm" : "HH:mm"
        return "5H ↻ \(rel) (\(df.string(from: target)))"
    }

    public func weeklyResetText(now: Date = Date(), compact: Bool = false) -> String? {
        guard hasValidWeekly, metricKind == .rollingWindow,
              let target = resolvedRealReset(weeklyResetDate, hasRealReset: hasWeeklyReset, now: now) else {
            return nil
        }
        let remaining = target.timeIntervalSince(now)
        if remaining <= 0 {
            return compact ? "WK↻已重置" : "WK ↻ 即将重置"
        }
        let rel = Self.formatShortRelative(remaining)
        if compact {
            return "WK↻\(rel)"
        }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = remaining >= 24 * 3600 ? "MM/dd HH:mm" : "HH:mm"
        return "WK ↻ \(rel) (\(df.string(from: target)))"
    }

    public func compactInlineResetBadge(now: Date = Date()) -> String? {
        guard metricKind == .rollingWindow else { return nil }
        if hasValidFiveHour, let t5 = resolvedRealReset(resetDate, hasRealReset: hasFiveHourReset, now: now) {
            return "↻\(Self.formatShortRelative(t5.timeIntervalSince(now)))"
        }
        if hasValidWeekly, let tw = resolvedRealReset(weeklyResetDate, hasRealReset: hasWeeklyReset, now: now) {
            return "↻\(Self.formatShortRelative(tw.timeIntervalSince(now)))"
        }
        return nil
    }
}

// MARK: - 2. Countdown & Time Progress Models

public struct CountdownEvent: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var startDate: Date
    public var targetDate: Date
    public var iconName: String
    public var accentHex: String
    public var isPinned: Bool
    public var showHoursMinutes: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        startDate: Date,
        targetDate: Date,
        iconName: String = "timer",
        accentHex: String = "#5CE1F5",
        isPinned: Bool = false,
        showHoursMinutes: Bool = true
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.targetDate = targetDate
        self.iconName = iconName
        self.accentHex = accentHex
        self.isPinned = isPinned
        self.showHoursMinutes = showHoursMinutes
    }

    public func daysRemaining(from now: Date = Date()) -> Int {
        let seconds = targetDate.timeIntervalSince(now)
        if seconds <= 0 { return 0 }
        return Int(ceil(seconds / 86400.0))
    }

    public func hmsComponents(from now: Date = Date()) -> (days: Int, hours: Int, minutes: Int) {
        let total = max(0, Int(targetDate.timeIntervalSince(now)))
        return (total / 86400, (total % 86400) / 3600, (total % 3600) / 60)
    }

    public func progressFraction(at now: Date = Date()) -> Double {
        let totalSpan = targetDate.timeIntervalSince(startDate)
        guard totalSpan > 0 else { return 1.0 }
        return min(max(now.timeIntervalSince(startDate) / totalSpan, 0.0), 1.0)
    }
}

// MARK: - 3. Real-Time iPhone Duo Hardware Telemetry

public struct TelemetrySnapshot: Codable, Equatable, Sendable {
    public var cpuUsage: Double
    public var memoryUsage: Double
    public var memoryUsedGB: Double
    public var memoryTotalGB: Double
    public var storageUsage: Double
    public var storageFreeGB: Double
    public var batteryLevel: Double
    public var isCharging: Bool
    public var thermalLabel: String
    public var deviceModel: String
    public var sampledAt: Date

    public init(
        cpuUsage: Double = 0.22,
        memoryUsage: Double = 0.56,
        memoryUsedGB: Double = 6.72,
        memoryTotalGB: Double = 12.00,
        storageUsage: Double = 0.48,
        storageFreeGB: Double = 264.0,
        batteryLevel: Double = 0.88,
        isCharging: Bool = false,
        thermalLabel: String = "NOMINAL",
        deviceModel: String = "iPhone Duo",
        sampledAt: Date = Date()
    ) {
        self.cpuUsage = cpuUsage
        self.memoryUsage = memoryUsage
        self.memoryUsedGB = memoryUsedGB
        self.memoryTotalGB = memoryTotalGB
        self.storageUsage = storageUsage
        self.storageFreeGB = storageFreeGB
        self.batteryLevel = batteryLevel
        self.isCharging = isCharging
        self.thermalLabel = thermalLabel
        self.deviceModel = deviceModel
        self.sampledAt = sampledAt
    }
}

// MARK: - 4. Weather Snapshot

public enum KIWIWeatherCondition: String, Codable, CaseIterable, Sendable {
    case clearDay = "clearDay"
    case clearNight = "clearNight"
    case partlyCloudy = "partlyCloudy"
    case cloudy = "cloudy"
    case rain = "rain"
    case thunderstorm = "thunderstorm"
    case snow = "snow"
    case fog = "fog"

    public var labelCN: String {
        switch self {
        case .clearDay: return "晴朗"
        case .clearNight: return "晴夜"
        case .partlyCloudy: return "多云"
        case .cloudy: return "阴天"
        case .rain: return "阵雨"
        case .thunderstorm: return "雷暴"
        case .snow: return "降雪"
        case .fog: return "薄雾"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .clearDay: return "sun.max.fill"
        case .clearNight: return "moon.stars.fill"
        case .partlyCloudy: return "cloud.sun.fill"
        case .cloudy: return "cloud.fill"
        case .rain: return "cloud.rain.fill"
        case .thunderstorm: return "cloud.bolt.rain.fill"
        case .snow: return "snowflake"
        case .fog: return "cloud.fog.fill"
        }
    }
}

public struct HourlyForecastItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String { hourLabel }
    public var hourLabel: String
    public var temperature: Int
    public var condition: KIWIWeatherCondition

    public init(hourLabel: String, temperature: Int, condition: KIWIWeatherCondition) {
        self.hourLabel = hourLabel
        self.temperature = temperature
        self.condition = condition
    }
}

public struct WeatherSnapshot: Codable, Equatable, Sendable {
    public var cityName: String
    public var latitude: Double
    public var longitude: Double
    public var temperature: Int
    public var highTemp: Int
    public var lowTemp: Int
    public var feelsLike: Int
    public var humidity: Int
    public var uvIndex: Int
    public var windSpeedKph: Double
    public var aqi: Int
    /// Rain / precipitation probability percentage (0 ... 100)
    public var precipitationProbability: Int
    public var condition: KIWIWeatherCondition
    public var hourly: [HourlyForecastItem]
    public var hasValidReading: Bool
    public var updatedAt: Date

    public init(
        cityName: String = "上海",
        latitude: Double = 31.2304,
        longitude: Double = 121.4737,
        temperature: Int = 18,
        highTemp: Int = 21,
        lowTemp: Int = 12,
        feelsLike: Int = 17,
        humidity: Int = 54,
        uvIndex: Int = 4,
        windSpeedKph: Double = 13.5,
        aqi: Int = 32,
        precipitationProbability: Int = 15,
        condition: KIWIWeatherCondition = .partlyCloudy,
        hourly: [HourlyForecastItem] = [
            HourlyForecastItem(hourLabel: "NOW", temperature: 18, condition: .partlyCloudy),
            HourlyForecastItem(hourLabel: "+1H", temperature: 19, condition: .clearDay),
            HourlyForecastItem(hourLabel: "+2H", temperature: 18, condition: .clearDay),
            HourlyForecastItem(hourLabel: "+3H", temperature: 16, condition: .partlyCloudy),
            HourlyForecastItem(hourLabel: "+4H", temperature: 14, condition: .clearNight)
        ],
        hasValidReading: Bool = true,
        updatedAt: Date = Date()
    ) {
        self.cityName = cityName
        self.latitude = latitude
        self.longitude = longitude
        self.temperature = temperature
        self.highTemp = highTemp
        self.lowTemp = lowTemp
        self.feelsLike = feelsLike
        self.humidity = humidity
        self.uvIndex = uvIndex
        self.windSpeedKph = windSpeedKph
        self.aqi = aqi
        self.precipitationProbability = min(100, max(0, precipitationProbability))
        self.condition = condition
        self.hourly = hourly
        self.hasValidReading = hasValidReading
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case cityName, latitude, longitude, temperature, highTemp, lowTemp
        case feelsLike, humidity, uvIndex, windSpeedKph, aqi, precipitationProbability, condition
        case hourly, hasValidReading, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cityName = try c.decodeIfPresent(String.self, forKey: .cityName) ?? "上海"
        latitude = try c.decodeIfPresent(Double.self, forKey: .latitude) ?? 31.2304
        longitude = try c.decodeIfPresent(Double.self, forKey: .longitude) ?? 121.4737
        temperature = try c.decodeIfPresent(Int.self, forKey: .temperature) ?? 18
        highTemp = try c.decodeIfPresent(Int.self, forKey: .highTemp) ?? 21
        lowTemp = try c.decodeIfPresent(Int.self, forKey: .lowTemp) ?? 12
        feelsLike = try c.decodeIfPresent(Int.self, forKey: .feelsLike) ?? 17
        humidity = try c.decodeIfPresent(Int.self, forKey: .humidity) ?? 54
        uvIndex = try c.decodeIfPresent(Int.self, forKey: .uvIndex) ?? 4
        windSpeedKph = try c.decodeIfPresent(Double.self, forKey: .windSpeedKph) ?? 13.5
        aqi = try c.decodeIfPresent(Int.self, forKey: .aqi) ?? 32
        precipitationProbability = min(100, max(0, try c.decodeIfPresent(Int.self, forKey: .precipitationProbability) ?? 0))
        condition = try c.decodeIfPresent(KIWIWeatherCondition.self, forKey: .condition) ?? .partlyCloudy
        hourly = try c.decodeIfPresent([HourlyForecastItem].self, forKey: .hourly) ?? []
        hasValidReading = try c.decodeIfPresent(Bool.self, forKey: .hasValidReading) ?? true
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

// MARK: - 5. Calendar & To-Do Event Summary

public struct CalendarEventSummary: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var timeText: String
    public var colorHex: String
    public var isAllDay: Bool
    public var isReminder: Bool
    public var isManualTodo: Bool
    public var isCompleted: Bool

    public init(
        id: String = UUID().uuidString,
        title: String,
        timeText: String,
        colorHex: String = "#5CE1F5",
        isAllDay: Bool = false,
        isReminder: Bool = false,
        isManualTodo: Bool = false,
        isCompleted: Bool = false
    ) {
        self.id = id
        self.title = title
        self.timeText = timeText
        self.colorHex = colorHex
        self.isAllDay = isAllDay
        self.isReminder = isReminder
        self.isManualTodo = isManualTodo
        self.isCompleted = isCompleted
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, timeText, colorHex, isAllDay, isReminder, isManualTodo, isCompleted
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        title = try c.decode(String.self, forKey: .title)
        timeText = try c.decodeIfPresent(String.self, forKey: .timeText) ?? "待办"
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#5CE1F5"
        isAllDay = try c.decodeIfPresent(Bool.self, forKey: .isAllDay) ?? false
        isReminder = try c.decodeIfPresent(Bool.self, forKey: .isReminder) ?? false
        isManualTodo = try c.decodeIfPresent(Bool.self, forKey: .isManualTodo) ?? false
        isCompleted = try c.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
    }
}

// MARK: - 6. Large Folder with Local iPhone App Configuration & Real Icons!

public enum FolderGridLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case grid1x1 = "1x1"
    case grid1x2 = "1x2"
    case grid2x2 = "2x2"
    case grid4x2 = "4x2"
    case grid2x4 = "2x4"
    case grid2x8 = "2x8"
    case grid3x3 = "3x3"
    case grid3x4 = "3x4"
    case grid4x4 = "4x4"

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .grid1x1: return "1×1"
        case .grid1x2: return "1×2"
        case .grid2x2: return "2×2"
        case .grid4x2: return "4×2"
        case .grid2x4: return "2×4"
        case .grid2x8: return "2×8"
        case .grid3x3: return "3×3"
        case .grid3x4: return "3×4"
        case .grid4x4: return "4×4"
        }
    }

    public var displayName: String {
        switch self {
        case .grid1x1: return "1×1 满屏无框单图 (1 应用)"
        case .grid1x2: return "1×2 上下满幅双联 (2 应用)"
        case .grid2x2: return "2×2 极简四宫格 (4 应用)"
        case .grid4x2: return "4×2 快捷指令八联卡 (8 应用)"
        case .grid2x4: return "2×4 宽幅八宫格 (8 应用)"
        case .grid2x8: return "2×8 宽屏十六连排 (16 应用)"
        case .grid3x3: return "3×3 经典九宫格 (9 应用)"
        case .grid3x4: return "3×4 满载大文件夹 (12 应用)"
        case .grid4x4: return "4×4 十六宫格矩阵 (16 应用)"
        }
    }

    public var rows: Int {
        switch self {
        case .grid1x1: return 1
        case .grid1x2, .grid2x2, .grid2x4, .grid2x8: return 2
        case .grid3x3, .grid3x4: return 3
        case .grid4x2, .grid4x4: return 4
        }
    }

    public var columns: Int {
        switch self {
        case .grid1x1, .grid1x2: return 1
        case .grid2x2, .grid4x2: return 2
        case .grid3x3: return 3
        case .grid2x4, .grid3x4, .grid4x4: return 4
        case .grid2x8: return 8
        }
    }

    public var maxItems: Int {
        rows * columns
    }
}

public struct LauncherAppItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var urlScheme: String
    public var bundleIdentifier: String
    /// Optional Apple Shortcuts name to open ANY local iOS app even without a custom URL scheme!
    public var shortcutName: String
    public var symbolName: String
    public var tintHex: String
    public var category: String
    /// Downscaled 96x96 PNG/JPEG icon data from App Store lookup or local Photos picker
    public var customIconData: Data?
    /// True for pre-installed Apple iOS system apps so local scanning never wastes the 50-scheme query cap
    public var isSystemBuiltIn: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        urlScheme: String,
        bundleIdentifier: String = "",
        shortcutName: String = "",
        symbolName: String = "app.fill",
        tintHex: String = "#5CE1F5",
        category: String = "常用",
        customIconData: Data? = nil,
        isSystemBuiltIn: Bool = false
    ) {
        self.id = id
        self.name = name
        self.urlScheme = urlScheme
        self.bundleIdentifier = bundleIdentifier
        self.shortcutName = shortcutName
        self.symbolName = symbolName
        self.tintHex = tintHex
        self.category = category
        self.customIconData = customIconData
        self.isSystemBuiltIn = isSystemBuiltIn
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, urlScheme, bundleIdentifier, shortcutName
        case symbolName, tintHex, category, customIconData, isSystemBuiltIn
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        urlScheme = try c.decodeIfPresent(String.self, forKey: .urlScheme) ?? ""
        bundleIdentifier = try c.decodeIfPresent(String.self, forKey: .bundleIdentifier) ?? ""
        shortcutName = try c.decodeIfPresent(String.self, forKey: .shortcutName) ?? ""
        symbolName = try c.decodeIfPresent(String.self, forKey: .symbolName) ?? "app.fill"
        tintHex = try c.decodeIfPresent(String.self, forKey: .tintHex) ?? "#5CE1F5"
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "常用"
        customIconData = try c.decodeIfPresent(Data.self, forKey: .customIconData)
        isSystemBuiltIn = try c.decodeIfPresent(Bool.self, forKey: .isSystemBuiltIn) ?? false
    }

    /// True when this item has a configured direct URL scheme or explicit user-created Shortcut name
    public var hasConfiguredLaunchTarget: Bool {
        !urlScheme.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !shortcutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Resolves direct URL scheme first, or explicit Apple Shortcuts launcher (`shortcuts://run-shortcut?name=...`),
    /// falling back safely to KIWI's Folder configuration tab instead of invoking a non-existent Shortcut file.
    public var launchURL: URL {
        let trimmedScheme = urlScheme.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedScheme.isEmpty, let url = URL(string: trimmedScheme) {
            return url
        }
        let trimmedShortcut = shortcutName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedShortcut.isEmpty,
           let encoded = trimmedShortcut.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let sURL = URL(string: "shortcuts://run-shortcut?name=\(encoded)") {
            return sURL
        }
        let encodedName = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "kiwi://open?tab=folders&app=\(encodedName)") ?? URL(string: "kiwi://open?tab=folders")!
    }

    /// WidgetKit-compatible launch relay URL (`kiwi://launch?target=<encoded>`) so tapping a folder icon
    /// on the Home Screen wakes KIWI in ultra-minimal zero-flash relay mode and immediately opens the target app!
    public var widgetRelayLaunchURL: URL {
        let direct = launchURL
        if direct.scheme?.lowercased() == "kiwi" {
            return direct
        }
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        if let encoded = direct.absoluteString.addingPercentEncoding(withAllowedCharacters: unreserved),
           let relay = URL(string: "kiwi://launch?target=\(encoded)") {
            return relay
        }
        return direct
    }
}

public struct FolderStyleSettings: Codable, Equatable, Hashable, Sendable {
    public static let currentStyleSchemaVersion: Int = 2

    public var useIndependentStyle: Bool
    public var customStyle: KIWIVisualStyle
    public var customAccent: KIWIAccentPreset
    public var backgroundOpacity: Double
    public var iconCornerRatio: Double
    public var showFolderHeader: Bool
    public var coloredGlyphs: Bool
    public var useDotMatrixFont: Bool
    /// When true, hides app icons and renders Shortcuts-style glass tiles with glowing dot-matrix app names only!
    public var textOnlyDotMatrix: Bool
    public var styleSchemaVersion: Int

    public init(
        useIndependentStyle: Bool = false,
        customStyle: KIWIVisualStyle = .liquidGlass,
        customAccent: KIWIAccentPreset = .cyberCyan,
        backgroundOpacity: Double = 0.03,
        iconCornerRatio: Double = 0.24,
        showFolderHeader: Bool = true,
        coloredGlyphs: Bool = false,
        useDotMatrixFont: Bool = true,
        textOnlyDotMatrix: Bool = false,
        styleSchemaVersion: Int = FolderStyleSettings.currentStyleSchemaVersion
    ) {
        self.useIndependentStyle = useIndependentStyle
        self.customStyle = customStyle
        self.customAccent = customAccent
        self.backgroundOpacity = backgroundOpacity
        self.iconCornerRatio = iconCornerRatio
        self.showFolderHeader = showFolderHeader
        self.coloredGlyphs = coloredGlyphs
        self.useDotMatrixFont = useDotMatrixFont
        self.textOnlyDotMatrix = textOnlyDotMatrix
        self.styleSchemaVersion = styleSchemaVersion
    }

    private enum CodingKeys: String, CodingKey {
        case useIndependentStyle, customStyle, customAccent, backgroundOpacity
        case iconCornerRatio, showFolderHeader, coloredGlyphs, useDotMatrixFont, textOnlyDotMatrix, styleSchemaVersion
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        useIndependentStyle = try c.decodeIfPresent(Bool.self, forKey: .useIndependentStyle) ?? false
        customStyle = try c.decodeIfPresent(KIWIVisualStyle.self, forKey: .customStyle) ?? .liquidGlass
        customAccent = try c.decodeIfPresent(KIWIAccentPreset.self, forKey: .customAccent) ?? .cyberCyan
        backgroundOpacity = try c.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? 0.03
        iconCornerRatio = try c.decodeIfPresent(Double.self, forKey: .iconCornerRatio) ?? 0.24
        showFolderHeader = try c.decodeIfPresent(Bool.self, forKey: .showFolderHeader) ?? true
        textOnlyDotMatrix = try c.decodeIfPresent(Bool.self, forKey: .textOnlyDotMatrix) ?? false
        let decodedSchema = try c.decodeIfPresent(Int.self, forKey: .styleSchemaVersion) ?? 1
        if decodedSchema < Self.currentStyleSchemaVersion {
            // One-time upgrade from legacy schema v1: adopt default Dot-Matrix Style + theme-synced icons!
            coloredGlyphs = false
            useDotMatrixFont = true
            styleSchemaVersion = Self.currentStyleSchemaVersion
        } else {
            coloredGlyphs = try c.decodeIfPresent(Bool.self, forKey: .coloredGlyphs) ?? false
            useDotMatrixFont = try c.decodeIfPresent(Bool.self, forKey: .useDotMatrixFont) ?? true
            styleSchemaVersion = decodedSchema
        }
    }
}

public struct LauncherFolder: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var subtitle: String
    public var iconName: String
    public var gridLayout: FolderGridLayout
    public var showAppLabels: Bool
    public var styleSettings: FolderStyleSettings
    public var apps: [LauncherAppItem]

    public init(
        id: UUID = UUID(),
        title: String,
        subtitle: String = "DUO LAUNCHER",
        iconName: String = "square.grid.3x3.fill",
        gridLayout: FolderGridLayout = .grid3x3,
        showAppLabels: Bool = true,
        styleSettings: FolderStyleSettings = FolderStyleSettings(),
        apps: [LauncherAppItem]
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.iconName = iconName
        self.gridLayout = gridLayout
        self.showAppLabels = showAppLabels
        self.styleSettings = styleSettings
        self.apps = apps
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, subtitle, iconName
        case gridLayout, showAppLabels, styleSettings, apps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "大文件夹"
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? "DUO LAUNCHER"
        iconName = try c.decodeIfPresent(String.self, forKey: .iconName) ?? "square.grid.3x3.fill"
        gridLayout = try c.decodeIfPresent(FolderGridLayout.self, forKey: .gridLayout) ?? .grid3x3
        showAppLabels = try c.decodeIfPresent(Bool.self, forKey: .showAppLabels) ?? true
        styleSettings = try c.decodeIfPresent(FolderStyleSettings.self, forKey: .styleSettings) ?? FolderStyleSettings()
        apps = try c.decodeIfPresent([LauncherAppItem].self, forKey: .apps) ?? []
    }

    public func resolvedTheme(fallback global: KIWIThemeConfiguration) -> KIWIThemeConfiguration {
        guard styleSettings.useIndependentStyle else { return global }
        var custom = global
        custom.style = styleSettings.customStyle
        custom.accent = styleSettings.customAccent
        custom.glassOpacityLevel = styleSettings.backgroundOpacity
        return custom
    }
}

// MARK: - 7. 9-Hour Work Countdown Timer & Custom Dot-Matrix Text Banner Models

public struct WorkTimerState: Codable, Equatable, Hashable, Sendable {
    public static let defaultNineHours: TimeInterval = 9 * 3600

    public var isRunning: Bool
    public var startDate: Date?
    public var targetEndDate: Date?
    public var durationSeconds: TimeInterval

    private static let endClockFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "HH:mm"
        return df
    }()

    public init(
        isRunning: Bool = false,
        startDate: Date? = nil,
        targetEndDate: Date? = nil,
        durationSeconds: TimeInterval = WorkTimerState.defaultNineHours
    ) {
        self.isRunning = isRunning
        self.startDate = startDate
        self.targetEndDate = targetEndDate
        self.durationSeconds = max(60, durationSeconds)
    }

    private enum CodingKeys: String, CodingKey {
        case isRunning, startDate, targetEndDate, durationSeconds
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isRunning = try c.decodeIfPresent(Bool.self, forKey: .isRunning) ?? false
        startDate = try c.decodeIfPresent(Date.self, forKey: .startDate)
        targetEndDate = try c.decodeIfPresent(Date.self, forKey: .targetEndDate)
        durationSeconds = max(60, try c.decodeIfPresent(TimeInterval.self, forKey: .durationSeconds) ?? WorkTimerState.defaultNineHours)
    }

    public var durationHours: Int {
        max(0, Int(durationSeconds) / 3600)
    }

    public var durationMinutesPart: Int {
        max(0, (Int(durationSeconds) % 3600) / 60)
    }

    /// Compact duration tag for badges & buttons: e.g. `"9H"`, `"8.5H"`, `"8H15m"`, `"45m"`
    public var durationLabelShort: String {
        let h = durationHours
        let m = durationMinutesPart
        if h == 0 {
            return "\(max(1, m))m"
        }
        if m == 0 {
            return "\(h)H"
        }
        if m == 30 {
            return "\(h).5H"
        }
        return "\(h)H\(m)m"
    }

    /// Chinese readable duration label: e.g. `"9 小时"`, `"8.5 小时"`, `"8 小时 15 分"`, `"45 分钟"`
    public var durationLabelCN: String {
        let h = durationHours
        let m = durationMinutesPart
        if h == 0 {
            return "\(max(1, m)) 分钟"
        }
        if m == 0 {
            return "\(h) 小时"
        }
        if m == 30 {
            return "\(h).5 小时"
        }
        return "\(h) 小时 \(m) 分"
    }

    public var initialFormattedHM: String {
        String(format: "%02d:%02d", durationHours, durationMinutesPart)
    }

    public var initialFormattedHMS: String {
        String(format: "%02d:%02d:00", durationHours, durationMinutesPart)
    }

    public func isActivelyCounting(at now: Date = Date()) -> Bool {
        guard isRunning, let end = targetEndDate else { return false }
        return end > now
    }

    public func isFinished(at now: Date = Date()) -> Bool {
        guard isRunning, let end = targetEndDate else { return false }
        return end <= now
    }

    public func remainingSeconds(at now: Date = Date()) -> TimeInterval {
        guard isRunning, let end = targetEndDate else { return durationSeconds }
        return max(0, end.timeIntervalSince(now))
    }

    /// Progress fraction strictly from `0.0` (0% at start / idle) to `1.0` (100% when finished).
    public func progressFraction(at now: Date = Date()) -> Double {
        guard isRunning, let end = targetEndDate else { return 0.0 }
        if now >= end { return 1.0 }
        let span = max(1.0, startDate.map { end.timeIntervalSince($0) } ?? durationSeconds)
        let elapsed = startDate.map { now.timeIntervalSince($0) } ?? (span - max(0, end.timeIntervalSince(now)))
        return min(max(elapsed / span, 0.0), 1.0)
    }

    /// Integer completion percentage (`0` when idle, `0...99` while counting, `100` once finished).
    public func completionPercentInt(at now: Date = Date()) -> Int {
        guard isRunning, let end = targetEndDate else { return 0 }
        if now >= end { return 100 }
        return min(99, max(0, Int((progressFraction(at: now) * 100).rounded(.down))))
    }

    public func remainingFraction(at now: Date = Date()) -> Double {
        guard isRunning else { return 1.0 }
        return max(0.0, 1.0 - progressFraction(at: now))
    }

    public func formattedHM(at now: Date = Date()) -> String {
        let secs = Int(ceil(remainingSeconds(at: now)))
        let h = secs / 3600
        let m = (secs % 3600) / 60
        return String(format: "%02d:%02d", h, m)
    }

    public func formattedHMS(at now: Date = Date()) -> String {
        let secs = max(0, Int(remainingSeconds(at: now)))
        let h = secs / 3600
        let m = (secs % 3600) / 60
        let s = secs % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    public var endClockText: String? {
        guard let end = targetEndDate else { return nil }
        return Self.endClockFormatter.string(from: end)
    }
}

public struct DotTextBannerConfig: Codable, Equatable, Hashable, Sendable {
    public var text: String
    public var subtitle: String

    public init(text: String = "KIWI", subtitle: String = "STAY FOCUSED") {
        self.text = text
        self.subtitle = subtitle
    }
}

// MARK: - 8. Teenage Engineering / Braun Dot-Matrix Cassette & Focus Soundscape Models

public enum NowPlayingAudioSourceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case systemMusic = "systemMusic"
    case focusSoundscape = "focusSoundscape"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .systemMusic: return "系统音乐 (Apple Music)"
        case .focusSoundscape: return "内置专注声景"
        }
    }

    public var shortCode: String {
        switch self {
        case .systemMusic: return "MUSIC"
        case .focusSoundscape: return "FOCUS"
        }
    }
}

public enum NowPlayingDeckStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case dualReelCassette = "dualReelCassette"
    case spectrumColumns = "spectrumColumns"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dualReelCassette: return "双转轮点阵磁带"
        case .spectrumColumns: return "7行频谱柱矩阵"
        }
    }

    public var symbolName: String {
        switch self {
        case .dualReelCassette: return "recordingtape"
        case .spectrumColumns: return "waveform.badge.magnifyingglass"
        }
    }
}

public enum FocusSoundscapePreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case mechKeycaps = "mechKeycaps"
    case rainOnGlass = "rainOnGlass"
    case tapeWarmth = "tapeWarmth"
    case deepBrownNoise = "deepBrownNoise"
    case binauralGamma = "binauralGamma"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .mechKeycaps: return "机械键盘轴体音"
        case .rainOnGlass: return "极夜雨落玻璃"
        case .tapeWarmth: return "复古磁带暖底噪"
        case .deepBrownNoise: return "深空柔和棕噪"
        case .binauralGamma: return "40Hz 专注律动波"
        }
    }

    public var tapeCode: String {
        switch self {
        case .mechKeycaps: return "TAPE-01 · KEYCAPS"
        case .rainOnGlass: return "TAPE-02 · RAINFALL"
        case .tapeWarmth: return "TAPE-03 · CR-O2 90"
        case .deepBrownNoise: return "TAPE-04 · BROWNIAN"
        case .binauralGamma: return "TAPE-05 · 40HZ LAB"
        }
    }

    public var symbolName: String {
        switch self {
        case .mechKeycaps: return "keyboard.fill"
        case .rainOnGlass: return "cloud.rain.fill"
        case .tapeWarmth: return "recordingtape"
        case .deepBrownNoise: return "waveform.path"
        case .binauralGamma: return "headphones"
        }
    }

    /// Deterministic 12-band visual equalizer profile (1...7 rows) for 7-row dot-matrix spectrum rendering
    public var spectrumProfile: [Int] {
        switch self {
        case .mechKeycaps:    return [2, 5, 7, 4, 6, 7, 3, 6, 5, 4, 6, 2]
        case .rainOnGlass:    return [3, 4, 5, 6, 5, 7, 6, 5, 6, 4, 5, 3]
        case .tapeWarmth:     return [5, 6, 5, 4, 5, 4, 3, 4, 3, 2, 3, 2]
        case .deepBrownNoise: return [7, 7, 6, 5, 5, 4, 3, 3, 2, 2, 1, 1]
        case .binauralGamma:  return [2, 4, 6, 7, 6, 4, 4, 6, 7, 6, 4, 2]
        }
    }
}

public struct NowPlayingSnapshot: Codable, Equatable, Hashable, Sendable {
    public var sourceMode: NowPlayingAudioSourceMode
    public var deckStyle: NowPlayingDeckStyle
    public var trackTitle: String
    public var artistName: String
    public var albumTitle: String
    public var isSystemPlaying: Bool
    public var elapsedSeconds: Double
    public var durationSeconds: Double
    public var selectedSoundscape: FocusSoundscapePreset
    public var isSoundscapePlaying: Bool
    public var soundscapeVolume: Double
    public var syncSoundscapeWithWorkTimer: Bool
    public var reelPhaseStep: Int
    public var sampledAt: Date

    public init(
        sourceMode: NowPlayingAudioSourceMode = .systemMusic,
        deckStyle: NowPlayingDeckStyle = .dualReelCassette,
        trackTitle: String = "",
        artistName: String = "",
        albumTitle: String = "",
        isSystemPlaying: Bool = false,
        elapsedSeconds: Double = 0,
        durationSeconds: Double = 0,
        selectedSoundscape: FocusSoundscapePreset = .mechKeycaps,
        isSoundscapePlaying: Bool = false,
        soundscapeVolume: Double = 0.58,
        syncSoundscapeWithWorkTimer: Bool = true,
        reelPhaseStep: Int = 0,
        sampledAt: Date = .distantPast
    ) {
        self.sourceMode = sourceMode
        self.deckStyle = deckStyle
        self.trackTitle = trackTitle
        self.artistName = artistName
        self.albumTitle = albumTitle
        self.isSystemPlaying = isSystemPlaying
        self.elapsedSeconds = max(0, elapsedSeconds)
        self.durationSeconds = max(0, durationSeconds)
        self.selectedSoundscape = selectedSoundscape
        self.isSoundscapePlaying = isSoundscapePlaying
        self.soundscapeVolume = min(max(soundscapeVolume, 0.05), 1.0)
        self.syncSoundscapeWithWorkTimer = syncSoundscapeWithWorkTimer
        self.reelPhaseStep = reelPhaseStep
        self.sampledAt = sampledAt
    }

    private enum CodingKeys: String, CodingKey {
        case sourceMode, deckStyle, trackTitle, artistName, albumTitle
        case isSystemPlaying, elapsedSeconds, durationSeconds
        case selectedSoundscape, isSoundscapePlaying, soundscapeVolume
        case syncSoundscapeWithWorkTimer, reelPhaseStep, sampledAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sourceMode = try c.decodeIfPresent(NowPlayingAudioSourceMode.self, forKey: .sourceMode) ?? .systemMusic
        deckStyle = try c.decodeIfPresent(NowPlayingDeckStyle.self, forKey: .deckStyle) ?? .dualReelCassette
        trackTitle = try c.decodeIfPresent(String.self, forKey: .trackTitle) ?? ""
        artistName = try c.decodeIfPresent(String.self, forKey: .artistName) ?? ""
        albumTitle = try c.decodeIfPresent(String.self, forKey: .albumTitle) ?? ""
        isSystemPlaying = try c.decodeIfPresent(Bool.self, forKey: .isSystemPlaying) ?? false
        elapsedSeconds = max(0, try c.decodeIfPresent(Double.self, forKey: .elapsedSeconds) ?? 0)
        durationSeconds = max(0, try c.decodeIfPresent(Double.self, forKey: .durationSeconds) ?? 0)
        selectedSoundscape = try c.decodeIfPresent(FocusSoundscapePreset.self, forKey: .selectedSoundscape) ?? .mechKeycaps
        isSoundscapePlaying = try c.decodeIfPresent(Bool.self, forKey: .isSoundscapePlaying) ?? false
        soundscapeVolume = min(max(try c.decodeIfPresent(Double.self, forKey: .soundscapeVolume) ?? 0.58, 0.05), 1.0)
        syncSoundscapeWithWorkTimer = try c.decodeIfPresent(Bool.self, forKey: .syncSoundscapeWithWorkTimer) ?? true
        reelPhaseStep = try c.decodeIfPresent(Int.self, forKey: .reelPhaseStep) ?? 0
        sampledAt = try c.decodeIfPresent(Date.self, forKey: .sampledAt) ?? .distantPast
    }

    public var hasSystemTrack: Bool {
        !trackTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var effectiveIsPlaying: Bool {
        switch sourceMode {
        case .focusSoundscape:
            return isSoundscapePlaying
        case .systemMusic:
            return isSystemPlaying || (!hasSystemTrack && isSoundscapePlaying)
        }
    }

    public var effectiveShowsSoundscape: Bool {
        sourceMode == .focusSoundscape || (!hasSystemTrack && isSoundscapePlaying)
    }

    public var displayTitle: String {
        if effectiveShowsSoundscape {
            return selectedSoundscape.displayName
        }
        return hasSystemTrack ? trackTitle : "未在播放音乐"
    }

    public var displaySubtitle: String {
        if effectiveShowsSoundscape {
            return isSoundscapePlaying ? "\(selectedSoundscape.tapeCode) · 专注播放中" : "\(selectedSoundscape.tapeCode) · 待机"
        }
        if hasSystemTrack {
            let trimmedArtist = artistName.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmedArtist.isEmpty ? "SYSTEM AUDIO" : trimmedArtist
        }
        return "点按 ▶ 播放音乐或切换专注声景"
    }

    public var progressFraction: Double {
        if effectiveShowsSoundscape {
            return isSoundscapePlaying ? 0.62 : 0.35
        }
        guard durationSeconds > 1 else { return hasSystemTrack ? 0.35 : 0.0 }
        return min(max(elapsedSeconds / durationSeconds, 0.0), 1.0)
    }

    public var formattedTimeBadge: String {
        if effectiveShowsSoundscape {
            return isSoundscapePlaying ? "LIVE" : "IDLE"
        }
        guard durationSeconds > 1 else { return hasSystemTrack ? "PLAY" : "IDLE" }
        let cur = max(0, Int(elapsedSeconds.rounded()))
        return String(format: "%02d:%02d", cur / 60, cur % 60)
    }
}

// MARK: - 9. AI Subscription Pricing Ledger & Live Global Token Market Models

public enum AIPricingDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case officialTiers = "officialTiers"
    case tokenMarket = "tokenMarket"
    case mySubscriptions = "mySubscriptions"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .officialTiers: return "主流 AI 订阅官方行情"
        case .tokenMarket: return "全球模型 API 实时单价"
        case .mySubscriptions: return "我的 AI 月度订阅账本"
        }
    }

    public var shortLabel: String {
        switch self {
        case .officialTiers: return "订阅行情"
        case .tokenMarket: return "API单价"
        case .mySubscriptions: return "我的月供"
        }
    }
}

public enum SubscriptionBillingCycle: String, Codable, CaseIterable, Identifiable, Sendable {
    case monthly = "monthly"
    case yearly = "yearly"

    public var id: String { rawValue }

    public var labelCN: String {
        switch self {
        case .monthly: return "按月"
        case .yearly: return "包年折算"
        }
    }
}

public struct AISubscriptionTierItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var platform: AIQuotaPlatform
    public var tierName: String
    /// Price per month in `currency` (`"USD"` or `"CNY"`)
    public var monthlyPrice: Double
    public var currency: String
    public var quotaSummary: String
    public var isSubscribed: Bool
    public var billingCycle: SubscriptionBillingCycle

    public init(
        id: UUID = UUID(),
        platform: AIQuotaPlatform,
        tierName: String,
        monthlyPrice: Double,
        currency: String = "USD",
        quotaSummary: String,
        isSubscribed: Bool = false,
        billingCycle: SubscriptionBillingCycle = .monthly
    ) {
        self.id = id
        self.platform = platform
        self.tierName = tierName
        self.monthlyPrice = max(0, monthlyPrice)
        self.currency = currency.uppercased() == "CNY" ? "CNY" : "USD"
        self.quotaSummary = quotaSummary
        self.isSubscribed = isSubscribed
        self.billingCycle = billingCycle
    }

    public func priceInUSD(usdToCny: Double?) -> Double {
        if currency == "USD" { return monthlyPrice }
        let fx = (usdToCny ?? 0) > 1.0 ? (usdToCny ?? 7.2) : 7.2
        return monthlyPrice / fx
    }

    public func formattedPrice(preferCNY: Bool, usdToCny: Double?) -> String {
        if currency == "CNY" {
            if !preferCNY, let fx = usdToCny, fx > 1.0 {
                return AIQuotaAccount.formatMonetaryValue(monthlyPrice / fx, symbol: "$", compactCap: true)
            }
            return AIQuotaAccount.formatMonetaryValue(monthlyPrice, symbol: "¥", compactCap: true)
        }
        if preferCNY, let fx = usdToCny, fx > 1.0 {
            return AIQuotaAccount.formatMonetaryValue(monthlyPrice * fx, symbol: "¥", compactCap: true)
        }
        return AIQuotaAccount.formatMonetaryValue(monthlyPrice, symbol: "$", compactCap: true)
    }
}

public struct AITokenMarketQuote: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var shortName: String
    public var providerCode: String
    /// Real upstream USD price per 1,000,000 input tokens
    public var inputPerMillionUSD: Double
    /// Real upstream USD price per 1,000,000 output tokens
    public var outputPerMillionUSD: Double
    public var contextLengthK: Int

    public init(
        id: String,
        shortName: String,
        providerCode: String,
        inputPerMillionUSD: Double,
        outputPerMillionUSD: Double,
        contextLengthK: Int
    ) {
        self.id = id
        self.shortName = shortName
        self.providerCode = providerCode
        self.inputPerMillionUSD = max(0, inputPerMillionUSD)
        self.outputPerMillionUSD = max(0, outputPerMillionUSD)
        self.contextLengthK = max(0, contextLengthK)
    }

    public var formattedPairUSD: String {
        let inStr = Self.compactRate(inputPerMillionUSD)
        let outStr = Self.compactRate(outputPerMillionUSD)
        return "$\(inStr)/$\(outStr)"
    }

    public static func compactRate(_ v: Double) -> String {
        if v <= 0.001 { return "0" }
        if v < 1.0 { return String(format: "%.2f", v) }
        if abs(v.rounded() - v) < 0.01 { return String(format: "%.0f", v.rounded()) }
        return String(format: "%.2g", v)
    }
}

public struct AIPricingMarketSnapshot: Codable, Equatable, Sendable {
    public var displayMode: AIPricingDisplayMode
    public var preferCNYDisplay: Bool
    public var subscriptionTiers: [AISubscriptionTierItem]
    public var marketQuotes: [AITokenMarketQuote]
    public var usdToCnyRate: Double?
    public var fxSourceDate: String
    public var lastSyncedAt: Date
    public var lastSyncError: String

    public init(
        displayMode: AIPricingDisplayMode = .officialTiers,
        preferCNYDisplay: Bool = false,
        subscriptionTiers: [AISubscriptionTierItem] = Self.defaultOfficialSubscriptionTiers(),
        marketQuotes: [AITokenMarketQuote] = [],
        usdToCnyRate: Double? = nil,
        fxSourceDate: String = "",
        lastSyncedAt: Date = .distantPast,
        lastSyncError: String = ""
    ) {
        self.displayMode = displayMode
        self.preferCNYDisplay = preferCNYDisplay
        self.subscriptionTiers = subscriptionTiers
        self.marketQuotes = marketQuotes
        self.usdToCnyRate = usdToCnyRate
        self.fxSourceDate = fxSourceDate
        self.lastSyncedAt = lastSyncedAt
        self.lastSyncError = lastSyncError
    }

    private enum CodingKeys: String, CodingKey {
        case displayMode, preferCNYDisplay, subscriptionTiers, marketQuotes
        case usdToCnyRate, fxSourceDate, lastSyncedAt, lastSyncError
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        displayMode = try c.decodeIfPresent(AIPricingDisplayMode.self, forKey: .displayMode) ?? .officialTiers
        preferCNYDisplay = try c.decodeIfPresent(Bool.self, forKey: .preferCNYDisplay) ?? false
        subscriptionTiers = try c.decodeIfPresent([AISubscriptionTierItem].self, forKey: .subscriptionTiers) ?? Self.defaultOfficialSubscriptionTiers()
        marketQuotes = try c.decodeIfPresent([AITokenMarketQuote].self, forKey: .marketQuotes) ?? []
        usdToCnyRate = try c.decodeIfPresent(Double.self, forKey: .usdToCnyRate)
        fxSourceDate = try c.decodeIfPresent(String.self, forKey: .fxSourceDate) ?? ""
        lastSyncedAt = try c.decodeIfPresent(Date.self, forKey: .lastSyncedAt) ?? .distantPast
        lastSyncError = try c.decodeIfPresent(String.self, forKey: .lastSyncError) ?? ""
    }

    public var hasLiveFX: Bool {
        if let r = usdToCnyRate, r > 1.0 { return true }
        return false
    }

    public var hasLiveQuotes: Bool {
        !marketQuotes.isEmpty
    }

    public var subscribedItems: [AISubscriptionTierItem] {
        subscriptionTiers.filter(\.isSubscribed)
    }

    /// Total monthly spend across user-checked subscriptions in USD (when FX available or USD-only)
    public var totalSubscribedMonthlyUSD: Double {
        subscribedItems.reduce(0.0) { $0 + $1.priceInUSD(usdToCny: usdToCnyRate) }
    }

    public var formattedMonthlyBurnHeadline: String {
        guard !subscribedItems.isEmpty else {
            return preferCNYDisplay ? "¥0" : "$0"
        }
        if preferCNYDisplay, let fx = usdToCnyRate, fx > 1.0 {
            let totalCNY = subscribedItems.reduce(0.0) { acc, item in
                acc + (item.currency == "CNY" ? item.monthlyPrice : item.monthlyPrice * fx)
            }
            return AIQuotaAccount.formatMonetaryValue(totalCNY, symbol: "¥", compactCap: true)
        }
        return AIQuotaAccount.formatMonetaryValue(totalSubscribedMonthlyUSD, symbol: "$", compactCap: true)
    }

    public var formattedDailyAmortizedText: String {
        guard !subscribedItems.isEmpty else { return "未勾选已订套餐" }
        if preferCNYDisplay, let fx = usdToCnyRate, fx > 1.0 {
            let dailyCNY = subscribedItems.reduce(0.0) { acc, item in
                acc + (item.currency == "CNY" ? item.monthlyPrice : item.monthlyPrice * fx)
            } / 30.0
            return String(format: "日均 ¥%.1f", dailyCNY)
        }
        return String(format: "日均 $%.2f", totalSubscribedMonthlyUSD / 30.0)
    }

    /// Official published AI developer plan pricing tiers (user can toggle `isSubscribed` or edit prices)
    public static func defaultOfficialSubscriptionTiers() -> [AISubscriptionTierItem] {
        [
            AISubscriptionTierItem(
                platform: .claudeCode,
                tierName: "Claude Max 20x",
                monthlyPrice: 200,
                currency: "USD",
                quotaSummary: "Claude Code 重度 5H+7D 池"
            ),
            AISubscriptionTierItem(
                platform: .claudeCode,
                tierName: "Claude Max 5x",
                monthlyPrice: 100,
                currency: "USD",
                quotaSummary: "Claude Code 5倍扩容池"
            ),
            AISubscriptionTierItem(
                platform: .claudeCode,
                tierName: "Claude Pro",
                monthlyPrice: 20,
                currency: "USD",
                quotaSummary: "标准 5H 滚动窗口"
            ),
            AISubscriptionTierItem(
                platform: .codex,
                tierName: "ChatGPT Pro",
                monthlyPrice: 200,
                currency: "USD",
                quotaSummary: "Codex 高频工程配额"
            ),
            AISubscriptionTierItem(
                platform: .codex,
                tierName: "ChatGPT Plus",
                monthlyPrice: 20,
                currency: "USD",
                quotaSummary: "Codex CLI 基础窗口"
            ),
            AISubscriptionTierItem(
                platform: .cursor,
                tierName: "Cursor Ultra",
                monthlyPrice: 200,
                currency: "USD",
                quotaSummary: "20x 旗舰模型请求池"
            ),
            AISubscriptionTierItem(
                platform: .cursor,
                tierName: "Cursor Pro",
                monthlyPrice: 20,
                currency: "USD",
                quotaSummary: "每月快速请求配额"
            ),
            AISubscriptionTierItem(
                platform: .antigravity,
                tierName: "Google AI Pro",
                monthlyPrice: 19.99,
                currency: "USD",
                quotaSummary: "Gemini & AGY 标准订阅"
            ),
            AISubscriptionTierItem(
                platform: .antigravity,
                tierName: "Google AI Ultra",
                monthlyPrice: 249.99,
                currency: "USD",
                quotaSummary: "最高阶 Agent 配额池"
            )
        ]
    }
}

// MARK: - 10. iPhone Duo Full-Screen Desk HUD Cockpit Configuration (Flex / Tent / Book)

public enum DuoDeskHUDPosture: String, Codable, CaseIterable, Identifiable, Sendable {
    case tabletopFlex = "tabletopFlex"   // 90° L-Stand: Upper HUD + Lower Touch Macro Deck
    case tentMode = "tentMode"           // ∧ Tent Stand: Far-field Giant Readout + 180° Flip Option
    case bookMode = "bookMode"           // 📖 Open Book Stand: Left Time/Audio Leaf | Right AI/Market Leaf

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .tabletopFlex: return "90° 悬停模式"
        case .tentMode: return "帐篷模式"
        case .bookMode: return "书本模式"
        }
    }

    public var badgeCode: String {
        switch self {
        case .tabletopFlex: return "90° FLEX"
        case .tentMode: return "∧ TENT"
        case .bookMode: return "📖 BOOK"
        }
    }

    public var symbolName: String {
        switch self {
        case .tabletopFlex: return "laptopcomputer"
        case .tentMode: return "triangle.tophalf.filled"
        case .bookMode: return "book.pages.fill"
        }
    }
}

public enum DuoDeskHUDScene: String, Codable, CaseIterable, Identifiable, Sendable {
    case clockAndQuota = "clockAndQuota"
    case cassetteAndFocus = "cassetteAndFocus"
    case aiPricingTicker = "aiPricingTicker"
    case telemetryAndSchedule = "telemetryAndSchedule"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .clockAndQuota: return "时钟 & AI 额度"
        case .cassetteAndFocus: return "磁带 & 专注声景"
        case .aiPricingTicker: return "AI 订阅行情"
        case .telemetryAndSchedule: return "性能 & 日程"
        }
    }

    public var symbolName: String {
        switch self {
        case .clockAndQuota: return "cpu.fill"
        case .cassetteAndFocus: return "recordingtape"
        case .aiPricingTicker: return "chart.bar.xaxis"
        case .telemetryAndSchedule: return "gauge.with.dots.needle.67percent"
        }
    }
}

public struct DuoDeskHUDConfig: Codable, Equatable, Hashable, Sendable {
    public var posture: DuoDeskHUDPosture
    public var activeScene: DuoDeskHUDScene
    /// In Tent Mode (`∧`), allows flipping the screen 180° when the charging cable exits upward
    public var isTentInverted: Bool
    /// One-tap Braun / Nixie warm amber night-vision filter
    public var nightAmberMode: Bool
    /// Subtle ±2pt slow drift every minute to protect iPhone Duo OLED panels
    public var oledPixelShift: Bool
    public var statusSignText: String

    public static let statusSignPresets: [String] = [
        "DEEP WORK",
        "VIBE CODING",
        "IN MEETING",
        "COFFEE BREAK",
        "SHIP IT"
    ]

    public init(
        posture: DuoDeskHUDPosture = .tabletopFlex,
        activeScene: DuoDeskHUDScene = .clockAndQuota,
        isTentInverted: Bool = false,
        nightAmberMode: Bool = false,
        oledPixelShift: Bool = true,
        statusSignText: String = "DEEP WORK"
    ) {
        self.posture = posture
        self.activeScene = activeScene
        self.isTentInverted = isTentInverted
        self.nightAmberMode = nightAmberMode
        self.oledPixelShift = oledPixelShift
        self.statusSignText = statusSignText
    }
}

// MARK: - Color Hex Helper

public extension Color {
    init(kiwiHex hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (92, 225, 245)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}
