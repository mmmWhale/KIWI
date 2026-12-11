import Foundation
import AppIntents
#if canImport(MediaPlayer)
import MediaPlayer
#endif
#if canImport(AVFoundation)
import AVFoundation
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - System Music & Procedural Focus Soundscape Service (Shared by KIWI & KIWIWidgets)

public final class NowPlayingAndSoundService: @unchecked Sendable {
    public static let shared = NowPlayingAndSoundService()

    public enum UniversalToggleOutcome: Sendable, Equatable {
        case appleMusicPaused
        case appleMusicResumed
        case thirdPartyPaused
        case thirdPartyResumed(wasHoldingInProcess: Bool)
        case idleNoActiveMedia
    }

    private let lock = NSLock()
    private let lyricsLock = NSLock()
    private var lyricsCache: [String: CachedLyricsEntry] = [:]
    private var inFlightLyricsKeys: Set<String> = []

    private struct CachedLyricsEntry {
        let trackKey: String
        let parsed: KIWILyricsParser.ParsedLyrics
        let isMiss: Bool
        let fetchedAt: Date
    }

    private static let lyricsURLSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 3.5
        cfg.timeoutIntervalForResource = 4.0
        cfg.urlCache = nil
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpMaximumConnectionsPerHost = 2
        return URLSession(configuration: cfg)
    }()

    private struct LRCLIBResponse: Decodable {
        let trackName: String?
        let artistName: String?
        let syncedLyrics: String?
        let plainLyrics: String?
        let instrumental: Bool?
    }
    #if canImport(AVFoundation)
    private var pauseHolderPlayer: AVAudioPlayer?
    private var isHoldingThirdPartyPause: Bool = false
    private var autoReleaseWorkItem: DispatchWorkItem?
    private lazy var silentWAVData: Data = Self.makeSilentWAV(sampleRate: 8000, durationSeconds: 0.25)
    #endif

    private init() {
        #if canImport(AVFoundation)
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: nil
        ) { [weak self] note in
            guard let self,
                  let rawType = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: rawType),
                  type == .began else {
                return
            }
            // Another app (e.g. QQ Music / Spotify / Phone call) took audio focus: drop our silent pause holder cleanly.
            let wasHolding = self.releaseThirdPartyPauseHolder(notifyOthers: false)
            if wasHolding {
                _ = KIWIStore.updateNowPlaying { state in
                    state.isThirdPartyPausedByKIWI = false
                    state.isOtherAppAudioPlaying = true
                    state.isSystemPlaying = true
                    state.sampledAt = Date()
                }
                #if canImport(WidgetKit)
                WidgetCenter.shared.reloadTimelines(ofKind: "KIWINowPlayingMatrixWidget")
                #endif
            }
        }
        #endif
    }

    public var isCurrentlyHoldingThirdPartyPause: Bool {
        #if canImport(AVFoundation)
        lock.lock()
        defer { lock.unlock() }
        return isHoldingThirdPartyPause
        #else
        return false
        #endif
    }

    #if canImport(AVFoundation)
    private static func makeSilentWAV(sampleRate: Int, durationSeconds: Double) -> Data {
        let frames = max(512, Int(Double(sampleRate) * durationSeconds))
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let blockAlign = numChannels * (bitsPerSample / 8)
        let byteRate = UInt32(sampleRate) * UInt32(blockAlign)
        let dataByteCount = UInt32(frames) * UInt32(blockAlign)
        let riffChunkSize = 36 + dataByteCount

        var data = Data(capacity: Int(44 + dataByteCount))
        func appendLE<T: FixedWidthInteger>(_ v: T) {
            var le = v.littleEndian
            Swift.withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8)
        appendLE(riffChunkSize)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        appendLE(UInt32(16))
        appendLE(UInt16(1))
        appendLE(numChannels)
        appendLE(UInt32(sampleRate))
        appendLE(byteRate)
        appendLE(blockAlign)
        appendLE(bitsPerSample)
        data.append(contentsOf: "data".utf8)
        appendLE(dataByteCount)
        data.append(Data(count: Int(dataByteCount)))
        return data
    }

    @discardableResult
    private func engageThirdPartyPauseHolder() -> Bool {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)

            let player = try AVAudioPlayer(data: silentWAVData, fileTypeHint: AVFileType.wav.rawValue)
            player.numberOfLoops = -1
            player.volume = 0.0
            player.prepareToPlay()
            player.play()

            lock.lock()
            pauseHolderPlayer?.stop()
            pauseHolderPlayer = player
            isHoldingThirdPartyPause = true
            autoReleaseWorkItem?.cancel()
            let releaseTask = DispatchWorkItem { [weak self] in
                _ = self?.releaseThirdPartyPauseHolder(notifyOthers: false)
            }
            autoReleaseWorkItem = releaseTask
            lock.unlock()

            // Safety auto-release after 30 minutes so silent session never lingers indefinitely
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1800, execute: releaseTask)
            return true
        } catch {
            return false
        }
    }

    @discardableResult
    public func releaseThirdPartyPauseHolder(notifyOthers: Bool) -> Bool {
        lock.lock()
        let wasHolding = isHoldingThirdPartyPause
        autoReleaseWorkItem?.cancel()
        autoReleaseWorkItem = nil
        pauseHolderPlayer?.stop()
        pauseHolderPlayer = nil
        isHoldingThirdPartyPause = false
        lock.unlock()

        if notifyOthers {
            let session = AVAudioSession.sharedInstance()
            if !wasHolding {
                try? session.setCategory(.playback, mode: .default, options: [])
                try? session.setActive(true)
            }
            try? session.setActive(false, options: [.notifyOthersOnDeactivation])
        }
        return wasHolding
    }
    #endif

    /// Samples Apple Music & live third-party audio activity (`AVAudioSession.isOtherAudioPlaying`) automatically
    /// with zero user configuration required.
    public func sampleSystemMusic(existing: NowPlayingSnapshot) -> NowPlayingSnapshot {
        var updated = existing
        updated.sampledAt = Date()

        var otherAudioActive = false
        #if KIWI_WIDGET_EXTENSION
        // Inside the separate Widget Extension process, the host KIWI app's own background audio session
        // (either our silent pause holder or Focus Soundscape) reports `isOtherAudioPlaying == true`!
        // Never misread KIWI's own pause holder as external music playing!
        if existing.isThirdPartyPausedByKIWI {
            updated.isOtherAppAudioPlaying = false
            updated.isSystemPlaying = false
            updated.isThirdPartyPausedByKIWI = true
            return updated
        }
        #if canImport(AVFoundation)
        if !existing.isSoundscapePlaying {
            otherAudioActive = AVAudioSession.sharedInstance().isOtherAudioPlaying
        }
        #endif
        #else
        #if canImport(AVFoundation)
        let audioSession = AVAudioSession.sharedInstance()
        otherAudioActive = audioSession.isOtherAudioPlaying
        if otherAudioActive && isCurrentlyHoldingThirdPartyPause {
            // User manually pressed Play in the third-party app
            _ = releaseThirdPartyPauseHolder(notifyOthers: false)
            updated.isThirdPartyPausedByKIWI = false
        }
        #endif
        #endif

        #if canImport(MediaPlayer)
        let authStatus = MPMediaLibrary.authorizationStatus()
        if authStatus == .authorized {
            let player = MPMusicPlayerController.systemMusicPlayer
            let amPlaying = (player.playbackState == .playing)
            if amPlaying, let item = player.nowPlayingItem {
                updated.trackTitle = item.title ?? ""
                updated.artistName = item.artist ?? ""
                updated.albumTitle = item.albumTitle ?? ""
                updated.durationSeconds = max(0, item.playbackDuration)
                let rawElapsed = player.currentPlaybackTime
                updated.elapsedSeconds = (rawElapsed.isFinite && rawElapsed >= 0)
                    ? min(max(0, rawElapsed), max(updated.durationSeconds, rawElapsed))
                    : 0
                updated.isSystemPlaying = true
                updated.isOtherAppAudioPlaying = false
                updated.isThirdPartyPausedByKIWI = false
                applyLocalOrCachedLyrics(to: &updated, mediaItemLyrics: item.lyrics)
                return updated
            }

            if otherAudioActive {
                // Any third-party app (QQ Music, NetEase, Spotify, Soda Music, Xiaoyuzhou, etc.) is playing!
                updated.isOtherAppAudioPlaying = true
                updated.isSystemPlaying = true
                updated.isThirdPartyPausedByKIWI = false
                // Clear stale paused Apple Music track metadata if it matches the paused Apple Music queue
                if let amTitle = player.nowPlayingItem?.title,
                   !amTitle.isEmpty,
                   amTitle == updated.trackTitle {
                    updated.trackTitle = ""
                    updated.artistName = ""
                    updated.albumTitle = ""
                    updated.elapsedSeconds = 0
                    updated.durationSeconds = 0
                    clearLyrics(in: &updated)
                }
                return updated
            }

            if isCurrentlyHoldingThirdPartyPause || existing.isThirdPartyPausedByKIWI {
                updated.isOtherAppAudioPlaying = false
                updated.isSystemPlaying = false
                updated.isThirdPartyPausedByKIWI = true
                return updated
            }

            if let item = player.nowPlayingItem {
                updated.trackTitle = item.title ?? ""
                updated.artistName = item.artist ?? ""
                updated.albumTitle = item.albumTitle ?? ""
                updated.durationSeconds = max(0, item.playbackDuration)
                let rawElapsed = player.currentPlaybackTime
                updated.elapsedSeconds = (rawElapsed.isFinite && rawElapsed >= 0)
                    ? min(max(0, rawElapsed), max(updated.durationSeconds, rawElapsed))
                    : 0
                updated.isSystemPlaying = false
                updated.isOtherAppAudioPlaying = false
                updated.isThirdPartyPausedByKIWI = false
                applyLocalOrCachedLyrics(to: &updated, mediaItemLyrics: item.lyrics)
                return updated
            }
        }
        #endif

        if otherAudioActive {
            updated.isOtherAppAudioPlaying = true
            updated.isSystemPlaying = true
            updated.isThirdPartyPausedByKIWI = false
            return updated
        }

        if isCurrentlyHoldingThirdPartyPause || existing.isThirdPartyPausedByKIWI {
            updated.isOtherAppAudioPlaying = false
            updated.isSystemPlaying = false
            updated.isThirdPartyPausedByKIWI = true
            return updated
        }

        updated.isOtherAppAudioPlaying = false
        updated.isSystemPlaying = false
        if !updated.isThirdPartyPlatform {
            updated.trackTitle = ""
            updated.artistName = ""
            updated.albumTitle = ""
            updated.elapsedSeconds = 0
            updated.durationSeconds = 0
            clearLyrics(in: &updated)
        }
        return updated
    }

    /// Zero-config universal Play/Pause controller adapting automatically to Apple Music and ANY active third-party
    /// audio app (QQ Music, NetEase, Spotify, Soda Music, Podcasts, Bilibili, etc.) via public AVAudioSession interruption.
    public func toggleUniversalSystemAudio(existing: NowPlayingSnapshot) -> UniversalToggleOutcome {
        #if canImport(MediaPlayer)
        let amAuthorized = (MPMediaLibrary.authorizationStatus() == .authorized)
        if amAuthorized {
            let player = MPMusicPlayerController.systemMusicPlayer
            if player.playbackState == .playing {
                player.pause()
                return .appleMusicPaused
            }
        }
        #endif

        #if canImport(AVFoundation)
        let session = AVAudioSession.sharedInstance()
        let otherPlaying = session.isOtherAudioPlaying

        if otherPlaying && !isCurrentlyHoldingThirdPartyPause {
            // Pause currently playing third-party app via non-mixing AVAudioSession interruption
            if engageThirdPartyPauseHolder() {
                return .thirdPartyPaused
            }
        }

        if isCurrentlyHoldingThirdPartyPause || existing.isThirdPartyPausedByKIWI {
            // Resume previously interrupted third-party app via `.notifyOthersOnDeactivation`
            let wasHolding = releaseThirdPartyPauseHolder(notifyOthers: true)
            return .thirdPartyResumed(wasHoldingInProcess: wasHolding)
        }
        #endif

        #if canImport(MediaPlayer)
        if MPMediaLibrary.authorizationStatus() == .authorized {
            let player = MPMusicPlayerController.systemMusicPlayer
            if player.nowPlayingItem != nil {
                player.play()
                return .appleMusicResumed
            }
        }
        #endif

        #if canImport(AVFoundation)
        // Best-effort notify any recently suspended third-party player even after a cold intent launch
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        #endif
        return .idleNoActiveMedia
    }

    #if !KIWI_WIDGET_EXTENSION && canImport(MediaPlayer)
    @MainActor
    public func requestMediaLibraryPermissionIfNeeded() async -> Bool {
        let current = MPMediaLibrary.authorizationStatus()
        if current == .authorized { return true }
        if current == .notDetermined {
            let granted = await withCheckedContinuation { cont in
                MPMediaLibrary.requestAuthorization { newStatus in
                    cont.resume(returning: newStatus == .authorized)
                }
            }
            return granted
        }
        return false
    }
    #endif

    public func performSystemTransport(_ command: TransportCommand) {
        #if canImport(MediaPlayer)
        guard MPMediaLibrary.authorizationStatus() == .authorized else { return }
        let player = MPMusicPlayerController.systemMusicPlayer
        switch command {
        case .togglePlayPause:
            if player.playbackState == .playing {
                player.pause()
            } else {
                player.play()
            }
        case .nextTrack:
            player.skipToNextItem()
        case .previousTrack:
            player.skipToPreviousItem()
        }
        #endif
    }

    public func sampleSystemMusicAfterSkip(existing: NowPlayingSnapshot, previousTitle: String) async -> NowPlayingSnapshot {
        try? await Task.sleep(nanoseconds: 260_000_000)
        var sampled = sampleSystemMusic(existing: existing)
        let prevTrimmed = previousTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prevTrimmed.isEmpty && sampled.trackTitle.trimmingCharacters(in: .whitespacesAndNewlines) == prevTrimmed {
            try? await Task.sleep(nanoseconds: 220_000_000)
            sampled = sampleSystemMusic(existing: existing)
        }
        return sampled
    }

    // MARK: - Lyrics Extraction, Caching & Lightweight LRCLIB Synced Fetcher

    private func clearLyrics(in snap: inout NowPlayingSnapshot) {
        snap.currentLyricLine = ""
        snap.timedLyrics = []
        snap.lyricsLines = []
        snap.lyricsTrackKey = ""
    }

    private func cachedLyricsEntry(for trackKey: String, now: Date = Date()) -> CachedLyricsEntry? {
        lyricsLock.lock()
        defer { lyricsLock.unlock() }
        guard let entry = lyricsCache[trackKey] else { return nil }
        let ttl: TimeInterval = entry.isMiss ? 15 * 60 : 6 * 60 * 60
        if abs(now.timeIntervalSince(entry.fetchedAt)) > ttl {
            lyricsCache.removeValue(forKey: trackKey)
            return nil
        }
        return entry
    }

    private func storeLyricsCache(trackKey: String, parsed: KIWILyricsParser.ParsedLyrics, isMiss: Bool) {
        lyricsLock.lock()
        defer { lyricsLock.unlock() }
        if lyricsCache.count >= 64,
           let oldestKey = lyricsCache.min(by: { $0.value.fetchedAt < $1.value.fetchedAt })?.key {
            lyricsCache.removeValue(forKey: oldestKey)
        }
        lyricsCache[trackKey] = CachedLyricsEntry(
            trackKey: trackKey,
            parsed: parsed,
            isMiss: isMiss,
            fetchedAt: Date()
        )
    }

    private func applyCompactLyrics(
        _ parsed: KIWILyricsParser.ParsedLyrics,
        trackKey: String,
        to updated: inout NowPlayingSnapshot
    ) {
        let compact = KIWILyricsParser.compactPayload(from: parsed, elapsedSeconds: updated.elapsedSeconds)
        updated.timedLyrics = compact.timed
        updated.lyricsLines = compact.plain
        updated.currentLyricLine = compact.currentLine
        updated.lyricsTrackKey = trackKey
    }

    private func applyLocalOrCachedLyrics(to updated: inout NowPlayingSnapshot, mediaItemLyrics: String?) {
        let trackKey = NowPlayingSnapshot.normalizedLyricsKey(title: updated.trackTitle, artist: updated.artistName)
        guard !trackKey.isEmpty else {
            clearLyrics(in: &updated)
            return
        }

        if let cached = cachedLyricsEntry(for: trackKey), !cached.isMiss, !cached.parsed.isEmpty {
            applyCompactLyrics(cached.parsed, trackKey: trackKey, to: &updated)
            return
        }

        if updated.lyricsTrackKey != trackKey {
            clearLyrics(in: &updated)
        }

        if let rawLocal = mediaItemLyrics, !rawLocal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let parsed = KIWILyricsParser.parse(raw: rawLocal)
            if !parsed.isEmpty {
                storeLyricsCache(trackKey: trackKey, parsed: parsed, isMiss: false)
                applyCompactLyrics(parsed, trackKey: trackKey, to: &updated)
                return
            }
        }
    }

    private func beginLyricsFetch(for trackKey: String) -> Bool {
        lyricsLock.withLock {
            if inFlightLyricsKeys.contains(trackKey) {
                return false
            }
            inFlightLyricsKeys.insert(trackKey)
            return true
        }
    }

    private func endLyricsFetch(for trackKey: String) {
        _ = lyricsLock.withLock {
            inFlightLyricsKeys.remove(trackKey)
        }
    }

    /// Resolves synced/plain lyrics via cached local/LRCLIB lookup with strict timeout & negative cache.
    /// Returns a snapshot copy with updated lyrics fields, or `nil` if already current or unavailable.
    public func resolveLyricsIfNeeded(
        for snapshot: NowPlayingSnapshot,
        timeoutSeconds: TimeInterval = 3.5,
        allowSearchFallback: Bool = true
    ) async -> NowPlayingSnapshot? {
        guard !snapshot.effectiveShowsSoundscape, snapshot.hasSystemTrack else { return nil }
        let title = snapshot.trackTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = snapshot.artistName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trackKey = NowPlayingSnapshot.normalizedLyricsKey(title: title, artist: artist)
        guard !trackKey.isEmpty else { return nil }

        if snapshot.lyricsTrackKey == trackKey,
           (!snapshot.timedLyrics.isEmpty || !snapshot.lyricsLines.isEmpty) {
            return nil
        }

        if let cached = cachedLyricsEntry(for: trackKey) {
            guard !cached.isMiss, !cached.parsed.isEmpty else { return nil }
            var copy = snapshot
            applyCompactLyrics(cached.parsed, trackKey: trackKey, to: &copy)
            return copy
        }

        guard beginLyricsFetch(for: trackKey) else { return nil }
        defer { endLyricsFetch(for: trackKey) }

        var parsed = await fetchLRCLIBGet(title: title, artist: artist, timeoutSeconds: timeoutSeconds)
        if parsed.isEmpty && allowSearchFallback {
            parsed = await fetchLRCLIBSearch(title: title, artist: artist, timeoutSeconds: min(timeoutSeconds, 3.0))
        }

        if parsed.isEmpty {
            storeLyricsCache(trackKey: trackKey, parsed: parsed, isMiss: true)
            return nil
        }

        storeLyricsCache(trackKey: trackKey, parsed: parsed, isMiss: false)
        var copy = snapshot
        applyCompactLyrics(parsed, trackKey: trackKey, to: &copy)
        return copy
    }

    private func fetchLRCLIBGet(title: String, artist: String, timeoutSeconds: TimeInterval) async -> KIWILyricsParser.ParsedLyrics {
        var comps = URLComponents(string: "https://lrclib.net/api/get")
        var items: [URLQueryItem] = [URLQueryItem(name: "track_name", value: title)]
        if !artist.isEmpty {
            items.append(URLQueryItem(name: "artist_name", value: artist))
        }
        comps?.queryItems = items
        guard let url = comps?.url else { return .empty }

        var req = URLRequest(url: url)
        req.timeoutInterval = max(1.0, min(timeoutSeconds, 4.0))
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("KIWI-iOS/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await Self.lyricsURLSession.data(for: req)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  data.count <= 256_000 else {
                return .empty
            }
            let record = try JSONDecoder().decode(LRCLIBResponse.self, from: data)
            return parseLRCLIBRecord(record)
        } catch {
            return .empty
        }
    }

    private func fetchLRCLIBSearch(title: String, artist: String, timeoutSeconds: TimeInterval) async -> KIWILyricsParser.ParsedLyrics {
        var comps = URLComponents(string: "https://lrclib.net/api/search")
        let query = artist.isEmpty ? title : "\(title) \(artist)"
        comps?.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = comps?.url else { return .empty }

        var req = URLRequest(url: url)
        req.timeoutInterval = max(1.0, min(timeoutSeconds, 3.5))
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("KIWI-iOS/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await Self.lyricsURLSession.data(for: req)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  data.count <= 256_000 else {
                return .empty
            }
            let records = try JSONDecoder().decode([LRCLIBResponse].self, from: data)
            if let syncedBest = records.first(where: { !($0.syncedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }) {
                let parsed = parseLRCLIBRecord(syncedBest)
                if !parsed.isEmpty { return parsed }
            }
            if let plainBest = records.first(where: { !($0.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }) {
                return parseLRCLIBRecord(plainBest)
            }
            return .empty
        } catch {
            return .empty
        }
    }

    private func parseLRCLIBRecord(_ record: LRCLIBResponse) -> KIWILyricsParser.ParsedLyrics {
        if record.instrumental == true {
            return .empty
        }
        if let synced = record.syncedLyrics, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let parsed = KIWILyricsParser.parse(raw: synced)
            if !parsed.isEmpty { return parsed }
        }
        if let plain = record.plainLyrics, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return KIWILyricsParser.parse(raw: plain)
        }
        return .empty
    }

    public enum TransportCommand: Sendable {
        case togglePlayPause
        case nextTrack
        case previousTrack
    }

    #if !KIWI_WIDGET_EXTENSION
    @MainActor
    public func performInAppTogglePlayPause(store: KIWIStore, forceSystemMusic: Bool = false) {
        if forceSystemMusic && store.nowPlaying.sourceMode != .systemMusic {
            store.nowPlaying.sourceMode = .systemMusic
        }
        if store.nowPlaying.sourceMode == .focusSoundscape {
            store.nowPlaying.isSoundscapePlaying.toggle()
            store.nowPlaying.reelPhaseStep = (store.nowPlaying.reelPhaseStep + 1) % 8
            store.nowPlaying.sampledAt = Date()
            #if canImport(AVFoundation)
            if store.nowPlaying.isSoundscapePlaying {
                _ = releaseThirdPartyPauseHolder(notifyOthers: false)
            }
            KIWIFocusSoundEngine.shared.syncWithSnapshot(store.nowPlaying)
            #endif
            store.saveAndReloadWidgets()
            return
        }

        if store.nowPlaying.isSoundscapePlaying {
            store.nowPlaying.isSoundscapePlaying = false
            #if canImport(AVFoundation)
            KIWIFocusSoundEngine.shared.stop()
            #endif
        }

        let initial = store.nowPlaying
        let outcome = toggleUniversalSystemAudio(existing: initial)

        Task { @MainActor in
            var updated = store.nowPlaying
            updated.sourceMode = .systemMusic
            updated.isSoundscapePlaying = false

            switch outcome {
            case .thirdPartyPaused:
                updated.isSystemPlaying = false
                updated.isOtherAppAudioPlaying = false
                updated.isThirdPartyPausedByKIWI = true
            case .thirdPartyResumed(let wasHoldingInProcess):
                if wasHoldingInProcess {
                    updated.isSystemPlaying = true
                    updated.isOtherAppAudioPlaying = true
                    updated.isThirdPartyPausedByKIWI = false
                } else {
                    try? await Task.sleep(nanoseconds: 220_000_000)
                    #if canImport(AVFoundation)
                    let resumedLive = AVAudioSession.sharedInstance().isOtherAudioPlaying
                    #else
                    let resumedLive = false
                    #endif
                    updated.isSystemPlaying = resumedLive
                    updated.isOtherAppAudioPlaying = resumedLive
                    updated.isThirdPartyPausedByKIWI = false
                }
            case .appleMusicPaused:
                try? await Task.sleep(nanoseconds: 160_000_000)
                let sampled = self.sampleSystemMusic(existing: initial)
                updated.trackTitle = sampled.trackTitle
                updated.artistName = sampled.artistName
                updated.albumTitle = sampled.albumTitle
                updated.elapsedSeconds = sampled.elapsedSeconds
                updated.durationSeconds = sampled.durationSeconds
                updated.currentLyricLine = sampled.currentLyricLine
                updated.timedLyrics = sampled.timedLyrics
                updated.lyricsLines = sampled.lyricsLines
                updated.lyricsTrackKey = sampled.lyricsTrackKey
                updated.isSystemPlaying = false
                updated.isOtherAppAudioPlaying = false
                updated.isThirdPartyPausedByKIWI = false
            case .appleMusicResumed:
                try? await Task.sleep(nanoseconds: 160_000_000)
                let sampled = self.sampleSystemMusic(existing: initial)
                updated.trackTitle = sampled.trackTitle
                updated.artistName = sampled.artistName
                updated.albumTitle = sampled.albumTitle
                updated.elapsedSeconds = sampled.elapsedSeconds
                updated.durationSeconds = sampled.durationSeconds
                updated.currentLyricLine = sampled.currentLyricLine
                updated.timedLyrics = sampled.timedLyrics
                updated.lyricsLines = sampled.lyricsLines
                updated.lyricsTrackKey = sampled.lyricsTrackKey
                updated.isSystemPlaying = true
                updated.isOtherAppAudioPlaying = false
                updated.isThirdPartyPausedByKIWI = false
            case .idleNoActiveMedia:
                try? await Task.sleep(nanoseconds: 160_000_000)
                updated = self.sampleSystemMusic(existing: initial)
                updated.sourceMode = .systemMusic
                updated.isSoundscapePlaying = false
            }

            updated.reelPhaseStep = (updated.reelPhaseStep + 1) % 8
            updated.sampledAt = Date()
            store.nowPlaying = updated
            store.saveAndReloadWidgets()
            await self.refreshLyricsIfNeeded(store: store)
        }
    }

    @MainActor
    public func refreshLyricsIfNeeded(store: KIWIStore) async {
        let current = store.nowPlaying
        guard !current.effectiveShowsSoundscape, current.hasSystemTrack else { return }
        let key = current.expectedLyricsTrackKey
        guard !key.isEmpty else { return }
        if current.lyricsTrackKey == key && (!current.timedLyrics.isEmpty || !current.lyricsLines.isEmpty) {
            return
        }
        guard let resolved = await resolveLyricsIfNeeded(
            for: current,
            timeoutSeconds: 3.5,
            allowSearchFallback: true
        ) else {
            return
        }
        guard store.nowPlaying.expectedLyricsTrackKey == key else { return }
        store.nowPlaying.timedLyrics = resolved.timedLyrics
        store.nowPlaying.lyricsLines = resolved.lyricsLines
        store.nowPlaying.currentLyricLine = resolved.currentLyricLine
        store.nowPlaying.lyricsTrackKey = resolved.lyricsTrackKey
        store.saveAndReloadWidgets()
    }

    @MainActor
    public func performInAppNext(store: KIWIStore) {
        if store.nowPlaying.sourceMode == .focusSoundscape {
            let all = FocusSoundscapePreset.allCases
            let curIdx = all.firstIndex(of: store.nowPlaying.selectedSoundscape) ?? 0
            store.nowPlaying.selectedSoundscape = all[(curIdx + 1) % all.count]
            store.nowPlaying.reelPhaseStep = (store.nowPlaying.reelPhaseStep + 2) % 8
            store.nowPlaying.sampledAt = Date()
            #if canImport(AVFoundation)
            KIWIFocusSoundEngine.shared.syncWithSnapshot(store.nowPlaying)
            #endif
            store.saveAndReloadWidgets()
            return
        }

        let initial = store.nowPlaying
        performSystemTransport(.nextTrack)
        Task { @MainActor in
            var sampled = await self.sampleSystemMusicAfterSkip(existing: initial, previousTitle: initial.trackTitle)
            sampled.reelPhaseStep = (sampled.reelPhaseStep + 2) % 8
            sampled.sampledAt = Date()
            store.nowPlaying = sampled
            store.saveAndReloadWidgets()
            await self.refreshLyricsIfNeeded(store: store)
        }
    }

    @MainActor
    public func performInAppPrevious(store: KIWIStore) {
        if store.nowPlaying.sourceMode == .focusSoundscape {
            let all = FocusSoundscapePreset.allCases
            let curIdx = all.firstIndex(of: store.nowPlaying.selectedSoundscape) ?? 0
            store.nowPlaying.selectedSoundscape = all[(curIdx - 1 + all.count) % all.count]
            store.nowPlaying.reelPhaseStep = (store.nowPlaying.reelPhaseStep + 6) % 8
            store.nowPlaying.sampledAt = Date()
            #if canImport(AVFoundation)
            KIWIFocusSoundEngine.shared.syncWithSnapshot(store.nowPlaying)
            #endif
            store.saveAndReloadWidgets()
            return
        }

        let initial = store.nowPlaying
        performSystemTransport(.previousTrack)
        Task { @MainActor in
            var sampled = await self.sampleSystemMusicAfterSkip(existing: initial, previousTitle: initial.trackTitle)
            sampled.reelPhaseStep = (sampled.reelPhaseStep + 6) % 8
            sampled.sampledAt = Date()
            store.nowPlaying = sampled
            store.saveAndReloadWidgets()
            await self.refreshLyricsIfNeeded(store: store)
        }
    }

    @MainActor
    public func performInAppSwitchSource(store: KIWIStore) {
        let nextMode: NowPlayingAudioSourceMode = (store.nowPlaying.sourceMode == .systemMusic) ? .focusSoundscape : .systemMusic
        var updated = store.nowPlaying
        updated.sourceMode = nextMode
        if nextMode == .systemMusic {
            updated.isSoundscapePlaying = false
            #if canImport(AVFoundation)
            KIWIFocusSoundEngine.shared.stop()
            #endif
            updated = sampleSystemMusic(existing: updated)
            updated.sourceMode = .systemMusic
        }
        updated.reelPhaseStep = (updated.reelPhaseStep + 1) % 8
        updated.sampledAt = Date()
        store.nowPlaying = updated
        #if canImport(AVFoundation)
        if nextMode == .focusSoundscape {
            KIWIFocusSoundEngine.shared.syncWithSnapshot(updated)
        }
        #endif
        store.saveAndReloadWidgets()
        if nextMode == .systemMusic {
            Task { @MainActor in
                await self.refreshLyricsIfNeeded(store: store)
            }
        }
    }
    #endif
}

