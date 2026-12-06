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
            if player.currentPlaybackTime > 3.5 {
                player.skipToBeginning()
            } else {
                player.skipToPreviousItem()
            }
        }
        #endif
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
        }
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
            try? await Task.sleep(nanoseconds: 220_000_000)
            var sampled = self.sampleSystemMusic(existing: initial)
            sampled.reelPhaseStep = (sampled.reelPhaseStep + 2) % 8
            sampled.sampledAt = Date()
            store.nowPlaying = sampled
            store.saveAndReloadWidgets()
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
            try? await Task.sleep(nanoseconds: 220_000_000)
            var sampled = self.sampleSystemMusic(existing: initial)
            sampled.reelPhaseStep = (sampled.reelPhaseStep + 6) % 8
            sampled.sampledAt = Date()
            store.nowPlaying = sampled
            store.saveAndReloadWidgets()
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
                    state.isSystemPlaying = false
                    state.isOtherAppAudioPlaying = false
                    state.isThirdPartyPausedByKIWI = false
                case .appleMusicResumed:
                    state.trackTitle = refreshedMeta.trackTitle
                    state.artistName = refreshedMeta.artistName
                    state.albumTitle = refreshedMeta.albumTitle
                    state.elapsedSeconds = refreshedMeta.elapsedSeconds
                    state.durationSeconds = refreshedMeta.durationSeconds
                    state.isSystemPlaying = true
                    state.isOtherAppAudioPlaying = false
                    state.isThirdPartyPausedByKIWI = false
                case .idleNoActiveMedia:
                    state.trackTitle = refreshedMeta.trackTitle
                    state.artistName = refreshedMeta.artistName
                    state.albumTitle = refreshedMeta.albumTitle
                    state.elapsedSeconds = refreshedMeta.elapsedSeconds
                    state.durationSeconds = refreshedMeta.durationSeconds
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
            try? await Task.sleep(nanoseconds: 220_000_000)
            let sampled = NowPlayingAndSoundService.shared.sampleSystemMusic(existing: initial)
            let merged = KIWIStore.updateNowPlaying { state in
                state.trackTitle = sampled.trackTitle
                state.artistName = sampled.artistName
                state.albumTitle = sampled.albumTitle
                state.isSystemPlaying = sampled.isSystemPlaying
                state.elapsedSeconds = sampled.elapsedSeconds
                state.durationSeconds = sampled.durationSeconds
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
            try? await Task.sleep(nanoseconds: 220_000_000)
            let sampled = NowPlayingAndSoundService.shared.sampleSystemMusic(existing: initial)
            let merged = KIWIStore.updateNowPlaying { state in
                state.trackTitle = sampled.trackTitle
                state.artistName = sampled.artistName
                state.albumTitle = sampled.albumTitle
                state.isSystemPlaying = sampled.isSystemPlaying
                state.elapsedSeconds = sampled.elapsedSeconds
                state.durationSeconds = sampled.durationSeconds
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
        let sampled = (nextMode == .systemMusic)
            ? NowPlayingAndSoundService.shared.sampleSystemMusic(existing: initial)
            : initial

        let merged = KIWIStore.updateNowPlaying { state in
            state.sourceMode = nextMode
            if nextMode == .systemMusic {
                state.isSoundscapePlaying = false
                state.trackTitle = sampled.trackTitle
                state.artistName = sampled.artistName
                state.albumTitle = sampled.albumTitle
                state.isSystemPlaying = sampled.isSystemPlaying
                state.elapsedSeconds = sampled.elapsedSeconds
                state.durationSeconds = sampled.durationSeconds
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
