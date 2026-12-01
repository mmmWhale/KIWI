import SwiftUI
import WidgetKit

@MainActor
final class StudioModel: ObservableObject {
    @Published private(set) var board = Board.load()
    @Published var weatherError: String?
    @Published var quotaError: String?
    @Published private(set) var lastQuotaContact: Date?
    @Published var route: Module?
    @Published var guide = false
    @Published var launchError: String?
    private var lastSaved = Date.distantPast
    private var lastQuotaReload = Date.distantPast

    init() {
        // Preserve the selected legacy snapshot offline and discard old network addresses.
        guard !board.prefs.usesPairedQuota else { return }
        do {
            if let feed = board.feed { try QuotaDisk.save(feed, source: "") }
            if !board.prefs.feedURL.isEmpty { change { $0.feedURL = "" } }
            for key in SharedStore.defaults.dictionaryRepresentation().keys where key.hasPrefix("quota.") {
                SharedStore.defaults.removeObject(forKey: key)
            }
        } catch { quotaError = "本机快照暂未迁移，请解锁手机后再打开 Duo。" }
    }

    func change(_ edit: (inout Preferences) -> Void) {
        edit(&board.prefs)
        SharedStore.write(board.prefs, key: "preferences.v1")
        WidgetCenter.shared.reloadAllTimelines()
    }
    func monitor() async {
        var sampler = SystemSampler()
        while !Task.isCancelled {
            let reading = sampler.sample()
            board.system = reading
            if reading.cpu != nil && reading.time.timeIntervalSince(lastSaved) >= 60 {
                SharedStore.write(reading, key: "system")
                lastSaved = reading.time
            }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
        }
    }
    func onBackground() {
        lastQuotaContact = nil
        if let reading = board.system { SharedStore.write(reading, key: "system") }
    }
    func refreshWeather(force: Bool = false) async {
        let city = board.prefs.city
        if let cache = SharedStore.read(SharedStore.weatherKey(city), as: WeatherReading.self) { board.weather = cache }
        if !force, let weather = board.weather, weather.city == city, -60...900 ~= Date().timeIntervalSince(weather.time) { return }
        do {
            let fresh = try await RemoteData.weather(city)
            guard !Task.isCancelled, board.prefs.city == city else { return }
            board.weather = fresh
            SharedStore.write(fresh, key: SharedStore.weatherKey(city))
            weatherError = nil
            WidgetCenter.shared.reloadTimelines(ofKind: "duo.weather")
        } catch { if !Task.isCancelled && board.prefs.city == city { weatherError = error.localizedDescription } }
    }
    func selectCity(_ city: City) async {
        change { $0.city = city }
        board.weather = SharedStore.read(SharedStore.weatherKey(city), as: WeatherReading.self)
        weatherError = nil
        await refreshWeather(force: true)
    }
    func watchQuota() async {
        let source = board.prefs.feedURL
        guard board.prefs.usesPairedQuota else { return }
        var delay = 3
        var connection: QuotaConnection?
        while !Task.isCancelled && board.prefs.feedURL == source {
            do {
                if connection == nil {
                    let pair = try QuotaVault.load()
                    guard pair.source == source else { throw DuoError("请重新配对电脑。") }
                    connection = QuotaConnection(pair)
                }
                let feed = try await connection?.read()
                guard !Task.isCancelled, board.prefs.feedURL == source else { return }
                if let feed {
                    board.feed = try QuotaDisk.saveLive(feed, source: source)
                    if Date().timeIntervalSince(lastQuotaReload) >= 60 {
                        WidgetCenter.shared.reloadTimelines(ofKind: "duo.quota")
                        lastQuotaReload = Date()
                    }
                }
                lastQuotaContact = Date()
                quotaError = nil
                delay = 3
            } catch {
                guard !Task.isCancelled, board.prefs.feedURL == source else { return }
                connection = nil
                quotaError = "电脑暂未连接，显示上次采样。请检查同一 Wi-Fi、电脑桥接程序和配对码。"
                delay = min(30, delay * 2)
            }
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
        }
    }
    func pairQuota(_ code: String) async throws {
        let connection = try QuotaConnection(QuotaPair(code: code))
        let pair = try await connection.enroll()
        try Task.checkCancellation()
        try QuotaVault.save(pair)
        let old = board.prefs.feedURL
        board.feed = nil
        change { $0.feedURL = pair.source }
        if old != pair.source { QuotaDisk.remove(old) }
        quotaError = nil
        lastQuotaContact = Date()
    }
    func useOfflineQuota(_ feed: QuotaFeed?) throws {
        let old = board.prefs.feedURL
        if let feed { try QuotaDisk.save(feed, source: "") }
        try QuotaVault.clear()
        change { $0.feedURL = ""; $0.quotaID = "" }
        if old != "" || feed == nil { QuotaDisk.remove(old) }
        board.feed = feed
        quotaError = nil
        lastQuotaContact = nil
    }
    func handle(_ url: URL, open: OpenURLAction) {
        guard url.scheme == "duostudio" else { return }
        switch url.host {
        case "module": route = Module(rawValue: url.lastPathComponent)
        case "launch":
            guard let id = UUID(uuidString: url.lastPathComponent), let item = board.prefs.apps.first(where: { $0.id == id }) else {
                route = .folder
                launchError = "这个入口已移除。"
                return
            }
            launch(item, open: open)
        default: break
        }
    }
    func launch(_ item: LaunchItem, open: OpenURLAction) {
        guard let url = LaunchItem.destination(item.address) else { launchError = "应用地址无效。"; return }
        open(url) { accepted in
            if !accepted { self.launchError = "无法打开「\(item.name)」。请确认已安装应用并检查启动链接。" }
        }
    }
}

@main
struct DuoApp: App {
    @StateObject private var studio = StudioModel()
    var body: some Scene {
        WindowGroup { StudioView().environmentObject(studio) }
    }
}
