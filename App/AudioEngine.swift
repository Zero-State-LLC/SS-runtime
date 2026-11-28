import AVFoundation
import CoreHaptics
import SurveillanceCore
import UIKit

/// Plays what `AudioProjector` projects, and nothing else.
///
/// `audio-haptics-001` / D-126: single persistent `AVAudioEngine` with 8
/// pre-attached reusable `PitchedVoice` channels and pre-decoded `AVAudioPCMBuffer`
/// assets so effects never allocate an `AVAudioEngine` or hit disk during play.
@MainActor
final class AudioEngine {
    /// Mix buses (`audio-haptics.md` §Mix buses, D-126: four active buses).
    struct Mix {
        var master: Float = 1.00
        var music: Float = 0.70
        var effects: Float = 0.85
        var haptics: Float = 0.80
    }

    private static let voiceCapacity = 8
    private static let musicCrossfadeSeconds: TimeInterval = 1.0
    private static let terminalCrossfadeSeconds: TimeInterval = 0.08
    private static let canonicalFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!

    var mix = Mix() {
        didSet { applyMixToActiveBeds() }
    }
    var settings: PresentationAudioSettings = .enabled {
        didSet {
            if !settings.musicEnabled || settings.reducedSensory {
                if musicStarted { fadeOutAll() }
            }
        }
    }

    private var engine: AVAudioEngine?
    private var voices: [PitchedVoice] = []
    private var pcmBuffers: [String: AVAudioPCMBuffer] = [:]
    private let effectPool = EffectVoicePool()

    /// Beds by asset ID, not by state: boss selects among four phase beds and
    /// terminal selects between victory and defeat.
    private var musicPlayers: [String: AVAudioPlayer] = [:]
    private var outgoingStopTasks: [String: Task<Void, Never>] = [:]
    private var currentBedId: String?
    private var ambience: AVAudioPlayer?
    private(set) var musicState: MusicState = .explore
    private var musicStarted = false
    /// D-088 / D-126 Network Blackout drop: ducks both music and ambience.
    private(set) var musicDropped = false
    private var dropGeneration = 0

    private var haptics: CHHapticEngine?
    private let impactLight = UIImpactFeedbackGenerator(style: .light)
    private let impactRigid = UIImpactFeedbackGenerator(style: .rigid)
    private let impactHeavy = UIImpactFeedbackGenerator(style: .heavy)
    private let notify = UINotificationFeedbackGenerator()

    private let deliveredPaths: [String: String]
    private let deliveredGainDb: [String: Double]

    private(set) var missingCueIds: Set<String> = []
    private(set) var pitchedCuesPlayed: [(audioId: String, cents: Int)] = []
    private(set) var interrupted = false
    private var suspended = false
    private var cueTasks: [UUID: Task<Void, Never>] = [:]
    private static var sessionConfigured = false
    private var dropTask: Task<Void, Never>?
    nonisolated(unsafe) private var interruptionObserver: NSObjectProtocol?

    init() {
        let catalog = try? AssetCatalog.bundled()
        deliveredPaths = catalog?.deliveredAudioPaths ?? [:]
        deliveredGainDb = catalog?.deliveredAudioGainDb ?? [:]
        configureSession()
        prepareHaptics()
        observeInterruptions()
    }