// MARK: - Host-App Procedural Focus Soundscape Synthesizer (Zero Bundled Audio Bloat · Seamless 8s Stereo WAV Loop)

#if !KIWI_WIDGET_EXTENSION && canImport(AVFoundation)
@MainActor
public final class KIWIFocusSoundEngine: ObservableObject {
    public static let shared = KIWIFocusSoundEngine()

    @Published public private(set) var isPlayingAudio: Bool = false
    @Published public private(set) var currentPreset: FocusSoundscapePreset = .mechKeycaps

    private var audioPlayer: AVAudioPlayer?
    private var cachedWAVByPreset: [FocusSoundscapePreset: Data] = [:]
    private var synthesisTask: Task<Void, Never>?

    private init() {}

    public func syncWithSnapshot(_ snap: NowPlayingSnapshot) {
        if snap.isSoundscapePlaying {
            start(preset: snap.selectedSoundscape, volume: snap.soundscapeVolume)
        } else {
            stop()
        }
    }

    public func start(preset: FocusSoundscapePreset, volume: Double) {
        let clampedVol = Float(min(max(volume, 0.05), 1.0))
        if isPlayingAudio, currentPreset == preset, let player = audioPlayer, player.isPlaying {
            player.volume = clampedVol
            return
        }

        currentPreset = preset
        isPlayingAudio = true

        if let cached = cachedWAVByPreset[preset] {
            playWAVData(cached, volume: clampedVol)
            return
        }

        synthesisTask?.cancel()
        synthesisTask = Task.detached(priority: .userInitiated) {
            let wavData = Self.generateSeamlessStereoWAV(for: preset, durationSeconds: 6.0, sampleRate: 22_050)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                let engine = KIWIFocusSoundEngine.shared
                engine.cachedWAVByPreset[preset] = wavData
                if engine.isPlayingAudio && engine.currentPreset == preset {
                    engine.playWAVData(wavData, volume: clampedVol)
                }
            }
        }
    }

    public func setVolume(_ volume: Double) {
        audioPlayer?.volume = Float(min(max(volume, 0.05), 1.0))
    }

    public func stop() {
        let wasActive = isPlayingAudio || audioPlayer != nil || synthesisTask != nil
        synthesisTask?.cancel()
        synthesisTask = nil
        audioPlayer?.stop()
        audioPlayer = nil
        isPlayingAudio = false
        // Only deactivate AVAudioSession if Focus Soundscape was actually running AND we aren't holding a third-party pause!
        if wasActive && !NowPlayingAndSoundService.shared.isCurrentlyHoldingThirdPartyPause {
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
    }

    private func playWAVData(_ data: Data, volume: Float) {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            let player = try AVAudioPlayer(data: data, fileTypeHint: AVFileType.wav.rawValue)
            player.numberOfLoops = -1
            player.volume = volume
            player.prepareToPlay()
            player.play()
            self.audioPlayer = player
            self.isPlayingAudio = true
        } catch {
            self.isPlayingAudio = false
        }
    }

    /// Synthesizes a crossfaded seamless-looping 16-bit stereo WAV in memory (< 8ms on Apple Silicon)
    nonisolated private static func generateSeamlessStereoWAV(
        for preset: FocusSoundscapePreset,
        durationSeconds: Double,
        sampleRate: Int
    ) -> Data {
        let totalFrames = max(4096, Int(durationSeconds * Double(sampleRate)))
        let fadeFrames = min(totalFrames / 6, sampleRate / 2)
        let rawFrames = totalFrames + fadeFrames

        var leftBuf = [Float](repeating: 0, count: rawFrames)
        var rightBuf = [Float](repeating: 0, count: rawFrames)

        // Deterministic fast PRNG so soundscape timbre is warm & repeatable
        var rngState: UInt64 = 0x4B49_5749_2027_CAFE ^ UInt64(preset.rawValue.hashValue & 0x7FFF_FFFF)
        func nextWhite() -> Float {
            rngState = rngState &* 6364136223846793005 &+ 1442695040888963407
            let u = Float((rngState >> 33) & 0x7FFF_FFFF) / Float(0x7FFF_FFFF)
            return u * 2.0 - 1.0
        }

        let sr = Float(sampleRate)
        let twoPi = Float.pi * 2.0

        switch preset {
        case .deepBrownNoise:
            var bL: Float = 0
            var bR: Float = 0
            for i in 0..<rawFrames {
                bL = (bL + 0.024 * nextWhite()) / 1.024
                bR = (bR + 0.024 * nextWhite()) / 1.024
                leftBuf[i] = max(-0.85, min(0.85, bL * 2.6))
                rightBuf[i] = max(-0.85, min(0.85, bR * 2.6))
            }

        case .rainOnGlass:
            var lpL: Float = 0
            var lpR: Float = 0
            var dropEnvL: Float = 0
            var dropEnvR: Float = 0
            for i in 0..<rawFrames {
                let wL = nextWhite()
                let wR = nextWhite()
                lpL = lpL * 0.84 + wL * 0.16
                lpR = lpR * 0.84 + wR * 0.16
                // Subtle distant windowpane raindrops
                if nextWhite() > 0.9986 {
                    dropEnvL = 0.22
                }
                if nextWhite() > 0.9986 {
                    dropEnvR = 0.22
                }
                dropEnvL *= 0.965
                dropEnvR *= 0.965
                let dropTone = sin(twoPi * 1680.0 * Float(i) / sr)
                leftBuf[i] = lpL * 0.34 + dropEnvL * dropTone * 0.30
                rightBuf[i] = lpR * 0.34 + dropEnvR * dropTone * 0.30
            }

        case .tapeWarmth:
            var hissL: Float = 0
            var hissR: Float = 0
            for i in 0..<rawFrames {
                let t = Float(i) / sr
                hissL = hissL * 0.76 + nextWhite() * 0.24
                hissR = hissR * 0.76 + nextWhite() * 0.24
                let wow = 1.0 + 0.003 * sin(twoPi * 0.5 * t)
                let warmChord = 0.11 * sin(twoPi * 110.0 * wow * t)
                    + 0.07 * sin(twoPi * 164.81 * wow * t)
                    + 0.05 * sin(twoPi * 220.0 * wow * t)
                leftBuf[i] = warmChord + hissL * 0.085
                rightBuf[i] = warmChord + hissR * 0.085
            }

        case .mechKeycaps:
            // Soft room ambience + rhythmic tactile switch clicks & keycap thocks
            let clickOffsetsMs: [Int] = [
                180, 340, 510, 760, 920, 1080, 1420, 1610, 1790, 1950,
                2380, 2560, 2710, 2890, 3120, 3540, 3720, 3910, 4260,
                4440, 4630, 4820, 5210, 5430, 5620
            ]
            var roomL: Float = 0
            var roomR: Float = 0
            for i in 0..<rawFrames {
                roomL = (roomL + 0.03 * nextWhite()) / 1.03
                roomR = (roomR + 0.03 * nextWhite()) / 1.03
                leftBuf[i] = roomL * 0.16
                rightBuf[i] = roomR * 0.16
            }
            for (idx, ms) in clickOffsetsMs.enumerated() {
                let startSample = (ms * sampleRate) / 1000
                let clickLen = min(sampleRate / 28, rawFrames - startSample)
                guard startSample >= 0, clickLen > 16 else { continue }
                let panLeft: Float = (idx % 3 == 0) ? 0.65 : ((idx % 3 == 1) ? 0.50 : 0.35)
                let pitchShift: Float = 1.0 + Float((idx % 5) - 2) * 0.045
                for k in 0..<clickLen {
                    let kt = Float(k) / sr
                    let fastEnv = exp(-kt * 190.0)
                    let thockEnv = exp(-kt * 68.0)
                    let tactile = 0.24 * fastEnv * sin(twoPi * 2350.0 * pitchShift * kt)
                    let thock = 0.32 * thockEnv * sin(twoPi * 185.0 * pitchShift * kt)
                    let sample = tactile + thock + 0.08 * fastEnv * nextWhite()
                    leftBuf[startSample + k] += sample * panLeft
                    rightBuf[startSample + k] += sample * (1.0 - panLeft)
                }
            }

        case .binauralGamma:
            // 200Hz Left + 240Hz Right (40Hz Gamma Focus Beat) + soft brownian pad
            var pad: Float = 0
            for i in 0..<rawFrames {
                let t = Float(i) / sr
                pad = (pad + 0.02 * nextWhite()) / 1.02
                leftBuf[i] = 0.16 * sin(twoPi * 200.0 * t) + pad * 0.18
                rightBuf[i] = 0.16 * sin(twoPi * 240.0 * t) + pad * 0.18
            }
        }

        // Cross-fade tail (`totalFrames ..< totalFrames+fadeFrames`) into head (`0 ..< fadeFrames`) for zero-click looping!
        for i in 0..<fadeFrames {
            let alpha = Float(i) / Float(max(1, fadeFrames))
            let headWeight = sin(alpha * .pi * 0.5)
            let tailWeight = cos(alpha * .pi * 0.5)
            leftBuf[i] = leftBuf[i] * headWeight + leftBuf[totalFrames + i] * tailWeight
            rightBuf[i] = rightBuf[i] * headWeight + rightBuf[totalFrames + i] * tailWeight
        }

        // Encode standard 44-byte RIFF WAVE header + 16-bit interleaved stereo PCM
        let numChannels: UInt16 = 2
        let bitsPerSample: UInt16 = 16
        let byteRate = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign = numChannels * (bitsPerSample / 8)
        let dataByteCount = UInt32(totalFrames) * UInt32(blockAlign)
        let riffChunkSize = 36 + dataByteCount

        var data = Data(capacity: Int(44 + dataByteCount))
        data.append(contentsOf: "RIFF".utf8)
        data.appendLittleEndian(riffChunkSize)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        data.appendLittleEndian(UInt32(16))
        data.appendLittleEndian(UInt16(1)) // PCM
        data.appendLittleEndian(numChannels)
        data.appendLittleEndian(UInt32(sampleRate))
        data.appendLittleEndian(byteRate)
        data.appendLittleEndian(blockAlign)
        data.appendLittleEndian(bitsPerSample)
        data.append(contentsOf: "data".utf8)
        data.appendLittleEndian(dataByteCount)

        for i in 0..<totalFrames {
            let clampedL = max(-0.95, min(0.95, leftBuf[i]))
            let clampedR = max(-0.95, min(0.95, rightBuf[i]))
            let sL = Int16(clampedL * Float(Int16.max))
            let sR = Int16(clampedR * Float(Int16.max))
            data.appendLittleEndian(UInt16(bitPattern: sL))
            data.appendLittleEndian(UInt16(bitPattern: sR))
        }

        return data
    }
}

private extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { ptr in
            append(contentsOf: ptr)
        }
    }
}
#endif

// MARK: - Interactive Home Screen & Desk HUD Audio Playback Intents (`AudioPlaybackIntent` for Zero-Flash Execution!)

public struct NowPlayingTogglePlayIntent: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "播放或暂停磁带/声景"
    public static let description = IntentDescription("切换系统音乐播放状态或启停 KIWI 专注声景")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let initial = KIWIStore.loadSnapshot().nowPlaying

        if initial.sourceMode == .focusSoundscape {
            let merged = KIWIStore.updateNowPlaying { state in
                state.sourceMode = .focusSoundscape
                state.isSoundscapePlaying.toggle()
                state.reelPhaseStep = (state.reelPhaseStep + 1) % 8
                state.sampledAt = Date()
            }
            #if !KIWI_WIDGET_EXTENSION
            await MainActor.run {
                KIWIStore.shared.nowPlaying = merged.nowPlaying
                #if canImport(AVFoundation)
                if merged.nowPlaying.isSoundscapePlaying {
                    _ = NowPlayingAndSoundService.shared.releaseThirdPartyPauseHolder(notifyOthers: false)
                }
                KIWIFocusSoundEngine.shared.syncWithSnapshot(merged.nowPlaying)
                #endif
            }
            #endif
        } else {
            #if !KIWI_WIDGET_EXTENSION && canImport(AVFoundation)
            if initial.isSoundscapePlaying {
                await MainActor.run {
                    KIWIFocusSoundEngine.shared.stop()
                }
            }
            #endif
            let outcome = NowPlayingAndSoundService.shared.toggleUniversalSystemAudio(existing: initial)
            var refreshedMeta = initial
            var coldResumeVerifiedPlaying = false
            if case .thirdPartyResumed(let wasHoldingInProcess) = outcome {
                if wasHoldingInProcess {
                    coldResumeVerifiedPlaying = true
                } else {
                    try? await Task.sleep(nanoseconds: 220_000_000)
                    #if canImport(AVFoundation)
                    coldResumeVerifiedPlaying = AVAudioSession.sharedInstance().isOtherAudioPlaying
                    #else
                    coldResumeVerifiedPlaying = false
                    #endif
                }
            } else if outcome == .idleNoActiveMedia || outcome == .appleMusicPaused || outcome == .appleMusicResumed {
                try? await Task.sleep(nanoseconds: 160_000_000)
                refreshedMeta = NowPlayingAndSoundService.shared.sampleSystemMusic(existing: initial)
                if refreshedMeta.hasSystemTrack && refreshedMeta.lyricsTrackKey != refreshedMeta.expectedLyricsTrackKey,
                   let withLyrics = await NowPlayingAndSoundService.shared.resolveLyricsIfNeeded(
                       for: refreshedMeta,
                       timeoutSeconds: 1.8,
                       allowSearchFallback: false
                   ) {
                    refreshedMeta = withLyrics
                }
            }
            let merged = KIWIStore.updateNowPlaying { state in
                state.sourceMode = .systemMusic
                state.isSoundscapePlaying = false
                switch outcome {
                case .thirdPartyPaused:
                    state.isSystemPlaying = false
                    state.isOtherAppAudioPlaying = false
                    state.isThirdPartyPausedByKIWI = true
                case .thirdPartyResumed:
                    state.isSystemPlaying = coldResumeVerifiedPlaying
                    state.isOtherAppAudioPlaying = coldResumeVerifiedPlaying
                    state.isThirdPartyPausedByKIWI = false
                case .appleMusicPaused:
                    state.trackTitle = refreshedMeta.trackTitle
                    state.artistName = refreshedMeta.artistName
                    state.albumTitle = refreshedMeta.albumTitle
                    state.elapsedSeconds = refreshedMeta.elapsedSeconds
                    state.durationSeconds = refreshedMeta.durationSeconds
                    state.currentLyricLine = refreshedMeta.currentLyricLine
                    state.timedLyrics = refreshedMeta.timedLyrics
                    state.lyricsLines = refreshedMeta.lyricsLines
                    state.lyricsTrackKey = refreshedMeta.lyricsTrackKey
                    state.isSystemPlaying = false
                    state.isOtherAppAudioPlaying = false
                    state.isThirdPartyPausedByKIWI = false
                case .appleMusicResumed:
                    state.trackTitle = refreshedMeta.trackTitle
                    state.artistName = refreshedMeta.artistName
                    state.albumTitle = refreshedMeta.albumTitle
                    state.elapsedSeconds = refreshedMeta.elapsedSeconds
                    state.durationSeconds = refreshedMeta.durationSeconds
                    state.currentLyricLine = refreshedMeta.currentLyricLine
                    state.timedLyrics = refreshedMeta.timedLyrics
                    state.lyricsLines = refreshedMeta.lyricsLines
                    state.lyricsTrackKey = refreshedMeta.lyricsTrackKey
                    state.isSystemPlaying = true
                    state.isOtherAppAudioPlaying = false
                    state.isThirdPartyPausedByKIWI = false
                case .idleNoActiveMedia:
                    state.trackTitle = refreshedMeta.trackTitle
                    state.artistName = refreshedMeta.artistName
                    state.albumTitle = refreshedMeta.albumTitle
                    state.elapsedSeconds = refreshedMeta.elapsedSeconds
                    state.durationSeconds = refreshedMeta.durationSeconds
                    state.currentLyricLine = refreshedMeta.currentLyricLine
                    state.timedLyrics = refreshedMeta.timedLyrics
                    state.lyricsLines = refreshedMeta.lyricsLines
                    state.lyricsTrackKey = refreshedMeta.lyricsTrackKey
                    state.isSystemPlaying = refreshedMeta.isSystemPlaying
                    state.isOtherAppAudioPlaying = refreshedMeta.isOtherAppAudioPlaying
                    state.isThirdPartyPausedByKIWI = refreshedMeta.isThirdPartyPausedByKIWI
                }
                state.reelPhaseStep = (state.reelPhaseStep + 1) % 8
                state.sampledAt = Date()
            }
            #if !KIWI_WIDGET_EXTENSION
            await MainActor.run {
                KIWIStore.shared.nowPlaying = merged.nowPlaying
            }
            #endif
        }

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWINowPlayingMatrixWidget")
        #endif
        return .result()
    }
}

