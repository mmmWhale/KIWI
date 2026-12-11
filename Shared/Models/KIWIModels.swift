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
    /// Optional explicit Universal Link (`https://...`) for iOS 18.1+ `OpenURLIntent` direct widget launch without waking KIWI.
    /// Set to `disabledUniversalLinkSentinel` ("disabled") to force fast URL-scheme relay even if a built-in Universal Link exists.
    public var universalLink: String
    public var symbolName: String
    public var tintHex: String
    public var category: String
    /// Downscaled 96x96 PNG/JPEG icon data from App Store lookup or local Photos picker
    public var customIconData: Data?
    /// True for pre-installed Apple iOS system apps so local scanning never wastes the 50-scheme query cap
    public var isSystemBuiltIn: Bool

    public static let disabledUniversalLinkSentinel = "disabled"

    public init(
        id: UUID = UUID(),
        name: String,
        urlScheme: String,
        bundleIdentifier: String = "",
        shortcutName: String = "",
        universalLink: String = "",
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
        self.universalLink = universalLink
        self.symbolName = symbolName
        self.tintHex = tintHex
        self.category = category
        self.customIconData = customIconData
        self.isSystemBuiltIn = isSystemBuiltIn
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, urlScheme, bundleIdentifier, shortcutName, universalLink
        case symbolName, tintHex, category, customIconData, isSystemBuiltIn
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        urlScheme = try c.decodeIfPresent(String.self, forKey: .urlScheme) ?? ""
        bundleIdentifier = try c.decodeIfPresent(String.self, forKey: .bundleIdentifier) ?? ""
        shortcutName = try c.decodeIfPresent(String.self, forKey: .shortcutName) ?? ""
        universalLink = try c.decodeIfPresent(String.self, forKey: .universalLink) ?? ""
        symbolName = try c.decodeIfPresent(String.self, forKey: .symbolName) ?? "app.fill"
        tintHex = try c.decodeIfPresent(String.self, forKey: .tintHex) ?? "#5CE1F5"
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "常用"
        customIconData = try c.decodeIfPresent(Data.self, forKey: .customIconData)
        isSystemBuiltIn = try c.decodeIfPresent(Bool.self, forKey: .isSystemBuiltIn) ?? false
    }

    public var isUniversalLinkExplicitlyDisabled: Bool {
        let normalized = universalLink.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized == Self.disabledUniversalLinkSentinel || normalized == "none"
    }

    /// Curated built-in Universal Links catalog for iOS 18.1+ zero-relay `OpenURLIntent` widget launches.
    /// ONLY includes apps whose real AASA (`apple-app-site-association`) natively claims the root/home or dedicated
    /// AppLink path (Apple native, Global social/media/AI/productivity, plus Feishu/DingTalk/Zhihu dedicated AppLink domains).
    /// Domestic CN consumer apps whose H5 homepages are excluded from AASA (Xiaohongshu, Douyin, Alipay, WeChat,
    /// Taobao, JD, Pinduoduo, Bilibili, Meituan, Eleme, NetEase Music, QQ Music, etc.) intentionally return `nil`
    /// so they reliably launch via native URL Scheme without ever falling back to Safari!
    public static func builtInUniversalLink(
        bundleIdentifier: String,
        urlScheme: String,
        name: String = ""
    ) -> String? {
        let trimmedScheme = urlScheme.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let bundle = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let schemeRoot: String = {
            if let range = trimmedScheme.range(of: "://") {
                return String(trimmedScheme[..<range.lowerBound])
            }
            return trimmedScheme
        }()
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // 1. Match by Bundle Identifier
        switch bundle {
        // 国内拥有独立专职唤端 AppLink 域名（AASA /* /client/* /page/*）的应用
        case "com.bytedance.ee.lark": return "https://applink.feishu.cn/client/chat/open"
        case "com.laiwang.dingtalk": return "https://applink.dingtalk.com/page/conversation"
        case "com.zhihu.ios": return "https://oia.zhihu.com/"
        // 苹果原生（系统级 Associated Domains 免唤醒直达）
        case "com.apple.maps": return "https://maps.apple.com/"
        case "com.apple.appstore": return "https://apps.apple.com/"
        case "com.apple.music": return "https://music.apple.com/"
        case "com.apple.podcasts": return "https://podcasts.apple.com/"
        case "com.apple.tv", "com.apple.tvwatchlist": return "https://tv.apple.com/"
        // 海外社交与通讯
        case "net.whatsapp.whatsapp": return "https://wa.me/"
        case "ph.telegra.telegraph": return "https://t.me/"
        case "com.atebits.tweetie2": return "https://x.com/home"
        case "com.burbn.instagram": return "https://www.instagram.com/"
        case "com.burbn.barcelona": return "https://www.threads.net/"
        case "com.facebook.facebook": return "https://www.facebook.com/"
        case "com.reddit.reddit": return "https://www.reddit.com/"
        case "com.hammerandchisel.discord": return "https://discord.com/channels/@me"
        case "com.tinyspeck.chatlyio": return "https://app.slack.com/client"
        case "jp.naver.line": return "https://line.me/R/"
        case "com.linkedin.linkedin": return "https://www.linkedin.com/feed/"
        // 海外影音与流媒体
        case "com.google.ios.youtube": return "https://www.youtube.com/"
        case "com.google.ios.youtubemusic": return "https://music.youtube.com/"
        case "com.spotify.client": return "https://open.spotify.com/"
        case "com.netflix.netflix": return "https://www.netflix.com/browse"
        case "com.zhiliaoapp.musically": return "https://www.tiktok.com/foryou"
        case "tv.twitch": return "https://www.twitch.tv/"
        // 效率、AI 与消费
        case "com.google.maps": return "https://www.google.com/maps"
        case "com.google.gmail": return "https://mail.google.com/mail/"
        case "com.google.drive": return "https://drive.google.com/drive/my-drive"
        case "com.google.gemini": return "https://gemini.google.com/app"
        case "notion.id": return "https://www.notion.so/"
        case "com.github.stormbreaker": return "https://github.com/"
        case "com.figma.mirror": return "https://www.figma.com/files/recent"
        case "com.openai.chat": return "https://chatgpt.com/"
        case "com.anthropic.claude": return "https://claude.ai/new"
        case "ai.perplexity.app": return "https://www.perplexity.ai/"
        case "ai.x.grokapp": return "https://grok.com/"
        case "com.amazon.amazon", "com.amazon.amazoncn", "com.amazon.mobile.shopping": return "https://www.amazon.com/"
        case "com.ubercab.uberclient": return "https://m.uber.com/"
        case "com.airbnb.app": return "https://www.airbnb.com/"
        default: break
        }

        // 2. Match by URL Scheme root
        switch schemeRoot {
        case "feishu": return "https://applink.feishu.cn/client/chat/open"
        case "dingtalk": return "https://applink.dingtalk.com/page/conversation"
        case "zhihu": return "https://oia.zhihu.com/"
        case "maps": return "https://maps.apple.com/"
        case "itms-apps": return "https://apps.apple.com/"
        case "music": return "https://music.apple.com/"
        case "podcasts": return "https://podcasts.apple.com/"
        case "videos": return "https://tv.apple.com/"
        case "whatsapp": return "https://wa.me/"
        case "tg": return "https://t.me/"
        case "twitter": return "https://x.com/home"
        case "instagram": return "https://www.instagram.com/"
        case "barcelona": return "https://www.threads.net/"
        case "fb": return "https://www.facebook.com/"
        case "reddit": return "https://www.reddit.com/"
        case "discord": return "https://discord.com/channels/@me"
        case "slack": return "https://app.slack.com/client"
        case "line": return "https://line.me/R/"
        case "linkedin": return "https://www.linkedin.com/feed/"
        case "youtube": return "https://www.youtube.com/"
        case "youtubemusic": return "https://music.youtube.com/"
        case "spotify": return "https://open.spotify.com/"
        case "nflx": return "https://www.netflix.com/browse"
        case "snssdk1233": return "https://www.tiktok.com/foryou"
        case "twitch": return "https://www.twitch.tv/"
        case "comgooglemaps": return "https://www.google.com/maps"
        case "googlegmail": return "https://mail.google.com/mail/"
        case "googledrive": return "https://drive.google.com/drive/my-drive"
        case "notion": return "https://www.notion.so/"
        case "github": return "https://github.com/"
        case "figma": return "https://www.figma.com/files/recent"
        case "chatgpt": return "https://chatgpt.com/"
        case "claude": return "https://claude.ai/new"
        case "perplexity": return "https://www.perplexity.ai/"
        case "grok": return "https://grok.com/"
        case "amazon": return "https://www.amazon.com/"
        case "uber": return "https://m.uber.com/"
        case "airbnb": return "https://www.airbnb.com/"
        default: break
        }

        // 3. Fallback match by normalized display name
        switch normalizedName {
        case "飞书", "lark": return "https://applink.feishu.cn/client/chat/open"
        case "钉钉": return "https://applink.dingtalk.com/page/conversation"
        case "知乎": return "https://oia.zhihu.com/"
        case "apple tv": return "https://tv.apple.com/"
        case "apple music": return "https://music.apple.com/"
        case "apple 地图": return "https://maps.apple.com/"
        case "播客": return "https://podcasts.apple.com/"
        case "app store": return "https://apps.apple.com/"
        case "whatsapp": return "https://wa.me/"
        case "telegram": return "https://t.me/"
        case "x", "twitter": return "https://x.com/home"
        case "instagram": return "https://www.instagram.com/"
        case "threads": return "https://www.threads.net/"
        case "facebook": return "https://www.facebook.com/"
        case "reddit": return "https://www.reddit.com/"
        case "discord": return "https://discord.com/channels/@me"
        case "slack": return "https://app.slack.com/client"
        case "line": return "https://line.me/R/"
        case "linkedin": return "https://www.linkedin.com/feed/"
        case "youtube": return "https://www.youtube.com/"
        case "spotify": return "https://open.spotify.com/"
        case "netflix": return "https://www.netflix.com/browse"
        case "tiktok": return "https://www.tiktok.com/foryou"
        case "twitch": return "https://www.twitch.tv/"
        case "google maps": return "https://www.google.com/maps"
        case "gmail": return "https://mail.google.com/mail/"
        case "google drive": return "https://drive.google.com/drive/my-drive"
        case "gemini": return "https://gemini.google.com/app"
        case "notion": return "https://www.notion.so/"
        case "github": return "https://github.com/"
        case "figma": return "https://www.figma.com/files/recent"
        case "chatgpt": return "https://chatgpt.com/"
        case "claude": return "https://claude.ai/new"
        case "perplexity": return "https://www.perplexity.ai/"
        case "grok": return "https://grok.com/"
        case "amazon": return "https://www.amazon.com/"
        case "uber": return "https://m.uber.com/"
        case "airbnb": return "https://www.airbnb.com/"
        default: return nil
        }
    }

    public var builtInUniversalLinkString: String? {
        Self.builtInUniversalLink(bundleIdentifier: bundleIdentifier, urlScheme: urlScheme, name: name)
    }

    /// True when `urlScheme` is empty or a bare root launcher like `youtube://` (preserving custom deep paths!).
    private var allowsBuiltInUniversalLink: Bool {
        let trimmed = urlScheme.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        guard let range = trimmed.range(of: "://") else { return false }
        let suffix = trimmed[range.upperBound...]
        return suffix.isEmpty || suffix == "/"
    }

    /// Resolved `https://` Universal Link for iOS 18.1+ `KIWILaunchUniversalLinkIntent` (`OpenURLIntent`),
    /// or `nil` to fall back cleanly to KIWI's dark-screen native URL-scheme launcher.
    public var resolvedUniversalLinkURL: URL? {
        if isUniversalLinkExplicitlyDisabled {
            return nil
        }
        let customTrimmed = universalLink.trimmingCharacters(in: .whitespacesAndNewlines)
        if !customTrimmed.isEmpty {
            if let customURL = URL(string: customTrimmed),
               customURL.scheme?.lowercased() == "https",
               let host = customURL.host, !host.isEmpty {
                return customURL
            }
            return nil
        }
        guard shortcutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              allowsBuiltInUniversalLink,
              let builtIn = builtInUniversalLinkString,
              let builtInURL = URL(string: builtIn) else {
            return nil
        }
        return builtInURL
    }

    /// True when this item has a configured direct URL scheme, Universal Link, or explicit user-created Shortcut name
    public var hasConfiguredLaunchTarget: Bool {
        !urlScheme.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !shortcutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        resolvedUniversalLinkURL != nil
    }

    /// Resolves direct URL scheme first, then explicit Apple Shortcuts launcher (`shortcuts://run-shortcut?name=...`),
    /// then custom Universal Link, falling back safely to KIWI's Folder configuration tab.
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
        if let universalURL = resolvedUniversalLinkURL {
            return universalURL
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
    public var useIndependentAccent: Bool
    public var customStyle: KIWIVisualStyle
    public var customAccent: KIWIAccentPreset
    public var backgroundOpacity: Double
    public var iconCornerRatio: Double
    public var showFolderHeader: Bool
    public var coloredGlyphs: Bool
    public var useDotMatrixFont: Bool
    /// When true, hides app icons and renders Shortcuts-style glass tiles with glowing dot-matrix app names only!
    public var textOnlyDotMatrix: Bool
    /// When true (default), iOS 18.1+ Home Screen widgets launch supported apps directly via `OpenURLIntent` (Universal Links)
    /// without waking KIWI, automatically falling back to KIWI's camouflaged zero-flash relay for scheme-only apps.
    public var preferUniversalLinks: Bool
    public var styleSchemaVersion: Int

    public init(
        useIndependentStyle: Bool = false,
        useIndependentAccent: Bool = false,
        customStyle: KIWIVisualStyle = .liquidGlass,
        customAccent: KIWIAccentPreset = .cyberCyan,
        backgroundOpacity: Double = 0.03,
        iconCornerRatio: Double = 0.24,
        showFolderHeader: Bool = true,
        coloredGlyphs: Bool = false,
        useDotMatrixFont: Bool = true,
        textOnlyDotMatrix: Bool = false,
        preferUniversalLinks: Bool = true,
        styleSchemaVersion: Int = FolderStyleSettings.currentStyleSchemaVersion
    ) {
        self.useIndependentStyle = useIndependentStyle
        self.useIndependentAccent = useIndependentAccent
        self.customStyle = customStyle
        self.customAccent = customAccent
        self.backgroundOpacity = backgroundOpacity
        self.iconCornerRatio = iconCornerRatio
        self.showFolderHeader = showFolderHeader
        self.coloredGlyphs = coloredGlyphs
        self.useDotMatrixFont = useDotMatrixFont
        self.textOnlyDotMatrix = textOnlyDotMatrix
        self.preferUniversalLinks = preferUniversalLinks
        self.styleSchemaVersion = styleSchemaVersion
    }

    private enum CodingKeys: String, CodingKey {
        case useIndependentStyle, useIndependentAccent, customStyle, customAccent, backgroundOpacity
        case iconCornerRatio, showFolderHeader, coloredGlyphs, useDotMatrixFont, textOnlyDotMatrix
        case preferUniversalLinks, styleSchemaVersion
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        useIndependentStyle = try c.decodeIfPresent(Bool.self, forKey: .useIndependentStyle) ?? false
        useIndependentAccent = try c.decodeIfPresent(Bool.self, forKey: .useIndependentAccent) ?? false
        customStyle = try c.decodeIfPresent(KIWIVisualStyle.self, forKey: .customStyle) ?? .liquidGlass
        customAccent = try c.decodeIfPresent(KIWIAccentPreset.self, forKey: .customAccent) ?? .cyberCyan
        backgroundOpacity = try c.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? 0.03
        iconCornerRatio = try c.decodeIfPresent(Double.self, forKey: .iconCornerRatio) ?? 0.24
        showFolderHeader = try c.decodeIfPresent(Bool.self, forKey: .showFolderHeader) ?? true
        textOnlyDotMatrix = try c.decodeIfPresent(Bool.self, forKey: .textOnlyDotMatrix) ?? false
        preferUniversalLinks = try c.decodeIfPresent(Bool.self, forKey: .preferUniversalLinks) ?? true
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
        if styleSettings.useIndependentAccent {
            custom.accent = styleSettings.customAccent
        }
        custom.glassOpacityLevel = styleSettings.backgroundOpacity
        return custom
    }

    /// Merges `RunSystemShortcutIntent` apps synced from the Home Screen widget's "Edit Widget" sheet
    /// into this folder using the exact same smart-hybrid / shortcuts-only rules as `KIWILargeFolderWidget`,
    /// returning the display folder, the set of app IDs backed by `RunSystemShortcutIntent`, and any
    /// widget-only synced items that aren't yet stored in `self.apps`.
    public func applyingSyncedShortcuts(
        _ syncedState: SyncedFolderShortcutState?,
        presetLibrary: [LauncherAppItem]
    ) -> (folder: LauncherFolder, syncedAppIDs: Set<UUID>, widgetOnlyItems: [SyncedSystemShortcutItem]) {
        guard let syncedState, !syncedState.items.isEmpty else {
            return (self, [], [])
        }

        if syncedState.modeRawValue == "shortcutsOnly" {
            var builtApps: [LauncherAppItem] = []
            var syncedIDs: Set<UUID> = []
            var usedIndices: Set<Int> = []
            var widgetOnly: [SyncedSystemShortcutItem] = []

            for item in syncedState.items {
                let candidates = KIWISystemShortcutNameMatcher.candidateNames(fromRawTitle: item.rawTitle, fallbackDisplayName: item.displayName)
                if let matchIdx = self.apps.indices.first(where: {
                    !usedIndices.contains($0) && KIWISystemShortcutNameMatcher.matchesApp(self.apps[$0], candidates: candidates)
                }) {
                    usedIndices.insert(matchIdx)
                    var matched = self.apps[matchIdx]
                    matched.id = KIWISystemShortcutNameMatcher.deterministicUUID(slotIndex: item.slotIndex, label: "\(matched.id.uuidString).\(item.slotIndex)")
                    builtApps.append(matched)
                    syncedIDs.insert(matched.id)
                } else {
                    let synthesized = KIWISystemShortcutNameMatcher.synthesizeAppItem(
                        slotIndex: item.slotIndex,
                        displayName: item.displayName,
                        rawTitle: item.rawTitle,
                        fallbackSymbolName: item.symbolName,
                        fallbackTintHex: item.tintHex,
                        presetLibrary: presetLibrary
                    )
                    builtApps.append(synthesized)
                    syncedIDs.insert(synthesized.id)
                    widgetOnly.append(item)
                }
            }

            var updated = self
            updated.apps = builtApps
            return (updated, syncedIDs, widgetOnly)
        } else {
            var workingApps = self.apps
            var syncedIDs: Set<UUID> = []
            var boundIndices: Set<Int> = []
            var unmatched: [SyncedSystemShortcutItem] = []

            for item in syncedState.items {
                let candidates = KIWISystemShortcutNameMatcher.candidateNames(fromRawTitle: item.rawTitle, fallbackDisplayName: item.displayName)
                if let matchIdx = workingApps.indices.first(where: {
                    !boundIndices.contains($0) && KIWISystemShortcutNameMatcher.matchesApp(workingApps[$0], candidates: candidates)
                }) {
                    boundIndices.insert(matchIdx)
                    syncedIDs.insert(workingApps[matchIdx].id)
                } else {
                    unmatched.append(item)
                }
            }

            if !unmatched.isEmpty {
                let maxVisible = max(1, self.gridLayout.maxItems)
                for item in unmatched {
                    let synthesized = KIWISystemShortcutNameMatcher.synthesizeAppItem(
                        slotIndex: item.slotIndex,
                        displayName: item.displayName,
                        rawTitle: item.rawTitle,
                        fallbackSymbolName: item.symbolName,
                        fallbackTintHex: item.tintHex,
                        presetLibrary: presetLibrary
                    )
                    syncedIDs.insert(synthesized.id)

                    if workingApps.count < maxVisible {
                        boundIndices.insert(workingApps.count)
                        workingApps.append(synthesized)
                    } else {
                        let visibleRange = 0..<min(workingApps.count, maxVisible)
                        let preferredReplaceIdx = visibleRange.first(where: { idx in
                            !boundIndices.contains(idx) && workingApps[idx].resolvedUniversalLinkURL == nil
                        }) ?? visibleRange.first(where: { idx in
                            !boundIndices.contains(idx)
                        })

                        if let replaceIdx = preferredReplaceIdx {
                            workingApps[replaceIdx] = synthesized
                            boundIndices.insert(replaceIdx)
                        } else {
                            workingApps.append(synthesized)
                        }
                    }
                }
            }

            var updated = self
            updated.apps = workingApps
            return (updated, syncedIDs, unmatched)
        }
    }
}

