import Foundation
import SwiftUI

// MARK: - Supported AI Providers & Quota Tracking Modes
public enum AIProviderKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case openAI = "openai"
    case claude = "claude"
    case gemini = "gemini"
    case deepSeek = "deepseek"
    case cursor = "cursor"
    case openRouter = "openrouter"
    case custom = "custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .openAI: return "OpenAI"
        case .claude: return "Claude"
        case .gemini: return "Gemini"
        case .deepSeek: return "DeepSeek"
        case .cursor: return "Cursor"
        case .openRouter: return "OpenRouter"
        case .custom: return "Custom AI"
        }
    }

    public var shortCode: String {
        switch self {
        case .openAI: return "OAI"
        case .claude: return "CLD"
        case .gemini: return "GEM"
        case .deepSeek: return "DSK"
        case .cursor: return "CSR"
        case .openRouter: return "OPR"
        case .custom: return "API"
        }
    }

    public var brandColor: Color {
        switch self {
        case .openAI: return Color(red: 0.06, green: 0.64, blue: 0.50)
        case .claude: return Color(red: 0.85, green: 0.47, blue: 0.34)
        case .gemini: return Color(red: 0.31, green: 0.56, blue: 0.98)
        case .deepSeek: return Color(red: 0.30, green: 0.42, blue: 0.99)
        case .cursor: return Color(red: 0.62, green: 0.48, blue: 1.00)
        case .openRouter: return Color(red: 0.95, green: 0.42, blue: 0.60)
        case .custom: return Color(red: 1.00, green: 0.58, blue: 0.18)
        }
    }

    public var systemSymbol: String {
        switch self {
        case .openAI: return "sparkles"
        case .claude: return "brain.head.profile"
        case .gemini: return "wand.and.stars"
        case .deepSeek: return "waveform.path.ecg"
        case .cursor: return "terminal.fill"
        case .openRouter: return "point.3.connected.trianglepath.dotted"
        case .custom: return "server.rack"
        }
    }
}

public enum QuotaBillingMode: String, Codable, CaseIterable, Sendable {
    case apiBalance = "api_balance"           // Prepaid credit balance ($ / ¥) fetched via API Key
    case slidingWindow = "sliding_window"     // e.g. Claude Max/Pro 5-hour sliding window quota
    case monthlyCycle = "monthly_cycle"       // e.g. Cursor 500 Fast Requests / monthly token budget
}

public enum QuotaHealthState: String, Codable, Sendable {
    case healthy    // >= 30% remaining
    case warning    // 12% ..< 30% remaining
    case critical   // < 12% remaining
}