public struct NowPlayingNextIntent: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "下一曲或切换下一个专注声景"
    public static let description = IntentDescription("跳转下一首系统音乐，或在专注模式下切换下一盘声景磁带")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let initial = KIWIStore.loadSnapshot().nowPlaying

        if initial.sourceMode == .focusSoundscape {
            let all = FocusSoundscapePreset.allCases
            let curIdx = all.firstIndex(of: initial.selectedSoundscape) ?? 0
            let nextPreset = all[(curIdx + 1) % all.count]
            let merged = KIWIStore.updateNowPlaying { state in
                state.selectedSoundscape = nextPreset
                state.reelPhaseStep = (state.reelPhaseStep + 2) % 8
                state.sampledAt = Date()
            }
            #if !KIWI_WIDGET_EXTENSION
            await MainActor.run {
                KIWIStore.shared.nowPlaying = merged.nowPlaying
                #if canImport(AVFoundation)
                KIWIFocusSoundEngine.shared.syncWithSnapshot(merged.nowPlaying)
                #endif
            }
            #endif
        } else {
            NowPlayingAndSoundService.shared.performSystemTransport(.nextTrack)
            var sampled = await NowPlayingAndSoundService.shared.sampleSystemMusicAfterSkip(
                existing: initial,
                previousTitle: initial.trackTitle
            )
            if sampled.hasSystemTrack && sampled.lyricsTrackKey != sampled.expectedLyricsTrackKey,
               let withLyrics = await NowPlayingAndSoundService.shared.resolveLyricsIfNeeded(
                   for: sampled,
                   timeoutSeconds: 2.0,
                   allowSearchFallback: false
               ) {
                sampled = withLyrics
            }
            let merged = KIWIStore.updateNowPlaying { state in
                state.trackTitle = sampled.trackTitle
                state.artistName = sampled.artistName
                state.albumTitle = sampled.albumTitle
                state.isSystemPlaying = sampled.isSystemPlaying
                state.isOtherAppAudioPlaying = sampled.isOtherAppAudioPlaying
                state.isThirdPartyPausedByKIWI = sampled.isThirdPartyPausedByKIWI
                state.elapsedSeconds = sampled.elapsedSeconds
                state.durationSeconds = sampled.durationSeconds
                state.currentLyricLine = sampled.currentLyricLine
                state.timedLyrics = sampled.timedLyrics
                state.lyricsLines = sampled.lyricsLines
                state.lyricsTrackKey = sampled.lyricsTrackKey
                state.reelPhaseStep = (state.reelPhaseStep + 2) % 8
                state.sampledAt = Date()
            }
            #if !KIWI_WIDGET_EXTENSION
            await MainActor.run {
                KIWIStore.shared.nowPlaying = merged.nowPlaying
            }
            #endif
        }

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWINowPlayingMatrixWidget")
        #endif
        return .result()
    }
}

