import Foundation
import SwiftUI

// MARK: - AI Quota Providers

public enum AIProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case codex = "codex"
    case gemini = "gemini"
    case claude = "claude"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .codex: return "CODEX"
        case .gemini: return "GEMINI"
        case .claude: return "CLAUDE"
        }
    }

    public var subtitle: String {
        switch self {
        case .codex: return "OpenAI Codex · 5h & Weekly"
        case .gemini: return "Google Gemini · 5h & Weekly"
        case .claude: return "Claude Code · Session & 7d"
        }
    }

    public var symbolName: String {
        switch self {
        case .codex: return "terminal.fill"
        case .gemini: return "sparkles"
        case .claude: return "bolt.horizontal.circle.fill"
        }
    }

    public var loginURL: URL {
        switch self {
        case .codex: return URL(string: "https://chatgpt.com/codex/settings/usage")!
        case .gemini: return URL(string: "https://gemini.google.com/usage")!
        case .claude: return URL(string: "https://claude.ai/settings/usage")!
        }
    }
}

// MARK: - Auth Source Configuration

public enum ProviderAuthMode: String, Codable, CaseIterable, Sendable {
    case webSession = "web_session"   // Built-in WKWebView login cookies / session
    case oauthToken = "oauth_token"   // Bearer access_token (+ optional refresh_token)
    case demo = "demo"                // Simulated live preview

    public var title: String {
        switch self {
        case .webSession: return "内置网页登录态"
        case .oauthToken: return "OAuth / Bearer Token"
        case .demo: return "演示预览数据"
        }
    }
}

public struct ProviderCredential: Codable, Sendable, Equatable {
    public var provider: AIProvider
    public var mode: ProviderAuthMode
    public var accessToken: String?
    public var refreshToken: String?
    public var accountId: String?     // e.g. ChatGPT-Account-Id or Claude org UUID or GCP project
    public var cookieHeader: String?  // e.g. sessionKey=... or __Secure-1PSID=...
    public var accountEmail: String?
    public var updatedAt: Date

    public init(
        provider: AIProvider,
        mode: ProviderAuthMode = .demo,
        accessToken: String? = nil,
        refreshToken: String? = nil,
        accountId: String? = nil,
        cookieHeader: String? = nil,
        accountEmail: String? = nil,
        updatedAt: Date = .now
    ) {
        self.provider = provider
        self.mode = mode
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.accountId = accountId
        self.cookieHeader = cookieHeader
        self.accountEmail = accountEmail
        self.updatedAt = updatedAt
    }
}

// MARK: - Quota Window (5-Hour Rolling & 7-Day Weekly)

public enum QuotaWindowKind: String, Codable, Sendable {
    case fiveHour = "5H"
    case weekly = "WK"
    case modelScoped = "MDL"
}

public struct QuotaWindow: Codable, Identifiable, Sendable, Equatable {
    public var id: String
    public var kind: QuotaWindowKind
    public var label: String               // "5H", "WK", "SONNET"
    public var usedPercent: Double         // Clamped 0...100
    public var windowDurationSeconds: Int  // 18000 (5h) or 604800 (7d)
    public var resetAt: Date?

    public init(
        id: String,
        kind: QuotaWindowKind,
        label: String,
        usedPercent: Double,
        windowDurationSeconds: Int,
        resetAt: Date?
    ) {
        self.id = id
        self.kind = kind
        self.label = label
        self.usedPercent = min(max(usedPercent, 0), 100)
        self.windowDurationSeconds = windowDurationSeconds
        self.resetAt = resetAt
    }

    public var remainingPercent: Double {
        max(0, 100 - usedPercent)
    }

    /// Fraction (0...1) of the current window time already elapsed, used for vTimer-style pacing comparison.
    public func elapsedWindowFraction(at now: Date = .now) -> Double? {
        guard let resetAt, windowDurationSeconds > 0 else { return nil }
        let remaining = resetAt.timeIntervalSince(now)
        if remaining <= 0 { return 1.0 }
        let elapsed = Double(windowDurationSeconds) - remaining
        return min(max(elapsed / Double(windowDurationSeconds), 0), 1)
    }

    /// Positive means burning quota faster than time passes in the window.
    public func paceDeltaPercent(at now: Date = .now) -> Double? {
        guard let elapsed = elapsedWindowFraction(at: now) else { return nil }
        return usedPercent - (elapsed * 100.0)
    }

    public func compactResetCountdown(at now: Date = .now) -> String {
        guard let resetAt else { return "--:--" }
        let seconds = max(0, Int(resetAt.timeIntervalSince(now)))
        if seconds == 0 { return "00:00" }
        let days = seconds / 86400
        let hours = (seconds % 86400) / 3600
        let minutes = (seconds % 3600) / 60
        if days > 0 {
            return String(format: "%dD%02dH", days, hours)
        }
        return String(format: "%02d:%02d", hours, minutes)
    }
}