// MARK: - 6B. Cross-Process Synced iOS 27 `RunSystemShortcutIntent` Models & Shared Bilingual Matcher

public struct SyncedSystemShortcutItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var displayName: String
    public var rawTitle: String
    public var symbolName: String
    public var tintHex: String
    public var slotIndex: Int

    public init(
        id: String,
        displayName: String,
        rawTitle: String,
        symbolName: String = "bolt.horizontal.circle.fill",
        tintHex: String = "#5CE1F5",
        slotIndex: Int
    ) {
        self.id = id
        self.displayName = displayName
        self.rawTitle = rawTitle
        self.symbolName = symbolName
        self.tintHex = tintHex
        self.slotIndex = slotIndex
    }
}

public struct SyncedFolderShortcutState: Codable, Equatable, Hashable, Sendable {
    public var folderID: String
    public var modeRawValue: String
    public var items: [SyncedSystemShortcutItem]
    public var updatedAt: Date

    public init(
        folderID: String,
        modeRawValue: String,
        items: [SyncedSystemShortcutItem],
        updatedAt: Date = Date()
    ) {
        self.folderID = folderID
        self.modeRawValue = modeRawValue
        self.items = items
        self.updatedAt = updatedAt
    }
}

public enum KIWISystemShortcutNameMatcher {
    private static let bilingualAliasGroups: [[String]] = [
        ["微信", "wechat"],
        ["企业微信", "wecom", "wxwork"],
        ["支付宝", "alipay"],
        ["小红书", "rednote", "xiaohongshu"],
        ["抖音", "douyin"],
        ["哔哩哔哩", "b站", "bilibili"],
        ["淘宝", "taobao"],
        ["闲鱼", "goofish"],
        ["京东", "jd", "jdmobile"],
        ["拼多多", "pinduoduo", "pdd"],
        ["美团", "meituan"],
        ["饿了么", "eleme"],
        ["大众点评", "点评", "dianping"],
        ["招商银行", "招行", "cmb"],
        ["云闪付", "unionpay"],
        ["米家", "mi home", "mihome"],
        ["qq", "腾讯qq"],
        ["微博", "weibo"],
        ["知乎", "zhihu"],
        ["飞书", "lark", "feishu"],
        ["钉钉", "dingtalk"],
        ["腾讯会议", "voov meeting", "wemeet"],
        ["滴答清单", "ticktick"],
        ["wps office", "wps"],
        ["qq邮箱", "qq mail", "qqmail"],
        ["百度网盘", "baidu netdisk"],
        ["阿里云盘", "aliyun drive", "adrive"],
        ["夸克", "quark"],
        ["高德地图", "高德", "amap"],
        ["百度地图", "baidu maps"],
        ["滴滴出行", "滴滴", "didi"],
        ["铁路12306", "12306"],
        ["携程旅行", "携程", "ctrip", "trip.com"],
        ["网易云音乐", "网易云", "cloudmusic", "netease music"],
        ["qq音乐", "qq music", "qqmusic"],
        ["酷狗音乐", "酷狗", "kugou"],
        ["汽水音乐", "汽水", "soda music"],
        ["小宇宙", "xiaoyuzhou"],
        ["喜马拉雅", "ximalaya"],
        ["芒果 tv", "芒果tv", "mango tv"],
        ["腾讯视频", "tencent video"],
        ["爱奇艺", "iqiyi"],
        ["优酷", "youku"],
        ["快手", "kwai", "kuaishou"],
        ["剪映", "capcut"],
        ["豆瓣", "douban"],
        ["得物", "poizon", "dewu"],
        ["瑞幸咖啡", "瑞幸", "luckin coffee", "luckin"],
        ["instagram", "ins"],
        ["x", "twitter"],
        ["apple 地图", "地图", "maps", "apple maps"],
        ["系统设置", "设置", "settings"],
        ["相机", "camera"],
        ["照片", "相册", "photos"],
        ["快捷指令", "shortcuts"],
        ["备忘录", "notes"],
        ["日历", "calendar"],
        ["提醒事项", "reminders"],
        ["天气", "weather"],
        ["时钟", "clock"],
        ["电话", "phone"],
        ["信息", "短信", "messages"],
        ["邮件", "mail"],
        ["文件", "files"],
        ["播客", "podcasts"],
        ["图书", "books", "apple books"],
        ["健康", "health"],
        ["钱包", "wallet"],
        ["计算器", "calculator"],
        ["翻译", "translate"],
        ["无边记", "freeform"],
        ["语音备忘录", "voice memos"],
        ["查找", "find my", "findmy"],
        ["家庭", "home"]
    ]

    private static let aliasLookup: [String: Set<String>] = {
        var map: [String: Set<String>] = [:]
        for group in bilingualAliasGroups {
            let normalizedGroup = Set(group.map { normalizeToken($0) })
            for key in normalizedGroup {
                map[key, default: normalizedGroup].formUnion(normalizedGroup)
            }
        }
        return map
    }()

