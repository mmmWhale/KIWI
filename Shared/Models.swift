import Foundation
import CryptoKit

enum Module: String, CaseIterable, Identifiable, Codable {
    case clock, countdown, calendar, quota, system, weather, folder
    var id: Self { self }
    var title: String {
        switch self {
        case .clock: return "点阵时钟"
        case .countdown: return "专注倒计时"
        case .calendar: return "日历"
        case .quota: return "平台额度"
        case .system: return "系统监控"
        case .weather: return "天气"
        case .folder: return "应用文件夹"
        }
    }
    var symbol: String {
        switch self {
        case .clock: return "clock"
        case .countdown: return "timer"
        case .calendar: return "calendar"
        case .quota: return "chart.bar.xaxis"
        case .system: return "waveform.path.ecg"
        case .weather: return "cloud.sun"
        case .folder: return "square.grid.2x2"
        }
    }
    var link: URL { URL(string: "duostudio://module/\(rawValue)")! }
}

enum Look: String, CaseIterable, Codable, Identifiable {
    case liquid, frost, material
    var id: Self { self }
    var title: String {
        switch self {
        case .liquid: return "Liquid Glass"
        case .frost: return "高斯玻璃"
        case .material: return "Material"
        }
    }
}
enum Meter: String, CaseIterable, Codable { case bar, ring }

struct Countdown: Codable {
    var title = "专注时间"
    var duration: TimeInterval = 1500
    var held: TimeInterval = 1500
    var end: Date?

    func remaining(at date: Date) -> TimeInterval {
        min(duration, max(0, end?.timeIntervalSince(date) ?? held))
    }
    func fraction(at date: Date) -> Double { remaining(at: date) / max(1, duration) }
    mutating func toggle(at date: Date) {
        let seconds = remaining(at: date)
        if end != nil && seconds > 0 {
            held = seconds
            end = nil
        } else {
            held = seconds > 0 ? seconds : duration
            end = date.addingTimeInterval(held)
        }
    }
    mutating func reset() { end = nil; held = duration }
}

struct City: Codable, Equatable {
    var name: String
    var latitude: Double
    var longitude: Double
    static let shanghai = City(name: "上海", latitude: 31.2304, longitude: 121.4737)
}
struct WeatherReading: Codable {
    var city: City
    var time: Date
    var temperature: Double
    var code: Int
    var isDay: Bool
    var description: String {
        switch code {
        case 0: return "晴"
        case 1, 2: return "少云"
        case 3: return "阴"
        case 45, 48: return "雾"
        case 51...57: return "毛毛雨"
        case 61...67, 80...82: return "雨"
        case 71...77, 85, 86: return "雪"
        case 95...99: return "雷雨"
        default: return "天气观测"
        }
    }
    var symbol: String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.rain.fill"
        }
    }
}

struct SystemReading: Codable {
    let time: Date
    let cpu: Double?
    let memory: Double?
    let totalBytes: UInt64
}

