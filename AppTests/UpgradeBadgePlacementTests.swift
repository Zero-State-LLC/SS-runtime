import SpriteKit
@testable import SurveillanceCore
import Testing
import UIKit
@testable import SSRuntime

/// Owner-approved V1 HUD-only reflow. World visibility is checked separately
/// in the unchanged legal-route capture, not inferred from these HUD rectangles.
@Suite(.serialized) @MainActor
struct UpgradeBadgePlacementTests {
    @Test func badgeFitsAboveMetersWithoutMovingControlsOrShrinkingGlyphs() throws {
        let upgrades: [(UpgradeID, String)] = [(.ricochetPulse, "<>"), (.signalJammer, "///"), (.ghostStep, "::")]
        for size in [CGSize(width: 704, height: 326), CGSize(width: 667, height: 375), CGSize(width: 844, height: 390)] {
            for hand in [Handedness.left, .right] {
                for scale in HUDScaleSetting.allCases {
                    for insets in [EdgeInsetsPoints.zero,
                                   EdgeInsetsPoints(top: 0, left: 44, bottom: 21, right: 20),
                                   EdgeInsetsPoints(top: 12, left: 20, bottom: 21, right: 44)] {
                        let projector = HUDProjector(viewSize: size, safeInsets: insets, sceneSize: size)
                        let hud = HUDRenderer()
                        hud.configure(projector: projector, handedness: hand, hudScale: scale)
                        let session = GameSession()
                        let digest = session.simulation.state.digest()
                        for (upgrade, copy) in upgrades {
                            // A selected upgrade is immutable within a run. Reset
                            // between independent selections, as GameScene does.
                            hud.reset()
                            var snapshot = session.snapshot
                            snapshot.upgrade = upgrade
                            hud.captions = [CaptionBoard.Entry(text: "3 BOLTS: NARROWLY TAILORED", cueId: "test",
                                                               captionClass: .safety, priority: 1, tick: 0, sequence: 0)]
                            hud.render(snapshot, cameraHUD: session.cameraHUDProjection, paused: false)
                            func node(_ key: String) throws -> SKNode {
                                try #require(hud.root.children.first { $0.userData?["hudElementKey"] as? String == key })
                            }
                            func points(_ frame: CGRect) -> CGRect {
                                let topLeft = projector.points(fromScenePoint: CGPoint(x: frame.minX, y: frame.maxY))
                                let bottomRight = projector.points(fromScenePoint: CGPoint(x: frame.maxX, y: frame.minY))
                                return CGRect(x: topLeft.x, y: topLeft.y,
                                              width: bottomRight.x - topLeft.x, height: bottomRight.y - topLeft.y)
                            }
                            let badgeNode = try node("upgrade-badge")
                            let badge = badgeNode.calculateAccumulatedFrame()
                            let glyph = try #require(try node("upgrade-badge-glyph") as? SKLabelNode)
                            let badgePoints = points(badge)
                            let safe = CGRect(x: 0, y: 0, width: projector.safeWidth, height: projector.safeHeight)
                            #expect(safe.contains(badgePoints), "Badge safe containment: \(size), \(hand), \(scale)")
                            #expect(badge.contains(glyph.calculateAccumulatedFrame()), "Unchanged glyph must fit the compact panel")
                            #expect(glyph.text == copy)
                            #expect(abs(glyph.fontSize - 14 * HUDRenderer.framingScale) < 0.000001)
                            #expect(badgeNode.name == RuntimeAssetRegistry.HUD.upgradeBadge(for: upgrade))
                            #expect(badgeNode.accessibilityLabel == UpgradePresentation.card(for: upgrade).voiceOverLabel)
                            let exposure = try node("exposure-frame").calculateAccumulatedFrame()
                            #expect(badgePoints.maxY < points(exposure).minY, "Badge must occupy the upper HUD band, not the world-ring area")
                            for key in ["integrity-frame", "exposure-frame", "control-pause", "control-dodge", "control-stick-base", "caption-0"] {
                                #expect(!badge.intersects(try node(key).calculateAccumulatedFrame()), "Badge overlaps \(key): \(size), \(hand), \(scale)")
                            }
                            let expectedControls = ControlLayout.make(projector: projector, handedness: hand)
                            let actualControls = try #require(hud.controlLayout)
                            #expect(actualControls.stickCentre == expectedControls.stickCentre)
                            #expect(actualControls.stickRadius == expectedControls.stickRadius)
                            #expect(actualControls.stickZone == expectedControls.stickZone)
                            #expect(actualControls.dodgeRect == expectedControls.dodgeRect)
                            #expect(actualControls.pauseRect == expectedControls.pauseRect)
                            // Keep the previously reviewed caption floor rather
                            // than pulling captions back into the vacated ring area.
                            let legacy = projector.mapped(HUDElement.upgradeBadge.topLeftReferenceRect(handedness: hand),
                                                          hudScale: scale, informational: true)
                            let caption = try node("caption-0")
                            let captionTop = points(caption.calculateAccumulatedFrame()).minY
                            #expect(captionTop > CGFloat(legacy.y + legacy.height))
                            snapshot.upgrade = nil
                            hud.captions = []
                            hud.render(snapshot, cameraHUD: session.cameraHUDProjection, paused: false)
                            #expect(!hud.root.children.contains { ($0.userData?["hudElementKey"] as? String)?.hasPrefix("upgrade-badge") == true })
                            #expect(session.simulation.state.digest() == digest)
                        }
                    }
                }
            }
        }
    }
}
