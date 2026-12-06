import Foundation
#if canImport(UIKit)
import UIKit
#endif

// MARK: - On-Device Local App Scanner & App Icon Resolver (Main App Target Only)

public struct AppStoreSearchCandidate: Identifiable, Sendable {
    public var id: Int { trackId }
    public let trackId: Int
    public let trackName: String
    public let bundleId: String
    public let artworkUrl100: String
    public let primaryGenreName: String
}

public enum LocalAppDiscoveryService {

    /// Extended lookup table of 150+ mainstream CN & Global iOS Bundle Identifiers -> native URL Schemes.
    /// Combined with `KIWIStore.presetAppLibrary`, searching & adding apps in the catalog resolves real native URL Schemes
    /// directly without relying on non-existent Apple Shortcuts!
    private static let extendedBundleSchemes: [(String, String)] = [
        // 银行与金融支付
        ("com.cmbchina.MPBBank", "cmbmobilebank://"),
        ("com.icbc.iphoneclient", "com.icbc.iphoneclient://"),
        ("com.ccb.ccbiphone", "ccbapp://"),
        ("com.bankofchina.bocmbci", "bocmbciphone://"),
        ("com.abchina.ebank", "bankabc://"),
        ("com.pingan.paces.ccms", "paesuperbank://"),
        ("com.unionpay.chsp", "upwallet://"),
        ("com.eastmoney.iphone", "emstock://"),
        ("com.hexin.plat.iphone", "amihexin://"),
        ("com.futu.niuniu", "futunn://"),
        // 本地生活、电商与餐饮
        ("me.ele.ios.eleme", "eleme://"),
        ("com.dianping.dpscope", "dianping://"),
        ("com.taobao.fleamarket", "fleamarket://"),
        ("com.taobao.tmall", "tmall://"),
        ("com.vipshop.iphone", "vipshop://"),
        ("com.dewu.poison", "dewuapp://"),
        ("com.Freshippo.os", "hippo://"),
        ("com.sankuai.movie", "meituanmovie://"),
        ("com.starbucks.cn", "starbucks://"),
        ("com.luckin.coffee", "luckincoffee://"),
        ("com.mcdonalds.gma.cn", "mcdonalds://"),
        ("com.yum.kfc.iphone", "kfcapplinkurl://"),
        ("com.heytea.go", "heytea://"),
        // 出行、旅游与车控
        ("com.xiaojukeji.didi", "diditaxi://"),
        ("cn.12306.rails12306", "cn12306://"),
        ("ctrip.com", "ctrip://"),
        ("com.qunar.iphoneclient8", "qunariphone://"),
        ("com.taobao.travel", "taobaotravel://"),
        ("com.jingyao.EasyBike", "hellobike://"),
        ("com.tesla.TeslaApp", "tesla://"),
        ("com.xiaomi.mihome", "mihome://"),
        ("com.xiaomi.AutoApp", "xiaomiauto://"),
        ("com.byd.bydauto", "bydauto://"),
        ("com.nio.nomi", "nioapp://"),
        ("com.lixiang.chejia", "lixiang://"),
        // 影音、社交与内容社区
        ("com.kugou.kugou1002", "kugouURL://"),
        ("com.yeelion.kwplayer", "kwip://"),
        ("com.luna.music", "luna://"),
        ("app.podcast.cosmos", "cosmos://"),
        ("com.gemd.iting", "iting://"),
        ("com.jiangjia.gif", "kwai://"),
        ("com.tencent.live4iphone", "txvideo://"),
        ("com.qiyi.iphone", "qiyi-iphone://"),
        ("com.youku.YouKu", "youku://"),
        ("com.hunantv.imgotv", "imgotv://"),
        ("com.douban.frodo", "douban://"),
        ("com.hupu.games", "kanqiu://"),
        ("com.baidu.tieba", "com.baidu.tieba://"),
        ("com.netease.lofter", "lofter://"),
        ("com.gotokeep.keep", "keep://"),
        ("com.lemon.lv", "lv://"),
        ("com.xt.retouch", "retouch://"),
        ("com.meitu.mtxx", "mtxx://"),
        // 办公、云盘、效率与笔记
        ("com.tencent.meeting", "wemeet://"),
        ("com.tencent.docs", "tdocs://"),
        ("com.kingsoft.www.office.wpsoffice", "KingsoftOfficeApp://"),
        ("com.tencent.qqmail", "qqmail://"),
        ("com.netease.macmail", "mailmaster://"),
        ("com.baidu.netdisk", "baiduyun://"),
        ("com.alicloud.smartdrive", "smartdrive://"),
        ("com.ucweb.iphone.lowversion", "quark://"),
        ("com.ucweb.iphone", "ucbrowser://"),
        ("com.TickTick.task", "ticktick://"),
        ("com.dida365.task", "ticktick://"),
        ("md.obsidian", "obsidian://"),
        ("net.shinyfrog.bear-iOS", "bear://"),
        ("com.culturedcode.ThingsiPhone", "things:///"),
        ("com.todoist.ios", "todoist://"),
        ("com.lukilabs.lukiapp", "craftdocs://"),
        ("com.timebase.goodnotes6", "goodnotes6://"),
        ("com.gingerlabs.Notability", "notability://"),
        ("com.appliedphasor.working-copy", "working-copy://"),
        // AI 与全球常用应用
        ("ai.perplexity.app", "perplexity://"),
        ("ai.x.GrokApp", "grok://"),
        ("com.quora.poe", "poe://"),
        ("com.alibaba.tongyi", "tongyi://"),
        ("com.tencent.hy.yuanbao", "yuanbao://"),
        ("com.google.chrome.ios", "googlechrome://"),
        ("com.microsoft.msedge", "microsoft-edge://"),
        ("org.mozilla.ios.Firefox", "firefox://"),
        ("com.brave.ios.browser", "brave://"),
        ("com.google.Gmail", "googlegmail://"),
        ("com.google.Maps", "comgooglemaps://"),
        ("com.google.Drive", "googledrive://"),
        ("com.google.Translate", "googletranslate://"),
        ("com.google.ios.youtubemusic", "youtubemusic://"),
        ("com.hammerandchisel.discord", "discord://"),
        ("com.tinyspeck.chatlyio", "slack://"),
        ("us.zoom.videomeetings", "zoomus://"),
        ("com.microsoft.skype.teams", "msteams://"),
        ("net.whatsapp.WhatsApp", "whatsapp://"),
        ("com.burbn.instagram", "instagram://"),
        ("com.burbn.barcelona", "barcelona://"),
        ("com.facebook.Facebook", "fb://"),
        ("com.reddit.Reddit", "reddit://"),
        ("tv.twitch", "twitch://"),
        ("com.netflix.Netflix", "nflx://"),
        ("com.zhiliaoapp.musically", "snssdk1233://"),
        ("com.limelight.Moonlight", "moonlight://"),
        ("com.movo.video", "movo://"),
        ("com.valvesoftware.Steam", "steam://"),
        ("com.google.Gemini", "googleapp://"),
        ("com.duolingo.DuolingoMobile", "duolingo://"),
        ("com.strava.stravaride", "strava://"),
        ("com.tailscale.ipn.ios", "tailscale://"),
        ("com.8bit.bitwarden", "bitwarden://"),
        ("com.1password.1password", "onepassword://"),
        ("jp.naver.line", "line://"),
        ("com.linkedin.LinkedIn", "linkedin://"),
        ("com.figma.Mirror", "figma://"),
        ("com.amazon.Amazon", "amazon://"),
        ("com.amazon.mobile.shopping", "amazon://"),
        ("com.ubercab.UberClient", "uber://"),
        ("com.airbnb.app", "airbnb://"),
        // Apple 官方及系统应用
        ("com.apple.tv", "videos://"),
        ("com.apple.DocumentsApp", "shareddocuments://"),
        ("com.apple.Pages", "pages://"),
        ("com.apple.Numbers", "numbers://"),
        ("com.apple.Keynote", "keynote://"),
        ("com.apple.TestFlight", "itms-beta://"),
        ("com.apple.AppStore", "itms-apps://"),
        ("com.apple.Health", "x-apple-health://"),
        ("com.apple.Passbook", "shoebox://"),
        ("com.apple.calculator", "calc://"),
        ("com.apple.translate", "translate://"),
        ("com.apple.freeform", "freeform://")
    ]

