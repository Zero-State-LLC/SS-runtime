import AVFoundation

/// D-097 / D-126: one reusable effects voice channel (`AVAudioPlayerNode` +
/// `AVAudioUnitTimePitch`) attached to `AudioEngine`'s single persistent
/// `AVAudioEngine`. Never allocates its own `AVAudioEngine` or reads from disk.
@MainActor
final class PitchedVoice {
    let player = AVAudioPlayerNode()
    let pitch = AVAudioUnitTimePitch()
    private(set) var isPlaying = false
    private var generation = 0

    func attach(to engine: AVAudioEngine, format: AVAudioFormat) {
        engine.attach(player)
        engine.attach(pitch)
        engine.connect(player, to: pitch, format: format)
        engine.connect(pitch, to: engine.mainMixerNode, format: format)
    }

    /// Plays pre-decoded `buffer` once at `cents`, `rate`, and `volume`.
    func play(buffer: AVAudioPCMBuffer, cents: Int = 0, rate: Float = 1.0, volume: Float) {
        stop()
        pitch.pitch = Float(cents)
        pitch.rate = min(2.0, max(0.5, rate))
        player.volume = max(0, min(1, volume))
        isPlaying = true
        let current = generation
        player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.generation == current else { return }
                self.isPlaying = false
            }
        }
        if !player.isPlaying {
            player.play()
        }
    }

    func stop() {
        generation += 1
        isPlaying = false
        player.stop()
    }
}