public struct NowPlayingPreviousIntent: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "上一曲或上一盘声景磁带"
    public static let description = IntentDescription("返回上一首系统音乐，或在专注模式下切换上一盘声景磁带")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let initial = KIWIStore.loadSnapshot().nowPlaying

        if initial.sourceMode == .focusSoundscape {
            let all = FocusSoundscapePreset.allCases
            let curIdx = all.firstIndex(of: initial.selectedSoundscape) ?? 0
            let prevPreset = all[(curIdx - 1 + all.count) % all.count]
            let merged = KIWIStore.updateNowPlaying { state in
                state.selectedSoundscape = prevPreset
                state.reelPhaseStep = (state.reelPhaseStep + 6) % 8
                state.sampledAt = Date()
            }
            #if !KIWI_WIDGET_EXTENSION
            await MainActor.run {
                KIWIStore.shared.nowPlaying = merged.nowPlaying
                #if canImport(AVFoundation)
                KIWIFocusSoundEngine.shared.syncWithSnapshot(merged.nowPlaying)
                #endif
            }
            #endif
        } else {
            NowPlayingAndSoundService.shared.performSystemTransport(.previousTrack)
            var sampled = await NowPlayingAndSoundService.shared.sampleSystemMusicAfterSkip(
                existing: initial,
                previousTitle: initial.trackTitle
            )
            if sampled.hasSystemTrack && sampled.lyricsTrackKey != sampled.expectedLyricsTrackKey,
               let withLyrics = await NowPlayingAndSoundService.shared.resolveLyricsIfNeeded(
                   for: sampled,
                   timeoutSeconds: 2.0,
                   allowSearchFallback: false
               ) {
                sampled = withLyrics
            }
            let merged = KIWIStore.updateNowPlaying { state in
                state.trackTitle = sampled.trackTitle
                state.artistName = sampled.artistName
                state.albumTitle = sampled.albumTitle
                state.isSystemPlaying = sampled.isSystemPlaying
                state.isOtherAppAudioPlaying = sampled.isOtherAppAudioPlaying
                state.isThirdPartyPausedByKIWI = sampled.isThirdPartyPausedByKIWI
                state.elapsedSeconds = sampled.elapsedSeconds
                state.durationSeconds = sampled.durationSeconds
                state.currentLyricLine = sampled.currentLyricLine
                state.timedLyrics = sampled.timedLyrics
                state.lyricsLines = sampled.lyricsLines
                state.lyricsTrackKey = sampled.lyricsTrackKey
                state.reelPhaseStep = (state.reelPhaseStep + 6) % 8
                state.sampledAt = Date()
            }
            #if !KIWI_WIDGET_EXTENSION
            await MainActor.run {
                KIWIStore.shared.nowPlaying = merged.nowPlaying
            }
            #endif
        }

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWINowPlayingMatrixWidget")
        #endif
        return .result()
    }
}