    /// Maps common iOS Bundle Identifiers to known native URL Schemes.
    /// IMPORTANT: Uses `uniquingKeysWith` so multiple presets sharing one Bundle ID (e.g. Alipay & Alipay Scan)
    /// NEVER trigger a Swift duplicate-key fatalError crash!
    public static let bundleToSchemeMap: [String: String] = {
        var pairs: [(String, String)] = KIWIStore.presetAppLibrary.compactMap { item in
            guard !item.bundleIdentifier.isEmpty, !item.urlScheme.isEmpty else { return nil }
            return (item.bundleIdentifier, item.urlScheme)
        }
        pairs.append(contentsOf: extendedBundleSchemes)
        return Dictionary(pairs, uniquingKeysWith: { first, _ in first })
    }()

    @MainActor
    private static var cachedInstalledSchemes: Set<String>?

    /// Scans `KIWIStore.presetAppLibrary` on the physical iPhone:
    /// - Built-in Apple system apps (`isSystemBuiltIn == true`) are marked available immediately without consuming
    ///   any of iOS's 50 `LSApplicationQueriesSchemes` slots.
    /// - All 50 high-frequency third-party app schemes in `KIWI/Info.plist` are probed cleanly via `canOpenURL`.
    @available(iOSApplicationExtension, unavailable)
    @MainActor
    public static func scanInstalledPresetSchemes(forceRefresh: Bool = false) -> Set<String> {
        if !forceRefresh, let cached = cachedInstalledSchemes {
            return cached
        }
        var installed: Set<String> = []
        #if canImport(UIKit) && !KIWI_WIDGET_EXTENSION
        var probeResults: [String: Bool] = [:]
        for item in KIWIStore.presetAppLibrary {
            if item.isSystemBuiltIn {
                installed.insert(item.urlScheme)
                continue
            }
            // Share Alipay's primary `alipay://` probe for `alipayqr://` deep-link preset so both detect reliably
            let probeString = item.urlScheme.lowercased().hasPrefix("alipayqr:")
                ? "alipay://"
                : item.urlScheme
            let canOpen: Bool
            if let existing = probeResults[probeString] {
                canOpen = existing
            } else if let probeURL = URL(string: probeString) {
                let result = UIApplication.shared.canOpenURL(probeURL)
                probeResults[probeString] = result
                canOpen = result
            } else {
                canOpen = false
            }
            if canOpen {
                installed.insert(item.urlScheme)
            }
        }
        #endif
        cachedInstalledSchemes = installed
        return installed
    }

