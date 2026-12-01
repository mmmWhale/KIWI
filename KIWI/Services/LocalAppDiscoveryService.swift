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

    /// Maps common iOS Bundle Identifiers to known native URL Schemes.
    /// IMPORTANT: Uses `uniquingKeysWith` so multiple presets sharing one Bundle ID (e.g. Alipay & Alipay Scan)
    /// NEVER trigger a Swift duplicate-key fatalError crash!
    public static let bundleToSchemeMap: [String: String] = Dictionary(
        KIWIStore.presetAppLibrary.compactMap { item -> (String, String)? in
            guard !item.bundleIdentifier.isEmpty, !item.urlScheme.isEmpty else { return nil }
            return (item.bundleIdentifier, item.urlScheme)
        },
        uniquingKeysWith: { first, _ in first }
    )

    /// Scans `KIWIStore.presetAppLibrary` on the physical iPhone using `UIApplication.shared.canOpenURL(_:)`
    /// (backed by the 48 `LSApplicationQueriesSchemes` entries in `KIWI/Info.plist`).
    @available(iOSApplicationExtension, unavailable)
    @MainActor
    public static func scanInstalledPresetSchemes() -> Set<String> {
        var installed: Set<String> = []
        #if canImport(UIKit) && !KIWI_WIDGET_EXTENSION
        for item in KIWIStore.presetAppLibrary {
            let url = item.launchURL
            if UIApplication.shared.canOpenURL(url) {
                installed.insert(item.urlScheme)
            }
        }
        #endif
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
    public static func buildLauncherItem(from candidate: AppStoreSearchCandidate) async -> LauncherAppItem {
        let iconData = await downloadCompressedIcon(from: candidate.artworkUrl100)
        let knownScheme = bundleToSchemeMap[candidate.bundleId] ?? ""
        let fallbackShortcut = knownScheme.isEmpty ? "打开\(candidate.trackName)" : ""
        return LauncherAppItem(
            name: candidate.trackName,
            urlScheme: knownScheme,
            bundleIdentifier: candidate.bundleId,
            shortcutName: fallbackShortcut,
            symbolName: "app.fill",
            tintHex: "#5CE1F5",
            category: candidate.primaryGenreName,
            customIconData: iconData
        )
    }
}