    public static func normalizeToken(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "　", with: " ")
    }

    public static func canonicalTokens(for raw: String) -> Set<String> {
        let norm = normalizeToken(raw)
        guard !norm.isEmpty else { return [] }
        let compact = norm.replacingOccurrences(of: " ", with: "")
        var tokens: Set<String> = [norm, compact]
        if let mapped = aliasLookup[norm] {
            tokens.formUnion(mapped)
        }
        if let mappedCompact = aliasLookup[compact] {
            tokens.formUnion(mappedCompact)
        }
        return tokens
    }

    private static let genericShortcutTitles: Set<String> = [
        "", "打开 app", "打开app", "打开应用", "open app", "open", "运行快捷指令", "run shortcut"
    ]

    public static func isGenericTitle(_ raw: String) -> Bool {
        genericShortcutTitles.contains(normalizeToken(raw))
    }

    public static func extractLabels(rawTitle: String, rawSubtitle: String = "") -> (cleaned: String, strippedCN: String?) {
        let trimmedTitle = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSubtitle = rawSubtitle.trimmingCharacters(in: .whitespacesAndNewlines)

        var base = trimmedTitle
        if isGenericTitle(trimmedTitle), !trimmedSubtitle.isEmpty {
            base = trimmedSubtitle
        }

        let quotedPrefixes = [
            "打开“", "打开「", "打开\"", "打开'", "打开 “", "打开 「", "打开 \"", "打开 '",
            "Open “", "Open \"", "Open '", "open “", "open \"", "open '"
        ]
        let trailingQuotes: [Character] = ["”", "」", "\"", "'"]
        for prefix in quotedPrefixes where base.hasPrefix(prefix) {
            var trimmed = String(base.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if let last = trimmed.last, trailingQuotes.contains(last) {
                trimmed.removeLast()
            }
            let finalTrimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
            if !finalTrimmed.isEmpty {
                return (finalTrimmed, nil)
            }
        }

        for spacePrefix in ["打开 ", "Open ", "open "] where base.hasPrefix(spacePrefix) {
            let trimmed = String(base.dropFirst(spacePrefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return (trimmed, nil)
            }
        }

        let finalBase = base.isEmpty ? "快捷直达" : base
        if finalBase.hasPrefix("打开"), finalBase.count > 2 {
            let stripped = String(finalBase.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !stripped.isEmpty {
                return (finalBase, stripped)
            }
        }
        return (finalBase, nil)
    }

    public static func candidateNames(fromRawTitle rawTitle: String, fallbackDisplayName: String) -> [String] {
        let (cleaned, strippedCN) = extractLabels(rawTitle: rawTitle)
        var list = [fallbackDisplayName, cleaned]
        if let strippedCN { list.append(strippedCN) }
        return list
    }

    public static func matchesApp(_ app: LauncherAppItem, candidates: [String]) -> Bool {
        let appTokens = canonicalTokens(for: app.name)
        guard !appTokens.isEmpty else { return false }
        for candidate in candidates {
            let candidateTokens = canonicalTokens(for: candidate)
            if !appTokens.isDisjoint(with: candidateTokens) {
                return true
            }
        }
        return false
    }

    public static func deterministicUUID(slotIndex: Int, label: String) -> UUID {
        let seed = "kiwi.sysshortcut.v1.\(slotIndex).\(normalizeToken(label))"
        var h1: UInt64 = 0xcbf29ce484222325
        var h2: UInt64 = 0x84222325cbf29ce4
        for byte in seed.utf8 {
            h1 ^= UInt64(byte)
            h1 &*= 0x100000001b3
            h2 ^= UInt64(byte ^ 0x5A)
            h2 &*= 0x100000001b3
        }
        var bytes: uuid_t = (
            UInt8((h1 >> 56) & 0xFF), UInt8((h1 >> 48) & 0xFF),
            UInt8((h1 >> 40) & 0xFF), UInt8((h1 >> 32) & 0xFF),
            UInt8((h1 >> 24) & 0xFF), UInt8((h1 >> 16) & 0xFF),
            UInt8(((h1 >> 8) & 0x0F) | 0x50), UInt8(h1 & 0xFF),
            UInt8(((h2 >> 56) & 0x3F) | 0x80), UInt8((h2 >> 48) & 0xFF),
            UInt8((h2 >> 40) & 0xFF), UInt8((h2 >> 32) & 0xFF),
            UInt8((h2 >> 24) & 0xFF), UInt8((h2 >> 16) & 0xFF),
            UInt8((h2 >> 8) & 0xFF), UInt8(h2 & 0xFF)
        )
        return withUnsafePointer(to: &bytes) { ptr in
            UUID(uuid: ptr.pointee)
        }
    }

    public static func synthesizeAppItem(
        slotIndex: Int,
        displayName: String,
        rawTitle: String,
        fallbackSymbolName: String = "bolt.horizontal.circle.fill",
        fallbackTintHex: String = "#5CE1F5",
        presetLibrary: [LauncherAppItem]
    ) -> LauncherAppItem {
        let candidates = candidateNames(fromRawTitle: rawTitle, fallbackDisplayName: displayName)
        if let preset = presetLibrary.first(where: { matchesApp($0, candidates: candidates) }) {
            var copy = preset
            copy.id = deterministicUUID(slotIndex: slotIndex, label: preset.name)
            return copy
        }
        return LauncherAppItem(
            id: deterministicUUID(slotIndex: slotIndex, label: displayName),
            name: displayName,
            urlScheme: "",
            bundleIdentifier: "",
            shortcutName: "",
            universalLink: LauncherAppItem.disabledUniversalLinkSentinel,
            symbolName: fallbackSymbolName,
            tintHex: fallbackTintHex,
            category: "快捷直达"
        )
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

public enum ThirdPartyMusicPlatform: String, Codable, CaseIterable, Identifiable, Sendable {
    case appleMusic = "appleMusic"
    case qqMusic = "qqMusic"
    case netease = "netease"
    case sodaMusic = "sodaMusic"
    case spotify = "spotify"
    case kugou = "kugou"
    case cosmos = "cosmos"
    case youtubeMusic = "youtubeMusic"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .appleMusic: return "Apple Music"
        case .qqMusic: return "QQ音乐"
        case .netease: return "网易云音乐"
        case .sodaMusic: return "汽水音乐"
        case .spotify: return "Spotify"
        case .kugou: return "酷狗音乐"
        case .cosmos: return "小宇宙"
        case .youtubeMusic: return "YouTube Music"
        }
    }

    public var shortBadge: String {
        switch self {
        case .appleMusic: return "MUSIC"
        case .qqMusic: return "QQ音乐"
        case .netease: return "网易云"
        case .sodaMusic: return "汽水音乐"
        case .spotify: return "SPOTIFY"
        case .kugou: return "酷狗"
        case .cosmos: return "小宇宙"
        case .youtubeMusic: return "YT MUSIC"
        }
    }

    public var urlScheme: String {
        switch self {
        case .appleMusic: return "music://"
        case .qqMusic: return "qqmusic://"
        case .netease: return "orpheus://"
        case .sodaMusic: return "luna://"
        case .spotify: return "spotify://"
        case .kugou: return "kugouURL://"
        case .cosmos: return "cosmos://"
        case .youtubeMusic: return "youtubemusic://"
        }
    }

    public var symbolName: String {
        switch self {
        case .appleMusic: return "music.note"
        case .qqMusic: return "music.note.list"
        case .netease: return "headphones"
        case .sodaMusic: return "waveform.circle.fill"
        case .spotify: return "waveform"
        case .kugou: return "music.mic"
        case .cosmos: return "dot.radiowaves.left.and.right"
        case .youtubeMusic: return "play.circle.fill"
        }
    }

    public var tintHex: String {
        switch self {
        case .appleMusic: return "#FB7185"
        case .qqMusic: return "#22C55E"
        case .netease: return "#EF4444"
        case .sodaMusic: return "#34D399"
        case .spotify: return "#22C55E"
        case .kugou: return "#38BDF8"
        case .cosmos: return "#818CF8"
        case .youtubeMusic: return "#EF4444"
        }
    }
}

public enum NowPlayingAudioSourceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case systemMusic = "systemMusic"
    case focusSoundscape = "focusSoundscape"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .systemMusic: return "外部音乐平台"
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

public struct NowPlayingLyricLine: Codable, Equatable, Hashable, Sendable {
    public var timeSeconds: Double
    public var text: String

    public init(timeSeconds: Double, text: String) {
        self.timeSeconds = max(0, timeSeconds)
        self.text = text
    }
}

public struct NowPlayingSnapshot: Codable, Equatable, Hashable, Sendable {
    public var sourceMode: NowPlayingAudioSourceMode
    public var deckStyle: NowPlayingDeckStyle
    public var preferredPlatform: ThirdPartyMusicPlatform
    public var trackTitle: String
    public var artistName: String
    public var albumTitle: String
    public var isSystemPlaying: Bool
    public var isOtherAppAudioPlaying: Bool
    public var isThirdPartyPausedByKIWI: Bool
    public var elapsedSeconds: Double
    public var durationSeconds: Double
    public var selectedSoundscape: FocusSoundscapePreset
    public var isSoundscapePlaying: Bool
    public var soundscapeVolume: Double
    public var syncSoundscapeWithWorkTimer: Bool
    public var thirdPartyPlayShortcutName: String
    public var thirdPartyNextShortcutName: String
    public var reelPhaseStep: Int
    public var sampledAt: Date
    public var currentLyricLine: String
    public var timedLyrics: [NowPlayingLyricLine]
    public var lyricsLines: [String]
    public var lyricsTrackKey: String

    public init(
        sourceMode: NowPlayingAudioSourceMode = .systemMusic,
        deckStyle: NowPlayingDeckStyle = .dualReelCassette,
        preferredPlatform: ThirdPartyMusicPlatform = .appleMusic,
        trackTitle: String = "",
        artistName: String = "",
        albumTitle: String = "",
        isSystemPlaying: Bool = false,
        isOtherAppAudioPlaying: Bool = false,
        isThirdPartyPausedByKIWI: Bool = false,
        elapsedSeconds: Double = 0,
        durationSeconds: Double = 0,
        selectedSoundscape: FocusSoundscapePreset = .mechKeycaps,
        isSoundscapePlaying: Bool = false,
        soundscapeVolume: Double = 0.58,
        syncSoundscapeWithWorkTimer: Bool = false,
        thirdPartyPlayShortcutName: String = "",
        thirdPartyNextShortcutName: String = "",
        reelPhaseStep: Int = 0,
        sampledAt: Date = .distantPast,
        currentLyricLine: String = "",
        timedLyrics: [NowPlayingLyricLine] = [],
        lyricsLines: [String] = [],
        lyricsTrackKey: String = ""
    ) {
        self.sourceMode = sourceMode
        self.deckStyle = deckStyle
        self.preferredPlatform = preferredPlatform
        self.trackTitle = trackTitle
        self.artistName = artistName
        self.albumTitle = albumTitle
        self.isSystemPlaying = isSystemPlaying
        self.isOtherAppAudioPlaying = isOtherAppAudioPlaying
        self.isThirdPartyPausedByKIWI = isThirdPartyPausedByKIWI
        self.elapsedSeconds = max(0, elapsedSeconds)
        self.durationSeconds = max(0, durationSeconds)
        self.selectedSoundscape = selectedSoundscape
        self.isSoundscapePlaying = isSoundscapePlaying
        self.soundscapeVolume = min(max(soundscapeVolume, 0.05), 1.0)
        self.syncSoundscapeWithWorkTimer = syncSoundscapeWithWorkTimer
        self.thirdPartyPlayShortcutName = thirdPartyPlayShortcutName
        self.thirdPartyNextShortcutName = thirdPartyNextShortcutName
        self.reelPhaseStep = reelPhaseStep
        self.sampledAt = sampledAt
        self.currentLyricLine = currentLyricLine
        self.timedLyrics = timedLyrics
        self.lyricsLines = lyricsLines
        self.lyricsTrackKey = lyricsTrackKey
    }

    private enum CodingKeys: String, CodingKey {
        case sourceMode, deckStyle, preferredPlatform, trackTitle, artistName, albumTitle
        case isSystemPlaying, isOtherAppAudioPlaying, isThirdPartyPausedByKIWI, elapsedSeconds, durationSeconds
        case selectedSoundscape, isSoundscapePlaying, soundscapeVolume
        case syncSoundscapeWithWorkTimer, thirdPartyPlayShortcutName, thirdPartyNextShortcutName
        case reelPhaseStep, sampledAt
        case currentLyricLine, timedLyrics, lyricsLines, lyricsTrackKey
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sourceMode = try c.decodeIfPresent(NowPlayingAudioSourceMode.self, forKey: .sourceMode) ?? .systemMusic
        deckStyle = try c.decodeIfPresent(NowPlayingDeckStyle.self, forKey: .deckStyle) ?? .dualReelCassette
        preferredPlatform = try c.decodeIfPresent(ThirdPartyMusicPlatform.self, forKey: .preferredPlatform) ?? .appleMusic
        trackTitle = try c.decodeIfPresent(String.self, forKey: .trackTitle) ?? ""
        artistName = try c.decodeIfPresent(String.self, forKey: .artistName) ?? ""
        albumTitle = try c.decodeIfPresent(String.self, forKey: .albumTitle) ?? ""
        isSystemPlaying = try c.decodeIfPresent(Bool.self, forKey: .isSystemPlaying) ?? false
        isOtherAppAudioPlaying = try c.decodeIfPresent(Bool.self, forKey: .isOtherAppAudioPlaying) ?? false
        isThirdPartyPausedByKIWI = try c.decodeIfPresent(Bool.self, forKey: .isThirdPartyPausedByKIWI) ?? false
        elapsedSeconds = max(0, try c.decodeIfPresent(Double.self, forKey: .elapsedSeconds) ?? 0)
        durationSeconds = max(0, try c.decodeIfPresent(Double.self, forKey: .durationSeconds) ?? 0)
        selectedSoundscape = try c.decodeIfPresent(FocusSoundscapePreset.self, forKey: .selectedSoundscape) ?? .mechKeycaps
        isSoundscapePlaying = try c.decodeIfPresent(Bool.self, forKey: .isSoundscapePlaying) ?? false
        soundscapeVolume = min(max(try c.decodeIfPresent(Double.self, forKey: .soundscapeVolume) ?? 0.58, 0.05), 1.0)
        syncSoundscapeWithWorkTimer = try c.decodeIfPresent(Bool.self, forKey: .syncSoundscapeWithWorkTimer) ?? false
        thirdPartyPlayShortcutName = try c.decodeIfPresent(String.self, forKey: .thirdPartyPlayShortcutName) ?? ""
        thirdPartyNextShortcutName = try c.decodeIfPresent(String.self, forKey: .thirdPartyNextShortcutName) ?? ""
        reelPhaseStep = try c.decodeIfPresent(Int.self, forKey: .reelPhaseStep) ?? 0
        sampledAt = try c.decodeIfPresent(Date.self, forKey: .sampledAt) ?? .distantPast
        currentLyricLine = try c.decodeIfPresent(String.self, forKey: .currentLyricLine) ?? ""
        timedLyrics = try c.decodeIfPresent([NowPlayingLyricLine].self, forKey: .timedLyrics) ?? []
        lyricsLines = try c.decodeIfPresent([String].self, forKey: .lyricsLines) ?? []
        lyricsTrackKey = try c.decodeIfPresent(String.self, forKey: .lyricsTrackKey) ?? ""
    }

    public static func normalizedLyricsKey(title: String, artist: String) -> String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let a = artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !t.isEmpty else { return "" }
        return a.isEmpty ? t : "\(t)|\(a)"
    }

    public var expectedLyricsTrackKey: String {
        Self.normalizedLyricsKey(title: trackTitle, artist: artistName)
    }

    public func estimatedElapsedSeconds(at date: Date = Date()) -> Double {
        var current = max(0, elapsedSeconds)
        if isSystemPlaying && sampledAt > .distantPast {
            let delta = date.timeIntervalSince(sampledAt)
            if delta > 0 && delta < 3600 {
                current += delta
            }
        }
        if durationSeconds > 1 {
            return min(current, durationSeconds)
        }
        return current
    }

    public var hasResolvedLyrics: Bool {
        !timedLyrics.isEmpty || !lyricsLines.isEmpty || !currentLyricLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func displayLyricContext(at date: Date = Date()) -> (previous: String?, current: String, next: String?) {
        if effectiveShowsSoundscape {
            switch selectedSoundscape {
            case .mechKeycaps:
                return (nil, "清脆轴体节律 · 沉浸专注打字中", "轻触上下曲切换白噪音场景")
            case .rainOnGlass:
                return (nil, "极夜细雨轻敲玻璃 · 柔和环境底噪", "轻触上下曲切换白噪音场景")
            case .tapeWarmth:
                return (nil, "复古模拟磁带暖底噪 · 舒缓沉浸", "轻触上下曲切换白噪音场景")
            case .deepBrownNoise:
                return (nil, "深空柔和棕噪 · 隔绝外界干扰", "轻触上下曲切换白噪音场景")
            case .binauralGamma:
                return (nil, "40Hz 专注律动波 · 深度心流频段", "轻触上下曲切换白噪音场景")
            }
        }

        if !timedLyrics.isEmpty {
            let target = estimatedElapsedSeconds(at: date) + 0.35
            var activeIdx = 0
            for idx in timedLyrics.indices {
                if timedLyrics[idx].timeSeconds <= target {
                    activeIdx = idx
                } else {
                    break
                }
            }
            let prev = activeIdx > 0 ? timedLyrics[activeIdx - 1].text : nil
            let cur = timedLyrics[activeIdx].text
            let next = (activeIdx + 1 < timedLyrics.count) ? timedLyrics[activeIdx + 1].text : nil
            return (prev, cur, next)
        }

        if !lyricsLines.isEmpty {
            let ratio = durationSeconds > 1 ? min(max(estimatedElapsedSeconds(at: date) / durationSeconds, 0.0), 0.999) : 0.0
            let idx = min(lyricsLines.count - 1, max(0, Int((ratio * Double(lyricsLines.count)).rounded(.down))))
            let prev = idx > 0 ? lyricsLines[idx - 1] : nil
            let cur = lyricsLines[idx]
            let next = (idx + 1 < lyricsLines.count) ? lyricsLines[idx + 1] : nil
            return (prev, cur, next)
        }

        let trimmedSingle = currentLyricLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSingle.isEmpty {
            return (nil, trimmedSingle, nil)
        }

        if hasSystemTrack {
            return (nil, isSystemPlaying ? "暂无同步歌词 · 正在聆听" : "已暂停 · 点按继续播放", nil)
        }
        if isOtherAppAudioPlaying {
            return (nil, "外部音乐播放中 · 暂不支持读取第三方歌词", nil)
        }
        return (nil, "播放 Apple Music 自动显示歌词", nil)
    }

    public func displayLyricLine(at date: Date = Date()) -> String {
        displayLyricContext(at: date).current
    }

    public var isThirdPartyPlatform: Bool {
        preferredPlatform != .appleMusic
    }

    public var hasSystemTrack: Bool {
        !trackTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var isAutoThirdPartyAudioActive: Bool {
        sourceMode == .systemMusic && !hasSystemTrack && (isOtherAppAudioPlaying || isThirdPartyPausedByKIWI)
    }

    public var effectiveIsPlaying: Bool {
        switch sourceMode {
        case .focusSoundscape:
            return isSoundscapePlaying
        case .systemMusic:
            return isSystemPlaying || isOtherAppAudioPlaying
        }
    }

    public var effectiveShowsSoundscape: Bool {
        sourceMode == .focusSoundscape
    }

    public var displayTitle: String {
        if effectiveShowsSoundscape {
            return selectedSoundscape.displayName
        }
        if hasSystemTrack {
            return trackTitle
        }
        if isOtherAppAudioPlaying {
            return isThirdPartyPlatform ? "\(preferredPlatform.displayName) · 正在播放" : "第三方音频 · 正在播放"
        }
        if isThirdPartyPausedByKIWI {
            return isThirdPartyPlatform ? "\(preferredPlatform.displayName) · 已暂停" : "第三方音频 · 已暂停"
        }
        return "等待播放音乐"
    }

    public var displaySubtitle: String {
        if effectiveShowsSoundscape {
            return isSoundscapePlaying ? "\(selectedSoundscape.tapeCode) · 专注播放中" : "\(selectedSoundscape.tapeCode) · 待机"
        }
        if hasSystemTrack {
            let trimmedArtist = artistName.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmedArtist.isEmpty ? "Apple Music" : trimmedArtist
        }
        if isOtherAppAudioPlaying {
            return "已自动适配当前媒体 · 点按即可暂停"
        }
        if isThirdPartyPausedByKIWI {
            return "已暂停外部媒体 · 点按继续播放"
        }
        return "自动适配第三方音乐与 Apple Music"
    }

    public var progressFraction: Double {
        if effectiveShowsSoundscape {
            return isSoundscapePlaying ? 0.62 : 0.35
        }
        if durationSeconds > 1 {
            return min(max(elapsedSeconds / durationSeconds, 0.0), 1.0)
        }
        if isOtherAppAudioPlaying {
            return 0.56
        }
        if isThirdPartyPausedByKIWI {
            return 0.42
        }
        return hasSystemTrack ? 0.35 : 0.0
    }

    public var formattedTimeBadge: String {
        if effectiveShowsSoundscape {
            return isSoundscapePlaying ? "LIVE" : "IDLE"
        }
        if durationSeconds > 1 {
            let cur = max(0, Int(elapsedSeconds.rounded()))
            return String(format: "%02d:%02d", cur / 60, cur % 60)
        }
        if isOtherAppAudioPlaying {
            return "LIVE"
        }
        if isThirdPartyPausedByKIWI {
            return "PAUSED"
        }
        return hasSystemTrack ? "PLAY" : "AUTO"
    }

    /// Builds a WidgetKit-safe zero-flash relay URL for third-party music apps or optional Apple Shortcuts media control.
    public func thirdPartyRelayURL(shortcutName: String = "", platformOverride: ThirdPartyMusicPlatform? = nil) -> URL {
        let targetPlatform = platformOverride ?? preferredPlatform
        let trimmedShortcut = shortcutName.trimmingCharacters(in: .whitespacesAndNewlines)
        let directString: String
        if !trimmedShortcut.isEmpty,
           let encodedName = trimmedShortcut.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            directString = "shortcuts://run-shortcut?name=\(encodedName)"
        } else {
            directString = targetPlatform.urlScheme
        }
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        if let encoded = directString.addingPercentEncoding(withAllowedCharacters: unreserved),
           let relay = URL(string: "kiwi://launch?target=\(encoded)") {
            return relay
        }
        return URL(string: "kiwi://open?tab=studio&action=musicCassette")!
    }
}

// MARK: - 9. Regional AI Subscription Pricing, Unified FX Conversion & X Quota Reset News Models

public enum AIPricingDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case officialTiers = "officialTiers"
    case quotaNews = "quotaNews"
    case tokenMarket = "tokenMarket"
    case mySubscriptions = "mySubscriptions"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .officialTiers: return "各区 AI 订阅行情"
        case .quotaNews: return "X 额度重置与快讯"
        case .tokenMarket: return "全球模型 API 单价"
        case .mySubscriptions: return "我的 AI 月供账本"
        }
    }

    public var shortLabel: String {
        switch self {
        case .officialTiers: return "各区订阅"
        case .quotaNews: return "重置快讯"
        case .tokenMarket: return "API单价"
        case .mySubscriptions: return "我的月供"
        }
    }
}

