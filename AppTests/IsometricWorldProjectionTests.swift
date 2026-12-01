import CoreGraphics
import SpriteKit
import Testing
@testable import SSRuntime
@testable import SurveillanceCore

/// Stage-1 2.5D world projection (`visual-language-002` / `arena-presentation-001`):
/// verifies permanent `S · R(+π/4)` ground projection + algebraic `R(-π/4) · S(1,2)`
/// upright counter-transform, zero per-frame reparenting, camera-space 4-facing,
/// paired field contours, projected ground rings, and `dec-12`/`dec-16` omission.
@Suite(.serialized)
@MainActor
struct IsometricWorldProjectionTests {
    @Test func uprightSpritesCancelGroundTransformWithoutReparenting() throws {
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 844, height: 390))
        view.isPaused = true
        let scene = GameScene(size: view.bounds.size)
        view.presentScene(scene)
        defer { view.presentScene(nil) }

        #expect(scene.scaleMode == .resizeFill)
        let player = try #require(scene.childNode(withName: "//sprite-player") as? SKSpriteNode)
        let parentBefore = player.parent
        #expect(parentBefore != nil)

        // Check that local quad corners `(32, 0)` and `(0, 32)` around anchor map
        // to axis-aligned, unrotated, unsquashed 1:1 world-scale vectors in scene space!
        let originInScene = scene.convert(CGPoint.zero, from: player)
        // Note: `player` has `size = (64, 128)` (`yScale` 2x relative to 64x64 logical box)
        // and `zRotation = -π/4`, while ancestors apply `R(+π/4)` then `S(1, 0.5)`.
        let rightInScene = scene.convert(CGPoint(x: 32, y: 0), from: player)
        let upInScene = scene.convert(CGPoint(x: 0, y: 64), from: player)

        #expect(abs((rightInScene.x - originInScene.x) - 32.0) < 0.05)
        #expect(abs(rightInScene.y - originInScene.y) < 0.05)
        #expect(abs(upInScene.x - originInScene.x) < 0.05)
        #expect(abs((upInScene.y - originInScene.y) - 32.0) < 0.05)

        // Step 5 frames and verify zero reparenting and projected ground ring presence.
        for t in 1...5 { scene.update(TimeInterval(t) / 60.0) }
        #expect(player.parent === parentBefore)
        #expect(scene.childNode(withName: "//player-ground-ring") != nil)
        #expect(scene.childNode(withName: "//paired-field-inner") != nil)
    }

    @Test func cameraSpaceFacingMapsAllFourScreenSectors() {
        // Screen +X (`x > 0, y < 0` in world) -> "e"
        #expect(ClipFrameLibrary.cameraSpaceDirection(forFacing: VecQ8(unitsX: 10, unitsY: -10)) == "e")
        // Screen -X (`x < 0, y > 0` in world) -> "w"
        #expect(ClipFrameLibrary.cameraSpaceDirection(forFacing: VecQ8(unitsX: -10, unitsY: 10)) == "w")
        // Screen +Y (`x > 0, y > 0` in world) -> "n"
        #expect(ClipFrameLibrary.cameraSpaceDirection(forFacing: VecQ8(unitsX: 10, unitsY: 10)) == "n")
        // Screen -Y (`x < 0, y < 0` in world) -> "s"
        #expect(ClipFrameLibrary.cameraSpaceDirection(forFacing: VecQ8(unitsX: -10, unitsY: -10)) == "s")
    }
}