public struct SwitchNowPlayingSourceIntent: AudioPlaybackIntent {
    public static let title: LocalizedStringResource = "切换系统音乐与专注声景模式"
    public static let description = IntentDescription("在系统 Apple Music 与 KIWI 内置专注声景磁带之间一键切换")

    public init() {}

    public func perform() async throws -> some IntentResult {
        let initial = KIWIStore.loadSnapshot().nowPlaying
        let nextMode: NowPlayingAudioSourceMode = (initial.sourceMode == .systemMusic) ? .focusSoundscape : .systemMusic
        var sampled = (nextMode == .systemMusic)
            ? NowPlayingAndSoundService.shared.sampleSystemMusic(existing: initial)
            : initial
        if nextMode == .systemMusic && sampled.hasSystemTrack && sampled.lyricsTrackKey != sampled.expectedLyricsTrackKey,
           let withLyrics = await NowPlayingAndSoundService.shared.resolveLyricsIfNeeded(
               for: sampled,
               timeoutSeconds: 1.8,
               allowSearchFallback: false
           ) {
            sampled = withLyrics
        }

        let merged = KIWIStore.updateNowPlaying { state in
            state.sourceMode = nextMode
            if nextMode == .systemMusic {
                state.isSoundscapePlaying = false
                state.trackTitle = sampled.trackTitle
                state.artistName = sampled.artistName
                state.albumTitle = sampled.albumTitle
                state.isSystemPlaying = sampled.isSystemPlaying
                state.isOtherAppAudioPlaying = sampled.isOtherAppAudioPlaying
                state.isThirdPartyPausedByKIWI = sampled.isThirdPartyPausedByKIWI
                state.elapsedSeconds = sampled.elapsedSeconds
                state.durationSeconds = sampled.durationSeconds
                state.currentLyricLine = sampled.currentLyricLine
                state.timedLyrics = sampled.timedLyrics
                state.lyricsLines = sampled.lyricsLines
                state.lyricsTrackKey = sampled.lyricsTrackKey
            }
            state.reelPhaseStep = (state.reelPhaseStep + 1) % 8
            state.sampledAt = Date()
        }

        #if !KIWI_WIDGET_EXTENSION
        await MainActor.run {
            KIWIStore.shared.nowPlaying = merged.nowPlaying
            #if canImport(AVFoundation)
            KIWIFocusSoundEngine.shared.syncWithSnapshot(merged.nowPlaying)
            #endif
        }
        #endif

        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: "KIWINowPlayingMatrixWidget")
        #endif
        return .result()
    }
}

