import Foundation
#if canImport(UIKit)
import UIKit
#endif

// MARK: - On-Device Local App Scanner & App Icon Resolver

public struct AppStoreSearchCandidate: Identifiable, Sendable {
    public var id: Int { trackId }
    public let trackId: Int
    public let trackName: String
    public let bundleId: String
    public let artworkUrl100: String
    public let primaryGenreName: String
}

public enum LocalAppDiscoveryService {

    /// Maps common iOS Bundle Identifiers to known native URL Schemes
    public static let bundleToSchemeMap: [String: String] = Dictionary(
        uniqueKeysWithValues: KIWIStore.presetAppLibrary.compactMap { item in
            guard !item.bundleIdentifier.isEmpty, !item.urlScheme.isEmpty else { return nil }
            return (item.bundleIdentifier, item.urlScheme)
        }
    )

    /// Scans `KIWIStore.presetAppLibrary` on the physical iPhone using `UIApplication.shared.canOpenURL(_:)`
    /// (backed by the 48 `LSApplicationQueriesSchemes` entries in `KIWI/Info.plist`).
    @MainActor
    public static func scanInstalledPresetSchemes() -> Set<String> {
        var installed: Set<String> = []
        #if canImport(UIKit)
        for item in KIWIStore.presetAppLibrary {
            let url = item.launchURL
            if UIApplication.shared.canOpenURL(url) {
                installed.insert(item.urlScheme)
            }
        }
        #endif
        return installed
    }

    /// Tests opening a configured local app directly on the device.
    @MainActor
    public static func openLocalApp(_ item: LauncherAppItem) {
        #if canImport(UIKit)
        UIApplication.shared.open(item.launchURL, options: [:], completionHandler: nil)
        #endif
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
                let trackId: Int
                let trackName: String
                let bundleId: String
                let artworkUrl100: String?
                let primaryGenreName: String?
            }
            let results: [Item]
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 6.0
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let parsed = try? JSONDecoder().decode(ITunesResp.self, from: data) else {
            return []
        }

        return parsed.results.map {
            AppStoreSearchCandidate(
                trackId: $0.trackId,
                trackName: $0.trackName,
                bundleId: $0.bundleId,
                artworkUrl100: $0.artworkUrl100 ?? "",
                primaryGenreName: $0.primaryGenreName ?? "应用"
            )
        }
    }

    /// Downloads & compresses an app icon (or user photo) to <= 96x96 JPEG so WidgetKit App Group snapshots stay fast and tiny.
    public static func downloadCompressedIcon(from urlString: String) async -> Data? {
        guard let url = URL(string: urlString),
              let (data, resp) = try? await URLSession.shared.data(from: url),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }
        return downscaleImageData(data)
    }

    public static func downscaleImageData(_ rawData: Data, maxDimension: CGFloat = 96) -> Data? {
        #if canImport(UIKit)
        guard let img = UIImage(data: rawData) else { return nil }
        let size = img.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1.0, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(width: round(size.width * scale), height: round(size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: targetSize)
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
