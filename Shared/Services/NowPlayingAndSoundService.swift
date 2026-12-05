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

    private init() {}

    /// Samples Apple Music / System Music Player state safely without blocking or triggering unwanted auth prompts in extensions.
    public func sampleSystemMusic(existing: NowPlayingSnapshot) -> NowPlayingSnapshot {
        var updated = existing
        updated.sampledAt = Date()

        #if canImport(MediaPlayer)
        let authStatus = MPMediaLibrary.authorizationStatus()
        guard authStatus == .authorized else {
            // Preserve user's soundscape settings; clear stale track if permission not granted
            if authStatus == .denied || authStatus == .restricted {
                updated.trackTitle = ""
                updated.artistName = ""
                updated.albumTitle = ""
                updated.isSystemPlaying = false
            }
            return updated
        }

        let player = MPMusicPlayerController.systemMusicPlayer
        let state = player.playbackState
        updated.isSystemPlaying = (state == .playing)

        if let item = player.nowPlayingItem {
            updated.trackTitle = item.title ?? ""
            updated.artistName = item.artist ?? ""
            updated.albumTitle = item.albumTitle ?? ""
            updated.durationSeconds = max(0, item.playbackDuration)
            let rawElapsed = player.currentPlaybackTime
            if rawElapsed.isFinite && rawElapsed >= 0 {
                updated.elapsedSeconds = min(max(0, rawElapsed), max(updated.durationSeconds, rawElapsed))
            } else {
                updated.elapsedSeconds = 0
            }
        } else {
            updated.trackTitle = ""
            updated.artistName = ""
            updated.albumTitle = ""
            updated.elapsedSeconds = 0
            updated.durationSeconds = 0
            updated.isSystemPlaying = false
        }
        #endif

        return updated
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
        synthesisTask?.cancel()
        synthesisTask = nil
        audioPlayer?.stop()
        audioPlayer = nil
        isPlayingAudio = false
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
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

        if initial.sourceMode == .focusSoundscape || (!initial.hasSystemTrack && initial.isSoundscapePlaying) {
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
                KIWIFocusSoundEngine.shared.syncWithSnapshot(merged.nowPlaying)
                #endif
            }
            #endif
        } else {
            NowPlayingAndSoundService.shared.performSystemTransport(.togglePlayPause)
            try? await Task.sleep(nanoseconds: 160_000_000)
            let sampled = NowPlayingAndSoundService.shared.sampleSystemMusic(existing: initial)
            let merged = KIWIStore.updateNowPlaying { state in
                state.trackTitle = sampled.trackTitle
                state.artistName = sampled.artistName
                state.albumTitle = sampled.albumTitle
                state.isSystemPlaying = sampled.hasSystemTrack ? sampled.isSystemPlaying : !state.isSystemPlaying
                state.elapsedSeconds = sampled.elapsedSeconds
                state.durationSeconds = sampled.durationSeconds
                // If no Apple Music track is queued, seamlessly fall back to playing Focus Soundscape!
                if !sampled.hasSystemTrack {
                    state.sourceMode = .focusSoundscape
                    state.isSoundscapePlaying = true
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

        if initial.sourceMode == .focusSoundscape || !initial.hasSystemTrack {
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

        if initial.sourceMode == .focusSoundscape || !initial.hasSystemTrack {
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