public enum AIPricingRegion: String, Codable, CaseIterable, Identifiable, Sendable {
    case us = "US"
    case tr = "TR"
    case jp = "JP"
    case hk = "HK"
    case ng = "NG"
    case gb = "GB"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .us: return "美区"
        case .tr: return "土耳其区"
        case .jp: return "日区"
        case .hk: return "港区"
        case .ng: return "尼日利亚区"
        case .gb: return "英区"
        }
    }

    public var shortName: String {
        switch self {
        case .us: return "美区"
        case .tr: return "土区"
        case .jp: return "日区"
        case .hk: return "港区"
        case .ng: return "尼区"
        case .gb: return "英区"
        }
    }

    public var flag: String {
        switch self {
        case .us: return "🇺🇸"
        case .tr: return "🇹🇷"
        case .jp: return "🇯🇵"
        case .hk: return "🇭🇰"
        case .ng: return "🇳🇬"
        case .gb: return "🇬🇧"
        }
    }

    public var currencyCode: String {
        switch self {
        case .us: return "USD"
        case .tr: return "TRY"
        case .jp: return "JPY"
        case .hk: return "HKD"
        case .ng: return "NGN"
        case .gb: return "GBP"
        }
    }

    public var currencySymbol: String {
        switch self {
        case .us: return "$"
        case .tr: return "₺"
        case .jp: return "JP¥"
        case .hk: return "HK$"
        case .ng: return "₦"
        case .gb: return "£"
        }
    }
}

public enum AIPricingUnifiedCurrency: String, Codable, CaseIterable, Identifiable, Sendable {
    case cny = "CNY"
    case usd = "USD"
    case hkd = "HKD"
    case jpy = "JPY"

    public var id: String { rawValue }

    public var symbol: String {
        switch self {
        case .cny: return "¥"
        case .usd: return "$"
        case .hkd: return "HK$"
        case .jpy: return "JP¥"
        }
    }

    public var shortBadge: String {
        switch self {
        case .cny: return "CNY ¥"
        case .usd: return "USD $"
        case .hkd: return "HKD"
        case .jpy: return "JPY"
        }
    }

    public var displayName: String {
        switch self {
        case .cny: return "人民币 ¥"
        case .usd: return "美元 $"
        case .hkd: return "港币 HK$"
        case .jpy: return "日元 JP¥"
        }
    }
}

public struct AIRegionalSubscriptionItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var serviceName: String
    public var platform: AIQuotaPlatform
    public var region: AIPricingRegion
    public var localPrice: Double
    public var previousLocalPrice: Double?
    public var channelNote: String

    public init(
        id: UUID = UUID(),
        serviceName: String,
        platform: AIQuotaPlatform,
        region: AIPricingRegion,
        localPrice: Double,
        previousLocalPrice: Double? = nil,
        channelNote: String = ""
    ) {
        self.id = id
        self.serviceName = serviceName
        self.platform = platform
        self.region = region
        self.localPrice = max(0, localPrice)
        self.previousLocalPrice = previousLocalPrice
        self.channelNote = channelNote
    }

    public var formattedLocalPrice: String {
        let sym = region.currencySymbol
        if region == .jp || region == .ng || localPrice >= 1000 {
            return String(format: "%@%.0f", sym, localPrice.rounded())
        }
        if abs(localPrice.rounded() - localPrice) < 0.005 {
            return String(format: "%@%.0f", sym, localPrice.rounded())
        }
        return String(format: "%@%.2f", sym, localPrice)
    }

    public var isUltraTier: Bool {
        let low = serviceName.lowercased()
        return low.contains("ultra") || low.contains("max 20x") || low.contains("pro 200")
    }
}

public enum AINewsCategory: String, Codable, CaseIterable, Sendable {
    case quotaReset = "quotaReset"
    case quotaResetCompleted = "quotaResetCompleted"
    case pricingUpdate = "pricingUpdate"
    case serviceStatus = "serviceStatus"
    case industryNews = "industryNews"
    case officialX = "officialX"
    /// Legacy persisted case retained strictly for backward-compatible JSON decoding; always mapped to `.industryNews`.
    case resetRule = "resetRule"

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let raw = (try? c.decode(String.self)) ?? ""
        if raw == "resetRule" {
            self = .industryNews
        } else {
            self = AINewsCategory(rawValue: raw) ?? .industryNews
        }
    }

    public var badgeText: String {
        switch self {
        case .quotaReset: return "额度重置预告"
        case .quotaResetCompleted: return "已重置记录"
        case .pricingUpdate: return "价格动态"
        case .serviceStatus: return "服务状态"
        case .industryNews, .resetRule: return "行业资讯"
        case .officialX: return "X 推文动态"
        }
    }

    public var shortWidgetCode: String {
        switch self {
        case .quotaReset: return "预告"
        case .quotaResetCompleted: return "已重"
        case .pricingUpdate: return "调价"
        case .serviceStatus: return "状态"
        case .industryNews, .resetRule: return "资讯"
        case .officialX: return "推文"
        }
    }

    public var tintHex: String {
        switch self {
        case .quotaReset: return "#34D399"
        case .quotaResetCompleted: return "#38BDF8"
        case .pricingUpdate: return "#FBBF24"
        case .serviceStatus: return "#FB923C"
        case .industryNews, .resetRule: return "#60A5FA"
        case .officialX: return "#5CE1F5"
        }
    }

    public var isResetCategory: Bool {
        self == .quotaReset || self == .quotaResetCompleted
    }
}

public enum AINewsSourceKind: String, Codable, CaseIterable, Sendable {
    case tweet = "tweet"
    case news = "news"

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let raw = (try? c.decode(String.self)) ?? ""
        self = AINewsSourceKind(rawValue: raw) ?? .news
    }

    public var labelCN: String {
        switch self {
        case .tweet: return "推文"
        case .news: return "新闻"
        }
    }
}