public struct ProviderQuotaSnapshot: Codable, Identifiable, Sendable, Equatable {
    public var provider: AIProvider
    public var planLabel: String           // e.g. "PLUS", "PRO 200", "AI ULTRA", "MAX 5X"
    public var fiveHour: QuotaWindow?
    public var weekly: QuotaWindow?
    public var extraWindow: QuotaWindow?   // e.g. Spark / Sonnet / Reserve
    public var bankedResets: Int?
    public var isAllowed: Bool
    public var fetchedAt: Date
    public var errorMessage: String?

    public var id: String { provider.rawValue }

    public init(
        provider: AIProvider,
        planLabel: String,
        fiveHour: QuotaWindow?,
        weekly: QuotaWindow?,
        extraWindow: QuotaWindow? = nil,
        bankedResets: Int? = nil,
        isAllowed: Bool = true,
        fetchedAt: Date = .now,
        errorMessage: String? = nil
    ) {
        self.provider = provider
        self.planLabel = planLabel
        self.fiveHour = fiveHour
        self.weekly = weekly
        self.extraWindow = extraWindow
        self.bankedResets = bankedResets
        self.isAllowed = isAllowed
        self.fetchedAt = fetchedAt
        self.errorMessage = errorMessage
    }

    public static func sample(for provider: AIProvider, now: Date = .now) -> ProviderQuotaSnapshot {
        switch provider {
        case .codex:
            return ProviderQuotaSnapshot(
                provider: .codex,
                planLabel: "PLUS",
                fiveHour: QuotaWindow(
                    id: "codex-5h",
                    kind: .fiveHour,
                    label: "5H",
                    usedPercent: 64,
                    windowDurationSeconds: 18_000,
                    resetAt: now.addingTimeInterval(6_720) // 1h 52m
                ),
                weekly: QuotaWindow(
                    id: "codex-wk",
                    kind: .weekly,
                    label: "WK",
                    usedPercent: 41,
                    windowDurationSeconds: 604_800,
                    resetAt: now.addingTimeInterval(312_400) // 3d 14h
                ),
                bankedResets: 2,
                fetchedAt: now
            )
        case .gemini:
            return ProviderQuotaSnapshot(
                provider: .gemini,
                planLabel: "AI PRO",
                fiveHour: QuotaWindow(
                    id: "gemini-5h",
                    kind: .fiveHour,
                    label: "5H",
                    usedPercent: 38,
                    windowDurationSeconds: 18_000,
                    resetAt: now.addingTimeInterval(11_100) // 3h 05m
                ),
                weekly: QuotaWindow(
                    id: "gemini-wk",
                    kind: .weekly,
                    label: "WK",
                    usedPercent: 27,
                    windowDurationSeconds: 604_800,
                    resetAt: now.addingTimeInterval(410_400) // 4d 18h
                ),
                fetchedAt: now
            )
        case .claude:
            return ProviderQuotaSnapshot(
                provider: .claude,
                planLabel: "MAX 5X",
                fiveHour: QuotaWindow(
                    id: "claude-5h",
                    kind: .fiveHour,
                    label: "5H",
                    usedPercent: 78,
                    windowDurationSeconds: 18_000,
                    resetAt: now.addingTimeInterval(3_240) // 0h 54m
                ),
                weekly: QuotaWindow(
                    id: "claude-wk",
                    kind: .weekly,
                    label: "WK",
                    usedPercent: 53,
                    windowDurationSeconds: 604_800,
                    resetAt: now.addingTimeInterval(201_600) // 2d 08h
                ),
                fetchedAt: now
            )
        }
    }
}

// MARK: - Dot-Matrix Visual Customization (vTimer Inspired)

public enum DotPixelStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case nothingCircle = "circle"     // Classic Nothing / Braun circular LED matrix
    case retroSquare = "square"       // Sharp retro square pixel matrix
    case capsuleLED = "capsule"       // Pill-shaped horizontal LED segments

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .nothingCircle: return "圆点阵 · Nothing/博朗"
        case .retroSquare: return "方格像素 · 复古LED"
        case .capsuleLED: return "胶囊点阵 · 仪表盘"
        }
    }
}