// MARK: - Lightweight LRC & Plain Lyrics Parser (Compact Snapshot Persistence)

public enum KIWILyricsParser {
    public struct ParsedLyrics: Sendable, Equatable {
        public let timed: [NowPlayingLyricLine]
        public let plain: [String]

        public static let empty = ParsedLyrics(timed: [], plain: [])

        public var isEmpty: Bool {
            timed.isEmpty && plain.isEmpty
        }
    }

    private static let maxStoredTimedLines = 64
    private static let maxStoredPlainLines = 32
    private static let maxLineCharacters = 72

    public static func parse(raw: String) -> ParsedLyrics {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let rawLines = normalized.components(separatedBy: "\n")

        var offsetSeconds: Double = 0
        var timedEntries: [NowPlayingLyricLine] = []
        var plainEntries: [String] = []

        for rawLine in rawLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            // Check for LRC [offset:ms] tag
            if trimmed.hasPrefix("[offset:") && trimmed.hasSuffix("]") {
                let start = trimmed.index(trimmed.startIndex, offsetBy: 8)
                let end = trimmed.index(before: trimmed.endIndex)
                if start < end, let ms = Double(trimmed[start..<end].trimmingCharacters(in: .whitespaces)) {
                    offsetSeconds = ms / 1000.0
                }
                continue
            }

            let (timestamps, remainder) = extractLeadingTimestamps(from: trimmed)
            if !timestamps.isEmpty {
                let cleaned = sanitizeLyricLine(remainder)
                guard !cleaned.isEmpty else { continue }
                for ts in timestamps {
                    let adjusted = max(0, ts - offsetSeconds)
                    timedEntries.append(NowPlayingLyricLine(timeSeconds: adjusted, text: cleaned))
                }
            } else if !isMetadataTagLine(trimmed) {
                let cleaned = sanitizeLyricLine(trimmed)
                if !cleaned.isEmpty {
                    plainEntries.append(cleaned)
                }
            }
        }

