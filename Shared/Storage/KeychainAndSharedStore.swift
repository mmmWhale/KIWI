import Foundation
import Security
#if canImport(WidgetKit)
import WidgetKit
#endif

public enum DuoMatrixConstants {
    public static let appGroupID = "group.com.duomatrix.vtimer"
    public static let keychainService = "com.duomatrix.vtimer.credentials"
    public static let snapshotsKey = "duomatrix.provider.snapshots.v1"
    public static let presetsKey = "duomatrix.widget.presets.v1"
}

// MARK: - App Group Keychain Store (Shared Between iOS App & WidgetKit)

public enum SharedKeychainStore {
    public static func saveCredential(_ credential: ProviderCredential) throws {
        let data = try JSONEncoder().encode(credential)
        let account = credential.provider.rawValue

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: DuoMatrixConstants.keychainService,
            kSecAttrAccount as String: account
        ]

        SecItemDelete(baseQuery as CFDictionary)

        var insertQuery = baseQuery
        insertQuery[kSecValueData as String] = data
        insertQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

        let status = SecItemAdd(insertQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    public static func loadCredential(for provider: AIProvider) -> ProviderCredential {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: DuoMatrixConstants.keychainService,
            kSecAttrAccount as String: provider.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let decoded = try? JSONDecoder().decode(ProviderCredential.self, from: data) else {
            return ProviderCredential(provider: provider, mode: .demo)
        }
        return decoded
    }

    public static func clearCredential(for provider: AIProvider) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: DuoMatrixConstants.keychainService,
            kSecAttrAccount as String: provider.rawValue
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - App Group Shared Snapshot & Preset Cache

public final class SharedQuotaStore: @unchecked Sendable {
    public static let shared = SharedQuotaStore()

    private let defaults: UserDefaults

    public init() {
        self.defaults = UserDefaults(suiteName: DuoMatrixConstants.appGroupID) ?? .standard
    }

    public func loadSnapshots() -> [AIProvider: ProviderQuotaSnapshot] {
        guard let data = defaults.data(forKey: DuoMatrixConstants.snapshotsKey),
              let list = try? JSONDecoder().decode([ProviderQuotaSnapshot].self, from: data) else {
            var initial: [AIProvider: ProviderQuotaSnapshot] = [:]
            for provider in AIProvider.allCases {
                initial[provider] = .sample(for: provider)
            }
            return initial
        }
        return Dictionary(uniqueKeysWithValues: list.map { ($0.provider, $0) })
    }

    public func saveSnapshots(_ map: [AIProvider: ProviderQuotaSnapshot], reloadWidgets: Bool = true) {
        let ordered = AIProvider.allCases.compactMap { map[$0] }
        if let data = try? JSONEncoder().encode(ordered) {
            defaults.set(data, forKey: DuoMatrixConstants.snapshotsKey)
        }
        #if canImport(WidgetKit)
        if reloadWidgets {
            WidgetCenter.shared.reloadAllTimelines()
        }
        #endif
    }

    public func loadPresets() -> [WidgetPreset] {
        guard let data = defaults.data(forKey: DuoMatrixConstants.presetsKey),
              let presets = try? JSONDecoder().decode([WidgetPreset].self, from: data),
              !presets.isEmpty else {
            return WidgetPreset.defaults
        }
        return presets
    }

    public func savePresets(_ presets: [WidgetPreset], reloadWidgets: Bool = true) {
        if let data = try? JSONEncoder().encode(presets) {
            defaults.set(data, forKey: DuoMatrixConstants.presetsKey)
        }
        #if canImport(WidgetKit)
        if reloadWidgets {
            WidgetCenter.shared.reloadAllTimelines()
        }
        #endif
    }
}