public struct AIPlatformQuota: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var provider: AIProviderKind
    public var customTitle: String
    public var planLabel: String              // e.g. "API Tier 4", "Max 5x Window", "Pro 500"
    public var billingMode: QuotaBillingMode
    public var unitSymbol: String             // "$", "¥", "REQ", "%"
    public var totalQuota: Double             // e.g. 100.0 ($100) or 500 (requests)
    public var remainingQuota: Double         // e.g. 64.20 ($64.20 left) or 158 (requests left)
    public var windowResetDate: Date?         // Next window or monthly cycle reset timestamp
    public var apiEndpoint: String?           // Optional custom endpoint
    public var isPinnedToCover: Bool          // Prioritized on iPhone Duo 5.4" Cover Screen
    public var dailyBurnTrend: [Double]       // Last 7 intervals for dot-matrix bar sparkline
    public var lastSyncedAt: Date

    public init(
        id: UUID = UUID(),
        provider: AIProviderKind,
        customTitle: String? = nil,
        planLabel: String,
        billingMode: QuotaBillingMode,
        unitSymbol: String,
        totalQuota: Double,
        remainingQuota: Double,
        windowResetDate: Date? = nil,
        apiEndpoint: String? = nil,
        isPinnedToCover: Bool = false,
        dailyBurnTrend: [Double] = [0.35, 0.52, 0.48, 0.76, 0.61, 0.84, 0.58],
        lastSyncedAt: Date = Date()
    ) {
        self.id = id
        self.provider = provider
        self.customTitle = customTitle ?? provider.displayName
        self.planLabel = planLabel
        self.billingMode = billingMode
        self.unitSymbol = unitSymbol
        self.totalQuota = max(0.01, totalQuota)
        self.remainingQuota = max(0, remainingQuota)
        self.windowResetDate = windowResetDate
        self.apiEndpoint = apiEndpoint
        self.isPinnedToCover = isPinnedToCover
        self.dailyBurnTrend = dailyBurnTrend
        self.lastSyncedAt = lastSyncedAt
    }

    public var remainingRatio: Double {
        min(max(remainingQuota / max(totalQuota, 0.001), 0.0), 1.0)
    }

    public var usedRatio: Double {
        1.0 - remainingRatio
    }

    public var remainingPercentInt: Int {
        Int((remainingRatio * 100.0).rounded())
    }

    public var healthState: QuotaHealthState {
        if remainingRatio < 0.12 { return .critical }
        if remainingRatio < 0.30 { return .warning }
        return .healthy
    }

    /// Formatted compact string tailored for 5x7 vTimer Dot-Matrix rendering
    public var matrixValueText: String {
        switch unitSymbol {
        case "$", "¥":
            return String(format: "%@%.1f", unitSymbol, remainingQuota)
        case "%":
            return "\(remainingPercentInt)%"
        default:
            return "\(Int(remainingQuota.rounded()))"
        }
    }

    /// Formatted reset countdown in HH:MM or Xd for dot-matrix sub-readout
    public func resetCountdownString(from now: Date = Date()) -> String? {
        guard let target = windowResetDate else { return nil }
        let diff = max(0, Int(target.timeIntervalSince(now)))
        if diff >= 86400 {
            let days = diff / 86400
            return "\(days)D"
        } else {
            let hrs = diff / 3600
            let mins = (diff % 3600) / 60
            return String(format: "%02d:%02d", hrs, mins)
        }
    }

    public static var sampleDefaults: [AIPlatformQuota] {
        let now = Date()
        return [
            AIPlatformQuota(
                provider: .claude,
                planLabel: "Max 5x · 5h Window",
                billingMode: .slidingWindow,
                unitSymbol: "%",
                totalQuota: 100,
                remainingQuota: 78,
                windowResetDate: now.addingTimeInterval(6140),
                isPinnedToCover: true,
                dailyBurnTrend: [0.42, 0.65, 0.80, 0.55, 0.90, 0.72, 0.48]
            ),
            AIPlatformQuota(
                provider: .openAI,
                planLabel: "API Tier 4 Credits",
                billingMode: .apiBalance,
                unitSymbol: "$",
                totalQuota: 100.0,
                remainingQuota: 64.5,
                windowResetDate: now.addingTimeInterval(86400 * 12),
                isPinnedToCover: true,
                dailyBurnTrend: [0.30, 0.45, 0.52, 0.68, 0.60, 0.74, 0.55]
            ),
            AIPlatformQuota(
                provider: .gemini,
                planLabel: "AI Studio Pay-as-you-go",
                billingMode: .apiBalance,
                unitSymbol: "$",
                totalQuota: 150.0,
                remainingQuota: 118.2,
                windowResetDate: now.addingTimeInterval(86400 * 18),
                isPinnedToCover: false,
                dailyBurnTrend: [0.20, 0.35, 0.44, 0.40, 0.58, 0.62, 0.49]
            ),
            AIPlatformQuota(
                provider: .deepSeek,
                planLabel: "DeepSeek API 余额",
                billingMode: .apiBalance,
                unitSymbol: "¥",
                totalQuota: 200.0,
                remainingQuota: 156.8,
                isPinnedToCover: false,
                dailyBurnTrend: [0.25, 0.38, 0.60, 0.42, 0.51, 0.47, 0.36]
            ),
            AIPlatformQuota(
                provider: .cursor,
                planLabel: "Pro Fast Requests",
                billingMode: .monthlyCycle,
                unitSymbol: "REQ",
                totalQuota: 500,
                remainingQuota: 184,
                windowResetDate: now.addingTimeInterval(86400 * 6),
                isPinnedToCover: false,
                dailyBurnTrend: [0.55, 0.72, 0.68, 0.85, 0.79, 0.91, 0.64]
            ),
            AIPlatformQuota(
                provider: .openRouter,
                planLabel: "Unified Credits",
                billingMode: .apiBalance,
                unitSymbol: "$",
                totalQuota: 50.0,
                remainingQuota: 9.4,
                isPinnedToCover: false,
                dailyBurnTrend: [0.48, 0.62, 0.77, 0.84, 0.90, 0.88, 0.92]
            )
        ]
    }
}