public struct AIMarketNewsItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var summary: String
    public var authorHandle: String
    public var category: AINewsCategory
    public var publishedLabel: String
    public var publishedAt: Date?
    public var sourceKind: AINewsSourceKind
    public var sourceURL: String
    public var isResetHighlight: Bool

    public init(
        id: String = UUID().uuidString,
        title: String,
        summary: String,
        authorHandle: String,
        category: AINewsCategory,
        publishedLabel: String,
        publishedAt: Date? = nil,
        sourceKind: AINewsSourceKind? = nil,
        sourceURL: String,
        isResetHighlight: Bool = false
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.authorHandle = authorHandle
        self.category = category
        self.publishedLabel = publishedLabel
        self.publishedAt = publishedAt
        self.sourceKind = sourceKind ?? Self.inferSourceKind(id: id, publishedLabel: publishedLabel, sourceURL: sourceURL)
        self.sourceURL = sourceURL
        self.isResetHighlight = isResetHighlight
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, summary, authorHandle, category, publishedLabel, publishedAt, sourceKind, sourceURL, isResetHighlight
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        title = try c.decode(String.self, forKey: .title)
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        authorHandle = try c.decodeIfPresent(String.self, forKey: .authorHandle) ?? "@AIWire"
        category = try c.decodeIfPresent(AINewsCategory.self, forKey: .category) ?? .officialX
        publishedLabel = try c.decodeIfPresent(String.self, forKey: .publishedLabel) ?? ""
        publishedAt = try c.decodeIfPresent(Date.self, forKey: .publishedAt)
        sourceURL = try c.decodeIfPresent(String.self, forKey: .sourceURL) ?? ""
        isResetHighlight = try c.decodeIfPresent(Bool.self, forKey: .isResetHighlight) ?? false
        if let explicitKind = try c.decodeIfPresent(AINewsSourceKind.self, forKey: .sourceKind) {
            sourceKind = explicitKind
        } else {
            sourceKind = Self.inferSourceKind(id: id, publishedLabel: publishedLabel, sourceURL: sourceURL)
        }
    }

    public static func inferSourceKind(id: String, publishedLabel: String, sourceURL: String) -> AINewsSourceKind {
        let lowerID = id.lowercased()
        let lowerLabel = publishedLabel.lowercased()
        let lowerURL = sourceURL.lowercased()
        if lowerID.hasPrefix("x-")
            || lowerID.contains("mohansolo")
            || lowerID.contains("tibo")
            || lowerLabel.hasPrefix("x ")
            || lowerLabel.hasPrefix("x·")
            || lowerLabel.contains("推文")
            || lowerURL.contains("x.com/")
            || lowerURL.contains("twitter.com/") {
            return .tweet
        }
        return .news
    }

    private static let fullDateTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "MM-dd HH:mm"
        return df
    }()

    private static let shortTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "HH:mm"
        return df
    }()

    private static let shortDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "MM-dd"
        return df
    }()

    /// Identifies legacy static reset-rule filler cards that should be purged during migration/filtering.
    public static func isLegacyResetRuleFiller(
        id: String,
        title: String,
        summary: String,
        publishedLabel: String
    ) -> Bool {
        let legacyIDs: Set<String> = [
            "x-openai-codex-reset",
            "x-gemini-agy-quota",
            "x-gemini-mohansolo-reset",
            "x-codex-tibo-reset",
            "x-claude-reset-window",
            "x-cursor-quota-cycle",
            "x-regional-fx-alert",
            "v2-gemini-mohansolo-reset",
            "v2-codex-tibo-reset",
            "v2-claude-reset-window",
            "v2-cursor-quota-cycle",
            "v2-news-reset-digest",
            "v3-gemini-mohansolo-reset",
            "v3-codex-tibo-reset",
            "v3-claude-reset-window",
            "v3-cursor-quota-cycle",
            "v3-news-reset-digest"
        ]
        if legacyIDs.contains(id) || id.hasPrefix("v2-") || id.hasPrefix("v3-") {
            return true
        }
        let hay = (title + " " + summary + " " + publishedLabel).lowercased()
        let ruleFillers = ["重置机制", "重置规则", "重置窗口说明", "规则说明", "聚合说明", "机制说明"]
        return ruleFillers.contains(where: { hay.contains($0) })
    }

    public var isLegacyResetRuleItem: Bool {
        Self.isLegacyResetRuleFiller(id: id, title: title, summary: summary, publishedLabel: publishedLabel)
    }

    /// Strictly checks whether a news item / tweet describes a genuine AI quota reset event
    /// (preventing generic pricing, model release, rate-limit, or outage articles from being mislabeled as "已重置记录").
    public static func isGenuineQuotaResetContent(title: String, summary: String) -> Bool {
        let hay = (title + " " + summary).lowercased()

        // Exclude non-AI technical/account resets
        let excludedResetContexts = [
            "password reset", "reset password", "factory reset", "hard reset",
            "git reset", "browser reset", "network reset", "device reset",
            "重置密码", "恢复出厂", "重设密码"
        ]
        if excludedResetContexts.contains(where: { hay.contains($0) }) {
            return false
        }

        // High-precision quota reset / refill event phrases
        let explicitResetPhrases = [
            "quota reset", "quotas reset", "global reset", "banked reset", "banked resets",
            "limits reset", "limit reset", "rate limit reset", "rate-limit reset", "usage reset",
            "usage limits reset", "usage limit reset",
            "reset your quota", "reset everyone", "reset all quota", "reset all usage", "reset all limits",
            "resetting quota", "resetting limits", "resetting usage",
            "we reset", "we've reset", "we have reset", "just reset", "already reset",
            "was reset", "were reset", "has been reset", "have been reset",
            "will reset", "next reset", "scheduled reset", "planned reset",
            "reset completed", "reset is live", "reset done", "got reset",
            "quota refill", "quotas refilled", "credits refilled", "usage refilled", "been refilled", "just refilled",
            "额度重置", "配额重置", "重置额度", "重置配额", "全量重置", "全局重置",
            "已重置", "已经重置", "刚刚重置", "已完成重置", "完成重置", "此前重置",
            "即将重置", "计划重置", "重置预告", "预计重置", "将重置", "明日重置", "今晚重置",
            "额度回血", "配额回血", "已回血", "全量回血"
        ]
        if explicitResetPhrases.contains(where: { hay.contains($0) }) {
            return true
        }

        // Secondary check: word-boundary "reset" / "重置" paired with explicit quota-window context
        let hasResetToken = hay.range(of: #"\b(reset|resets|resetting|refill|refilled)\b"#, options: .regularExpression) != nil
            || hay.contains("重置")
        guard hasResetToken else { return false }

        let quotaContextTerms = [
            "quota", "rate limit", "rate-limit", "usage limit", "allowance", "banked",
            "weekly limit", "5h", "5-hour", "5 hour", "fast request", "credits",
            "额度", "配额", "限额", "次数", "回血"
        ]
        return quotaContextTerms.contains(where: { hay.contains($0) })
    }

    /// Accurately categorizes non-reset AI items into Pricing Update, Service Status, X Tweet, or Industry News.
    public static func classifyNonResetCategory(
        title: String,
        summary: String,
        sourceKind: AINewsSourceKind
    ) -> AINewsCategory {
        let hay = (title + " " + summary).lowercased()

        let statusCues = [
            "outage", "incident", "degraded", "elevated error", "downtime", "investigating",
            "partial outage", "major outage", "service disruption", "high latency",
            "故障", "宕机", "异常", "中断", "维护", "服务降级", "状态页"
        ]
        if statusCues.contains(where: { hay.contains($0) }) {
            return .serviceStatus
        }

        let priceCues = [
            "price", "pricing", "subscription", "ultra", "billing", "cost", "discount",
            "per million", "$/1m", "plan tier", "pay-as-you-go", "cheaper", "price cut", "price drop",
            "调价", "涨价", "降价", "订阅", "价格", "单价", "套餐", "月费", "资费"
        ]
        if priceCues.contains(where: { hay.contains($0) }) {
            return .pricingUpdate
        }

        return sourceKind == .tweet ? .officialX : .industryNews
    }

    /// Dynamically evaluates the accurate display category for an item.
    /// Non-reset items ALWAYS resolve to a non-reset category (never mislabeled as `已重置记录` or `重置机制`);
    /// genuine quota-reset items accurately distinguish upcoming notices (`quotaReset`) vs past records (`quotaResetCompleted`).
    public func resolvedCategory(relativeTo now: Date = Date()) -> AINewsCategory {
        if category == .resetRule || isLegacyResetRuleItem {
            return Self.classifyNonResetCategory(title: title, summary: summary, sourceKind: sourceKind)
        }

        // Strict guard: non-reset content MUST NEVER be labeled as `quotaReset` or `quotaResetCompleted`!
        guard Self.isGenuineQuotaResetContent(title: title, summary: summary) else {
            if category == .pricingUpdate || category == .serviceStatus || category == .industryNews || category == .officialX {
                return category
            }
            return Self.classifyNonResetCategory(title: title, summary: summary, sourceKind: sourceKind)
        }

        let hay = (title + " " + summary).lowercased()
        let upcomingCues = [
            "will reset", "upcoming", "scheduled", "tomorrow", "tonight", "next reset", "starting ",
            "planned reset", "later today", "in a few hours", "soon",
            "即将重置", "计划重置", "重置预告", "将重置", "明日重置", "今晚重置", "预计重置"
        ]
        let completedCues = [
            "was reset", "were reset", "has been reset", "have been reset", "just reset", "already reset",
            "we reset", "we've reset", "we have reset", "reset completed", "reset is live", "reset done",
            "reset yesterday", "reset earlier", "got reset", "been refilled", "just refilled",
            "已重置", "已经重置", "刚刚重置", "已完成重置", "此前重置", "完成重置", "已全量重置", "已回血"
        ]

        let hasUpcoming = upcomingCues.contains(where: { hay.contains($0) })
        let hasCompleted = completedCues.contains(where: { hay.contains($0) })

        if hasCompleted && !hasUpcoming {
            return .quotaResetCompleted
        }

        if let publishedAt {
            let ageSeconds = now.timeIntervalSince(publishedAt)
            // Future-dated event or recent (<24h) upcoming announcement stays upcoming
            if ageSeconds < 0 {
                return .quotaReset
            }
            if hasUpcoming && ageSeconds < 24 * 3600 {
                return .quotaReset
            }
            if ageSeconds > 6 * 3600 {
                return .quotaResetCompleted
            }
            return hasUpcoming ? .quotaReset : .quotaResetCompleted
        }

        return hasUpcoming ? .quotaReset : .quotaResetCompleted
    }

    public func isGenuineReset(relativeTo now: Date = Date()) -> Bool {
        resolvedCategory(relativeTo: now).isResetCategory
    }

    /// Concrete date & time stamp for in-app cards (e.g. "今日 21:30" / "昨日 14:10" / "12-04 09:20")
    public func formattedTimestampText(relativeTo now: Date = Date()) -> String {
        if let publishedAt {
            let cal = Calendar.current
            if cal.isDate(publishedAt, inSameDayAs: now) {
                return "今日 \(Self.shortTimeFormatter.string(from: publishedAt))"
            }
            if let yesterday = cal.date(byAdding: .day, value: -1, to: now),
               cal.isDate(publishedAt, inSameDayAs: yesterday) {
                return "昨日 \(Self.shortTimeFormatter.string(from: publishedAt))"
            }
            return Self.fullDateTimeFormatter.string(from: publishedAt)
        }
        let trimmed = publishedLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? sourceKind.labelCN : trimmed
    }

    /// Compact timestamp for Home Screen widget ticker rows (e.g. "12-06 21:30" or "21:30" / "12-05")
    public func compactWidgetTimeText(relativeTo now: Date = Date()) -> String {
        if let publishedAt {
            let cal = Calendar.current
            if cal.isDate(publishedAt, inSameDayAs: now) {
                return Self.shortTimeFormatter.string(from: publishedAt)
            }
            return Self.shortDateFormatter.string(from: publishedAt)
        }
        return sourceKind.labelCN
    }

    public var xProfileScreenName: String? {
        let cleaned = authorHandle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.hasPrefix("@"), cleaned.count > 1 else { return nil }
        return String(cleaned.dropFirst())
    }

    public var resolvedWebURL: URL? {
        if let direct = URL(string: sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)),
           direct.scheme != nil {
            return direct
        }
        if let screen = xProfileScreenName {
            return URL(string: "https://x.com/\(screen)")
        }
        return nil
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

    public var isUltraTier: Bool {
        let low = tierName.lowercased()
        return low.contains("ultra") || low.contains("max 20x") || low.contains("pro 200")
    }

    /// Unified tier-bracket sort key so same-tier subscriptions across providers stay grouped together
    /// (Tier 0: ~$200 20x/Ultra/Pro 200 -> Tier 1: $60–$100 5x/Max/Pro 100/Pro+ -> Tier 2: $20–$30 Pro/Plus).
    public func tierSortTuple(usdToCny: Double? = nil) -> (Int, Int, Int, String) {
        let usd = priceInUSD(usdToCny: usdToCny)
        let bracket: Int
        if usd >= 150 {
            bracket = 0
        } else if usd >= 50 {
            bracket = 1
        } else {
            bracket = 2
        }
        let priceBand = -Int((usd / 25.0).rounded())
        let platOrder: Int = {
            switch platform {
            case .antigravity: return 0
            case .claudeCode: return 1
            case .codex: return 2
            case .cursor: return 3
            default: return 4
            }
        }()
        return (bracket, priceBand, platOrder, tierName)
    }
}

public enum AITokenMarketRankingMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case latestFlagship = "latestFlagship"
    case topWeeklyUsage = "topWeeklyUsage"

    public var id: String { rawValue }

    public var titleCN: String {
        switch self {
        case .latestFlagship: return "最新旗舰 API"
        case .topWeeklyUsage: return "调用量最高 API"
        }
    }

    public var shortLabel: String {
        switch self {
        case .latestFlagship: return "最新旗舰"
        case .topWeeklyUsage: return "调用量最高"
        }
    }
}

public enum AIQuotaResetStatus: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case completed = "completed"
    case upcoming = "upcoming"

    public var labelCN: String {
        switch self {
        case .completed: return "已重置"
        case .upcoming: return "即将重置"
        }
    }

    public var tintHex: String {
        switch self {
        case .completed: return "#38BDF8"
        case .upcoming: return "#34D399"
        }
    }
}

public enum AIQuotaResetWindowKind: String, Codable, CaseIterable, Identifiable, Equatable, Hashable, Sendable {
    case fiveHour = "fiveHour"
    case weekly = "weekly"

    public var id: String { rawValue }

    public var labelCN: String {
        switch self {
        case .fiveHour: return "5H 重置"
        case .weekly: return "周重置"
        }
    }

    public var shortBadge: String {
        switch self {
        case .fiveHour: return "5H"
        case .weekly: return "周"
        }
    }

    public var tintHex: String {
        switch self {
        case .fiveHour: return "#38BDF8"
        case .weekly: return "#A78BFA"
        }
    }

    public static func infer(from text: String) -> AIQuotaResetWindowKind {
        let low = text.lowercased()
        let fiveHourSignals = [
            "5h", "5-hour", "5 hour", "5小时", "五小时", "滚动窗口",
            "rolling window", "session limit", "session reset", "short window", "hourly"
        ]
        if fiveHourSignals.contains(where: { low.contains($0) }) {
            return .fiveHour
        }
        return .weekly
    }
}

public struct AIQuotaResetRecord: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var date: Date
    public var platformName: String
    public var title: String
    public var detail: String
    public var status: AIQuotaResetStatus
    public var windowKind: AIQuotaResetWindowKind
    public var isUserManual: Bool

    public init(
        id: String = UUID().uuidString,
        date: Date,
        platformName: String,
        title: String,
        detail: String = "",
        status: AIQuotaResetStatus,
        windowKind: AIQuotaResetWindowKind? = nil,
        isUserManual: Bool = false
    ) {
        self.id = id
        self.date = date
        self.platformName = platformName
        self.title = title
        self.detail = detail
        self.status = status
        self.windowKind = windowKind ?? AIQuotaResetWindowKind.infer(from: title + " " + detail)
        self.isUserManual = isUserManual
    }

    enum CodingKeys: String, CodingKey {
        case id, date, platformName, title, detail, status, windowKind, isUserManual
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        date = try c.decode(Date.self, forKey: .date)
        platformName = try c.decodeIfPresent(String.self, forKey: .platformName) ?? "AI 平台"
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        detail = try c.decodeIfPresent(String.self, forKey: .detail) ?? ""
        status = try c.decodeIfPresent(AIQuotaResetStatus.self, forKey: .status) ?? .completed
        windowKind = try c.decodeIfPresent(AIQuotaResetWindowKind.self, forKey: .windowKind)
            ?? AIQuotaResetWindowKind.infer(from: title + " " + detail)
        isUserManual = try c.decodeIfPresent(Bool.self, forKey: .isUserManual) ?? false
    }
}