    deinit {
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// Pre-decodes delivered short SFX into RAM once before play begins so the
    /// first hit of each cue never touches disk on a 60 Hz frame.
    func preloadEffects() {
        for (assetId, path) in deliveredPaths {
            if assetId.hasPrefix("music_") || assetId.hasPrefix("ambience_") { continue }
            _ = pcmBuffer(for: assetId, path: path)
        }
        startEngineIfNeeded()
    }

    private func configureSession() {
        guard !Self.sessionConfigured else { return }
        Self.sessionConfigured = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    @discardableResult
    private func ensureVoiceGraphAttached() -> AVAudioEngine {
        if let engine { return engine }
        let created = AVAudioEngine()
        let pool = (0..<Self.voiceCapacity).map { _ in PitchedVoice() }
        for voice in pool {
            voice.attach(to: created, format: Self.canonicalFormat)
        }
        voices = pool
        engine = created
        return created
    }

    private func startEngineIfNeeded() {
        let eng = ensureVoiceGraphAttached()
        guard !eng.isRunning else { return }
        try? eng.start()
    }

    private func prepareHaptics() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        haptics = try? CHHapticEngine()
        try? haptics?.start()
        impactLight.prepare()
        impactRigid.prepare()
        impactHeavy.prepare()
        notify.prepare()
    }

    // MARK: - Interruptions

    private func observeInterruptions() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw)
            else { return }
            MainActor.assumeIsolated { self?.handleInterruption(type) }
        }
    }

    func handleInterruption(_ type: AVAudioSession.InterruptionType) {
        switch type {
        case .began:
            interrupted = true
            suspendPlayback()
        case .ended:
            interrupted = false
            try? AVAudioSession.sharedInstance().setActive(true)
            if !suspended, let bed = currentBedId { setMusic(musicState, bed: bed) }
        @unknown default:
            break
        }
    }

    func setSuspended(_ value: Bool) {
        suspended = value
        if value {
            suspendPlayback()
        } else if !interrupted, let bed = currentBedId {
            setMusic(musicState, bed: bed)
        }
    }

    private func cancelDeferredWork() {
        dropGeneration += 1
        cueTasks.values.forEach { $0.cancel() }
        cueTasks.removeAll()
        outgoingStopTasks.values.forEach { $0.cancel() }
        outgoingStopTasks.removeAll()
        dropTask?.cancel()
        dropTask = nil
        musicDropped = false
    }

    private func suspendPlayback() {
        cancelDeferredWork()
        effectPool.stopAll()
        for voice in voices { voice.stop() }
        if let engine, engine.isRunning { engine.pause() }
        for player in musicPlayers.values { player.stop() }
        ambience?.stop()
        ambience = nil
        musicStarted = false
        haptics?.stop(completionHandler: nil)
    }

    // MARK: - Frame

    func apply(_ projection: AudioProjection) {
        guard !interrupted, !suspended else {
            musicState = projection.musicState
            currentBedId = projection.musicBedAssetId
            return
        }
        let drop = BlackoutMusicDrop.triggers(projection)
        if drop { beginBlackoutDrop() }
        for cue in projection.cues {
            if drop, cue.audioId == BlackoutMusicDrop.cueId {
                playAfterDuck(cue)
            } else {
                play(cue)
            }
            fire(cue.haptic)
        }
        setMusic(projection.musicState, bed: projection.musicBedAssetId)
    }

    func playPresentationCue(_ cue: ProjectedCue) {
        guard !interrupted, !suspended else { return }
        play(cue)
        fire(cue.haptic)
    }

    // MARK: - Network Blackout drop

    func beginBlackoutDrop() {
        guard !interrupted, !suspended else { return }
        dropGeneration += 1
        let generation = dropGeneration
        musicDropped = true
        for player in musicPlayers.values {
            player.setVolume(0, fadeDuration: BlackoutMusicDrop.duckSeconds)
        }
        ambience?.setVolume(0, fadeDuration: BlackoutMusicDrop.duckSeconds)
        dropTask?.cancel()
        dropTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(BlackoutMusicDrop.restoreStartSeconds * 1_000_000_000)) }
            catch { return }
            guard !Task.isCancelled, let self, self.dropGeneration == generation,
                  !self.interrupted, !self.suspended else { return }
            self.dropTask = nil
            self.musicDropped = false
            guard self.settings.musicEnabled, !self.settings.reducedSensory else { return }
            if let bed = self.currentBedId, let player = self.musicPlayers[bed] {
                player.setVolume(self.bedVolume(for: bed), fadeDuration: BlackoutMusicDrop.restoreSeconds)
            }
            self.ambience?.setVolume(self.ambienceVolume, fadeDuration: BlackoutMusicDrop.restoreSeconds)
        }
    }

    func playAfterDuck(_ cue: ProjectedCue, delayMs: Int = Int(BlackoutMusicDrop.cueDelaySeconds * 1000)) {
        guard !interrupted, !suspended else { return }
        let generation = dropGeneration
        let id = UUID()
        cueTasks[id] = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(max(0, delayMs)) * 1_000_000) }
            catch { return }
            guard !Task.isCancelled, let self else { return }
            self.cueTasks[id] = nil
            guard self.dropGeneration == generation else { return }
            self.play(cue)
        }
    }

    func reset() {
        cancelDeferredWork()
        effectPool.stopAll()
        for voice in voices { voice.stop() }
        for player in musicPlayers.values { player.stop() }
        musicPlayers = [:]
        ambience?.stop()
        ambience = nil
        musicStarted = false
        musicState = .explore
        currentBedId = nil
    }

    // MARK: - Effects

    private func linearGain(for assetId: String) -> Float {
        guard let db = deliveredGainDb[assetId] else { return 1.0 }
        return Float(pow(10.0, db / 20.0))
    }

    private func play(_ cue: ProjectedCue) {
        guard !interrupted, !suspended else { return }
        guard !cue.audioId.isEmpty else { return }
        guard settings.effectsEnabled else { return }
        guard let path = deliveredPaths[cue.audioId],
              let buffer = pcmBuffer(for: cue.audioId, path: path)
        else {
            missingCueIds.insert(cue.audioId)
            return
        }
        startEngineIfNeeded()
        // Pick an idle voice channel, or let `effectPool` steal the lowest-priority
        // oldest voice first so its `stop()` frees a channel deterministically.
        var chosen = voices.first { !$0.isPlaying }
        if chosen == nil {
            // Admitting with a placeholder steals one voice if allowed, freeing a slot.
            var freed: PitchedVoice?
            guard effectPool.admit(
                priority: cue.priority,
                isPlaying: { freed?.isPlaying ?? false },
                stop: { freed?.stop() }
            ) else { return }
            chosen = voices.first { !$0.isPlaying } ?? voices[0]
            freed = chosen
        } else {
            let voice = chosen!
            guard effectPool.admit(priority: cue.priority, isPlaying: { voice.isPlaying }, stop: { voice.stop() }) else {
                return
            }
        }
        guard let voice = chosen else { return }
        let rate: Float
        if let variant = cue.variant, variant > 0 {
            rate = min(2.0, 1.0 + Float(variant) * 0.06)
        } else {
            rate = 1.0
        }
        let volume = mix.master * mix.effects * linearGain(for: cue.audioId)
        voice.play(buffer: buffer, cents: cue.pitchCents, rate: rate, volume: volume)
        if cue.pitchCents != 0 {
            pitchedCuesPlayed.append((cue.audioId, cue.pitchCents))
        }
    }

    private func pcmBuffer(for assetId: String, path: String) -> AVAudioPCMBuffer? {
        if let cached = pcmBuffers[assetId] { return cached }
        guard let url = RuntimeAssetBundle.url(forFile: path),
              let file = try? AVAudioFile(forReading: url)
        else { return nil }
        let frameCount = AVAudioFrameCount(max(1, file.length))
        guard let sourceBuffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frameCount),
              (try? file.read(into: sourceBuffer)) != nil
        else { return nil }
        if file.processingFormat == Self.canonicalFormat {
            pcmBuffers[assetId] = sourceBuffer
            return sourceBuffer
        }
        guard let converter = AVAudioConverter(from: file.processingFormat, to: Self.canonicalFormat) else {
            return nil
        }
        let ratio = Self.canonicalFormat.sampleRate / max(1, file.processingFormat.sampleRate)
        let outCapacity = AVAudioFrameCount(Double(sourceBuffer.frameLength) * ratio) + 64
        guard let converted = AVAudioPCMBuffer(pcmFormat: Self.canonicalFormat, frameCapacity: outCapacity) else {
            return nil
        }
        final class InputState: @unchecked Sendable { var supplied = false }
        let state = InputState()
        var error: NSError?
        converter.convert(to: converted, error: &error) { _, outStatus in
            if state.supplied {
                outStatus.pointee = .endOfStream
                return nil
            }
            state.supplied = true
            outStatus.pointee = .haveData
            return sourceBuffer
        }
        guard error == nil, converted.frameLength > 0 else { return nil }
        pcmBuffers[assetId] = converted
        return converted
    }

    // MARK: - Music

    private func bedVolume(for bed: String) -> Float {
        min(1.0, mix.master * mix.music * linearGain(for: bed))
    }

    private var ambienceVolume: Float {
        min(1.0, mix.master * mix.music * 0.5 * linearGain(for: "ambience_civic_seam"))
    }

    private func applyMixToActiveBeds() {
        guard !interrupted, !suspended, settings.musicEnabled, !settings.reducedSensory, !musicDropped else {
            return
        }
        if let bed = currentBedId, let active = musicPlayers[bed], active.isPlaying {
            active.volume = bedVolume(for: bed)
        }
        if let ambience, ambience.isPlaying {
            ambience.volume = ambienceVolume
        }
    }

    private func setMusic(_ state: MusicState, bed: String) {
        guard !interrupted, !suspended else { return }
        guard settings.musicEnabled, !settings.reducedSensory else {
            if musicStarted { fadeOutAll() }
            return
        }
        startAmbienceIfNeeded()
        guard bed != currentBedId || !musicStarted else { return }

        let previous = currentBedId
        musicState = state
        currentBedId = bed
        musicStarted = true
        let duration = state == .terminal
            ? Self.terminalCrossfadeSeconds
            : Self.musicCrossfadeSeconds

        outgoingStopTasks[bed]?.cancel()
        outgoingStopTasks[bed] = nil

        if let previous, previous != bed, let outgoing = musicPlayers[previous] {
            outgoing.setVolume(0, fadeDuration: duration)
            outgoingStopTasks[previous]?.cancel()
            outgoingStopTasks[previous] = Task { @MainActor [weak self, weak outgoing] in
                do { try await Task.sleep(nanoseconds: UInt64((duration + 0.05) * 1_000_000_000)) }
                catch { return }
                guard !Task.isCancelled, let self, self.currentBedId != previous else { return }
                outgoing?.stop()
                self.outgoingStopTasks[previous] = nil
            }
        }
        guard let incoming = musicPlayer(for: bed) else { return }
        if !incoming.isPlaying {
            incoming.numberOfLoops = -1
            incoming.volume = 0
            incoming.prepareToPlay()
            incoming.play()
        }
        incoming.setVolume(musicDropped ? 0 : bedVolume(for: bed), fadeDuration: duration)
    }

    private func musicPlayer(for assetId: String) -> AVAudioPlayer? {
        if let existing = musicPlayers[assetId] { return existing }
        let fallback: String?
        if assetId.hasPrefix("music_boss_") {
            fallback = "music_boss"
        } else if assetId.hasPrefix("music_terminal_") {
            fallback = "music_terminal"
        } else {
            fallback = nil
        }
        guard let path = deliveredPaths[assetId] ?? fallback.flatMap({ deliveredPaths[$0] }),
              let url = RuntimeAssetBundle.url(forFile: path),
              let player = try? AVAudioPlayer(contentsOf: url)
        else { return nil }
        musicPlayers[assetId] = player
        return player
    }

    static func musicAssetId(for state: MusicState) -> String {
        "music_\(state.rawValue)"
    }

    private func startAmbienceIfNeeded() {
        guard ambience == nil,
              let path = deliveredPaths["ambience_civic_seam"],
              let url = RuntimeAssetBundle.url(forFile: path),
              let player = try? AVAudioPlayer(contentsOf: url)
        else { return }
        player.numberOfLoops = -1
        player.volume = 0
        player.prepareToPlay()
        player.play()
        player.setVolume(musicDropped ? 0 : ambienceVolume, fadeDuration: Self.musicCrossfadeSeconds)
        ambience = player
    }

    private func fadeOutAll() {
        for (id, player) in musicPlayers {
            player.setVolume(0, fadeDuration: Self.musicCrossfadeSeconds)
            outgoingStopTasks[id]?.cancel()
            outgoingStopTasks[id] = Task { @MainActor [weak player] in
                try? await Task.sleep(nanoseconds: UInt64((Self.musicCrossfadeSeconds + 0.05) * 1_000_000_000))
                guard !Task.isCancelled else { return }
                player?.stop()
            }
        }
        ambience?.setVolume(0, fadeDuration: Self.musicCrossfadeSeconds)
        musicStarted = false
    }

    // MARK: - Haptics

    private func fire(_ pattern: HapticPattern) {
        guard !interrupted, !suspended else { return }
        guard settings.hapticsEnabled, !settings.reducedSensory, mix.haptics > 0 else { return }
        switch pattern {
        case .none: break
        case .light: impactLight.impactOccurred(intensity: CGFloat(mix.haptics))
        case .rigid: impactRigid.impactOccurred(intensity: CGFloat(mix.haptics))
        case .heavy: impactHeavy.impactOccurred(intensity: CGFloat(mix.haptics))
        case .warning: notify.notificationOccurred(.warning)
        case .success: notify.notificationOccurred(.success)
        }
    }
}