public enum DotColorTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case nothingCrimson = "nothing_crimson"
    case braunAmber = "braun_amber"
    case codexEmerald = "codex_emerald"
    case geminiCyan = "gemini_cyan"
    case monoPaper = "mono_paper"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .nothingCrimson: return "Nothing 赤红黑底"
        case .braunAmber: return "博朗琥珀荧光"
        case .codexEmerald: return "Codex 终端翠绿"
        case .geminiCyan: return "Gemini 星云冰蓝"
        case .monoPaper: return "极简白昼墨点"
        }
    }

    public var activeColor: Color {
        switch self {
        case .nothingCrimson: return Color(red: 1.0, green: 0.22, blue: 0.24)
        case .braunAmber: return Color(red: 1.0, green: 0.65, blue: 0.12)
        case .codexEmerald: return Color(red: 0.16, green: 0.94, blue: 0.58)
        case .geminiCyan: return Color(red: 0.32, green: 0.78, blue: 1.0)
        case .monoPaper: return Color(red: 0.08, green: 0.09, blue: 0.11)
        }
    }

    public var secondaryAccent: Color {
        switch self {
        case .nothingCrimson: return .white
        case .braunAmber: return Color(red: 1.0, green: 0.86, blue: 0.56)
        case .codexEmerald: return Color(red: 0.72, green: 1.0, blue: 0.86)
        case .geminiCyan: return Color(red: 0.76, green: 0.90, blue: 1.0)
        case .monoPaper: return Color(red: 0.88, green: 0.18, blue: 0.20)
        }
    }

    public var cardBackground: Color {
        switch self {
        case .nothingCrimson: return Color(red: 0.06, green: 0.06, blue: 0.07)
        case .braunAmber: return Color(red: 0.08, green: 0.07, blue: 0.06)
        case .codexEmerald: return Color(red: 0.04, green: 0.07, blue: 0.06)
        case .geminiCyan: return Color(red: 0.05, green: 0.07, blue: 0.10)
        case .monoPaper: return Color(red: 0.95, green: 0.95, blue: 0.93)
        }
    }

    public var inactiveDotColor: Color {
        switch self {
        case .monoPaper:
            return Color.black.opacity(0.09)
        default:
            return Color.white.opacity(0.09)
        }
    }

    public var primaryTextColor: Color {
        switch self {
        case .monoPaper: return Color(red: 0.08, green: 0.09, blue: 0.11)
        default: return .white
        }
    }
}

public enum WidgetMetricMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case dualQuotaAndReset = "dual_quota_reset"     // Codex + Gemini 5h/WK + Reset countdown
    case singleProviderDeep = "single_deep"         // Single provider 5h matrix + Weekly + Pace
    case quotaWithTimeProgress = "quota_vtimer"     // AI Quota + vTimer Today/Week dot progress

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .dualQuotaAndReset: return "双平台 5h/周额度对照"
        case .singleProviderDeep: return "单平台深度点阵 + 重置倒计时"
        case .quotaWithTimeProgress: return "AI 额度 × vTimer 今日/周流逝点阵"
        }
    }
}

public struct WidgetPreset: Codable, Identifiable, Sendable, Equatable {
    public var id: String
    public var title: String
    public var mode: WidgetMetricMode
    public var primaryProvider: AIProvider
    public var secondaryProvider: AIProvider
    public var showRemainingInsteadOfUsed: Bool
    public var showGhostMatrixDots: Bool
    public var pixelStyle: DotPixelStyle
    public var theme: DotColorTheme

    public init(
        id: String = UUID().uuidString,
        title: String,
        mode: WidgetMetricMode,
        primaryProvider: AIProvider,
        secondaryProvider: AIProvider = .gemini,
        showRemainingInsteadOfUsed: Bool = false,
        showGhostMatrixDots: Bool = true,
        pixelStyle: DotPixelStyle = .nothingCircle,
        theme: DotColorTheme = .nothingCrimson
    ) {
        self.id = id
        self.title = title
        self.mode = mode
        self.primaryProvider = primaryProvider
        self.secondaryProvider = secondaryProvider
        self.showRemainingInsteadOfUsed = showRemainingInsteadOfUsed
        self.showGhostMatrixDots = showGhostMatrixDots
        self.pixelStyle = pixelStyle
        self.theme = theme
    }

    public static let defaults: [WidgetPreset] = [
        WidgetPreset(
            id: "preset-duo-cockpit",
            title: "Duo 双屏 AI 额度总览",
            mode: .dualQuotaAndReset,
            primaryProvider: .codex,
            secondaryProvider: .gemini,
            showRemainingInsteadOfUsed: false,
            showGhostMatrixDots: true,
            pixelStyle: .nothingCircle,
            theme: .nothingCrimson
        ),
        WidgetPreset(
            id: "preset-codex-5h",
            title: "Codex 5h 窗口点阵计",
            mode: .quotaWithTimeProgress,
            primaryProvider: .codex,
            secondaryProvider: .claude,
            showRemainingInsteadOfUsed: true,
            showGhostMatrixDots: true,
            pixelStyle: .retroSquare,
            theme: .codexEmerald
        ),
        WidgetPreset(
            id: "preset-gemini-amber",
            title: "Gemini × 博朗时间流速",
            mode: .singleProviderDeep,
            primaryProvider: .gemini,
            secondaryProvider: .codex,
            showRemainingInsteadOfUsed: false,
            showGhostMatrixDots: true,
            pixelStyle: .capsuleLED,
            theme: .braunAmber
        )
    ]
}
