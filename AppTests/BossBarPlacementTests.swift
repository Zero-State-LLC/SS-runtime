import SpriteKit
@testable import SurveillanceCore
import Testing
import UIKit
@testable import SSRuntime

/// OD-2: verify the compact bottom-center boss integrity bar remains inside the
/// safe canvas, never overlaps controls or upper-arena combat space, and leaves
/// authoritative simulation untouched across supported viewports and HUD scales.
@Suite(.serialized) @MainActor
struct BossBarPlacementTests {
    @Test func compactBossBarStaysClearOfControlsAndUpperCombatField() throws {
        let phases: [BossPhase] = [.publicSafety, .civilLiberties, .temporarySafeguard, .independentReview]
        for size in [CGSize(width: 704, height: 326), CGSize(width: 667, height: 375), CGSize(width: 844, height: 390)] {
            for hand in [Handedness.left, .right] {
                for scale in HUDScaleSetting.allCases {
                    for insets in [
                        EdgeInsetsPoints.zero,
                        EdgeInsetsPoints(top: 0, left: 44, bottom: 21, right: 20),
                        EdgeInsetsPoints(top: 12, left: 20, bottom: 21, right: 44)
                    ] {
                        let projector = HUDProjector(viewSize: size, safeInsets: insets, sceneSize: size)
                        let hud = HUDRenderer()
                        hud.configure(projector: projector, handedness: hand, hudScale: scale)
                        let session = GameSession()
                        let digest = session.simulation.state.digest()
                        for phase in phases {
                            hud.reset()
                            var snapshot = session.snapshot
                            snapshot.upgrade = .ricochetPulse
                            snapshot.boss = PresentationSnapshot.BossHUD(
                                id: EntityID(999),
                                integrity: 420,
                                maxIntegrity: 600,
                                phase: phase,
                                inTransition: false
                            )
                            hud.captions = [
                                CaptionBoard.Entry(
                                    text: "3 BOLTS: NARROWLY TAILORED",
                                    cueId: "test",
                                    captionClass: .safety,
                                    priority: 1,
                                    tick: 0,
                                    sequence: 0
                                )
                            ]
                            hud.render(snapshot, cameraHUD: session.cameraHUDProjection, paused: false)

                            func node(_ key: String) throws -> SKNode {
                                try #require(hud.root.children.first { $0.userData?["hudElementKey"] as? String == key })
                            }
                            func points(_ frame: CGRect) -> CGRect {
                                let topLeft = projector.points(fromScenePoint: CGPoint(x: frame.minX, y: frame.maxY))
                                let bottomRight = projector.points(fromScenePoint: CGPoint(x: frame.maxX, y: frame.minY))
                                return CGRect(
                                    x: topLeft.x,
                                    y: topLeft.y,
                                    width: bottomRight.x - topLeft.x,
                                    height: bottomRight.y - topLeft.y
                                )
                            }

                            let barFrame = try node("boss-frame").calculateAccumulatedFrame()
                            let phaseLabel = try node("boss-phase").calculateAccumulatedFrame()
                            let backdrop = try node("boss-backdrop").calculateAccumulatedFrame()
                            let barPoints = points(barFrame)
                            let backdropPoints = points(backdrop)
                            let safe = CGRect(x: 0, y: 0, width: projector.safeWidth, height: projector.safeHeight)

                            #expect(safe.contains(barPoints), "Boss bar out of safe bounds: \(size), \(hand), \(scale)")
                            #expect(safe.contains(points(phaseLabel)), "Boss phase label out of safe bounds: \(size), \(hand), \(scale)")
                            #expect(barPoints.minY > CGFloat(projector.safeHeight) * 0.72, "Boss bar must stay in bottom HUD strip, clear of Authority Court north entry")
                            #expect(backdropPoints.maxY <= CGFloat(projector.safeHeight), "Boss backdrop must stay inside safe height")

                            for key in ["integrity-frame", "exposure-frame", "upgrade-badge", "control-pause", "control-dodge", "control-stick-base", "caption-0"] {
                                #expect(!backdrop.intersects(try node(key).calculateAccumulatedFrame()),
                                        "Boss bar overlaps \(key): \(size), \(hand), \(scale)")
                            }
                            #expect(session.simulation.state.digest() == digest)
                        }
                    }
                }
            }
        }
    }
}
