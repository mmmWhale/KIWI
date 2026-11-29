import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
public final class DuoAppModel {
    public var snapshots: [AIProvider: ProviderQuotaSnapshot] = [:]
    public var presets: [WidgetPreset] = []
    public var credentials: [AIProvider: ProviderCredential] = [:]

    public var selectedPresetID: String = ""
    public var isRefreshing: Bool = false
    public var lastSyncBanner: String?
    public var posture: DuoPostureState = .innerFlat
    public var hingeDegrees: Double = 180.0
    public var unfoldPulseTrigger: Int = 0

    public init() {
        reloadFromStore()
    }

    public func reloadFromStore() {
        snapshots = SharedQuotaStore.shared.loadSnapshots()
        presets = SharedQuotaStore.shared.loadPresets()
        for provider in AIProvider.allCases {
            credentials[provider] = SharedKeychainStore.loadCredential(for: provider)
        }
        if selectedPresetID.isEmpty || !presets.contains(where: { $0.id == selectedPresetID }) {
            selectedPresetID = presets.first?.id ?? WidgetPreset.defaults[0].id
        }
    }

    public var selectedPreset: WidgetPreset {
        get {
            presets.first(where: { $0.id == selectedPresetID }) ?? presets.first ?? WidgetPreset.defaults[0]
        }
        set {
            if let idx = presets.firstIndex(where: { $0.id == newValue.id }) {
                presets[idx] = newValue
            } else {
                presets.append(newValue)
                selectedPresetID = newValue.id
            }
            SharedQuotaStore.shared.savePresets(presets, reloadWidgets: true)
        }
    }

    public func addNewPreset() {
        let count = presets.count + 1
        let created = WidgetPreset(
            title: "自定义点阵组件 #\(count)",
            mode: .quotaWithTimeProgress,
            primaryProvider: .codex,
            secondaryProvider: .gemini,
            showRemainingInsteadOfUsed: false,
            showGhostMatrixDots: true,
            pixelStyle: .nothingCircle,
            theme: .nothingCrimson
        )
        presets.append(created)
        selectedPresetID = created.id
        SharedQuotaStore.shared.savePresets(presets, reloadWidgets: true)
    }

    public func deletePreset(id: String) {
        guard presets.count > 1 else { return }
        presets.removeAll { $0.id == id }
        if selectedPresetID == id {
            selectedPresetID = presets.first?.id ?? ""
        }
        SharedQuotaStore.shared.savePresets(presets, reloadWidgets: true)
    }

    public func saveCredential(_ credential: ProviderCredential) async {
        try? SharedKeychainStore.saveCredential(credential)
        credentials[credential.provider] = credential
        await refreshProvider(credential.provider)
    }

    public func refreshAllProviders() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        var errors: [String] = []
        for provider in AIProvider.allCases {
            let cred = credentials[provider] ?? SharedKeychainStore.loadCredential(for: provider)
            do {
                let snap = try await QuotaNetworkService.shared.fetchSnapshot(for: provider, credential: cred)
                snapshots[provider] = snap
            } catch {
                var existing = snapshots[provider] ?? .sample(for: provider)
                existing.errorMessage = error.localizedDescription
                snapshots[provider] = existing
                errors.append("\(provider.displayName): \(error.localizedDescription)")
            }
        }
        SharedQuotaStore.shared.saveSnapshots(snapshots, reloadWidgets: true)
        lastSyncBanner = errors.isEmpty ? "已同步全部平台 5h / 每周额度并刷新桌面组件" : errors.joined(separator: " | ")
    }

    public func refreshProvider(_ provider: AIProvider) async {
        let cred = credentials[provider] ?? SharedKeychainStore.loadCredential(for: provider)
        do {
            let snap = try await QuotaNetworkService.shared.fetchSnapshot(for: provider, credential: cred)
            snapshots[provider] = snap
            SharedQuotaStore.shared.saveSnapshots(snapshots, reloadWidgets: true)
            lastSyncBanner = "\(provider.displayName) 最新额度已同步"
        } catch {
            var existing = snapshots[provider] ?? .sample(for: provider)
            existing.errorMessage = error.localizedDescription
            snapshots[provider] = existing
            lastSyncBanner = error.localizedDescription
        }
    }

    public func handleHingeUpdate(newPosture: DuoPostureState, degrees: Double) {
        let wasOuter = (posture == .compactOuter)
        posture = newPosture
        hingeDegrees = degrees
        if wasOuter && newPosture != .compactOuter {
            unfoldPulseTrigger += 1
        }
    }
}