        if !timedEntries.isEmpty {
            timedEntries.sort { $0.timeSeconds < $1.timeSeconds }
            var deduped: [NowPlayingLyricLine] = []
            deduped.reserveCapacity(timedEntries.count)
            for item in timedEntries {
                if let last = deduped.last,
                   abs(last.timeSeconds - item.timeSeconds) < 0.05,
                   last.text == item.text {
                    continue
                }
                deduped.append(item)
            }
            return ParsedLyrics(timed: deduped, plain: [])
        }

        return ParsedLyrics(timed: [], plain: plainEntries)
    }

    public static func compactPayload(
        from parsed: ParsedLyrics,
        elapsedSeconds: Double
    ) -> (timed: [NowPlayingLyricLine], plain: [String], currentLine: String) {
        if !parsed.timed.isEmpty {
            let all = parsed.timed
            let activeIdx = activeTimedIndex(in: all, at: elapsedSeconds)
            let sliced: [NowPlayingLyricLine]
            if all.count <= maxStoredTimedLines {
                sliced = all
            } else {
                let startIdx = max(0, min(all.count - maxStoredTimedLines, activeIdx - 6))
                sliced = Array(all[startIdx..<(startIdx + maxStoredTimedLines)])
            }
            let current = all[activeIdx].text
            return (sliced, [], current)
        }

        if !parsed.plain.isEmpty {
            let sliced = Array(parsed.plain.prefix(maxStoredPlainLines))
            return ([], sliced, sliced.first ?? "")
        }

        return ([], [], "")
    }

    private static func activeTimedIndex(in lines: [NowPlayingLyricLine], at elapsed: Double) -> Int {
        guard !lines.isEmpty else { return 0 }
        let target = max(0, elapsed) + 0.35
        var idx = 0
        for i in lines.indices {
            if lines[i].timeSeconds <= target {
                idx = i
            } else {
                break
            }
        }
        return idx
    }

    private static func extractLeadingTimestamps(from line: String) -> ([Double], String) {
        var times: [Double] = []
        var cursor = line.startIndex

        while cursor < line.endIndex, line[cursor] == "[" {
            guard let closeIdx = line[cursor...].firstIndex(of: "]") else { break }
            let insideStart = line.index(after: cursor)
            let token = String(line[insideStart..<closeIdx])
            guard let seconds = parseLRCTimestamp(token) else { break }
            times.append(seconds)
            cursor = line.index(after: closeIdx)
            while cursor < line.endIndex, line[cursor] == " " {
                cursor = line.index(after: cursor)
            }
        }

        let remainder = String(line[cursor...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return (times, remainder)
    }

    private static func parseLRCTimestamp(_ token: String) -> Double? {
        let trimmed = token.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2,
              let minutes = Double(parts[0]),
              minutes >= 0, minutes < 180,
              let seconds = Double(parts[1]),
              seconds >= 0, seconds < 60 else {
            return nil
        }
        return minutes * 60.0 + seconds
    }

    private static func isMetadataTagLine(_ line: String) -> Bool {
        guard line.hasPrefix("["), line.hasSuffix("]"), let colon = line.firstIndex(of: ":") else {
            return false
        }
        let keyStart = line.index(after: line.startIndex)
        guard keyStart < colon else { return false }
        let key = line[keyStart..<colon].lowercased()
        return ["ar", "ti", "al", "au", "by", "length", "re", "ve", "offset", "la", "id"].contains(key)
    }

    private static func sanitizeLyricLine(_ raw: String) -> String {
        let collapsed = raw
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collapsed.isEmpty else { return "" }
        let strippedSymbols = collapsed.trimmingCharacters(in: CharacterSet(charactersIn: "-~·•.…_ "))
        guard !strippedSymbols.isEmpty else { return "" }
        if collapsed.count <= maxLineCharacters {
            return collapsed
        }
        return String(collapsed.prefix(maxLineCharacters - 1)) + "…"
    }
}
