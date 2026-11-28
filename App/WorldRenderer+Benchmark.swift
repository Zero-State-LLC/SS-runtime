#if DEBUG || SS_RENDERER_TEST_SUPPORT
import SpriteKit
import SurveillanceCore

extension WorldRenderer {
    struct BenchmarkPlayerSettleSequence {
        let direction: String
        let frames: [SKTexture]
        let timing: ClipTiming
    }

    func applyBenchmarkPlayerSettle(_ snap: PresentationSnapshot, reducedMotion: Bool,
        drawn: Bool, previousClip: String?, previousTexture: SKTexture?) {
        guard let sprite = nodes[.actors]?["sprite-player"] as? SKSpriteNode else {
            benchmarkPlayerSettle = nil; benchmarkPlayerSettleFrame = nil; return
        }
        let wasSettling = benchmarkPlayerSettle != nil
        guard drawn, snap.playerClipId == "player_idle", snap.playerReactionClipId == nil,
              !reducedMotion, reviewArt?.playerPresentation != .staticComposition else {
            benchmarkPlayerSettle = nil; benchmarkPlayerSettleFrame = nil
            // The idle token may be unchanged when Reduced Motion is enabled.
            // Restore its backed pose rather than leaving a partial settle behind.
            if wasSettling, reviewArt?.playerPresentation != .staticComposition,
               activeClips["player"] == "player_idle|\(snap.playerDirection)" {
                sprite.removeAllActions()
                sprite.texture = sprites.firstTexture(clipId: "player_idle", direction: snap.playerDirection)
            }
            return
        }
        if previousClip == "player_move|\(snap.playerDirection)", let previousTexture,
           let sequence = benchmarkPlayerSettleSequences[ObjectIdentifier(previousTexture)],
           sequence.direction == snap.playerDirection, sequence.frames.count > 1,
           sequence.timing.frameUnits.count == sequence.frames.count,
           sequence.frames.first === previousTexture {
            benchmarkPlayerSettle = (sequence, snap.tick,
                benchmarkPlayerPresentationTime, benchmarkPlayerPresentationTime)
        }
        guard let settle = benchmarkPlayerSettle else { benchmarkPlayerSettleFrame = nil; return }
        let clockValid: Bool
        if let start = settle.startTime, let now = benchmarkPlayerPresentationTime {
            clockValid = start.isFinite && now.isFinite && now >= (settle.lastTime ?? start)
        } else {
            clockValid = settle.startTime == nil && benchmarkPlayerPresentationTime == nil
        }
        guard snap.tick >= settle.startTick, settle.sequence.direction == snap.playerDirection, clockValid else {
            benchmarkPlayerSettle = nil; benchmarkPlayerSettleFrame = nil
            // A rewound snapshot can retain the idle token. Drop the stale pose too.
            sprite.removeAllActions()
            sprite.texture = sprites.firstTexture(clipId: "player_idle", direction: snap.playerDirection)
            return
        }
        let frame: Int
        if let start = settle.startTime, let now = benchmarkPlayerPresentationTime {
            let elapsedUnits = (now - start) * Double(settle.sequence.timing.unitsPerSecond)
            var boundary = 0.0
            var selected = 0
            for index in 1..<settle.sequence.frames.count {
                boundary += Double(settle.sequence.timing.frameUnits[index - 1])
                if elapsedUnits >= boundary { selected = index } else { break }
            }
            frame = selected
            benchmarkPlayerSettle?.lastTime = now
        } else {
            frame = settle.sequence.timing.frameIndex(atTickOffset: snap.tick - settle.startTick)
        }
        sprite.removeAllActions()
        sprite.texture = settle.sequence.frames[frame]
        benchmarkPlayerSettleFrame = frame
        if frame == settle.sequence.frames.count - 1 { benchmarkPlayerSettle = nil }
    }

    var benchmarkOutlineMetrics: OutlineTextures.Metrics { outlines.metrics }
    var benchmarkOutlineBytes: Int { outlines.retainedMaskBytes }
    func resetBenchmarkOutlineMetrics() { outlines.resetMetrics() }
    func prepareBenchmarkPlayerOutline(texture: SKTexture, image: CGImage, size: CGSize) -> SKTexture? {
        outlines.outline(for: texture, faction: .player, logicalSize: size, sourceImage: image)?.texture
    }

    enum BenchmarkFieldContrast: String, CaseIterable {
        case control, dark, paired
    }

    func applyBenchmarkFieldContrast(_ shape: SKShapeNode) {
        let childName = "benchmark-field-inner"
        guard benchmarkFieldContrast != .control else {
            shape.strokeColor = .clear
            shape.childNode(withName: childName)?.removeFromParent()
            return
        }
        // Authored comparison widths in logical world units, not field expansion.
        shape.strokeColor = SKColor(white: 0.08, alpha: 1)
        shape.lineWidth = benchmarkFieldContrast == .paired ? 3 : 1.5
        guard benchmarkFieldContrast == .paired else {
            shape.childNode(withName: childName)?.removeFromParent()
            return
        }
        let inner: SKShapeNode
        if let existing = shape.childNode(withName: childName) as? SKShapeNode { inner = existing }
        else {
            inner = SKShapeNode(); inner.name = childName
            inner.fillColor = .clear; inner.strokeColor = SKColor(white: 0.95, alpha: 1)
            inner.lineWidth = 1; inner.zPosition = 0.1
            shape.addChild(inner)
        }
        inner.path = shape.path
    }

    struct PlayerPlaybackObservation {
        let deliveredPath: String?
        let clipToken: String?
        let position: CGPoint
        let size: CGSize
        let anchor: CGPoint
    }

    /// Call after SpriteKit evaluates actions. Nil paths explicitly identify
    /// textures outside the admitted library, including static review art.
    func observePlayerPlayback() -> PlayerPlaybackObservation? {
        guard let sprite = root.childNode(withName: "//sprite-player") as? SKSpriteNode,
              let texture = sprite.texture else { return nil }
        return PlayerPlaybackObservation(deliveredPath: sprites.deliveredPath(for: texture),
            clipToken: activeClips["player"], position: sprite.position,
            size: sprite.size, anchor: sprite.anchorPoint)
    }

    /// Shares the shipping integrity/action policy, unlike the static art fixture.
    @discardableResult
    func installBenchmarkCameraFrames(_ frames: [String: [SKTexture]]) -> Bool {
        guard sprites.installBenchmarkCameraFrames(frames) else { return false }
        reset()
        benchmarkCompleteCamera = true
        return true
    }

    func installBenchmarkArt(_ art: BenchmarkReviewArt) {
        reset()
        reviewArt = art
    }
}
#endif
