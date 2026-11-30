import SpriteKit
import SurveillanceCore
import Testing
import UIKit
@testable import SSRuntime

@Suite(.serialized) @MainActor
struct HUDViewCoordinateTests {
    private final class InsetView: SKView {
        var insets = UIEdgeInsets.zero
        override var safeAreaInsets: UIEdgeInsets { insets }
    }

    @Test func renderedControlsMatchSafeAreaTouchCoordinates() throws {
        for size in [CGSize(width: 667, height: 375), CGSize(width: 704, height: 326),
                     CGSize(width: 844, height: 390)] {
            for handedness in [Handedness.left, .right] {
                for insets in [UIEdgeInsets.zero,
                               UIEdgeInsets(top: 0, left: 44, bottom: 21, right: 20)] {
                    let view = InsetView(frame: CGRect(origin: .zero, size: size))
                    view.insets = insets
                    view.isPaused = true
                    let scene = GameScene(size: size)
                    var settings = PresentationSettings.defaults
                    settings.handedness = handedness
                    settings.audio = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
                    scene.apply(settings: settings)
                    view.presentScene(scene)
                    defer { view.presentScene(nil) }
                    scene.skipIntroIfRunning()
                    let layout = try #require(scene.controlLayout)
                    let camera = try #require(scene.camera)
                    #expect(abs(camera.xScale - 704 / size.width) < 0.001)
                    let cases: [(String, CGPoint)] = [
                        (RuntimeAssetRegistry.HUD.stickBase, layout.stickCentre),
                        (RuntimeAssetRegistry.HUD.dodge, CGPoint(x: layout.dodgeRect.midX, y: layout.dodgeRect.midY)),
                        (RuntimeAssetRegistry.HUD.pause, CGPoint(x: layout.pauseRect.midX, y: layout.pauseRect.midY))
                    ]
                    for (name, expected) in cases {
                        let node = try #require(scene.childNode(withName: "//\(name)"))
                        let world = node.convert(CGPoint.zero, to: scene)
                        let actual = view.convert(world, from: scene)
                        #expect(abs(actual.x - expected.x - insets.left) < 0.01,
                                "\(name) x at \(size), \(handedness)")
                        #expect(abs(actual.y - expected.y - insets.top) < 0.01,
                                "\(name) y at \(size), \(handedness)")
                    }
                }
            }
        }
    }
}