struct LaunchItem: Codable, Identifiable {
    var id = UUID()
    var name: String
    var address: String
    var symbol: String
    var tint: Int
    static let defaults = [
        LaunchItem(id: UUID(uuidString: "65C78859-3194-4ABC-AAB3-258686785AD1")!, name: "地图", address: "https://maps.apple.com/", symbol: "map.fill", tint: 0),
        LaunchItem(id: UUID(uuidString: "F9B12079-858A-4C4B-BC5A-A5768AE10597")!, name: "音乐", address: "music://", symbol: "music.note", tint: 1),
        LaunchItem(id: UUID(uuidString: "A144730F-5625-4618-827A-3A48519F6CD4")!, name: "快捷指令", address: "shortcuts://", symbol: "square.3.layers.3d", tint: 2)
    ]
    static func destination(_ value: String) -> URL? {
        guard let url = URL(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              !["file", "javascript", "data", "duostudio", "about"].contains(scheme)
        else { return nil }
        if ["https", "http"].contains(scheme) && url.host?.isEmpty != false { return nil }
        return url
    }
    var link: URL { URL(string: "duostudio://launch/\(id.uuidString)")! }
}

struct QuotaRow: Codable, Identifiable {
    let platform: String
    let window: String
    let usedPercent: Double?
    let remainingAmount: Double?
    let resetsAt: Date?
    let measuredAt: Date?
    var id: String { "\(platform.utf8.count):\(platform)\(window)" }
    var valueText: String {
        if let usedPercent { return "\(Int(usedPercent.rounded()))%" }
        return remainingAmount.map { $0.formatted(.number.precision(.fractionLength(0...2))) } ?? "—"
    }
    var label: String { usedPercent == nil ? "剩余量" : "已用" }
    func sampleStatus(at now: Date, fallback: Date) -> String {
        let age = now.timeIntervalSince(measuredAt ?? fallback)
        if age < -60 { return "检查设备时间" }
        if let resetsAt, resetsAt <= now { return "上期数据" }
        return age >= 120 ? "等平台更新" : "最近采样"
    }
}
struct QuotaFeed: Codable {
    let updatedAt: Date
    let quotas: [QuotaRow]
    static func parse(_ data: Data) throws -> Self {
        guard data.count <= 256_000 else { throw DuoError("额度文件超过 256 KB。") }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { reader in
            let raw = try reader.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            if let date = formatter.date(from: raw) { return date }
            formatter.formatOptions.insert(.withFractionalSeconds)
            guard let date = formatter.date(from: raw) else { throw DuoError("时间需要使用 ISO 8601 格式。") }
            return date
        }
        let feed = try decoder.decode(Self.self, from: data)
        guard feed.quotas.count <= 100, Set(feed.quotas.map(\.id)).count == feed.quotas.count,
              feed.quotas.allSatisfy({ row in
                  !row.platform.trimmingCharacters(in: .whitespaces).isEmpty &&
                  !row.window.trimmingCharacters(in: .whitespaces).isEmpty &&
                  (row.usedPercent.map { (0...100).contains($0) } ??
                   row.remainingAmount.map { $0 >= 0 } ?? false)
              }) else { throw DuoError("请检查平台、额度窗口和数值，每个窗口应有唯一名称。") }
        return feed
    }
}
struct DuoError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Preferences: Codable {
    var look = Look.liquid
    var meter = Meter.ring
    var countdown = Countdown()
    var city = City.shanghai
    var folderName = "常用应用"
    var apps = LaunchItem.defaults
    var feedURL = ""
    var quotaID = ""
    var usesPairedQuota: Bool { feedURL.hasPrefix("paired:") }
}

enum SharedStore {
    static let defaults: UserDefaults = {
        let group = Bundle.main.object(forInfoDictionaryKey: "DuoAppGroup") as! String
        return UserDefaults(suiteName: group)!
    }()
    static func read<T: Decodable>(_ key: String, as type: T.Type) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
    static func write<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
    static var preferences: Preferences { read("preferences.v1", as: Preferences.self) ?? Preferences() }
    static func weatherKey(_ city: City) -> String { "weather.\(city.latitude).\(city.longitude)" }
    static func quotaKey(_ url: String) -> String { "quota.\(url)" }
}

enum QuotaDisk {
    private static func file(_ source: String) throws -> URL {
        let group = Bundle.main.object(forInfoDictionaryKey: "DuoAppGroup") as! String
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        else { throw DuoError("无法打开共享额度目录，请检查 App Group。") }
        var dir = container.appendingPathComponent("QuotaCache", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                               attributes: [.protectionKey: FileProtectionType.complete])
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try dir.setResourceValues(flags)
        let key = SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
        return dir.appendingPathComponent(key + ".json")
    }
    static func load(_ source: String) -> QuotaFeed? {
        guard let path = try? file(source), let bytes = try? Data(contentsOf: path) else { return nil }
        return try? JSONDecoder().decode(QuotaFeed.self, from: bytes)
    }
    static func save(_ feed: QuotaFeed, source: String) throws {
        try JSONEncoder().encode(feed).write(to: file(source), options: [.atomic, .completeFileProtection])
    }
    static func saveLive(_ feed: QuotaFeed, source: String) throws -> QuotaFeed {
        let path = try file(source)
        var coordinationError: NSError?
        var outcome: Result<QuotaFeed, Error> = .failure(DuoError("额度缓存暂不可用。"))
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: path, options: .forReplacing, error: &coordinationError) { url in
            outcome = Result {
                guard SharedStore.preferences.feedURL == source else { throw CancellationError() }
                if let bytes = try? Data(contentsOf: url),
                   let previous = try? JSONDecoder().decode(QuotaFeed.self, from: bytes),
                   previous.updatedAt > feed.updatedAt, previous.updatedAt <= Date().addingTimeInterval(60) {
                    return previous
                }
                try JSONEncoder().encode(feed).write(to: url, options: [.atomic, .completeFileProtection])
                return feed
            }
        }
        if let coordinationError { throw coordinationError }
        return try outcome.get()
    }
    static func remove(_ source: String) {
        guard let path = try? file(source) else { return }
        var error: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: path, options: .forDeleting, error: &error) {
            try? FileManager.default.removeItem(at: $0)
        }
    }
}
struct Board {
    var prefs: Preferences
    var weather: WeatherReading?
    var system: SystemReading?
    var feed: QuotaFeed?
    var widgetQuotaID: String?

    static func load() -> Board {
        let prefs = SharedStore.preferences
        return Board(prefs: prefs,
                     weather: SharedStore.read(SharedStore.weatherKey(prefs.city), as: WeatherReading.self),
                     system: SharedStore.read("system", as: SystemReading.self),
                     feed: QuotaDisk.load(prefs.feedURL) ?? SharedStore.read(SharedStore.quotaKey(prefs.feedURL), as: QuotaFeed.self))
    }
    var selectedQuota: QuotaRow? {
        if let widgetQuotaID { return feed?.quotas.first { $0.id == widgetQuotaID } }
        return feed?.quotas.first { $0.id == prefs.quotaID } ?? feed?.quotas.first
    }
}

enum Dates {
    static let zh = Locale(identifier: "zh_CN")
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .autoupdatingCurrent
        return c
    }
    static func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = zh; f.calendar = calendar; f.timeZone = .autoupdatingCurrent
        f.dateFormat = pattern
        return f.string(from: date)
    }
    static func duration(_ seconds: TimeInterval) -> String {
        let n = Int(ceil(seconds))
        if n >= 3600 { return String(format: "%d:%02d:%02d", n / 3600, (n % 3600) / 60, n % 60) }
        return String(format: "%02d:%02d", n / 60, n % 60)
    }
}
