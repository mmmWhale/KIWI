import Foundation
import Security
import WidgetKit
import Combine

// MARK: - Shared AppGroup Store & Secure Keychain Bridge
@MainActor
public final class AppGroupStore: ObservableObject {
    public static let shared = AppGroupStore()
    public static let appGroupID = "group.com.kiwi.duomatrix.shared"

    @Published public var glassConfig: LiquidGlassConfig {
        didSet { persistAndReload(glassConfig, key: Keys.glassConfig) }
    }
    @Published public var aiQuotas: [AIPlatformQuota] {
        didSet { persistAndReload(aiQuotas, key: Keys.aiQuotas) }
    }
    @Published public var countdownEvents: [CountdownEvent] {
        didSet { persistAndReload(countdownEvents, key: Keys.countdowns) }
    }
    @Published public var weatherSnapshot: WeatherSnapshot {
        didSet { persistAndReload(weatherSnapshot, key: Keys.weather) }
    }
    @Published public var largeFolder: LargeFolderConfig {
        didSet { persistAndReload(largeFolder, key: Keys.largeFolder) }
    }
    @Published public var schedules: [CalendarScheduleItem] {
        didSet { persistAndReload(schedules, key: Keys.schedules) }
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let glassConfig = "duomatrix.glassConfig.v1"
        static let aiQuotas = "duomatrix.aiQuotas.v1"
        static let countdowns = "duomatrix.countdowns.v1"
        static let weather = "duomatrix.weather.v1"
        static let largeFolder = "duomatrix.largeFolder.v1"
        static let schedules = "duomatrix.schedules.v1"
    }

    public init() {
        let suite = UserDefaults(suiteName: Self.appGroupID) ?? .standard
        self.defaults = suite
        self.glassConfig = Self.decode(from: suite, key: Keys.glassConfig) ?? LiquidGlassConfig()
        self.aiQuotas = Self.decode(from: suite, key: Keys.aiQuotas) ?? AIPlatformQuota.sampleDefaults
        self.countdownEvents = Self.decode(from: suite, key: Keys.countdowns) ?? CountdownEvent.sampleEvents
        self.weatherSnapshot = Self.decode(from: suite, key: Keys.weather) ?? WeatherSnapshot.sample
        self.largeFolder = Self.decode(from: suite, key: Keys.largeFolder) ?? LargeFolderConfig.sampleAIWorkspace
        self.schedules = Self.decode(from: suite, key: Keys.schedules) ?? CalendarScheduleItem.sampleList
    }

    private static func decode<T: Decodable>(from defaults: UserDefaults, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func persistAndReload<T: Encodable>(_ value: T, key: String) {
        if let encoded = try? JSONEncoder().encode(value) {
            defaults.set(encoded, forKey: key)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Keychain API Key Access (Shared Keychain Access Group)
    public func saveAPIKey(_ apiKey: String, for quotaID: UUID) {
        let account = "apikey.\(quotaID.uuidString)"
        let data = Data(apiKey.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.kiwi.duomatrix.apikeys",
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var attributes = query
        attributes[kSecValueData as String] = data
        SecItemAdd(attributes as CFDictionary, nil)
    }

    public func readAPIKey(for quotaID: UUID) -> String? {
        let account = "apikey.\(quotaID.uuidString)"
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.kiwi.duomatrix.apikeys",
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