public struct AIQuotaResetCalendarEvent: Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var date: Date
    public var platformName: String
    public var title: String
    public var detail: String
    public var status: AIQuotaResetStatus
    public var windowKind: AIQuotaResetWindowKind
    public var sourceBadge: String
    public var isUserManual: Bool

    public init(
        id: String,
        date: Date,
        platformName: String,
        title: String,
        detail: String,
        status: AIQuotaResetStatus,
        windowKind: AIQuotaResetWindowKind = .weekly,
        sourceBadge: String,
        isUserManual: Bool = false
    ) {
        self.id = id
        self.date = date
        self.platformName = platformName
        self.title = title
        self.detail = detail
        self.status = status
        self.windowKind = windowKind
        self.sourceBadge = sourceBadge
        self.isUserManual = isUserManual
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
    public var unifiedCurrency: AIPricingUnifiedCurrency
    public var selectedRegionalService: String
    public var regionalSubscriptions: [AIRegionalSubscriptionItem]
    public var subscriptionTiers: [AISubscriptionTierItem]
    public var marketQuotes: [AITokenMarketQuote]
    public var popularMarketQuotes: [AITokenMarketQuote]
    public var tokenRankingMode: AITokenMarketRankingMode
    public var usdToCnyRate: Double?
    public var fxRatesFromUSD: [String: Double]
    public var historicalFxRatesFromUSD: [String: Double]
    public var newsItems: [AIMarketNewsItem]
    public var quotaResetHistory: [AIQuotaResetRecord]
    public var customNewsFeedURL: String
    public var fxSourceDate: String
    public var lastSyncedAt: Date
    public var lastSyncError: String

    public static let referenceFxRatesFromUSD: [String: Double] = [
        "USD": 1.0,
        "CNY": 7.24,
        "TRY": 36.40,
        "JPY": 152.50,
        "HKD": 7.78,
        "NGN": 1545.0,
        "GBP": 0.79
    ]

    public static let referenceHistorical30dFxRatesFromUSD: [String: Double] = [
        "USD": 1.0,
        "CNY": 7.20,
        "TRY": 35.10,
        "JPY": 155.80,
        "HKD": 7.78,
        "NGN": 1610.0,
        "GBP": 0.78
    ]

    public init(
        displayMode: AIPricingDisplayMode = .officialTiers,
        preferCNYDisplay: Bool = true,
        unifiedCurrency: AIPricingUnifiedCurrency = .cny,
        selectedRegionalService: String = "Google AI Ultra (20x)",
        regionalSubscriptions: [AIRegionalSubscriptionItem] = Self.defaultRegionalSubscriptions(),
        subscriptionTiers: [AISubscriptionTierItem] = Self.defaultOfficialSubscriptionTiers(),
        marketQuotes: [AITokenMarketQuote] = Self.defaultFlagshipTokenQuotes(),
        popularMarketQuotes: [AITokenMarketQuote] = Self.defaultPopularTokenQuotes(),
        tokenRankingMode: AITokenMarketRankingMode = .latestFlagship,
        usdToCnyRate: Double? = nil,
        fxRatesFromUSD: [String: Double] = [:],
        historicalFxRatesFromUSD: [String: Double] = [:],
        newsItems: [AIMarketNewsItem] = Self.defaultCuratedXNews(),
        quotaResetHistory: [AIQuotaResetRecord] = [],
        customNewsFeedURL: String = "",
        fxSourceDate: String = "",
        lastSyncedAt: Date = .distantPast,
        lastSyncError: String = ""
    ) {
        self.displayMode = displayMode
        self.preferCNYDisplay = preferCNYDisplay
        self.unifiedCurrency = unifiedCurrency
        self.selectedRegionalService = selectedRegionalService
        self.regionalSubscriptions = regionalSubscriptions
        self.subscriptionTiers = subscriptionTiers
        self.marketQuotes = marketQuotes
        self.popularMarketQuotes = popularMarketQuotes
        self.tokenRankingMode = tokenRankingMode
        self.usdToCnyRate = usdToCnyRate
        self.fxRatesFromUSD = fxRatesFromUSD
        self.historicalFxRatesFromUSD = historicalFxRatesFromUSD
        self.newsItems = newsItems
        self.quotaResetHistory = quotaResetHistory
        self.customNewsFeedURL = customNewsFeedURL
        self.fxSourceDate = fxSourceDate
        self.lastSyncedAt = lastSyncedAt
        self.lastSyncError = lastSyncError
    }

    private enum CodingKeys: String, CodingKey {
        case displayMode, preferCNYDisplay, unifiedCurrency, selectedRegionalService
        case regionalSubscriptions, subscriptionTiers, marketQuotes, popularMarketQuotes, tokenRankingMode
        case usdToCnyRate, fxRatesFromUSD, historicalFxRatesFromUSD
        case newsItems, quotaResetHistory, customNewsFeedURL, fxSourceDate, lastSyncedAt, lastSyncError
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        displayMode = try c.decodeIfPresent(AIPricingDisplayMode.self, forKey: .displayMode) ?? .officialTiers
        let decodedPreferCNY = try c.decodeIfPresent(Bool.self, forKey: .preferCNYDisplay) ?? true
        preferCNYDisplay = decodedPreferCNY
        unifiedCurrency = try c.decodeIfPresent(AIPricingUnifiedCurrency.self, forKey: .unifiedCurrency)
            ?? (decodedPreferCNY ? .cny : .usd)
        selectedRegionalService = try c.decodeIfPresent(String.self, forKey: .selectedRegionalService) ?? "Google AI Ultra (20x)"
        let decodedRegional = try c.decodeIfPresent([AIRegionalSubscriptionItem].self, forKey: .regionalSubscriptions)
        regionalSubscriptions = (decodedRegional?.isEmpty == false) ? decodedRegional! : Self.defaultRegionalSubscriptions()
        subscriptionTiers = try c.decodeIfPresent([AISubscriptionTierItem].self, forKey: .subscriptionTiers) ?? Self.defaultOfficialSubscriptionTiers()
        marketQuotes = try c.decodeIfPresent([AITokenMarketQuote].self, forKey: .marketQuotes) ?? Self.defaultFlagshipTokenQuotes()
        popularMarketQuotes = try c.decodeIfPresent([AITokenMarketQuote].self, forKey: .popularMarketQuotes) ?? Self.defaultPopularTokenQuotes()
        tokenRankingMode = try c.decodeIfPresent(AITokenMarketRankingMode.self, forKey: .tokenRankingMode) ?? .latestFlagship
        usdToCnyRate = try c.decodeIfPresent(Double.self, forKey: .usdToCnyRate)
        fxRatesFromUSD = try c.decodeIfPresent([String: Double].self, forKey: .fxRatesFromUSD) ?? [:]
        historicalFxRatesFromUSD = try c.decodeIfPresent([String: Double].self, forKey: .historicalFxRatesFromUSD) ?? [:]
        let decodedNews = try c.decodeIfPresent([AIMarketNewsItem].self, forKey: .newsItems) ?? []
        newsItems = decodedNews
        quotaResetHistory = try c.decodeIfPresent([AIQuotaResetRecord].self, forKey: .quotaResetHistory) ?? []
        customNewsFeedURL = try c.decodeIfPresent(String.self, forKey: .customNewsFeedURL) ?? ""
        fxSourceDate = try c.decodeIfPresent(String.self, forKey: .fxSourceDate) ?? ""
        lastSyncedAt = try c.decodeIfPresent(Date.self, forKey: .lastSyncedAt) ?? .distantPast
        lastSyncError = try c.decodeIfPresent(String.self, forKey: .lastSyncError) ?? ""
        migrateCatalogAndNewsIfNeeded()
    }

    public var hasLiveFX: Bool {
        if let r = usdToCnyRate, r > 1.0 { return true }
        if let r = fxRatesFromUSD["CNY"], r > 1.0 { return true }
        return false
    }

    public var hasLiveQuotes: Bool {
        !marketQuotes.isEmpty
    }

    public func effectiveRate(for currencyCode: String, historical: Bool = false) -> Double {
        let code = currencyCode.uppercased()
        if code == "USD" { return 1.0 }
        if historical {
            if let h = historicalFxRatesFromUSD[code], h > 0 { return h }
            return Self.referenceHistorical30dFxRatesFromUSD[code] ?? Self.referenceFxRatesFromUSD[code] ?? 1.0
        }
        if let live = fxRatesFromUSD[code], live > 0 { return live }
        if code == "CNY", let cny = usdToCnyRate, cny > 1.0 { return cny }
        return Self.referenceFxRatesFromUSD[code] ?? 1.0
    }

    public func convertedAmount(
        _ amount: Double,
        from sourceCurrency: String,
        to target: AIPricingUnifiedCurrency? = nil,
        historical: Bool = false
    ) -> Double {
        let dest = target ?? unifiedCurrency
        let srcRate = max(0.0001, effectiveRate(for: sourceCurrency, historical: historical))
        let dstRate = max(0.0001, effectiveRate(for: dest.rawValue, historical: historical))
        let inUSD = amount / srcRate
        return inUSD * dstRate
    }

    public func formatInUnifiedCurrency(_ amount: Double, target: AIPricingUnifiedCurrency? = nil) -> String {
        let dest = target ?? unifiedCurrency
        let v = max(0.0, amount)
        if dest == .jpy || v >= 1000 {
            return String(format: "%@%.0f", dest.symbol, v.rounded())
        }
        if v >= 100 {
            return String(format: "%@%.1f", dest.symbol, v)
        }
        return String(format: "%@%.2f", dest.symbol, v)
    }

    public func unifiedPrice(for item: AIRegionalSubscriptionItem, target: AIPricingUnifiedCurrency? = nil) -> Double {
        convertedAmount(item.localPrice, from: item.region.currencyCode, to: target, historical: false)
    }

    public func formattedUnifiedPrice(for item: AIRegionalSubscriptionItem, target: AIPricingUnifiedCurrency? = nil) -> String {
        formatInUnifiedCurrency(unifiedPrice(for: item, target: target), target: target)
    }

    /// Computes percentage change in unified currency vs 30-day prior FX & previous local price (`+` = price rose / got costlier, `-` = price dropped / cheaper).
    public func changePercent(for item: AIRegionalSubscriptionItem) -> Double {
        let nowUnified = unifiedPrice(for: item)
        let prevLocal = item.previousLocalPrice ?? item.localPrice
        let prevUnified = convertedAmount(prevLocal, from: item.region.currencyCode, to: unifiedCurrency, historical: true)
        guard prevUnified > 0.0001 else { return 0.0 }
        return ((nowUnified - prevUnified) / prevUnified) * 100.0
    }

    public func trendDisplay(for item: AIRegionalSubscriptionItem) -> (badge: String, isUp: Bool, isDown: Bool) {
        let delta = changePercent(for: item)
        if delta > 0.08 {
            return (String(format: "▲ +%.1f%%", delta), true, false)
        }
        if delta < -0.08 {
            return (String(format: "▼ %.1f%%", delta), false, true)
        }
        return ("— 0.0%", false, false)
    }

    public var availableRegionalServiceNames: [String] {
        var repByService: [String: (usd: Double, platform: AIQuotaPlatform)] = [:]
        var uniqueNames: [String] = []
        for item in regionalSubscriptions {
            if repByService[item.serviceName] == nil {
                uniqueNames.append(item.serviceName)
            }
            let usd = convertedAmount(item.localPrice, from: item.region.currencyCode, to: .usd)
            if item.region == .us || repByService[item.serviceName] == nil {
                repByService[item.serviceName] = (usd, item.platform)
            }
        }
        return uniqueNames.sorted { lhs, rhs in
            let lInfo = repByService[lhs] ?? (20.0, .openRouter)
            let rInfo = repByService[rhs] ?? (20.0, .openRouter)
            let lKey = Self.regionalServiceSortTuple(name: lhs, usd: lInfo.usd, platform: lInfo.platform)
            let rKey = Self.regionalServiceSortTuple(name: rhs, usd: rInfo.usd, platform: rInfo.platform)
            return lKey < rKey
        }
    }

    private static func regionalServiceSortTuple(
        name: String,
        usd: Double,
        platform: AIQuotaPlatform
    ) -> (Int, Int, Int, String) {
        let bracket: Int
        if usd >= 150 {
            bracket = 0
        } else if usd >= 50 {
            bracket = 1
        } else {
            bracket = 2
        }
        let priceBand = -Int((usd / 25.0).rounded())
        let platOrder: Int = {
            switch platform {
            case .antigravity: return 0
            case .claudeCode: return 1
            case .codex: return 2
            case .cursor: return 3
            default: return 4
            }
        }()
        return (bracket, priceBand, platOrder, name)
    }

    public var sortedSubscriptionTiers: [AISubscriptionTierItem] {
        let fx = effectiveRate(for: "CNY")
        return subscriptionTiers.sorted { lhs, rhs in
            lhs.tierSortTuple(usdToCny: fx) < rhs.tierSortTuple(usdToCny: fx)
        }
    }

    public func filteredRegionalItems(service: String? = nil) -> [AIRegionalSubscriptionItem] {
        let target = service ?? selectedRegionalService
        let list: [AIRegionalSubscriptionItem]
        if target == "ALL" || target.isEmpty {
            list = regionalSubscriptions
        } else {
            let exact = regionalSubscriptions.filter { $0.serviceName == target }
            list = exact.isEmpty ? regionalSubscriptions : exact
        }
        return list.sorted { unifiedPrice(for: $0) < unifiedPrice(for: $1) }
    }

    public var subscribedItems: [AISubscriptionTierItem] {
        subscriptionTiers.filter(\.isSubscribed)
    }

    /// Total monthly spend across user-checked subscriptions in USD
    public var totalSubscribedMonthlyUSD: Double {
        subscribedItems.reduce(0.0) { $0 + $1.priceInUSD(usdToCny: effectiveRate(for: "CNY")) }
    }

    public var formattedMonthlyBurnHeadline: String {
        guard !subscribedItems.isEmpty else {
            return "\(unifiedCurrency.symbol)0"
        }
        let total = convertedAmount(totalSubscribedMonthlyUSD, from: "USD", to: unifiedCurrency)
        return formatInUnifiedCurrency(total)
    }

    public var formattedDailyAmortizedText: String {
        guard !subscribedItems.isEmpty else { return "未勾选已订套餐" }
        let total = convertedAmount(totalSubscribedMonthlyUSD, from: "USD", to: unifiedCurrency)
        return "日均 \(formatInUnifiedCurrency(total / 30.0))"
    }

    public static func defaultRegionalSubscriptions() -> [AIRegionalSubscriptionItem] {
        [
            // === Tier 1: ~$200 Flagship (20x / Ultra / Pro 200) ===
            AIRegionalSubscriptionItem(serviceName: "Google AI Ultra (20x)", platform: .antigravity, region: .us, localPrice: 199.99, previousLocalPrice: 249.99, channelNote: "美区 Google One Ultra 20x"),
            AIRegionalSubscriptionItem(serviceName: "Google AI Ultra (20x)", platform: .antigravity, region: .tr, localPrice: 7299.99, previousLocalPrice: 8999.99, channelNote: "土区 Google One Ultra 20x"),
            AIRegionalSubscriptionItem(serviceName: "Google AI Ultra (20x)", platform: .antigravity, region: .jp, localPrice: 29800, previousLocalPrice: 36400, channelNote: "日区 Google One Ultra 20x"),
            AIRegionalSubscriptionItem(serviceName: "Google AI Ultra (20x)", platform: .antigravity, region: .hk, localPrice: 1580.0, previousLocalPrice: 1948.0, channelNote: "港区 Google One Ultra 20x"),
            AIRegionalSubscriptionItem(serviceName: "Google AI Ultra (20x)", platform: .antigravity, region: .gb, localPrice: 189.99, previousLocalPrice: 234.99, channelNote: "英区 Google One Ultra 20x"),

            AIRegionalSubscriptionItem(serviceName: "Claude Ultra (20x)", platform: .claudeCode, region: .us, localPrice: 200.0, previousLocalPrice: 200.0, channelNote: "美区官网 20x 旗舰池"),
            AIRegionalSubscriptionItem(serviceName: "Claude Ultra (20x)", platform: .claudeCode, region: .tr, localPrice: 7199.99, previousLocalPrice: 6999.99, channelNote: "土区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "Claude Ultra (20x)", platform: .claudeCode, region: .jp, localPrice: 30000, previousLocalPrice: 30000, channelNote: "日区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "Claude Ultra (20x)", platform: .claudeCode, region: .hk, localPrice: 1580.0, previousLocalPrice: 1580.0, channelNote: "港区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "Claude Ultra (20x)", platform: .claudeCode, region: .gb, localPrice: 180.0, previousLocalPrice: 180.0, channelNote: "英区官网"),

            AIRegionalSubscriptionItem(serviceName: "ChatGPT Pro 200", platform: .codex, region: .us, localPrice: 200.0, previousLocalPrice: 200.0, channelNote: "美区官网高配池"),
            AIRegionalSubscriptionItem(serviceName: "ChatGPT Pro 200", platform: .codex, region: .tr, localPrice: 7299.99, previousLocalPrice: 6999.99, channelNote: "土区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "ChatGPT Pro 200", platform: .codex, region: .jp, localPrice: 30000, previousLocalPrice: 30000, channelNote: "日区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "ChatGPT Pro 200", platform: .codex, region: .hk, localPrice: 1580.0, previousLocalPrice: 1580.0, channelNote: "港区 App Store"),

            AIRegionalSubscriptionItem(serviceName: "Cursor Ultra", platform: .cursor, region: .us, localPrice: 200.0, previousLocalPrice: 200.0, channelNote: "美区官网 20x 池"),
            AIRegionalSubscriptionItem(serviceName: "Cursor Ultra", platform: .cursor, region: .tr, localPrice: 7299.99, previousLocalPrice: 6999.99, channelNote: "土区折算参考"),
            AIRegionalSubscriptionItem(serviceName: "Cursor Ultra", platform: .cursor, region: .jp, localPrice: 30000, previousLocalPrice: 30000, channelNote: "日区官网参考"),
            AIRegionalSubscriptionItem(serviceName: "Cursor Ultra", platform: .cursor, region: .hk, localPrice: 1560.0, previousLocalPrice: 1560.0, channelNote: "港区官网参考"),
            AIRegionalSubscriptionItem(serviceName: "Cursor Ultra", platform: .cursor, region: .gb, localPrice: 160.0, previousLocalPrice: 160.0, channelNote: "英区官网参考"),

            // === Tier 2: ~$100 Mid-High (5x / Max / Pro 100) ===
            AIRegionalSubscriptionItem(serviceName: "Google AI Ultra (5x)", platform: .antigravity, region: .us, localPrice: 99.99, previousLocalPrice: 99.99, channelNote: "美区 Google One Ultra 5x"),
            AIRegionalSubscriptionItem(serviceName: "Google AI Ultra (5x)", platform: .antigravity, region: .tr, localPrice: 3699.99, previousLocalPrice: 3499.99, channelNote: "土区 Google One Ultra 5x"),
            AIRegionalSubscriptionItem(serviceName: "Google AI Ultra (5x)", platform: .antigravity, region: .jp, localPrice: 14900, previousLocalPrice: 14900, channelNote: "日区 Google One Ultra 5x"),
            AIRegionalSubscriptionItem(serviceName: "Google AI Ultra (5x)", platform: .antigravity, region: .hk, localPrice: 788.0, previousLocalPrice: 788.0, channelNote: "港区 Google One Ultra 5x"),
            AIRegionalSubscriptionItem(serviceName: "Google AI Ultra (5x)", platform: .antigravity, region: .gb, localPrice: 94.99, previousLocalPrice: 94.99, channelNote: "英区 Google One Ultra 5x"),

            AIRegionalSubscriptionItem(serviceName: "Claude Max (5x)", platform: .claudeCode, region: .us, localPrice: 100.0, previousLocalPrice: 100.0, channelNote: "美区官网 5x 扩容池"),
            AIRegionalSubscriptionItem(serviceName: "Claude Max (5x)", platform: .claudeCode, region: .tr, localPrice: 3599.99, previousLocalPrice: 3499.99, channelNote: "土区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "Claude Max (5x)", platform: .claudeCode, region: .jp, localPrice: 15000, previousLocalPrice: 15000, channelNote: "日区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "Claude Max (5x)", platform: .claudeCode, region: .hk, localPrice: 788.0, previousLocalPrice: 788.0, channelNote: "港区 App Store"),

            AIRegionalSubscriptionItem(serviceName: "ChatGPT Pro 100", platform: .codex, region: .us, localPrice: 100.0, previousLocalPrice: 100.0, channelNote: "美区官网中档 Pro"),
            AIRegionalSubscriptionItem(serviceName: "ChatGPT Pro 100", platform: .codex, region: .tr, localPrice: 3649.99, previousLocalPrice: 3499.99, channelNote: "土区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "ChatGPT Pro 100", platform: .codex, region: .jp, localPrice: 15000, previousLocalPrice: 15000, channelNote: "日区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "ChatGPT Pro 100", platform: .codex, region: .hk, localPrice: 788.0, previousLocalPrice: 788.0, channelNote: "港区 App Store"),

            // === Tier 3: ~$20–$30 Standard (Pro / Plus / SuperGrok) ===
            AIRegionalSubscriptionItem(serviceName: "Google AI Pro", platform: .antigravity, region: .us, localPrice: 19.99, previousLocalPrice: 19.99, channelNote: "美区 Google One"),
            AIRegionalSubscriptionItem(serviceName: "Google AI Pro", platform: .antigravity, region: .tr, localPrice: 719.99, previousLocalPrice: 649.99, channelNote: "土区 Google One"),
            AIRegionalSubscriptionItem(serviceName: "Google AI Pro", platform: .antigravity, region: .jp, localPrice: 2900, previousLocalPrice: 2900, channelNote: "日区 Google One"),
            AIRegionalSubscriptionItem(serviceName: "Google AI Pro", platform: .antigravity, region: .hk, localPrice: 158.0, previousLocalPrice: 158.0, channelNote: "港区 Google One"),

            AIRegionalSubscriptionItem(serviceName: "Claude Pro", platform: .claudeCode, region: .us, localPrice: 20.0, previousLocalPrice: 20.0, channelNote: "美区官网 / App Store"),
            AIRegionalSubscriptionItem(serviceName: "Claude Pro", platform: .claudeCode, region: .tr, localPrice: 699.99, previousLocalPrice: 699.99, channelNote: "土区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "Claude Pro", platform: .claudeCode, region: .jp, localPrice: 3000, previousLocalPrice: 3000, channelNote: "日区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "Claude Pro", platform: .claudeCode, region: .hk, localPrice: 158.0, previousLocalPrice: 158.0, channelNote: "港区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "Claude Pro", platform: .claudeCode, region: .gb, localPrice: 18.0, previousLocalPrice: 18.0, channelNote: "英区官网"),

            AIRegionalSubscriptionItem(serviceName: "ChatGPT Plus", platform: .codex, region: .us, localPrice: 20.0, previousLocalPrice: 20.0, channelNote: "美区官网 / App Store"),
            AIRegionalSubscriptionItem(serviceName: "ChatGPT Plus", platform: .codex, region: .tr, localPrice: 699.99, previousLocalPrice: 649.99, channelNote: "土区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "ChatGPT Plus", platform: .codex, region: .jp, localPrice: 3000, previousLocalPrice: 3000, channelNote: "日区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "ChatGPT Plus", platform: .codex, region: .hk, localPrice: 158.0, previousLocalPrice: 158.0, channelNote: "港区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "ChatGPT Plus", platform: .codex, region: .ng, localPrice: 31500, previousLocalPrice: 29900, channelNote: "尼区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "ChatGPT Plus", platform: .codex, region: .gb, localPrice: 19.99, previousLocalPrice: 19.99, channelNote: "英区 App Store"),

            AIRegionalSubscriptionItem(serviceName: "SuperGrok", platform: .openRouter, region: .us, localPrice: 30.0, previousLocalPrice: 30.0, channelNote: "美区 X / Grok"),
            AIRegionalSubscriptionItem(serviceName: "SuperGrok", platform: .openRouter, region: .tr, localPrice: 999.99, previousLocalPrice: 949.99, channelNote: "土区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "SuperGrok", platform: .openRouter, region: .jp, localPrice: 4500, previousLocalPrice: 4500, channelNote: "日区 App Store"),
            AIRegionalSubscriptionItem(serviceName: "SuperGrok", platform: .openRouter, region: .hk, localPrice: 238.0, previousLocalPrice: 238.0, channelNote: "港区 App Store")
        ]
    }

    /// Curates AI feed into at most `maxTotal` items (balancing tweets & news, newest timestamp first),
    /// strictly stripping legacy static reset-rule filler cards and deduplicating by normalized title.
    public static func curateQuotaFeed(
        _ items: [AIMarketNewsItem],
        maxTotal: Int = 5,
        maxTweets: Int = 2,
        maxNews: Int = 3
    ) -> [AIMarketNewsItem] {
        var unique: [AIMarketNewsItem] = []
        var seenTitles = Set<String>()
        for item in items {
            guard !item.isLegacyResetRuleItem, item.category != .resetRule else { continue }
            let norm = item.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !norm.isEmpty, seenTitles.insert(norm).inserted else { continue }
            unique.append(item)
        }

        let now = Date()
        let sorted = unique.sorted { lhs, rhs in
            let lHasDate = lhs.publishedAt != nil
            let rHasDate = rhs.publishedAt != nil
            if lHasDate != rHasDate { return lHasDate }
            if let ld = lhs.publishedAt, let rd = rhs.publishedAt, abs(ld.timeIntervalSince(rd)) > 1 {
                return ld > rd
            }
            let lReset = lhs.isGenuineReset(relativeTo: now)
            let rReset = rhs.isGenuineReset(relativeTo: now)
            if lReset != rReset { return lReset }
            return false
        }

        let allTweets = sorted.filter { $0.sourceKind == .tweet }
        let allNews = sorted.filter { $0.sourceKind == .news }
        var tweets = Array(allTweets.prefix(maxTweets))
        var news = Array(allNews.prefix(maxNews))

        // If one channel has fewer items than its quota, fill remaining slots from the other channel up to `maxTotal`
        if tweets.count + news.count < maxTotal {
            let need = maxTotal - (tweets.count + news.count)
            if tweets.count < maxTweets && allNews.count > news.count {
                news.append(contentsOf: allNews.dropFirst(news.count).prefix(need))
            } else if news.count < maxNews && allTweets.count > tweets.count {
                tweets.append(contentsOf: allTweets.dropFirst(tweets.count).prefix(need))
            }
        }

        var combined: [AIMarketNewsItem] = []
        var ti = 0
        var ni = 0
        while combined.count < maxTotal && (ti < tweets.count || ni < news.count) {
            if ti < tweets.count && ni < news.count {
                let tDate = tweets[ti].publishedAt ?? .distantPast
                let nDate = news[ni].publishedAt ?? .distantPast
                if tDate >= nDate {
                    combined.append(tweets[ti])
                    ti += 1
                } else {
                    combined.append(news[ni])
                    ni += 1
                }
            } else if ti < tweets.count {
                combined.append(tweets[ti])
                ti += 1
            } else if ni < news.count {
                combined.append(news[ni])
                ni += 1
            }
        }
        return combined
    }

    /// Pre-curated <= 5 items ready for both in-app cards and Home Screen widgets.
    public var curatedQuotaNews: [AIMarketNewsItem] {
        Self.curateQuotaFeed(newsItems)
    }

    /// Returns empty by default (no static reset-rule filler or fabricated reset records); live feed populates on refresh.
    public static func defaultCuratedXNews() -> [AIMarketNewsItem] {
        []
    }

    /// Latest late-2026 flagship LLM API token pricing baseline (USD / 1M input & output tokens).
    /// Automatically refreshed with live OpenRouter `/api/v1/models` rates on sync.
    public static func defaultFlagshipTokenQuotes() -> [AITokenMarketQuote] {
        [
            AITokenMarketQuote(
                id: "anthropic/claude-fable-5.2",
                shortName: "Claude Fable 5.2",
                providerCode: "CLD",
                inputPerMillionUSD: 8.00,
                outputPerMillionUSD: 40.00,
                contextLengthK: 1000
            ),
            AITokenMarketQuote(
                id: "anthropic/claude-opus-5.5",
                shortName: "Claude Opus 5.5",
                providerCode: "CLD",
                inputPerMillionUSD: 5.00,
                outputPerMillionUSD: 25.00,
                contextLengthK: 1000
            ),
            AITokenMarketQuote(
                id: "openai/gpt-6.2-astra",
                shortName: "GPT-6.2 Astra",
                providerCode: "CDX",
                inputPerMillionUSD: 4.00,
                outputPerMillionUSD: 20.00,
                contextLengthK: 1050
            ),
            AITokenMarketQuote(
                id: "openai/gpt-5.6-sol",
                shortName: "GPT-5.6 Sol",
                providerCode: "CDX",
                inputPerMillionUSD: 5.00,
                outputPerMillionUSD: 30.00,
                contextLengthK: 1000
            ),
            AITokenMarketQuote(
                id: "google/gemini-4-carbon",
                shortName: "Gemini 4 Carbon",
                providerCode: "AGY",
                inputPerMillionUSD: 2.00,
                outputPerMillionUSD: 12.00,
                contextLengthK: 1000
            ),
            AITokenMarketQuote(
                id: "google/gemini-4-hydrogen",
                shortName: "Gemini 4 Hydrogen",
                providerCode: "AGY",
                inputPerMillionUSD: 1.50,
                outputPerMillionUSD: 7.50,
                contextLengthK: 1000
            ),
            AITokenMarketQuote(
                id: "deepseek/deepseek-v4-pro",
                shortName: "DeepSeek V4 Pro",
                providerCode: "DSK",
                inputPerMillionUSD: 0.90,
                outputPerMillionUSD: 1.50,
                contextLengthK: 128
            ),
            AITokenMarketQuote(
                id: "x-ai/grok-4.7",
                shortName: "Grok 4.7",
                providerCode: "XAI",
                inputPerMillionUSD: 2.00,
                outputPerMillionUSD: 6.00,
                contextLengthK: 256
            )
        ]
    }

    /// Top weekly highest-call-volume OpenRouter API workhorse models baseline.
    /// Automatically refreshed from live `openrouter.ai/api/v1/models?sort=top-weekly` on sync.
    public static func defaultPopularTokenQuotes() -> [AITokenMarketQuote] {
        [
            AITokenMarketQuote(
                id: "deepseek/deepseek-v4.1-flash",
                shortName: "DeepSeek V4.1 Flash",
                providerCode: "DSK",
                inputPerMillionUSD: 0.10,
                outputPerMillionUSD: 0.24,
                contextLengthK: 128
            ),
            AITokenMarketQuote(
                id: "deepseek/deepseek-v4-pro",
                shortName: "DeepSeek V4 Pro",
                providerCode: "DSK",
                inputPerMillionUSD: 0.90,
                outputPerMillionUSD: 1.50,
                contextLengthK: 128
            ),
            AITokenMarketQuote(
                id: "google/gemini-4-flash",
                shortName: "Gemini 4 Flash",
                providerCode: "AGY",
                inputPerMillionUSD: 0.30,
                outputPerMillionUSD: 1.50,
                contextLengthK: 1000
            ),
            AITokenMarketQuote(
                id: "z-ai/glm-5.3-flash",
                shortName: "GLM-5.3 Flash",
                providerCode: "GLM",
                inputPerMillionUSD: 0.08,
                outputPerMillionUSD: 0.22,
                contextLengthK: 256
            ),
            AITokenMarketQuote(
                id: "openai/gpt-luna",
                shortName: "GPT-Luna Mini",
                providerCode: "CDX",
                inputPerMillionUSD: 0.25,
                outputPerMillionUSD: 1.50,
                contextLengthK: 400
            ),
            AITokenMarketQuote(
                id: "anthropic/claude-sonnet-5.5",
                shortName: "Claude Sonnet 5.5",
                providerCode: "CLD",
                inputPerMillionUSD: 2.00,
                outputPerMillionUSD: 10.00,
                contextLengthK: 1000
            ),
            AITokenMarketQuote(
                id: "x-ai/grok-4-fast",
                shortName: "Grok 4 Fast",
                providerCode: "XAI",
                inputPerMillionUSD: 0.40,
                outputPerMillionUSD: 1.20,
                contextLengthK: 256
            ),
            AITokenMarketQuote(
                id: "qwen/qwen3.5-coder",
                shortName: "Qwen 3.5 Coder",
                providerCode: "QWN",
                inputPerMillionUSD: 0.18,
                outputPerMillionUSD: 0.60,
                contextLengthK: 256
            )
        ]
    }

    public var effectiveMarketQuotes: [AITokenMarketQuote] {
        marketQuotes.isEmpty ? Self.defaultFlagshipTokenQuotes() : marketQuotes
    }

    public var effectivePopularMarketQuotes: [AITokenMarketQuote] {
        popularMarketQuotes.isEmpty ? Self.defaultPopularTokenQuotes() : popularMarketQuotes
    }

    public var activeTokenMarketQuotes: [AITokenMarketQuote] {
        switch tokenRankingMode {
        case .latestFlagship: return effectiveMarketQuotes
        case .topWeeklyUsage: return effectivePopularMarketQuotes
        }
    }

    public static func containsLegacyOutdatedQuotes(_ quotes: [AITokenMarketQuote]) -> Bool {
        guard !quotes.isEmpty else { return true }
        let legacyTokens = [
            "claude-3.5", "claude-3.7", "claude-3-opus", "claude-sonnet-4", "claude-opus-4",
            "gpt-4o", "gpt-4.1", "gpt-5.4", "gemini-pro-1.5", "gemini-2.5-pro", "gemini-3.8-flash",
            "deepseek-chat", "deepseek-r1"
        ]
        return quotes.allSatisfy { q in
            let low = q.id.lowercased()
            return legacyTokens.contains(where: { low.contains($0) })
        }
    }

    /// Official published AI developer plan pricing tiers grouped strictly by tier bracket
    /// (Tier 1: ~$200 flagship -> Tier 2: $60–$100 mid-high -> Tier 3: ~$20 standard).
    public static func defaultOfficialSubscriptionTiers() -> [AISubscriptionTierItem] {
        [
            // Tier 1 (~$200 Flagship)
            AISubscriptionTierItem(
                platform: .antigravity,
                tierName: "Google AI Ultra (20x)",
                monthlyPrice: 199.99,
                currency: "USD",
                quotaSummary: "顶档 · 20x Gemini 4 & AGY 池 · 30TB"
            ),
            AISubscriptionTierItem(
                platform: .claudeCode,
                tierName: "Claude Ultra (20x)",
                monthlyPrice: 200,
                currency: "USD",
                quotaSummary: "顶档 · 20x 重度推理池（免 5H 限流）"
            ),
            AISubscriptionTierItem(
                platform: .codex,
                tierName: "ChatGPT Pro 200",
                monthlyPrice: 200,
                currency: "USD",
                quotaSummary: "顶档 · GPT-6 / Codex 高频工程池"
            ),
            AISubscriptionTierItem(
                platform: .cursor,
                tierName: "Cursor Ultra",
                monthlyPrice: 200,
                currency: "USD",
                quotaSummary: "顶档 · 20x 旗舰模型高配额池"
            ),

            // Tier 2 ($60–$100 Mid-High)
            AISubscriptionTierItem(
                platform: .antigravity,
                tierName: "Google AI Ultra (5x)",
                monthlyPrice: 99.99,
                currency: "USD",
                quotaSummary: "进阶档 · 5x Gemini 4 & AGY 池 · 20TB"
            ),
            AISubscriptionTierItem(
                platform: .claudeCode,
                tierName: "Claude Max (5x)",
                monthlyPrice: 100,
                currency: "USD",
                quotaSummary: "进阶档 · 5x Claude Code 扩容池"
            ),
            AISubscriptionTierItem(
                platform: .codex,
                tierName: "ChatGPT Pro 100",
                monthlyPrice: 100,
                currency: "USD",
                quotaSummary: "进阶档 · Codex & 推理加速配额"
            ),
            AISubscriptionTierItem(
                platform: .cursor,
                tierName: "Cursor Pro+",
                monthlyPrice: 60,
                currency: "USD",
                quotaSummary: "进阶档 · 3x 快速请求扩展池"
            ),

            // Tier 3 (~$20 Standard)
            AISubscriptionTierItem(
                platform: .antigravity,
                tierName: "Google AI Pro",
                monthlyPrice: 19.99,
                currency: "USD",
                quotaSummary: "标准档 · Gemini & AGY 订阅"
            ),
            AISubscriptionTierItem(
                platform: .claudeCode,
                tierName: "Claude Pro",
                monthlyPrice: 20,
                currency: "USD",
                quotaSummary: "标准档 · Claude 订阅池"
            ),
            AISubscriptionTierItem(
                platform: .codex,
                tierName: "ChatGPT Plus",
                monthlyPrice: 20,
                currency: "USD",
                quotaSummary: "标准档 · Codex CLI 配额"
            ),
            AISubscriptionTierItem(
                platform: .cursor,
                tierName: "Cursor Pro",
                monthlyPrice: 20,
                currency: "USD",
                quotaSummary: "标准档 · 月度快速请求池"
            )
        ]
    }

    /// Migrates persisted snapshots safely:
    /// 1. Ensures BOTH Ultra subscription tiers appear in regional comparison & ledger without overwriting user edits.
    /// 2. Removes legacy static reset-rule filler items and repairs misclassified non-reset news categories.
    /// 3. Upgrades empty or strictly-outdated API token pricing quotes to the latest late-2026 baseline.
    public mutating func migrateCatalogAndNewsIfNeeded(now: Date = Date()) {
        // 1. Upgrade legacy single-tier regional names & ensure BOTH Ultra tiers are present at the top
        for idx in regionalSubscriptions.indices {
            switch regionalSubscriptions[idx].serviceName {
            case "Google AI Ultra":
                regionalSubscriptions[idx].serviceName = "Google AI Ultra (20x)"
                if regionalSubscriptions[idx].region == .us && abs(regionalSubscriptions[idx].localPrice - 249.99) < 0.5 {
                    regionalSubscriptions[idx].previousLocalPrice = 249.99
                    regionalSubscriptions[idx].localPrice = 199.99
                }
            case "Claude Ultra (Max 20x)":
                regionalSubscriptions[idx].serviceName = "Claude Ultra (20x)"
            case "Claude Max 5x":
                regionalSubscriptions[idx].serviceName = "Claude Max (5x)"
            case "ChatGPT Pro":
                regionalSubscriptions[idx].serviceName = "ChatGPT Pro 200"
            default:
                break
            }
        }
        if selectedRegionalService == "Google AI Ultra" {
            selectedRegionalService = "Google AI Ultra (20x)"
        } else if selectedRegionalService == "Claude Ultra (Max 20x)" {
            selectedRegionalService = "Claude Ultra (20x)"
        } else if selectedRegionalService == "ChatGPT Pro" {
            selectedRegionalService = "ChatGPT Pro 200"
        }

        let defaultsRegional = Self.defaultRegionalSubscriptions()
        let existingRegionalServices = Set(regionalSubscriptions.map(\.serviceName))
        let missingHighTierRegional = defaultsRegional.filter { item in
            let low = item.serviceName.lowercased()
            let isHighTier = item.isUltraTier || low.contains("max (5x)") || low.contains("pro 100")
            return isHighTier && !existingRegionalServices.contains(item.serviceName)
        }
        if !missingHighTierRegional.isEmpty {
            regionalSubscriptions.insert(contentsOf: missingHighTierRegional, at: 0)
        }

        // 2. Upgrade legacy single-tier ledger names & ensure BOTH Ultra tiers exist while preserving `isSubscribed`
        for idx in subscriptionTiers.indices {
            switch subscriptionTiers[idx].tierName {
            case "Google AI Ultra":
                subscriptionTiers[idx].tierName = "Google AI Ultra (20x)"
                if abs(subscriptionTiers[idx].monthlyPrice - 249.99) < 0.5 {
                    subscriptionTiers[idx].monthlyPrice = 199.99
                }
            case "Claude Max 20x", "Claude Ultra (Max 20x)":
                subscriptionTiers[idx].tierName = "Claude Ultra (20x)"
            case "Claude Max 5x":
                subscriptionTiers[idx].tierName = "Claude Max (5x)"
            case "ChatGPT Pro":
                subscriptionTiers[idx].tierName = "ChatGPT Pro 200"
            default:
                break
            }
        }
        let defaultsTiers = Self.defaultOfficialSubscriptionTiers()
        let existingTierNames = Set(subscriptionTiers.map { $0.tierName.lowercased() })
        var missingTiers: [AISubscriptionTierItem] = []
        for tier in defaultsTiers {
            let low = tier.tierName.lowercased()
            if !existingTierNames.contains(low) {
                missingTiers.append(tier)
            }
        }
        if !missingTiers.isEmpty {
            subscriptionTiers.append(contentsOf: missingTiers)
        }
        let cnyRate = effectiveRate(for: "CNY")
        subscriptionTiers.sort { lhs, rhs in
            lhs.tierSortTuple(usdToCny: cnyRate) < rhs.tierSortTuple(usdToCny: cnyRate)
        }

        // 3. Strip legacy static reset-rule filler items and fix misclassified non-reset news categories
        newsItems = newsItems.compactMap { item -> AIMarketNewsItem? in
            guard !item.isLegacyResetRuleItem, item.category != .resetRule else { return nil }
            var fixed = item
            let accurateCat = fixed.resolvedCategory(relativeTo: now)
            fixed.category = accurateCat
            fixed.isResetHighlight = accurateCat.isResetCategory
            if fixed.summary.contains("点按查看原文") || fixed.summary.contains("点按阅读原文") {
                fixed.summary = fixed.summary
                    .replacingOccurrences(of: "，点按查看原文。", with: "。")
                    .replacingOccurrences(of: "，点按阅读原文或前往 X 核对。", with: "。")
            }
            return fixed
        }

        // 4. Upgrade empty or outdated token quotes to latest late-2026 baseline
        if Self.containsLegacyOutdatedQuotes(marketQuotes) {
            marketQuotes = Self.defaultFlagshipTokenQuotes()
        }
        if popularMarketQuotes.isEmpty {
            popularMarketQuotes = Self.defaultPopularTokenQuotes()
        }

        // 5. Persist genuine reset news timestamps into `quotaResetHistory` so Reset Calendar retains them
        recordResetHistoryFromNews(newsItems, now: now)
    }

    public mutating func recordResetHistoryFromNews(_ items: [AIMarketNewsItem], now: Date = Date()) {
        var existingIDs = Set(quotaResetHistory.map(\.id))
        for item in items {
            guard let pubDate = item.publishedAt else { continue }
            let cat = item.resolvedCategory(relativeTo: now)
            guard cat.isResetCategory else { continue }
            let recID = "news-\(item.id)"
            let status: AIQuotaResetStatus = (cat == .quotaReset) ? .upcoming : .completed
            let platformName: String = {
                let hay = (item.authorHandle + " " + item.title).lowercased()
                if hay.contains("mohansolo") || hay.contains("gemini") || hay.contains("antigravity") { return "Antigravity / Gemini" }
                if hay.contains("thsottiaux") || hay.contains("tibo") || hay.contains("codex") || hay.contains("openai") { return "Codex / OpenAI" }
                if hay.contains("claude") || hay.contains("anthropic") { return "Claude Code" }
                if hay.contains("cursor") { return "Cursor" }
                return item.authorHandle.isEmpty ? "AI 平台" : item.authorHandle
            }()
            if let idx = quotaResetHistory.firstIndex(where: { $0.id == recID }) {
                quotaResetHistory[idx].status = status
            } else if existingIDs.insert(recID).inserted {
                quotaResetHistory.append(
                    AIQuotaResetRecord(
                        id: recID,
                        date: pubDate,
                        platformName: platformName,
                        title: item.title,
                        detail: item.summary,
                        status: status,
                        windowKind: AIQuotaResetWindowKind.infer(from: item.title + " " + item.summary),
                        isUserManual: false
                    )
                )
            }
        }
        quotaResetHistory.sort { $0.date > $1.date }
        if quotaResetHistory.count > 60 {
            quotaResetHistory = Array(quotaResetHistory.prefix(60))
        }
    }

    /// Combines real account rolling/weekly reset schedules, persisted reset history, and genuine reset news
    /// into deduplicated calendar events clearly categorized as `已重置` (`.completed`) or `即将重置` (`.upcoming`).
    public func resetCalendarEvents(accounts: [AIQuotaAccount], now: Date = Date()) -> [AIQuotaResetCalendarEvent] {
        let cal = Calendar.current
        var events: [AIQuotaResetCalendarEvent] = []
        var seenKeys = Set<String>()

        func dayBucket(_ date: Date) -> String {
            let comps = cal.dateComponents([.year, .month, .day], from: date)
            return "\(comps.year ?? 0)-\(comps.month ?? 0)-\(comps.day ?? 0)"
        }

        func appendIfUnique(_ ev: AIQuotaResetCalendarEvent, dedupeKey: String) {
            if seenKeys.insert(dedupeKey).inserted {
                events.append(ev)
            }
        }

        // 1. Real account reset cycles (weekly + 5H rolling windows)
        for acc in accounts where acc.isEnabled && acc.hasRealData && acc.metricKind == .rollingWindow {
            let plat = acc.displayTitle
            if acc.hasValidWeekly && acc.hasWeeklyReset {
                let target = acc.weeklyResetDate
                let delta = target.timeIntervalSince(now)
                if delta > -86400 * 31 && delta < 86400 * 60 {
                    let st: AIQuotaResetStatus = delta > 0 ? .upcoming : .completed
                    let key = "acc-wk-\(acc.id.uuidString)-\(dayBucket(target))-\(st.rawValue)"
                    appendIfUnique(
                        AIQuotaResetCalendarEvent(
                            id: key,
                            date: target,
                            platformName: plat,
                            title: st == .upcoming ? "周配额即将重置" : "周配额已完成重置",
                            detail: "\(plat) 7日配额重置节点",
                            status: st,
                            windowKind: .weekly,
                            sourceBadge: "账号周期",
                            isUserManual: false
                        ),
                        dedupeKey: key
                    )
                }
                // Derive the most recent completed weekly cycle start (`weeklyResetDate - 7d`)
                if let prevCycle = cal.date(byAdding: .day, value: -7, to: target), prevCycle <= now {
                    let key = "acc-wk-prev-\(acc.id.uuidString)-\(dayBucket(prevCycle))"
                    appendIfUnique(
                        AIQuotaResetCalendarEvent(
                            id: key,
                            date: prevCycle,
                            platformName: plat,
                            title: "上周配额已重置",
                            detail: "\(plat) 上一周期 7日配额起点",
                            status: .completed,
                            windowKind: .weekly,
                            sourceBadge: "账号周期",
                            isUserManual: false
                        ),
                        dedupeKey: key
                    )
                }
            }

            if acc.hasValidFiveHour && acc.hasFiveHourReset {
                let target = acc.resetDate
                let delta = target.timeIntervalSince(now)
                if delta > -86400 * 7 && delta < 86400 * 7 {
                    let st: AIQuotaResetStatus = delta > 0 ? .upcoming : .completed
                    let key = "acc-5h-\(acc.id.uuidString)-\(dayBucket(target))-\(st.rawValue)"
                    appendIfUnique(
                        AIQuotaResetCalendarEvent(
                            id: key,
                            date: target,
                            platformName: plat,
                            title: st == .upcoming ? "5H 窗口即将重置" : "5H 窗口已重置",
                            detail: "\(plat) 滚动窗口重置时刻",
                            status: st,
                            windowKind: .fiveHour,
                            sourceBadge: "账号周期",
                            isUserManual: false
                        ),
                        dedupeKey: key
                    )
                }
            }
        }

        // 2. Persisted reset history (auto-logged account resets + historical reset news + user-marked dates)
        for rec in quotaResetHistory {
            let effectiveStatus: AIQuotaResetStatus = {
                if rec.isUserManual { return rec.status }
                if rec.status == .upcoming && rec.date < now.addingTimeInterval(-3600) {
                    return .completed
                }
                return rec.status
            }()
            let key = "hist-\(rec.id)"
            appendIfUnique(
                AIQuotaResetCalendarEvent(
                    id: rec.id,
                    date: rec.date,
                    platformName: rec.platformName,
                    title: rec.title,
                    detail: rec.detail,
                    status: effectiveStatus,
                    windowKind: rec.windowKind,
                    sourceBadge: rec.isUserManual ? "手动标记" : "历史记录",
                    isUserManual: rec.isUserManual
                ),
                dedupeKey: key
            )
        }

        // 3. Live genuine reset news items not yet in history
        for item in newsItems {
            guard let pubDate = item.publishedAt else { continue }
            let cat = item.resolvedCategory(relativeTo: now)
            guard cat.isResetCategory else { continue }
            let histKey = "hist-news-\(item.id)"
            guard !seenKeys.contains(histKey) else { continue }
            let st: AIQuotaResetStatus = (cat == .quotaReset) ? .upcoming : .completed
            let plat: String = {
                let hay = (item.authorHandle + " " + item.title).lowercased()
                if hay.contains("mohansolo") || hay.contains("gemini") || hay.contains("antigravity") { return "Antigravity / Gemini" }
                if hay.contains("thsottiaux") || hay.contains("tibo") || hay.contains("codex") || hay.contains("openai") { return "Codex / OpenAI" }
                if hay.contains("claude") || hay.contains("anthropic") { return "Claude Code" }
                if hay.contains("cursor") { return "Cursor" }
                return item.authorHandle.isEmpty ? "官方快讯" : item.authorHandle
            }()
            appendIfUnique(
                AIQuotaResetCalendarEvent(
                    id: "live-\(item.id)",
                    date: pubDate,
                    platformName: plat,
                    title: item.title,
                    detail: item.summary,
                    status: st,
                    windowKind: AIQuotaResetWindowKind.infer(from: item.title + " " + item.summary),
                    sourceBadge: item.sourceKind.labelCN,
                    isUserManual: false
                ),
                dedupeKey: histKey
            )
        }

        return events.sorted { $0.date < $1.date }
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