    /// Searches Apple's official software catalog so users can configure ANY app installed on their iPhone
    /// with its real App Icon and Bundle ID (auto-binding known URL scheme or Apple Shortcuts fallback).
    public static func searchAppsCatalog(query: String, country: String = "cn") async -> [AppStoreSearchCandidate] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var comps = URLComponents(string: "https://itunes.apple.com/search") else {
            return []
        }
        comps.queryItems = [
            URLQueryItem(name: "term", value: trimmed),
            URLQueryItem(name: "entity", value: "software"),
            URLQueryItem(name: "country", value: country),
            URLQueryItem(name: "limit", value: "10")
        ]
        guard let url = comps.url else { return [] }

        struct ITunesResp: Decodable {
            struct Item: Decodable {
                let trackId: Int?
                let trackName: String?
                let bundleId: String?
                let artworkUrl100: String?
                let primaryGenreName: String?
            }
            let results: [Item]?
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 7.0
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let parsed = try? JSONDecoder().decode(ITunesResp.self, from: data) else {
            return []
        }

        var seenIDs: Set<Int> = []
        var list: [AppStoreSearchCandidate] = []
        for item in parsed.results ?? [] {
            guard let tid = item.trackId,
                  let name = item.trackName, !name.isEmpty,
                  seenIDs.insert(tid).inserted else {
                continue
            }
            list.append(
                AppStoreSearchCandidate(
                    trackId: tid,
                    trackName: name,
                    bundleId: item.bundleId ?? "",
                    artworkUrl100: item.artworkUrl100 ?? "",
                    primaryGenreName: item.primaryGenreName ?? "应用"
                )
            )
        }
        return list
    }

    /// Downloads & compresses an app icon (or user photo) to <= 96x96 JPEG so WidgetKit App Group snapshots stay fast and tiny.
    public static func downloadCompressedIcon(from urlString: String) async -> Data? {
        guard !urlString.isEmpty,
              let url = URL(string: urlString),
              let (data, resp) = try? await URLSession.shared.data(from: url),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }
        return downscaleImageData(data)
    }

    public static func downscaleImageData(_ rawData: Data, maxDimension: CGFloat = 96) -> Data? {
        #if canImport(UIKit)
        guard !rawData.isEmpty, let img = UIImage(data: rawData) else { return nil }
        let size = img.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1.0, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(width: max(1, round(size.width * scale)), height: max(1, round(size.height * scale)))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let resized = renderer.image { _ in
            img.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.78)
        #else
        return rawData
        #endif
    }

    /// Converts an `AppStoreSearchCandidate` into a ready-to-launch `LauncherAppItem` with real icon data.
    /// NEVER fabricates a non-existent `shortcutName` (which previously caused Apple Shortcuts to pop up "文件不存在").
    public static func buildLauncherItem(from candidate: AppStoreSearchCandidate) async -> LauncherAppItem {
        let iconData = await downloadCompressedIcon(from: candidate.artworkUrl100)
        let knownScheme = bundleToSchemeMap[candidate.bundleId] ?? ""
        return LauncherAppItem(
            name: candidate.trackName,
            urlScheme: knownScheme,
            bundleIdentifier: candidate.bundleId,
            shortcutName: "",
            symbolName: "app.fill",
            tintHex: "#5CE1F5",
            category: candidate.primaryGenreName,
            customIconData: iconData
        )
    }
}
