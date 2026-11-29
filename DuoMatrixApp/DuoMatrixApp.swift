import BackgroundTasks
import SwiftUI
import WidgetKit

@main
struct DuoMatrixApp: App {
    @State private var model = DuoAppModel()
    private static let bgRefreshTaskID = "com.duomatrix.vtimer.quotarefresh"

    init() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.bgRefreshTaskID, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Self.handleBackgroundQuotaRefresh(refreshTask)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootDuoTabContainer(model: model)
                .onOpenURL { url in
                    handleDeepLink(url)
                }
                .task {
                    scheduleNextBackgroundRefresh()
                    await model.refreshAllProviders()
                }
        }
    }

    private func handleDeepLink(_ url: URL) {
        // Supports duomatrix://studio?preset=<id> or duomatrix://refresh
        guard url.scheme == "duomatrix" else { return }
        if url.host == "refresh" {
            Task { await model.refreshAllProviders() }
        }
    }

    private func scheduleNextBackgroundRefresh() {
        let req = BGAppRefreshTaskRequest(identifier: Self.bgRefreshTaskID)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    private static func handleBackgroundQuotaRefresh(_ task: BGAppRefreshTask) {
        let work = Task {
            var current = SharedQuotaStore.shared.loadSnapshots()
            for provider in AIProvider.allCases {
                let cred = SharedKeychainStore.loadCredential(for: provider)
                if cred.mode != .demo,
                   let fresh = try? await QuotaNetworkService.shared.fetchSnapshot(for: provider, credential: cred) {
                    current[provider] = fresh
                }
            }
            SharedQuotaStore.shared.saveSnapshots(current, reloadWidgets: true)
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = {
            work.cancel()
        }
    }
}

// MARK: - Root Tab Container Optimized for iPhone Duo's Vertical Trailing Rail

struct RootDuoTabContainer: View {
    @Bindable var model: DuoAppModel

    var body: some View {
        TabView {
            Tab("额度总览", systemImage: "dot.radiowaves.left.and.right") {
                QuotaDashboardView(model: model)
            }

            Tab("组件工坊", systemImage: "square.grid.2x2.fill") {
                WidgetStudioView(model: model)
            }

            Tab("连接设置", systemImage: "key.horizontal.fill") {
                SettingsOverviewView(model: model)
            }
        }
        .duoPreferTabBarInVerticalRail()
        .onDuoHingePostureChange { posture, degrees in
            model.handleHingeUpdate(newPosture: posture, degrees: degrees)
        }
    }
}

// MARK: - Settings & Fold Diagnostics Tab

struct SettingsOverviewView: View {
    @Bindable var model: DuoAppModel
    @State private var editingProvider: AIProvider?

    var body: some View {
        NavigationStack {
            List {
                Section("AI 平台直连账号") {
                    ForEach(AIProvider.allCases) { provider in
                        let cred = model.credentials[provider] ?? ProviderCredential(provider: provider)
                        Button {
                            editingProvider = provider
                        } label: {
                            HStack {
                                Label(provider.displayName, systemImage: provider.symbolName)
                                Spacer()
                                Text(cred.mode.title)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("iPhone Duo 硬件与双屏适配状态") {
                    LabeledContent("当前折叠姿态", value: model.posture.rawValue)
                    LabeledContent("铰链角度", value: "\(Int(model.hingeDegrees))°")
                    LabeledContent("外屏逻辑尺寸", value: "466 × 678 pt (@3x)")
                    LabeledContent("内屏逻辑尺寸", value: "951 × 669 pt (@3x)")
                    LabeledContent("中央折痕避让带", value: "40 pt ReservedRegion.division")
                }

                if let banner = model.lastSyncBanner {
                    Section("最近同步日志") {
                        Text(banner)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("连接与 Duo 适配")
            .sheet(item: $editingProvider) { provider in
                ProviderAuthSheet(model: model, provider: provider)
            }
        }
        .preferredColorScheme(.dark)
    }
}
